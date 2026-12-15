class_name Digger
extends CharacterBody3D
## The original game's excavator at its own size (vehicle/excavator_rig.gd: model, arm linkage, hydraulics, tracks; vehicle/rig_cab.gd:
## cab door; vehicle/vehicle_audio.gd: sounds). The bucket removes ground only where its own box sweeps through it, with
## Excavator.dig(), and what comes out goes into an ordinary MaterialStore (Economy.digger).

## All the balancing numbers.
## The bucket's real size: about 0.85 m wide and roughly 0.35 m3 heaped. The game lets it hold CAPACITY_FACTOR times that, so a
## shift is a few scoops rather than dozens.
const PHYSICAL_VOLUME := 0.35
const CAPACITY_FACTOR := 7.0
const SPEC := {"capacity": PHYSICAL_VOLUME * CAPACITY_FACTOR, "price": 0, "max_speed": 3.6, "reverse_speed": 2.6, "accel": 2.8, "brake": 10.0, "turn": 1.2,
	"swing_speed": 1.1, "boom_speed": 0.7, "stick_speed": 0.9, "curl_speed": 1.8,      # radians per second
	"dig_speed": 60.0, "dig_slow": 0.55,     # voxels per second on soft ground; how much the arm slows while cutting
	"power": [1.0, 0.8, 0.35, 0.6, 1.0]}     # per Geology material: dirt, gravel, bedrock, ore, topsoil
const HALF := Vector3(1.1, 1.3, 1.75)        ## half the machine's width, height and length (tracks and house, not the arm)
const BOOM_MIN := -0.4                       ## a little below the model's own -0.15, so it can dig about 1.4 m under its tracks
const BOOM_MAX := 0.95
const STICK_LIM := Vector2(-0.8, 0.85)
const ATT_LIM := Vector2(-1.3, 0.9)          ## bucket attitude in the world: negative = curled, positive = open
const SPILL := 0.35                          ## open further than this and the load slides out
const DUMP_RATE := 2.5                       ## m3 per second
const WHEEL_LIFT := 0.6
const FEET := [Vector3(-0.75, 0, -1.2), Vector3(0.75, 0, -1.2), Vector3(-0.75, 0, 1.2), Vector3(0.75, 0, 1.2)]
const BOARD_SECS := 0.6

var store: MaterialStore
var occupied := false
var cab_view := false
var drive := 0.0            ## -1..1
var turn := 0.0
var braking := true
var speed := 0.0
var swing := 0.0
var boom := 0.35
var stick := -0.5
var att := -0.6
var arm_in := {"swing": 0.0, "boom": 0.0, "stick": 0.0, "curl": 0.0}   ## -1..1 per joint, from the keys and buttons
var mouse := Vector2.ZERO   ## mouse movement waiting to be turned into swing and boom
var cutting := false        ## the bucket is in the ground this tick
var assist := false         ## T: the old one-button dig (left button) and tip (right button) instead of working the bucket directly
var reach_pending := 0.0    ## wheel notches waiting to become reach, metres
var truck: Node3D           ## the bucket is kept out of this (set by main.gd)
var dig_held := false       ## left button: lower in, drag, curl, lift, by itself
var tip_held := false       ## right button: raise clear and open
var _stroke := 0            ## 0 none, 1 going in, 2 dragging, 3 coming back up
var _stroke_time := 0.0
var _home := Vector2.ZERO   ## where the wrist was when the dig began (reach, height)
var _rearm := true          ## the button has been let go since the last dig
var _closing := false
var removed_total := 0.0
var bite_ms: Array = []     ## what each bite cost, for the performance check
var last_blocked := -1
var rig: ExcavatorRig
var audio: VehicleAudio
var tilt: Node3D
var cam: Camera3D
var pile: Pile
var look := Vector2(0.0, -0.38)
var _scoop: DigTool
var _excavator: Excavator
var _floor_at := Callable()
var _tip_local := Vector3(0, -0.5, -0.5)
var _last_mouth := Vector3.INF
var _blend := 1.0
var _from := Transform3D.IDENTITY
var _out: Camera3D
var _door := 0.0
var _arm := 6.5
var _yaw_rate := 0.0
var _prev_joints := Vector4.ZERO

