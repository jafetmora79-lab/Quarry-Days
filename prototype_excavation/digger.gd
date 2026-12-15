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
const READY := Vector2(2.9, 2.1)             ## the arm's resting reach and height (the stick's end pin)
const SWING_PACE := 2.2
const LIFT_PACE := 2.4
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
var hopper_points: Array[Vector3] = []   ## the hoppers it may unload into (set by main.gd)
var drop_points: Array[Vector3] = []     ## spots along conveyor belts it may unload onto (set by main.gd)
var _hopper_pt := Vector3.INF
var truck: Node3D           ## the bucket is kept out of this (set by main.gd)
var dig_held := false       ## left button is down: keep digging scoop after scoop
var aim_point := Vector3.INF    ## where the crosshair meets the world
var aim_kind := ""          ## "ground", "truck", "hopper" or ""
var aim_state := 1          ## 0 good, 1 out of reach or blocked, 2 bucket full
var follow_aim := true      ## the turntable follows the crosshair when idle (tests switch it off)
var job := 0                ## 0 idle, 1 digging, 2 unloading
var cam_yaw := 0.0
var cam_pitch := 0.58
var zoom := 7.0
var _phase := 0
var _job_t := 0.0
var _job_total := 0.0
var _target := Vector3.ZERO
var _home := Vector2.ZERO
var _dig_x0 := 0.0
var _gain0 := 0.0
var _want_dig := 0.0        ## a click waiting for the arm to be free (seconds it will wait)
var _want_unload := 0.0
var _exhausted := false
var _empty_t := 0.0
var _stall := 0.0
var _last_r := 0.0
var _reach_dig: PackedVector2Array
var _reach_carry: PackedVector2Array
var _marker: MeshInstance3D
var _marker_mat: StandardMaterial3D
signal said(text: String)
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
	cam_yaw = global_rotation.y
	cam_pitch = 0.1 if cab_view else 0.58
	job = 0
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
	job = 0
	_want_dig = 0.0
	_want_unload = 0.0
	if _marker:
		_marker.hide()
	_from = cam.global_transform
	_out = to
	_blend = 0.0
	rig.stop_engine()
	audio.stop_engine()

func set_view(cab: bool) -> void:
	cab_view = cab
	cam_pitch = 0.1 if cab else 0.58

## The mouse looks around; the arm follows whatever the crosshair is on.
func turn_head(by: Vector2) -> void:
	cam_yaw -= by.x * 0.0025
	cam_pitch = clampf(cam_pitch + by.y * 0.0025, -0.45 if cab_view else 0.12, 0.8 if cab_view else 1.2)

func wheel(dir: float) -> void:
	zoom = clampf(zoom - dir * 0.6, 4.0, 11.0)

func request_dig() -> void:
	_want_dig = 1.2

func request_unload() -> void:
	_want_unload = 1.2
	if job == 1 and _phase < 3:
		_to(3)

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
	if absf(p.x) > 1.35 or absf(p.z) > 2.6 or p.y > 1.6 or p.y < -0.5:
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

# ------------------------------------------------------------------ pointing

func _radial(p: Vector3) -> float:
	var l := global_transform.affine_inverse() * p
	return Vector2(l.x, l.z).length()

