class_name Dumper
extends CharacterBody3D
## The original game's Dump Truck at its own size (vehicle/truck_rig.gd), with its hull, cab, sounds, chase and cab cameras and
## boarding move, driven with the arcade steering of its scripts/vehicle.gd. It carries material like any other container (Economy.dumper), so a later excavator only has to move
## material into that store and aim at mouth().

## All the balancing numbers.
const SPEC := {"capacity": 8.0, "price": 0, "max_speed": 6.5, "reverse_speed": 3.0, "accel": 4.5, "brake": 11.0, "turn": 1.5}       # price 0 = free while prototyping; capacity m3
const HALF := Vector3(1.2, 1.25, 2.4)      ## half the truck's width, height and length
const SIZE := Vector3(2.2, 1.8, 4.6)        ## the original collision hull
const WHEELS := [Vector3(-0.73, 0.47, -1.55), Vector3(0.73, 0.47, -1.55), Vector3(-0.73, 0.47, 0.85), Vector3(0.73, 0.47, 0.85),
	Vector3(-0.73, 0.47, 1.65), Vector3(0.73, 0.47, 1.65)]
const BOARD_SECS := 0.6
const WHEEL_LIFT := 0.6              ## the wheel rays start this high: the tallest bump it rides over

var store: MaterialStore
var occupied := false
var tipping := false
var cab_view := false         ## Tab: from the driver's seat instead of behind the truck
var throttle := 0.0
var steer := 0.0
var braking := true
var speed := 0.0
var rig: TruckRig
var tilt: Node3D
var cam: Camera3D
var pile: Pile
var look := Vector2(0.0, -0.32)   ## yaw, pitch of the view (the original chase camera's starting pitch)
var audio: VehicleAudio
var _blend := 1.0             ## boarding / alighting camera move, 0..1
var _from := Transform3D.IDENTITY
var _out: Camera3D            ## set while stepping out: the camera to end on
var _door := 0.0
var _arm := 7.2
var _bed := 0.0
var _steer_show := 0.0
var _prev_speed := 0.0
var _susp := Vector2.ZERO
var _engine_on := false

func _init(s: MaterialStore) -> void:
	store = s
	collision_layer = 16 | 64
	collision_mask = 1 | 8 | 64
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.45
	floor_constant_speed = true
	# a ray down from each wheel rides the rough ground (far cheaper on voxel terrain than a ball); above them, the original hull
	# with its chamfered nose and tail takes the walls
	for at: Vector3 in WHEELS:
		var c := CollisionShape3D.new()
		var ray := SeparationRayShape3D.new()
		ray.length = WHEEL_LIFT
		ray.slide_on_slope = false
		c.shape = ray
		c.position = Vector3(at.x, WHEEL_LIFT, at.z)
		c.rotation.x = PI / 2.0
		add_child(c)
	var hx := SIZE.x * 0.5
	var hz := SIZE.z * 0.5
	var ramp_len := minf(0.9, hz * 0.4)
	var pts := PackedVector3Array()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			pts.append(Vector3(sx * (hx - 0.14), 0.55, sz * (hz - ramp_len)))
			pts.append(Vector3(sx * hx, 0.69, sz * (hz - ramp_len)))
			pts.append(Vector3(sx * hx, 0.55 + ramp_len * 0.36, sz * hz))
			pts.append(Vector3(sx * hx, 0.05 + SIZE.y, sz * hz))
	var hull := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	hull.shape = shape
	add_child(hull)

func _ready() -> void:
	tilt = Node3D.new()
	add_child(tilt)
	rig = TruckRig.new()
	tilt.add_child(rig)
	rig.build()
	rig.set_paint("PaintRed", "PaintOrange")
	RigCab.attach(self, "truck", rig, rig.model, "PaintRed")
	audio = VehicleAudio.new()
	add_child(audio)
	cam = Camera3D.new()
	cam.fov = 75.0
	cam.near = 0.05
	cam.far = 700.0
	add_child(cam)
	var at := rig.model.find_child("Marker_BedLoad", true, false) as Node3D
	pile = Pile.new(0.85, 0.45)
	at.add_child(pile)