func _init(s: MaterialStore, excavator: Excavator) -> void:
	store = s
	_excavator = excavator
	collision_layer = 16 | 64
	collision_mask = 1 | 8 | 64
	floor_max_angle = deg_to_rad(40.0)
	floor_snap_length = 0.45
	floor_constant_speed = true
	for at: Vector3 in FEET:
		var c := CollisionShape3D.new()
		var ray := SeparationRayShape3D.new()
		ray.length = WHEEL_LIFT
		ray.slide_on_slope = false
		c.shape = ray
		c.position = Vector3(at.x, WHEEL_LIFT, at.z)
		c.rotation.x = PI / 2.0
		add_child(c)
	var hull := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 1.6, 3.0)
	hull.shape = box
	hull.position = Vector3(0, 1.4, 0)
	add_child(hull)

func _ready() -> void:
	tilt = Node3D.new()
	add_child(tilt)
	rig = ExcavatorRig.new()
	tilt.add_child(rig)
	rig.build()
	RigCab.attach(self, "excavator", rig.turret, rig.model, "PaintYellow")
	audio = VehicleAudio.new()
	add_child(audio)
	cam = Camera3D.new()
	cam.fov = 75.0
	cam.near = 0.05
	cam.far = 700.0
	add_child(cam)
	var tip := rig.model.find_child("Marker_BucketTip", true, false) as Node3D
	_tip_local = rig.bucket.global_transform.affine_inverse() * tip.global_position
	# the bucket's own width decides how wide it cuts
	var half_w := 0.0
	for m: MeshInstance3D in rig.bucket.find_children("*", "MeshInstance3D", true, false) + ([rig.bucket] if rig.bucket is MeshInstance3D else []):
		half_w = maxf(half_w, m.get_aabb().size.x * 0.5)
	_scoop = DigTool.new("Excavator bucket", DigTool.Shape.BOX, clampf(half_w, 0.3, 0.55), SPEC["dig_speed"], 0.0, SPEC["power"])
	pile = Pile.new(half_w * 0.8, 0.22)
	pile.position = _tip_local * 0.55
	rig.bucket.add_child(pile)
	_pose()

# ------------------------------------------------------------------ what main.gd needs from any vehicle

func gap(at: Vector3) -> float:
	var p := global_transform.affine_inverse() * at
	return Vector2(maxf(absf(p.x) - HALF.x, 0.0), maxf(absf(p.z) - HALF.z, 0.0)).length()

func boarding() -> bool:
	return _blend < 1.0

func board(from: Transform3D) -> void:
	occupied = true
	look = Vector2(0.0, 0.0 if cab_view else -0.38)
	mouse = Vector2.ZERO
	_from = from
	_out = null
	_blend = 0.0
	cam.global_transform = from
	cam.make_current()
	rig.start_engine()
	audio.start_engine()

func leave(to: Camera3D) -> void:
	occupied = false
	drive = 0.0
	turn = 0.0
	braking = true
	for k in arm_in:
		arm_in[k] = 0.0
	dig_held = false
	tip_held = false
	_stroke = 0
	_from = cam.global_transform
	_out = to
	_blend = 0.0
	rig.stop_engine()
	audio.stop_engine()

func set_view(cab: bool) -> void:
	cab_view = cab
	look = Vector2(0.0, 0.0 if cab else -0.38)

## Mouse: sideways swings the upper body; forward lowers the bucket and back raises it (assist mode: reach out and in).
func turn_head(by: Vector2) -> void:
	mouse += by

## Wheel: out (+1) or in (-1), 40 cm a notch, worked by boom and stick together.
func wheel(dir: float) -> void:
	reach_pending = clampf(reach_pending + dir * 0.4, -3.0, 3.0)

func refresh() -> void:
	var f := store.fraction()
	pile.show_mix(store)
	pile.scale = Vector3.ONE * (0.55 + 0.5 * f)

## Where the load sits (world).
func mouth() -> Vector3:
	return pile.global_position

## The cutting edge (world).
func tip_point() -> Vector3:
	return rig.bucket.global_transform * _tip_local

## Where the planner keeps ground from being taken (set by main.gd each tick).
func protect(floor_at: Callable) -> void:
	_floor_at = floor_at

# ------------------------------------------------------------------ the arm and the bucket

func _pose() -> void:
	# the bucket keeps its attitude in the world as the arm moves, so a load is not tipped out by raising the boom
	rig.set_pose(swing, boom, stick, att - boom - stick)
	rig.boom.rotation.x = boom          # set_pose stops at the model's own boom limit; digging goes a little lower

func _solid(at: Vector3) -> float:
	var v: float = _excavator.tool.get_voxel_f(Vector3i((at / Excavator.VOXEL).round()))
	return maxf(-v, 0.0)

