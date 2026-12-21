extends CharacterBody3D
class_name Truck
## The player's old pickup. Arcade driving: W/S throttle, A/D steer, Space brake. It can only go on the road, in the yard and around town: leave
## them and it slides along the edge. Drifts and fallen trees stop it. The front of the truck is -Z.

const MAX_SPEED := 11.0
const REVERSE_SPEED := 4.0
const ACCEL := 5.0
const BRAKE := 11.0
const DRAG := 1.4
const STEER_RATE := 0.95
const ROAD_LIMIT := 4.3
const GRAVITY := 25.0
const TANK := 40.0                         ## litres
const FUEL_PER_M := 0.006                  ## litres per metre driven under throttle
const BED_CAP := 24                        ## logs the bed holds

var game: Node3D
var v: float = 0.0                         ## forward speed, m/s (negative: reversing)
var active: bool = false                   ## someone is driving it
var use_ext: bool = false                  ## tests drive it with `ext` = (throttle, steer, brake)
var ext: Vector3 = Vector3.ZERO
var model: Node3D
var wheels: Array[Node3D] = []
var lights: Array[SpotLight3D] = []
var glow_mat: StandardMaterial3D
var fuel: float = 25.0
var out_of_fuel: bool = false
var speed_mult: float = 1.0                ## storms slow it
var bed_logs: int = 0
var bed_vis: Node3D
var sprays: Array[CPUParticles3D] = []
var engine_tier := 0                       ## 0 stock, 1 tuned (+15% top speed), 2 big engine (+30%)
var has_plough := false                    ## a blade on the front: drive through snow drifts
var has_chains := false                    ## chains: storms slow the truck half as much
var plough_vis: Node3D
var chain_vis: Array[Node3D] = []
var ploughed := 0                          ## drifts the blade has thrown aside (read by the tests)

func _ready() -> void:
	add_to_group("truck")
	collision_layer = 1
	collision_mask = 3                     ## the world, and the drifts and trees on the road
	floor_snap_length = 1.0
	floor_max_angle = deg_to_rad(50.0)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.9, 1.5, 4.8)
	cs.shape = sh
	cs.position = Vector3(0, 0.78, 0)
	add_child(cs)
	_build_model()