## Is this point above the open bed (behind the cab)?
func over_bed(at: Vector3) -> bool:
	var p := global_transform.affine_inverse() * at
	return absf(p.x) < 1.15 and p.z > -0.75 and p.z < 2.4 and p.y > 1.1

## How far a point is from the truck's footprint.
func gap(at: Vector3) -> float:
	var p := global_transform.affine_inverse() * at
	return Vector2(maxf(absf(p.x) - HALF.x, 0.0), maxf(absf(p.z) - HALF.z, 0.0)).length()

func mouth() -> Vector3:
	return pile.global_position + Vector3.UP * 0.5

func refresh() -> void:
	var f := store.fraction()
	pile.show_mix(store)
	pile.position.y = -0.1 + f * 0.45
	pile.scale = Vector3(lerpf(0.75, 1.05, f), 0.4 + f * 0.8, lerpf(1.0, 1.55, f))

func boarding() -> bool:
	return _blend < 1.0

## The original's boarding: a short eased move from the person's eyes to the driver's view, the door and the engine with it.
func board(from: Transform3D) -> void:
	occupied = true
	look = Vector2(0.0, 0.0 if cab_view else -0.32)
	_from = from
	_out = null
	_blend = 0.0
	cam.global_transform = from
	cam.make_current()
	rig.start_engine()
	audio.start_engine()

func leave(to: Camera3D) -> void:
	occupied = false
	tipping = false
	throttle = 0.0
	steer = 0.0
	braking = true
	_from = cam.global_transform
	_out = to
	_blend = 0.0
	rig.stop_engine()
	audio.stop_engine()

func set_view(cab: bool) -> void:
	cab_view = cab
	look = Vector2(0.0, 0.0 if cab else -0.32)

func turn_head(by: Vector2) -> void:
	look.x = wrapf(look.x - by.x * 0.003, -PI, PI)
	look.y = clampf(look.y - by.y * 0.003, -0.9, 0.45) if cab_view else clampf(look.y - by.y * 0.003, -1.1, 0.25)