## The reach table: where the bucket's edge can be (distance from the turntable, height), sampled over the boom and stick range.
func _build_reach(attitude: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var keep := Vector4(swing, boom, stick, att)
	swing = 0.0
	att = attitude
	for i in 19:
		for j in 19:
			boom = lerpf(BOOM_MIN, BOOM_MAX, i / 18.0)
			stick = lerpf(STICK_LIM.x, STICK_LIM.y, j / 18.0)
			_pose()
			var l := global_transform.affine_inverse() * tip_point()
			out.append(Vector2(Vector2(l.x, l.z).length(), l.y))
	swing = keep.x
	boom = keep.y
	stick = keep.z
	att = keep.w
	_pose()
	return out

func _reachable(tab: PackedVector2Array, r: float, h: float) -> bool:
	for q in tab:
		if absf(q.x - r) < 0.4 and absf(q.y - h) < 0.4:
			return true
	return false

func _hopper_under(p: Vector3) -> Vector3:
	for h in hopper_points:
		var r := 2.6 if is_equal_approx(h.x, Station.HOPPER_AT.x) and is_equal_approx(h.z, Station.HOPPER_AT.z) else 1.7
		if Vector2(p.x - h.x, p.z - h.z).length() < r and p.y > h.y + 0.4:
			return h
	for q in drop_points:
		if Vector2(p.x - q.x, p.z - q.z).length() < 0.9 and p.y > q.y - 0.25:
			return q - Vector3(0, 0.6, 0)
	return Vector3.INF

func _container_point() -> Vector3:
	if aim_kind == "hopper":
		return _hopper_pt + Vector3.UP * 1.5
	# the nearest part of the bed to the machine (the arm is short, the truck is long)
	var p := truck.to_local(global_position)
	return truck.to_global(Vector3(clampf(p.x, -0.7, 0.7), 1.5, clampf(p.z, -0.4, 2.0)))

## Casts a ray from the middle of the screen and decides what the arm should do about it.
func _aim_update() -> void:
	if _reach_dig.is_empty():
		_reach_dig = _build_reach(0.1)
		_reach_carry = _build_reach(-1.1)
	aim_kind = ""
	aim_point = Vector3.INF
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * 60.0, 1 | 8 | 16)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		aim_point = hit["position"]
		var col: Object = hit["collider"]
		if truck != null and col == truck:
			aim_kind = "truck"
		elif _hopper_under(aim_point) != Vector3.INF:
			aim_kind = "hopper"
			_hopper_pt = _hopper_under(aim_point)
		elif not (col is CollisionObject3D) or (col as CollisionObject3D).get_collision_layer_value(1):
			aim_kind = "ground"
		else:
			aim_kind = ""
	aim_state = 1
	if aim_kind == "ground" and store.space() <= 0.001:
		aim_state = 2
	elif aim_kind == "ground":
		var r := _radial(aim_point)
		var h := aim_point.y - global_position.y
		var ok := r > 2.0 and _reachable(_reach_dig, r + 0.15, h + 0.2) and _reachable(_reach_dig, r, h - 0.3)
		ok = ok and not _in_chassis(aim_point + Vector3.UP * 0.5) and not _in_truck(aim_point + Vector3.UP * 0.5)
		if ok:
			aim_state = 2 if store.space() <= 0.001 else 0
	elif aim_kind == "truck" or aim_kind == "hopper":
		var c := _container_point()
		if store.total() > 1e-4 and _reachable(_reach_carry, _radial(c), 2.0):
			aim_state = 0
	_show_marker()

func _show_marker() -> void:
	if _marker == null:
		_marker = MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.62
		t.outer_radius = 0.78
		t.rings = 24
		t.ring_segments = 6
		_marker.mesh = t
		_marker_mat = StandardMaterial3D.new()
		_marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_marker_mat.no_depth_test = false
		_marker.material_override = _marker_mat
		_marker.top_level = true
		_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_marker)
	if not occupied or aim_kind == "":
		_marker.hide()
		return
	var colour := [Color(0.25, 0.9, 0.35, 0.6), Color(0.95, 0.25, 0.2, 0.55), Color(1.0, 0.6, 0.15, 0.6)][aim_state] as Color
	_marker_mat.albedo_color = colour
	_marker.global_position = (aim_point if aim_kind == "ground" else _container_point() * Vector3(1, 0, 1) + Vector3(0, aim_point.y, 0)) + Vector3.UP * 0.07
	_marker.scale = Vector3.ONE * (1.0 if aim_kind == "ground" else 1.7)
	_marker.show()

# ------------------------------------------------------------------ the arm's own movements

## Swings the upper body toward a world point. Returns what is left to turn (radians).
func _swing_to(p: Vector3, delta: float) -> float:
	var goal: float
	var l := global_transform.affine_inverse() * p
	var lt := global_transform.affine_inverse() * tip_point()
	var b := Vector2(l.x, l.z).angle()
	if Vector2(lt.x, lt.z).length() > 1.8:
		goal = swing + wrapf(Vector2(lt.x, lt.z).angle() - b, -PI, PI)         # trust where the bucket really is
	else:
		goal = -PI * 0.5 - b
	var err := wrapf(goal - swing, -PI, PI)
	swing = wrapf(swing + clampf(err * 7.0 * delta, -SWING_PACE * delta, SWING_PACE * delta), -PI, PI)
	return absf(err)

## Reaches the cutting edge out or in until it is `r` from the turntable. Returns what is left (metres).
func _reach_to(r: float, delta: float) -> float:
	var err := r - _radial(tip_point())
	_move_wrist(Vector2(clampf(err * 5.0 * delta, -2.6 * delta, 2.6 * delta), 0.0))
	return absf(err)

func _to(phase: int) -> void:
	_phase = phase
	_job_t = 0.0

func _cycle_done() -> void:
	var gain := store.total() - _gain0
	job = 0
	if gain < 0.01 and _exhausted_check():
		_exhausted = true
		said.emit("Nothing more to scoop there")

func _exhausted_check() -> bool:
	return store.space() > 0.001