func _pm(parent: Node, pos: Vector3, size: Vector3, col: Color, rough: float = 0.8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi

## A one-sided panel: seen from the front/top only, so it is invisible from inside the cab. `rot` turns it (a quad faces +Z by default).
func _pq(parent: Node, pos: Vector3, size: Vector2, col: Color, rot: Vector3, rough: float = 0.8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	mi.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi

func _build_model() -> void:
	if not ResourceLoader.exists("res://assets/vehicles/VEH_pickup.glb"):
		_build_model_boxes()
		return
	model = Node3D.new()
	model.name = "Model"
	add_child(model)
	# the Blender pickup: paint, chrome, glass, snow on the hood and roof; the wheels are separate nodes with their origin on the axle
	var car := Kit.car_node("pickup", Color(0.24, 0.4, 0.3), false)
	model.add_child(car)
	for w in car.find_children("Wheel_*", "Node3D", true, false):
		wheels.append(w as Node3D)
	glow_mat = StandardMaterial3D.new()
	glow_mat.albedo_color = Color(0.9, 0.9, 0.8)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.95, 0.75)
	glow_mat.emission_energy_multiplier = 0.2
	for mi in car.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for si in m.mesh.get_surface_count():
			var sm := m.get_active_material(si)
			if sm != null and sm.resource_name == "Headlight":
				m.set_surface_override_material(si, glow_mat)
	bed_vis = Node3D.new()
	bed_vis.position = Vector3(0, 1.05, 1.65)
	bed_vis.visible = false
	model.add_child(bed_vis)
	_pm(bed_vis, Vector3(0, 0.25, 0), Vector3(1.6, 0.5, 1.7), Color(0.42, 0.28, 0.16))
	for sx in [-0.72, 0.72]:
		var sp := SpotLight3D.new()
		sp.position = Vector3(sx, 1.08, -2.5)
		sp.spot_range = 40.0
		sp.spot_angle = 30.0
		sp.light_energy = 0.0
		sp.light_color = Color(1.0, 0.95, 0.8)
		model.add_child(sp)
		lights.append(sp)
	# snow thrown up behind the rear wheels
	for sx in [-0.98, 0.98]:
		var sp := CPUParticles3D.new()
		sp.position = Vector3(sx, 0.25, 2.1)
		sp.amount = 36
		sp.lifetime = 0.9
		sp.local_coords = false
		sp.direction = Vector3(0, 0.6, 1.0)
		sp.spread = 28.0
		sp.initial_velocity_min = 1.5
		sp.initial_velocity_max = 4.0
		sp.gravity = Vector3(0, -5.0, 0)
		sp.scale_amount_min = 0.5
		sp.scale_amount_max = 1.4
		var qm := QuadMesh.new()
		qm.size = Vector2(0.12, 0.12)
		var qmat := StandardMaterial3D.new()
		qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qmat.albedo_color = Color(1, 1, 1, 0.8)
		qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qm.material = qmat
		sp.mesh = qm
		sp.emitting = false
		sp.layers = 2
		model.add_child(sp)
		sprays.append(sp)
	# what you see from the driver's seat: dashboard, steering wheel, seat
	_pm(model, Vector3(0, 1.27, -0.95), Vector3(1.6, 0.24, 0.42), Color(0.12, 0.12, 0.13))
	_pm(model, Vector3(-0.45, 1.2, -0.05), Vector3(0.55, 0.5, 0.5), Color(0.35, 0.2, 0.15))
	var wheel := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.15
	tm.outer_radius = 0.19
	tm.rings = 14
	tm.ring_segments = 6
	wheel.mesh = tm
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.08, 0.08, 0.08)
	wheel.material_override = wmat
	wheel.position = Vector3(-0.45, 1.5, -0.72)
	wheel.rotation_degrees.x = 65.0
	model.add_child(wheel)