## How deep the cutting edge is in the ground (0 = in air), sampled at three points across it.
func _depth() -> float:
	var d := 0.0
	var side := rig.bucket.global_basis.x.normalized() * _scoop.radius * 0.8
	var tip := tip_point()
	for p: Vector3 in [tip, tip - side, tip + side]:
		d += _solid(p)
	return d

## Is any part of the cutting edge, or the middle of the bucket, in ground?
func _contact() -> float:
	return _depth() + _solid(_bucket_centre())

## The arm may not bring the bucket into the machine itself.
func _in_chassis(at: Vector3) -> bool:
	var p := global_transform.affine_inverse() * at
	return absf(p.x) < HALF.x + 0.15 and absf(p.z) < HALF.z + 0.15 and p.y < 2.6

## The truck's cab and sides (the open bed, from above, is the way in).
func _in_truck(at: Vector3) -> bool:
	if truck == null:
		return false
	var p := truck.global_transform.affine_inverse() * at
	if absf(p.x) > 1.35 or absf(p.z) > 2.6 or p.y > 2.25 or p.y < -0.5:
		return false
	return not (absf(p.x) < 1.0 and p.z > -0.7 and p.z < 2.3 and p.y > 1.2)

func _bucket_centre() -> Vector3:
	return rig.bucket.global_transform * (_tip_local * 0.75)

## The stick's end pin in the arm's own plane: x = reach forward, y = height.
func _wrist() -> Vector2:
	return ExcavatorKin.fk(boom, stick, 0.0)["W"]

## Moves that pin by `by`, working boom and stick together, as far as their limits allow.
func _move_wrist(by: Vector2) -> void:
	var f := ExcavatorKin.fk(boom, stick, 0.0)
	var w: Vector2 = f["W"]
	var a := (w - ExcavatorKin.P0).orthogonal() * -1.0        # how the pin moves per radian of boom
	var b := (w - (f["E"] as Vector2)).orthogonal() * -1.0    # ... and of stick
	# damped least squares: stays calm when the arm is nearly straight
	var m00 := a.x * a.x + b.x * b.x + 0.05
	var m01 := a.x * a.y + b.x * b.y
	var m11 := a.y * a.y + b.y * b.y + 0.05
	var det := m00 * m11 - m01 * m01
	var q := Vector2(m11 * by.x - m01 * by.y, m00 * by.y - m01 * by.x) / det
	boom = clampf(boom + a.dot(q), BOOM_MIN, BOOM_MAX)
	stick = clampf(stick + b.dot(q), STICK_LIM.x, STICK_LIM.y)

func _toward(goal: Vector2, pace: float, delta: float) -> void:
	_move_wrist((goal - _wrist()).limit_length(pace * delta))

## The one-button dig, and the tidy-up after tipping. Every movement is the arm's own, so the bucket cuts what it passes through.
func _auto(delta: float, slow: float) -> void:
	var tip := tip_point()
	var high := global_position.y + 1.7
	if tip_held:
		_stroke = 0
		_closing = true
		if tip.y < high:
			_move_wrist(Vector2(0.0, 1.6 * delta))
		else:
			att = move_toward(att, ATT_LIM.y, float(SPEC["curl_speed"]) * delta)
		return
	if _closing:
		att = move_toward(att, -0.6, float(SPEC["curl_speed"]) * delta)
		_closing = att > -0.6
	if not dig_held:
		_rearm = true
	elif _stroke == 0 and _rearm:
		_stroke = 1
		_stroke_time = 0.0
		_rearm = false
		_closing = false
		_home = Vector2(_wrist().x, maxf(_wrist().y, 2.2))
	if _stroke == 0:
		return
	_stroke_time += delta
	if (_stroke < 3 and not dig_held) or (_stroke == 2 and (att <= -1.15 or _wrist().x < 2.1 or store.space() < 0.001 or _stroke_time > 3.0)):
		_stroke = 3
		_stroke_time = 0.0
	var ground := _ground(tip)
	var depth := (global_position.y if is_nan(ground) else ground) - tip.y
	match _stroke:
		1:
			att = move_toward(att, 0.1, float(SPEC["curl_speed"]) * delta)     # teeth down, not open far enough to spill
			_move_wrist(Vector2(0.0, -1.5 * delta * slow))
			if depth > 0.4 or _stroke_time > 2.5:
				_stroke = 2
				_stroke_time = 0.0
		2:
			att = move_toward(att, -1.2, 1.0 * delta * slow)
			_move_wrist(Vector2(-1.2 * delta * slow, -0.2 * delta if depth < 0.4 else 0.2 * delta))
		3:
			att = move_toward(att, -1.1, float(SPEC["curl_speed"]) * delta)
			# straight up out of the hole first, then back to where the dig began
			if depth > -0.5:
				_move_wrist(Vector2(0.0, 2.2 * delta))
			else:
				_toward(_home, 2.2, delta)
			if _wrist().distance_to(_home) < 0.12 or _stroke_time > 2.5:
				_stroke = 0