func _ground(at: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 16.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"].y if hit else NAN

func _physics_process(delta: float) -> void:
	if is_nan(_ground(global_position)):
		return                                   # the ground has not loaded yet: stay put
	var want := throttle if occupied and not tipping else 0.0
	if braking and occupied:
		speed = move_toward(speed, 0.0, float(SPEC["brake"]) * delta)
	elif absf(want) > 0.05:
		if signf(want) != signf(speed) and absf(speed) > 0.2:
			speed = move_toward(speed, 0.0, float(SPEC["brake"]) * delta)      # throttle against motion brakes first
		else:
			speed = clampf(speed + want * float(SPEC["accel"]) * delta, -float(SPEC["reverse_speed"]), float(SPEC["max_speed"]))
	else:
		speed = move_toward(speed, 0.0, (3.0 if occupied else 20.0) * delta)
	var grip := clampf(speed / 2.0, -1.0, 1.0)
	rotation.y -= steer * float(SPEC["turn"]) * grip * delta
	var heading := -global_basis.z
	if is_on_floor():
		var on_slope := heading.slide(get_floor_normal())
		heading = on_slope.normalized() if on_slope.length() > 0.01 else heading
		velocity = heading * speed
	else:
		velocity = Vector3(heading.x * speed, velocity.y - 18.0 * delta, heading.z * speed)
	move_and_slide()
	var along := get_real_velocity().dot(heading)
	if absf(along) < absf(speed) - 0.3:
		speed = along                            # running into something takes the speed away
	_animate(delta)

## Pitch and roll follow the ground under the wheels; wheels roll and steer; the sprung body leans; the bed tips.
func _animate(delta: float) -> void:
	var h: Array = []
	for w: Vector3 in WHEELS:
		var g := _ground(global_transform * Vector3(w.x, 0.0, w.z))
		h.append(global_position.y if is_nan(g) else clampf(g, global_position.y - 0.8, global_position.y + 0.8))
	var pitch := atan2((h[0] + h[1]) * 0.5 - (h[2] + h[3] + h[4] + h[5]) * 0.25, 2.8)
	var roll := atan2((h[1] + h[3] + h[5] - h[0] - h[2] - h[4]) / 3.0, 1.46)
	var k := 1.0 - exp(-10.0 * delta)
	tilt.rotation = Vector3(lerpf(tilt.rotation.x, pitch, k), 0.0, lerpf(tilt.rotation.z, roll, k))
	_steer_show = move_toward(_steer_show, steer, 3.5 * delta)
	rig.drive(speed, delta)
	rig.set_steer(_steer_show)
	var acc := (speed - _prev_speed) / maxf(delta, 0.001)
	_prev_speed = speed
	_susp = _susp.lerp(Vector2(clampf(acc * 0.006, -0.05, 0.05), clampf(_steer_show * speed * 0.004, -0.05, 0.05)), 1.0 - exp(-6.0 * delta))
	var shake := sin(Time.get_ticks_msec() * 0.03) * 0.004 if _engine_on or occupied else 0.0
	rig.set_suspension(shake - 0.03 * store.fraction(), _susp.x, _susp.y)
	if tipping and _bed == 0.0:
		audio.dump()
		rig.dust_burst()
	var bed_was := _bed
	_bed = move_toward(_bed, 1.0 if tipping else 0.0, delta * 1.1)
	audio.update(delta, absf(speed) / float(SPEC["max_speed"]), 0.7 if _bed != bed_was else 0.0)
	rig.set_bed_angle(TruckKin.BED_MAX * smoothstep(0.0, 0.95, _bed))
	_camera(delta)
	var c: Dictionary = get_meta("cab")
	_door = move_toward(_door, 1.0 if boarding() else 0.0, delta * 4.0)
	(c["door"] as Node3D).rotation.y = float(c["open"]) * _door

## Where the view belongs now: the driver's eyes, or the original chase camera (pulled in rather than let through a wall).
func _view(delta: float) -> Transform3D:
	var c: Dictionary = get_meta("cab")
	if cab_view:
		var eye: Vector3 = (c["ref"] as Node3D).to_global(c["eye"])
		return Transform3D(global_basis * Basis.from_euler(Vector3(look.y, look.x, 0.0)), eye)
	if absf(speed) > 1.0:
		look.x = lerp_angle(look.x, 0.0, 1.0 - exp(-0.6 * delta))
	var pivot := Transform3D(global_basis * Basis.from_euler(Vector3(look.y, look.x, 0.0)), global_position + Vector3.UP * 2.0)
	var want := Vector3(0.0, 1.6, 7.2)
	var ball := SphereShape3D.new()
	ball.radius = 0.32
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform = Transform3D(Basis.IDENTITY, pivot.origin)
	q.motion = pivot * want - pivot.origin
	q.collision_mask = 1
	var fr := get_world_3d().direct_space_state.cast_motion(q)
	var reach := want.length()
	if fr.size() == 2 and fr[0] < 1.0:
		reach = maxf(reach * fr[0], 1.8)
	_arm = reach if reach < _arm else lerpf(_arm, reach, 1.0 - exp(-7.0 * delta))
	return Transform3D(pivot.basis, pivot * (want.normalized() * _arm))

func _camera(delta: float) -> void:
	if not occupied and _out == null:
		return
	var goal := _out.global_transform if _out != null else _view(delta)
	if _blend >= 1.0:
		cam.global_transform = goal
		return
	_blend = minf(_blend + delta / BOARD_SECS, 1.0)
	var t := smoothstep(0.0, 1.0, _blend)
	var at := _from.interpolate_with(goal, t)
	at.origin.y += sin(t * PI) * 0.12
	cam.global_transform = at
	if _blend >= 1.0 and _out != null:
		_out.make_current()
		_out = null