func _build_model_boxes() -> void:
	model = Node3D.new()
	model.name = "Model"
	add_child(model)
	var paint := Color(0.24, 0.4, 0.3)
	var snow := Color(0.6, 0.62, 0.66)
	var dark := Color(0.1, 0.1, 0.11)
	_pm(model, Vector3(0, 0.82, 0.2), Vector3(1.9, 0.7, 4.6), paint)
	_pm(model, Vector3(0, 1.12, -1.7), Vector3(1.84, 0.3, 1.4), paint)
	_pm(model, Vector3(0, 1.55, -0.3), Vector3(1.84, 0.95, 1.6), paint.lightened(0.05))
	_pq(model, Vector3(0, 1.62, -1.115), Vector2(1.6, 0.55), Color(0.3, 0.4, 0.5), Vector3(0, 180, 0), 0.2)
	_pm(model, Vector3(0, 1.0, 1.65), Vector3(1.84, 0.1, 1.9), Color(0.2, 0.2, 0.22))
	for sx in [-0.9, 0.9]:
		_pm(model, Vector3(sx, 1.3, 1.65), Vector3(0.08, 0.5, 1.9), paint)
	_pm(model, Vector3(0, 1.3, 0.72), Vector3(1.84, 0.5, 0.08), paint)
	_pm(model, Vector3(0, 1.3, 2.6), Vector3(1.84, 0.5, 0.08), paint)
	bed_vis = Node3D.new()
	bed_vis.position = Vector3(0, 1.05, 1.65)
	bed_vis.visible = false
	model.add_child(bed_vis)
	_pm(bed_vis, Vector3(0, 0.25, 0), Vector3(1.6, 0.5, 1.7), Color(0.42, 0.28, 0.16))
	_pm(model, Vector3(0, 0.55, -2.45), Vector3(2.0, 0.2, 0.2), Color(0.55, 0.55, 0.58))
	_pm(model, Vector3(0, 0.55, 2.7), Vector3(2.0, 0.2, 0.2), Color(0.55, 0.55, 0.58))
	_pq(model, Vector3(0, 2.05, -0.3), Vector2(1.9, 1.7), snow, Vector3(-90, 0, 0), 0.9)
	_pq(model, Vector3(0, 1.29, -1.7), Vector2(1.8, 1.3), snow, Vector3(-90, 0, 0), 0.9)
	_pq(model, Vector3(0, 1.07, 1.65), Vector2(1.7, 1.8), snow, Vector3(-90, 0, 0), 0.9)
	# headlights
	glow_mat = StandardMaterial3D.new()
	glow_mat.albedo_color = Color(0.9, 0.9, 0.8)
	glow_mat.emission_enabled = true
	glow_mat.emission = Color(1.0, 0.95, 0.75)
	glow_mat.emission_energy_multiplier = 0.2
	for sx in [-0.7, 0.7]:
		var hl := _pm(model, Vector3(sx, 0.98, -2.42), Vector3(0.32, 0.2, 0.05), Color.WHITE)
		hl.material_override = glow_mat
		var sp := SpotLight3D.new()
		sp.position = Vector3(sx, 0.98, -2.5)
		sp.spot_range = 40.0
		sp.spot_angle = 30.0
		sp.light_energy = 0.0
		sp.light_color = Color(1.0, 0.95, 0.8)
		model.add_child(sp)
		lights.append(sp)
	# wheels
	for wp in [Vector3(-0.98, 0.42, -1.55), Vector3(0.98, 0.42, -1.55), Vector3(-0.98, 0.42, 1.6), Vector3(0.98, 0.42, 1.6)]:
		var pivot := Node3D.new()
		pivot.position = wp
		model.add_child(pivot)
		var wm := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.42
		cm.bottom_radius = 0.42
		cm.height = 0.3
		cm.radial_segments = 12
		wm.mesh = cm
		var m := StandardMaterial3D.new()
		m.albedo_color = dark
		wm.material_override = m
		wm.rotation_degrees.z = 90.0
		pivot.add_child(wm)
		wheels.append(pivot)
	# snow thrown up behind the rear wheels
	for sx in [-0.98, 0.98]:
		var sp := CPUParticles3D.new()
		sp.position = Vector3(sx, 0.25, 2.1)
		sp.amount = 36
		sp.lifetime = 0.9
		sp.local_coords = false
		sp.direction = Vector3(0, 0.6, 1.0)
		sp.spread = 28.0
		sp.initial_velocity_min = 1.5
		sp.initial_velocity_max = 4.0
		sp.gravity = Vector3(0, -5.0, 0)
		sp.scale_amount_min = 0.5
		sp.scale_amount_max = 1.4
		var qm := QuadMesh.new()
		qm.size = Vector2(0.12, 0.12)
		var qmat := StandardMaterial3D.new()
		qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		qmat.albedo_color = Color(1, 1, 1, 0.8)
		qmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		qm.material = qmat
		sp.mesh = qm
		sp.emitting = false
		sp.layers = 2
		model.add_child(sp)
		sprays.append(sp)
	# what you see from the driver's seat: dashboard, steering wheel, seat
	_pm(model, Vector3(0, 1.27, -0.95), Vector3(1.6, 0.24, 0.42), Color(0.12, 0.12, 0.13))
	_pm(model, Vector3(-0.45, 1.2, -0.05), Vector3(0.55, 0.5, 0.5), Color(0.35, 0.2, 0.15))
	var wheel := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.15
	tm.outer_radius = 0.19
	tm.rings = 14
	tm.ring_segments = 6
	wheel.mesh = tm
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.08, 0.08, 0.08)
	wheel.material_override = wmat
	wheel.position = Vector3(-0.45, 1.5, -0.72)
	wheel.rotation_degrees.x = 65.0
	model.add_child(wheel)