func _work_arm(delta: float) -> void:
	var was := Vector4(swing, boom, stick, att)
	var slow: float = SPEC["dig_slow"] if cutting else 1.0
	var by_hand := absf(arm_in["boom"]) + absf(arm_in["stick"]) + absf(arm_in["curl"]) > 0.0
	if by_hand:
		_stroke = 0
		_closing = false
	swing = wrapf(swing + clampf(float(arm_in["swing"]) * float(SPEC["swing_speed"]) * delta + mouse.x * -0.003, -0.04, 0.04) * slow, -PI, PI)
	boom = clampf(boom + float(arm_in["boom"]) * float(SPEC["boom_speed"]) * delta * slow, BOOM_MIN, BOOM_MAX)
	stick = clampf(stick + float(arm_in["stick"]) * float(SPEC["stick_speed"]) * delta * slow, STICK_LIM.x, STICK_LIM.y)
	att = clampf(att + float(arm_in["curl"]) * float(SPEC["curl_speed"]) * delta * slow, ATT_LIM.x, ATT_LIM.y)
	var before := _depth()
	var tip_was := tip_point()
	var centre_was := _bucket_centre()
	var out := 0.0
	var up := 0.0
	if assist:
		out = clampf(mouse.y * -0.005, -0.08, 0.08)           # (the old way: the mouse reaches, one button digs)
		_home.x += out
	else:
		up = clampf(mouse.y * 0.004, -0.05, 0.05)              # forward (negative) is down, back is up
		var step := clampf(reach_pending, -4.0 * delta, 4.0 * delta)
		reach_pending -= step
		out = step
	mouse = Vector2.ZERO
	if out != 0.0 or up != 0.0:
		_move_wrist(Vector2(out, up))
	if occupied and assist and not by_hand:
		_auto(delta, slow)
	_pose()
	cutting = false
	var moved := was != Vector4(swing, boom, stick, att) or absf(speed) > 0.1
	if not moved:
		return
	var tip := tip_point()
	# into the machine or the truck: refused, but a move that takes the bucket back out is always allowed
	var centre := Vector2(global_position.x, global_position.z)
	var mid := _bucket_centre()
	if (_in_chassis(tip) or _in_chassis(mid)) and Vector2(tip.x, tip.z).distance_to(centre) < Vector2(tip_was.x, tip_was.z).distance_to(centre) - 0.001:
		_refuse(was)
		return
	if (_in_truck(tip) and not _in_truck(tip_was)) or (_in_truck(mid) and not _in_truck(centre_was)):
		_refuse(was)
		return
	var depth := _depth()
	if _contact() <= 0.0 or att > SPILL:
		_last_mouth = Vector3.INF
		return
	cutting = true
	var took := _bite(delta) if store.space() > 0.001 else 0.0
	# ground the bucket could not take (full, protected) or cuts too slowly (rock) stops it going any deeper; never on the way up
	var now := _depth()
	if tip.y < tip_was.y - 0.001 and ((took <= 0.0 and depth > before + 0.15 and depth > 0.6) or now > 2.4):
		_refuse(was)

func _refuse(was: Vector4) -> void:
	swing = was.x
	boom = was.y
	stick = was.z
	att = was.w
	_pose()
	if _stroke == 1 or _stroke == 2:
		_stroke = 3
		_stroke_time = 0.0

## Takes out what the bucket's box passes through since the last tick.
func _bite(delta: float) -> float:
	var centre := _bucket_centre()
	var basis := rig.bucket.global_basis.orthonormalized()
	var from := centre if _last_mouth == Vector3.INF or _last_mouth.distance_to(centre) > 0.8 else _last_mouth
	var steps := clampi(ceili(from.distance_to(centre) / 0.2), 1, 3)
	var began := Time.get_ticks_usec()
	var took := 0.0
	for i in steps:
		var at := from.lerp(centre, float(i + 1) / steps)
		var room := store.space()
		if room <= 0.001 or _in_chassis(at):
			break
		var res := _excavator.dig(_scoop, at, basis, delta, room, _floor_at)
		if res["total"] > 0.0:
			store.add(res["removed"])
			took += res["total"]
		last_blocked = res["blocked"]
	_last_mouth = centre
	bite_ms.append((Time.get_ticks_usec() - began) / 1000.0)
	if took > 0.0:
		removed_total += took
		refresh()
	return took