func _start_dig() -> void:
	if store.space() <= 0.001:
		said.emit("Bucket full: aim at the truck or hopper and right-click")
		return
	if aim_kind != "ground":
		said.emit("Aim at the ground to dig")
		return
	if aim_state != 0:
		said.emit("Out of reach: drive closer, or aim nearer")
		return
	_target = aim_point
	job = 1
	_to(0)
	_job_total = 0.0
	_gain0 = store.total()
	_want_dig = 0.0

func _start_unload() -> void:
	if store.total() < 1e-4:
		said.emit("The bucket is empty")
		return
	if aim_kind != "truck" and aim_kind != "hopper":
		said.emit("Aim at the truck or hopper, then right-click")
		return
	if aim_state != 0:
		said.emit("Out of reach: drive closer")
		return
	_target = _container_point()
	job = 2
	_to(0)
	_job_total = 0.0
	_empty_t = 0.0
	_want_unload = 0.0

## One tick of whatever the arm is doing for the player.
func _job_step(delta: float, slow: float) -> void:
	_job_t += delta
	_job_total += delta
	var tip := tip_point()
	if _job_total > 14.0:
		job = 0
		return
	if job == 1:
		var ground := _target.y          # the surface that was aimed at (the next scoop aims at the new one)
		var depth := ground - tip.y
		match _phase:
			0:     # swing round, reach out, teeth down
				var serr := _swing_to(_target, delta)
				var rerr := _reach_to(_radial(_target) + 0.15, delta)
				att = move_toward(att, 0.1, float(SPEC["curl_speed"]) * delta)
				if _wrist().y < 1.9 or (serr > 0.2 and tip.y < global_position.y + 1.6):
					_move_wrist(Vector2(0.0, LIFT_PACE * delta))
				if serr < 0.04 and rerr < 0.12 and absf(att - 0.1) < 0.05 and _wrist().y > 1.7:
					_home = Vector2(_wrist().x, maxf(_wrist().y, 2.2))
					_to(1)
				elif _job_t > 4.0:
					said.emit("Can't get the bucket there")
					job = 0
			1:     # lower onto the surface
				var v := 2.4 if tip.y - ground > 0.6 else 1.3
				_move_wrist(Vector2(0.0, -v * delta * slow))
				if depth > 0.4:
					_dig_x0 = _wrist().x
					_to(2)
				elif _job_t > 3.0:
					_to(3)
			2:     # drag it in, curling
				att = move_toward(att, -1.2, 1.0 * delta * slow)
				_move_wrist(Vector2(-1.2 * delta * slow, -0.35 * delta if depth < 0.55 else 0.2 * delta))
				if att <= -1.15 or _wrist().x < _dig_x0 - 1.5 or _radial(tip) < 2.3 or store.space() < 0.001 or _job_t > 3.2:
					_to(3)
			3:     # lift the load clear
				att = move_toward(att, -1.1, float(SPEC["curl_speed"]) * delta)
				if depth > -0.5:
					_move_wrist(Vector2(0.0, 2.6 * delta))
				else:
					_toward(_home, 2.6, delta)
				if _wrist().distance_to(_home) < 0.12 or _job_t > 4.5:
					_cycle_done()
	else:
		match _phase:
			0:     # bring the load up and in close
				att = move_toward(att, -1.1, float(SPEC["curl_speed"]) * delta)
				_move_wrist(Vector2(0.0, LIFT_PACE * delta))
				if _wrist().y > 2.2 or boom >= BOOM_MAX - 0.02 or _job_t > 1.8:
					_to(1)
			1:     # swing to the container
				att = move_toward(att, -1.1, float(SPEC["curl_speed"]) * delta)
				if _wrist().y < 2.1:
					_move_wrist(Vector2(0.0, LIFT_PACE * delta))
				if _swing_to(_target, delta) < 0.05:
					_to(2)
				elif _job_t > 4.0:
					_to(4)
			2:     # reach out over it
				_swing_to(_target, delta)
				if _wrist().y < 2.1:
					_move_wrist(Vector2(0.0, LIFT_PACE * delta))
				var rerr := _reach_to(_radial(_target), delta)
				var now_r := _radial(tip)
				_stall = _stall + delta if absf(now_r - _last_r) < 0.002 else 0.0
				_last_r = now_r
				# the arm is at the end of its reach: the open bucket's lip swings further out than the closed one, so near enough will do
				if rerr < 0.15 or (rerr < 0.5 and _stall > 0.3):
					_to(3)
				elif _job_t > 3.0:
					said.emit("Can't reach over it from here")
					_to(4)
			3:     # open the bucket (main.gd lets the load fall once it is open and over the container)
				att = move_toward(att, ATT_LIM.y, 0.9 * delta)
				if store.total() < 1e-4:
					_empty_t += delta
				if (_empty_t > 0.45 and att > SPILL) or _job_t > 6.0 or (att >= ATT_LIM.y - 0.01 and _job_t > 3.0 and store.total() > 1e-4 and _empty_t == 0.0 and _job_t > 4.0):
					_to(4)
			4:     # back to the resting pose
				att = move_toward(att, -0.6, float(SPEC["curl_speed"]) * delta)
				_toward(READY, 2.6, delta)
				if (_wrist().distance_to(READY) < 0.15 and absf(att + 0.6) < 0.05) or _job_t > 2.5:
					job = 0