## The logs in the bed: the pile in the back grows with them.
## Fits what the player has bought: engine tier, chains, plough blade (with their looks).
func apply_upgrades(econ) -> void:
	engine_tier = 2 if econ.has("engine2") else (1 if econ.has("engine1") else 0)
	has_chains = econ.has("chains")
	has_plough = econ.has("plough")
	if has_plough and plough_vis == null and model != null:
		plough_vis = Node3D.new()
		plough_vis.position = Vector3(0, 0.52, -2.55)
		model.add_child(plough_vis)
		_pm(plough_vis, Vector3(0, 0.0, 0.0), Vector3(2.4, 0.62, 0.1), Color(0.9, 0.62, 0.1), 0.6)
		_pm(plough_vis, Vector3(0, -0.05, 0.22), Vector3(2.2, 0.1, 0.5), Color(0.25, 0.25, 0.28))
		for sx in [-1.0, 1.0]:
			_pm(plough_vis, Vector3(sx * 0.9, 0.0, 0.32), Vector3(0.1, 0.1, 0.7), Color(0.25, 0.25, 0.28))
		plough_vis.rotation.x = -0.18
	if plough_vis != null:
		plough_vis.visible = has_plough
	if has_chains and chain_vis.is_empty():
		for w in wheels:
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.37
			tm.outer_radius = 0.46
			tm.rings = 12
			tm.ring_segments = 6
			ring.mesh = tm
			ring.rotation_degrees.z = 90.0
			ring.scale = Vector3(1.0, 1.7, 1.0)
			ring.material_override = _chain_mat()
			w.add_child(ring)
			chain_vis.append(ring)

func _chain_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.5, 0.54)
	m.metallic = 0.6
	m.roughness = 0.5
	return m

func set_bed(n: int) -> void:
	bed_logs = clampi(n, 0, BED_CAP)
	bed_vis.visible = bed_logs > 0
	bed_vis.scale = Vector3(1.0, maxf(0.2, float(bed_logs) / float(BED_CAP)), 1.0)

func set_lights(on: bool) -> void:
	for l in lights:
		l.light_energy = 3.0 if on else 0.0
	glow_mat.emission_energy_multiplier = 2.0 if on else 0.2

func _physics_process(delta: float) -> void:
	var th := 0.0
	var st := 0.0
	var br := true
	if use_ext:
		th = ext.x
		st = ext.y
		br = ext.z > 0.5
	elif active:
		th = Input.get_axis("move_back", "move_forward")
		st = Input.get_axis("move_right", "move_left")
		br = Input.is_action_pressed("jump")
	drive(delta, th, st, br)
	if active and game != null:
		game.sync_driver()

## One step of driving. throttle -1..1, steer -1 (right)..1 (left), brake on/off.
func drive(dt: float, th: float, st: float, br: bool) -> void:
	if fuel <= 0.0 and th > 0.05:
		th = 0.0
		out_of_fuel = true                   ## the engine coughs and dies
	elif fuel > 0.0:
		out_of_fuel = false
	var cap := MAX_SPEED * (1.0 + 0.15 * float(engine_tier)) * speed_mult
	var accel := ACCEL * (1.0 + 0.25 * float(engine_tier))
	if v > cap:
		v = move_toward(v, cap, 3.0 * dt)
	if th > 0.05:
		if v < -0.2:
			v = move_toward(v, 0.0, BRAKE * dt)
		else:
			v = minf(v + accel * th * dt, cap)
	elif th < -0.05:
		if v > 0.2:
			v = move_toward(v, 0.0, BRAKE * dt)
		else:
			v = maxf(v + ACCEL * th * dt * 0.7, -REVERSE_SPEED)
	else:
		v = move_toward(v, 0.0, DRAG * dt)
	if br:
		v = move_toward(v, 0.0, BRAKE * 1.5 * dt)
	var steer_factor := clampf(absf(v) / 5.0, 0.0, 1.0) * signf(v)
	rotation.y += st * STEER_RATE * steer_factor * dt
	var fwd := -global_transform.basis.z
	velocity.x = fwd.x * v
	velocity.z = fwd.z * v
	if is_on_floor():
		velocity.y = -1.0
	else:
		velocity.y -= GRAVITY * dt
	move_and_slide()
	_tell_blocked()
	if has_plough and absf(v) > 2.5:
		for i in get_slide_collision_count():
			var hit_b := get_slide_collision(i).get_collider()
			if hit_b is RoadBlock and (hit_b as RoadBlock).kind == "drift":
				(hit_b as RoadBlock).hit(1000.0)               ## the blade throws the drift aside
				v *= 0.6
				ploughed += 1
				if game != null:
					game.hud.say("The plough blade throws the drift aside.")
	var real := get_real_velocity()
	if absf(v) > 1.0 and Vector2(real.x, real.z).length() < absf(v) * 0.45:
		v = move_toward(v, 0.0, 30.0 * dt)      ## ran into something
	if th > 0.05:
		fuel = maxf(0.0, fuel - absf(v) * dt * FUEL_PER_M)
	_clamp_to_road()
	_tilt(dt)
	for sp in sprays:
		sp.emitting = absf(v) > 2.5 and is_on_floor()
	for w in wheels:
		w.rotation.x -= v * dt / 0.42

