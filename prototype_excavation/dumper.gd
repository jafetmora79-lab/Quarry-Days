class_name Dumper
extends CharacterBody3D
## The compact site dumper: the original game's dump truck (vehicle/truck_rig.gd) at site scale, driven with the arcade steering of
## its scripts/vehicle.gd. It carries material like any other container (Economy.dumper), so a later excavator only has to move
## material into that store and aim at mouth().

## All the balancing numbers.
const SPEC := {"capacity": 8.0, "price": 0, "max_speed": 6.5, "reverse_speed": 3.0, "accel": 4.5, "brake": 11.0, "turn": 1.5,
	"climb_step": 0.32}       # price 0 = free while prototyping; capacity m3; climb_step = the biggest bump it rides over, metres
const SCALE := 0.65
const EYE := Vector3(-0.3, 1.2, -0.8)
const WHEELS := [Vector3(-0.55, 0.3, -1.0), Vector3(0.55, 0.3, -1.0), Vector3(-0.55, 0.3, 0.85), Vector3(0.55, 0.3, 0.85)]

var store: MaterialStore
var occupied := false
var tipping := false
var chase := false            ## Tab: watch from behind
var throttle := 0.0
var steer := 0.0
var braking := true
var speed := 0.0
var rig: TruckRig
var tilt: Node3D
var cam: Camera3D
var pile: Pile
var look := Vector2.ZERO      ## yaw, pitch of the driver's head
var _bed := 0.0
var _steer_show := 0.0
var _prev_speed := 0.0
var _susp := Vector2.ZERO
var _engine_on := false

func _init(s: MaterialStore) -> void:
	store = s
	collision_layer = 16
	collision_mask = 1 | 8
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.45
	floor_constant_speed = true
	# a ball under each wheel rides over rough ground; the box above keeps the bodywork out of walls
	for at: Vector3 in WHEELS:
		var c := CollisionShape3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 0.3
		c.shape = ball
		c.position = at
		add_child(c)
	var hull := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.4, 0.7, 2.7)
	hull.shape = box
	hull.position = Vector3(0, 1.05, 0)
	add_child(hull)

func _ready() -> void:
	tilt = Node3D.new()
	add_child(tilt)
	rig = TruckRig.new()
	rig.scale = Vector3.ONE * SCALE
	tilt.add_child(rig)
	rig.build()
	cam = Camera3D.new()
	cam.fov = 80.0
	cam.near = 0.05
	tilt.add_child(cam)
	var at := rig.model.find_child("Marker_BedLoad", true, false) as Node3D
	pile = Pile.new(0.85, 0.45)
	at.add_child(pile)

func mouth() -> Vector3:
	return pile.global_position + Vector3.UP * 0.5

func refresh() -> void:
	var f := store.fraction()
	pile.show_mix(store)
	pile.position.y = -0.1 + f * 0.45
	pile.scale = Vector3(lerpf(0.75, 1.05, f), 0.4 + f * 0.8, lerpf(1.0, 1.55, f))

func board() -> void:
	occupied = true
	look = Vector2.ZERO
	cam.make_current()
	rig.start_engine()

func leave() -> void:
	occupied = false
	tipping = false
	throttle = 0.0
	steer = 0.0
	braking = true
	rig.stop_engine()

func turn_head(by: Vector2) -> void:
	look.x = clampf(look.x - by.x * 0.0025, -2.6, 2.6)
	look.y = clampf(look.y - by.y * 0.0025, -1.0, 0.7)

func _ground(at: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.9, at + Vector3.DOWN * 16.0, 1)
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
	_climb(delta)
	move_and_slide()
	var along := get_real_velocity().dot(heading)
	if absf(along) < absf(speed) - 0.3:
		speed = along                            # running into something takes the speed away
	_animate(delta)

## Rides up over a bump or small ledge instead of stopping against it. Anything taller than climb_step is a wall.
func _climb(delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z) * delta
	if not is_on_floor() or flat.length() < 0.001:
		return
	var hit := KinematicCollision3D.new()
	if not test_move(global_transform, flat, hit) or hit.get_normal().angle_to(Vector3.UP) <= floor_max_angle:
		return
	var step: float = SPEC["climb_step"]
	var ahead := Vector3(velocity.x, 0.0, velocity.z).normalized() * 0.2
	var over := global_transform
	over.origin.y += step
	if test_move(global_transform, Vector3.UP * step) or test_move(over, ahead):
		return
	var down := KinematicCollision3D.new()
	if test_move(over.translated(ahead), Vector3.DOWN * step, down):
		global_position += ahead + Vector3.UP * clampf(step + down.get_travel().y + 0.02, 0.0, step)

## Pitch and roll follow the ground under the wheels; wheels roll and steer; the sprung body leans; the bed tips.
func _animate(delta: float) -> void:
	var h: Array = []
	for w: Vector3 in WHEELS:
		var g := _ground(global_transform * Vector3(w.x, 0.0, w.z))
		h.append(global_position.y if is_nan(g) else clampf(g, global_position.y - 0.45, global_position.y + 0.45))
	var pitch := atan2((h[0] + h[1] - h[2] - h[3]) * 0.5, 1.85)
	var roll := atan2((h[1] + h[3] - h[0] - h[2]) * 0.5, 1.1)
	var k := 1.0 - exp(-10.0 * delta)
	tilt.rotation = Vector3(lerpf(tilt.rotation.x, pitch, k), 0.0, lerpf(tilt.rotation.z, roll, k))
	_steer_show = move_toward(_steer_show, steer, 3.5 * delta)
	rig.drive(speed / SCALE, delta)
	rig.set_steer(_steer_show)
	var acc := (speed - _prev_speed) / maxf(delta, 0.001)
	_prev_speed = speed
	_susp = _susp.lerp(Vector2(clampf(acc * 0.006, -0.05, 0.05), clampf(_steer_show * speed * 0.004, -0.05, 0.05)), 1.0 - exp(-6.0 * delta))
	var shake := sin(Time.get_ticks_msec() * 0.03) * 0.004 if _engine_on or occupied else 0.0
	rig.set_suspension(shake - 0.03 * store.fraction(), _susp.x, _susp.y)
	_bed = move_toward(_bed, 1.0 if tipping else 0.0, delta * 1.1)
	rig.set_bed_angle(TruckKin.BED_MAX * smoothstep(0.0, 0.95, _bed))
	if chase:
		var back := Basis(Vector3.UP, look.x) * Vector3(0, 0, 1)
		cam.position = Vector3(0, 2.6 - look.y * 2.0, 0) + back * 4.6
		cam.rotation = Vector3(look.y - 0.35, look.x, 0)
	else:
		cam.position = EYE
		cam.rotation = Vector3(look.y - 0.08, look.x, 0)