# ------------------------------------------------------------------ driving

func _ground(at: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 16.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"].y if hit else NAN

func _physics_process(delta: float) -> void:
	if is_nan(_ground(global_position)):
		return
	var want := drive if occupied else 0.0
	var spin := turn if occupied else 0.0
	if braking and occupied:
		speed = move_toward(speed, 0.0, float(SPEC["brake"]) * delta)
	elif absf(want) > 0.05:
		speed = clampf(speed + want * float(SPEC["accel"]) * delta, -float(SPEC["reverse_speed"]), float(SPEC["max_speed"]))
	else:
		speed = move_toward(speed, 0.0, 6.0 * delta)
	_yaw_rate = move_toward(_yaw_rate, -spin * float(SPEC["turn"]), 5.0 * delta)     # tracks turn it on the spot
	rotation.y += _yaw_rate * delta
	var heading := -global_basis.z
	var was := global_position
	if is_on_floor():
		var on_slope := heading.slide(get_floor_normal())
		heading = on_slope.normalized() if on_slope.length() > 0.01 else heading
		velocity = heading * speed
	else:
		velocity = Vector3(heading.x * speed, velocity.y - 18.0 * delta, heading.z * speed)
	move_and_slide()
	var along := get_real_velocity().dot(heading)
	if absf(along) < absf(speed) - 0.3:
		speed = along
	_animate(delta, (global_position - was).dot(-global_basis.z) / maxf(delta, 0.001))

func _animate(delta: float, travel: float) -> void:
	var h: Array = []
	for w: Vector3 in FEET:
		var g := _ground(global_transform * w)
		h.append(global_position.y if is_nan(g) else clampf(g, global_position.y - 0.6, global_position.y + 0.6))
	var pitch := atan2((h[0] + h[1] - h[2] - h[3]) * 0.5, 2.4)
	var roll := atan2((h[1] + h[3] - h[0] - h[2]) * 0.5, 1.5)
	var k := 1.0 - exp(-10.0 * delta)
	tilt.rotation = Vector3(lerpf(tilt.rotation.x, pitch, k), 0.0, lerpf(tilt.rotation.z, roll, k))
	_animate_tracks(delta, travel)
	_work_arm(delta)
	var joints := Vector4(swing, boom, stick, att)
	var hyd := (joints - _prev_joints).length() / maxf(delta, 0.001)
	_prev_joints = joints
	audio.update(delta, clampf(absf(speed) / float(SPEC["max_speed"]), 0.0, 1.0) * 0.7 + (0.35 if cutting else 0.0), hyd)
	_camera(delta)
	var c: Dictionary = get_meta("cab")
	_door = move_toward(_door, 1.0 if boarding() else 0.0, delta * 4.0)
	(c["door"] as Node3D).rotation.y = float(c["open"]) * _door

## Each track moves with the ground it covers: going straight they match, turning on the spot they run opposite ways.
func _animate_tracks(delta: float, travel: float) -> void:
	var left := travel - _yaw_rate * 0.75
	var right := travel + _yaw_rate * 0.75
	for w: Array in rig._wheels:
		var node := w[0] as Node3D
		var x := (global_transform.affine_inverse() * node.global_position).x
		node.rotate_x(-(left if x < 0.0 else right) * delta / float(w[1]))
	var belts := rig.belt_mats()
	for i in belts.size():
		var m := belts[i] as StandardMaterial3D
		m.uv1_offset.x = fposmod(m.uv1_offset.x + (left if i == 0 else right) * delta / ExcavatorRig.BELT_PITCH, 1000.0)

# ------------------------------------------------------------------ cameras

## The driver's eyes, or a chase view over the right shoulder that swings with the upper body, so the bucket stays in sight.
func _view(delta: float) -> Transform3D:
	var c: Dictionary = get_meta("cab")
	var yaw := global_basis * Basis(Vector3.UP, swing)
	if cab_view:
		var eye: Vector3 = (c["ref"] as Node3D).to_global(c["eye"])
		return Transform3D(yaw * Basis.from_euler(Vector3(-0.25 + look.y, 0.0, 0.0)), eye)
	var pivot := Transform3D(yaw, global_position + Vector3.UP * 2.0)
	var want := Vector3(2.6, 2.6, 4.6)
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
	var at := pivot * (want.normalized() * _arm)
	var target := pivot * Vector3(0.0, -1.6, -3.0)
	return Transform3D(Basis.looking_at(target - at), at)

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