var _last_ok := Vector2.INF

## Off the road you are pushed back to its edge: this is a pickup, not a tractor.
func _clamp_to_road() -> void:
	if game == null:
		return
	var p := Vector2(global_position.x, global_position.z)
	var d: float = game.road_distance(p)
	if game.in_yard(p) or game.in_town(p) or d <= ROAD_LIMIT:    ## the yard, all of town, and the road
		_last_ok = p
		return
	if _last_ok != Vector2.INF and game.in_town(_last_ok) and p.distance_to(_last_ok) < 3.0:
		var half: Vector2 = game.TOWN_HALF - Vector2(0.05, 0.05)       ## leaving town somewhere with no road: the edge of town holds you
		global_position.x = clampf(p.x, game.TOWN.x - half.x, game.TOWN.x + half.x)
		global_position.z = clampf(p.y, game.TOWN.y - half.y, game.TOWN.y + half.y)
		v *= 0.96
		return
	var q: Vector2 = game.road_nearest(p)
	var dir := (p - q).normalized()
	var np := q + dir * ROAD_LIMIT
	global_position.x = np.x
	global_position.z = np.y
	v *= 0.96

func _tilt(dt: float) -> void:
	if game == null:
		return
	var gp := global_position
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var hf: float = game.ground_at(gp.x + fwd.x * 1.8, gp.z + fwd.z * 1.8)
	var hb: float = game.ground_at(gp.x - fwd.x * 1.8, gp.z - fwd.z * 1.8)
	var hr: float = game.ground_at(gp.x + right.x * 1.0, gp.z + right.z * 1.0)
	var hl: float = game.ground_at(gp.x - right.x * 1.0, gp.z - right.z * 1.0)
	model.rotation.x = lerpf(model.rotation.x, atan2(hf - hb, 3.6), minf(1.0, 8.0 * dt))
	model.rotation.z = lerpf(model.rotation.z, atan2(hr - hl, 2.0), minf(1.0, 8.0 * dt))

var _blocked_cd := 0.0

## Driving into a drift or a fallen tree (note 35): the truck stops, and a line says what to do about it.
func _tell_blocked() -> void:
	_blocked_cd = maxf(0.0, _blocked_cd - get_physics_process_delta_time())
	if _blocked_cd > 0.0 or game == null:
		return
	for i in get_slide_collision_count():
		var hit_b := get_slide_collision(i).get_collider()
		if hit_b is RoadBlock and not (has_plough and (hit_b as RoadBlock).kind == "drift"):
			var drift := (hit_b as RoadBlock).kind == "drift"
			game.hud.say("A snow drift blocks the road. Step out (E) and dig it out with the shovel." if drift else "A fallen pine blocks the road. Step out (E) and chop it up with the axe.")
			_blocked_cd = 6.0
			return