## With nothing to do the arm lets the crosshair lead the turntable.
func _idle(delta: float) -> void:
	_want_dig = maxf(_want_dig - delta, 0.0)
	_want_unload = maxf(_want_unload - delta, 0.0)
	if not dig_held:
		_exhausted = false
	if _want_unload > 0.0:
		_start_unload()
		_want_unload = 0.0
	elif _want_dig > 0.0 or (dig_held and not _exhausted and store.space() > 0.001):
		_start_dig()
		if job == 0:
			_want_dig = 0.0
			_exhausted = dig_held
	att = move_toward(att, -0.6, float(SPEC["curl_speed"]) * delta * 0.6) if att < -0.6 else att
	if follow_aim and job == 0 and aim_kind != "" and _radial(aim_point) > 1.6:
		_swing_to(aim_point, delta)

func _work_arm(delta: float) -> void:
	var was := Vector4(swing, boom, stick, att)
	var slow: float = SPEC["dig_slow"] if cutting else 1.0
	var by_hand := absf(arm_in["swing"]) + absf(arm_in["boom"]) + absf(arm_in["stick"]) + absf(arm_in["curl"]) > 0.0
	if by_hand:
		job = 0
	swing = wrapf(swing + float(arm_in["swing"]) * float(SPEC["swing_speed"]) * delta * slow, -PI, PI)
	boom = clampf(boom + float(arm_in["boom"]) * float(SPEC["boom_speed"]) * delta * slow, BOOM_MIN, BOOM_MAX)
	stick = clampf(stick + float(arm_in["stick"]) * float(SPEC["stick_speed"]) * delta * slow, STICK_LIM.x, STICK_LIM.y)
	att = clampf(att + float(arm_in["curl"]) * float(SPEC["curl_speed"]) * delta * slow, ATT_LIM.x, ATT_LIM.y)
	var before := _depth()
	var tip_was := tip_point()
	var centre_was := _bucket_centre()
	if occupied and not by_hand:
		_aim_update()
		if job != 0:
			_job_step(delta, slow)
		else:
			_idle(delta)
	_pose()
	cutting = false
	var moved := was != Vector4(swing, boom, stick, att) or absf(speed) > 0.1
	if not moved:
		return
	var tip := tip_point()
	# into the machine or the truck: refused, but a move that takes the bucket back out is always allowed
	var mid := _bucket_centre()
	if (_in_chassis(tip) and not _in_chassis(tip_was)) or (_in_chassis(mid) and not _in_chassis(centre_was)):
		_refuse(was)
		return
	var over_it := job == 2 and _phase >= 3          # the bucket is already over the truck bed, opening
	if not over_it and ((_in_truck(tip) and not _in_truck(tip_was)) or (_in_truck(mid) and not _in_truck(centre_was))):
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
	if job == 1 and (_phase == 1 or _phase == 2):
		_to(3)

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
	if occupied:
		cam_yaw += _yaw_rate * delta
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

## The driver's eyes, or an orbit view around the machine; the mouse turns either one, and the arm follows the crosshair.
func _view(delta: float) -> Transform3D:
	var c: Dictionary = get_meta("cab")
	var yaw := Basis(Vector3.UP, cam_yaw)
	if cab_view:
		var eye: Vector3 = (c["ref"] as Node3D).to_global(c["eye"])
		return Transform3D(yaw * Basis(Vector3.RIGHT, -cam_pitch), eye)
	var pivot := global_position + Vector3.UP * 2.0
	var want := yaw * Basis(Vector3.RIGHT, -cam_pitch) * Vector3(0.0, 0.0, 1.0) * zoom
	var ball := SphereShape3D.new()
	ball.radius = 0.32
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform = Transform3D(Basis.IDENTITY, pivot)
	q.motion = want
	q.collision_mask = 1
	var fr := get_world_3d().direct_space_state.cast_motion(q)
	var reach := zoom
	if fr.size() == 2 and fr[0] < 1.0:
		reach = maxf(zoom * fr[0], 1.8)
	_arm = reach if reach < _arm else lerpf(_arm, reach, 1.0 - exp(-7.0 * delta))
	var at := pivot + want.normalized() * _arm
	return Transform3D(Basis.looking_at(pivot - at), at)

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
