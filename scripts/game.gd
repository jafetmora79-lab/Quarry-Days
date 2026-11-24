extends Node3D
## Timberline prototype: a snowy slope, a small cabin with a furnace, a bed and some canned food, a pine forest to chop,
## and the survival numbers (Survival) with a HUD. Everything is built in code so the scene stays a single node.

const WORLD := 240.0
const STEP := 2.0
const PLATEAU := 14.0
const CABIN_HALF := Vector2(3.0, 2.5)
const AXE_DAMAGE := 25.0
const AXE_COST := 8.0
const LOG_CAP := 2
const TREE_COUNT := 110

var s: Survival = Survival.new()
var player: FirstPerson
var hud: Hud
var sun: DirectionalLight3D
var env: Environment
var furnace: StaticBody3D
var furnace_light: OmniLight3D
var furnace_mat: StandardMaterial3D
var bed: StaticBody3D
var food: StaticBody3D
var cans: int = 3
var logs_carried: int = 0
var noise: FastNoiseLite
var rng := RandomNumberGenerator.new()
var trees: Array[ChoppableTree] = []
var sleeping: bool = false

func _ready() -> void:
	rng.seed = 40
	noise = FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.012
	_build_environment()
	_build_terrain()
	_build_cabin()
	_build_forest()
	_build_player()
	_build_hud()

func height_at(x: float, z: float) -> float:
	var d := Vector2(x, z).length()
	var blend := smoothstep(PLATEAU, PLATEAU + 26.0, d)
	return noise.get_noise_2d(x, z) * 16.0 * blend + blend * 2.0

# ---- world -----------------------------------------------------------------------------------------------------

func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.fog_enabled = true
	env.fog_density = 0.012
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	_update_sky()

func _update_sky() -> void:
	var d := s.daylight()
	var day_sky := Color(0.72, 0.8, 0.9)
	var night_sky := Color(0.03, 0.04, 0.08)
	var dusk := 1.0 - clampf(absf(s.time_of_day() - Survival.SUNRISE) / 70.0, 0.0, 1.0)
	dusk = maxf(dusk, 1.0 - clampf(absf(s.time_of_day() - Survival.SUNSET) / 70.0, 0.0, 1.0))
	var sky := night_sky.lerp(day_sky, clampf(d * 1.8, 0.0, 1.0)).lerp(Color(0.9, 0.55, 0.4), dusk * 0.35)
	env.background_color = sky
	env.fog_light_color = sky
	env.ambient_light_color = Color(0.12, 0.14, 0.22).lerp(Color(0.62, 0.68, 0.78), clampf(d * 1.6, 0.0, 1.0))
	env.ambient_light_energy = 1.0
	sun.light_energy = lerpf(0.06, 1.15, clampf(d * 1.4, 0.0, 1.0))
	sun.light_color = Color(0.55, 0.65, 1.0).lerp(Color(1.0, 0.94, 0.85), clampf(d * 2.0, 0.0, 1.0))
	sun.rotation_degrees.x = -(8.0 + 62.0 * d) if d > 0.0 else -40.0

func _build_terrain() -> void:
	var n := int(WORLD / STEP) + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := WORLD * 0.5
	for iz in n - 1:
		for ix in n - 1:
			var x0 := -half + ix * STEP
			var z0 := -half + iz * STEP
			var p00 := Vector3(x0, height_at(x0, z0), z0)
			var p10 := Vector3(x0 + STEP, height_at(x0 + STEP, z0), z0)
			var p01 := Vector3(x0, height_at(x0, z0 + STEP), z0 + STEP)
			var p11 := Vector3(x0 + STEP, height_at(x0 + STEP, z0 + STEP), z0 + STEP)
			for tri: Array in [[p00, p10, p01], [p10, p11, p01]]:
				for v: Vector3 in tri:
					st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.93, 0.95, 0.98)
	m.roughness = 0.95
	mi.material_override = m
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)

func _box(parent: Node, pos: Vector3, size: Vector3, col: Color, solid: bool = true) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.position = pos
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	mi.material_override = m
	b.add_child(mi)
	if solid:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		b.add_child(cs)
	parent.add_child(b)
	return b

func _build_cabin() -> void:
	var wood := Color(0.42, 0.28, 0.17)
	var dark := Color(0.3, 0.2, 0.12)
	var h := 2.6
	var t := 0.2
	_box(self, Vector3(0, 0.05, 0), Vector3(CABIN_HALF.x * 2 + 0.4, 0.1, CABIN_HALF.y * 2 + 0.4), dark)
	_box(self, Vector3(0, h * 0.5, -CABIN_HALF.y), Vector3(CABIN_HALF.x * 2, h, t), wood)
	_box(self, Vector3(-CABIN_HALF.x, h * 0.5, 0), Vector3(t, h, CABIN_HALF.y * 2), wood)
	_box(self, Vector3(CABIN_HALF.x, h * 0.5, 0), Vector3(t, h, CABIN_HALF.y * 2), wood)
	var door := 1.3
	var seg := (CABIN_HALF.x * 2 - door) * 0.5
	_box(self, Vector3(-(door * 0.5 + seg * 0.5), h * 0.5, CABIN_HALF.y), Vector3(seg, h, t), wood)
	_box(self, Vector3(door * 0.5 + seg * 0.5, h * 0.5, CABIN_HALF.y), Vector3(seg, h, t), wood)
	_box(self, Vector3(0, h - 0.3, CABIN_HALF.y), Vector3(door, 0.6, t), wood)
	var roof := _box(self, Vector3(0, h + 0.15, 0), Vector3(CABIN_HALF.x * 2 + 0.8, 0.3, CABIN_HALF.y * 2 + 0.8), Color(0.88, 0.9, 0.95))
	roof.rotation_degrees.z = 0.0
	# furnace
	furnace = _box(self, Vector3(-2.2, 0.55, -1.7), Vector3(0.8, 0.9, 0.8), Color(0.18, 0.18, 0.2))
	furnace.add_to_group("furnace")
	var glow := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.5, 0.35, 0.05)
	glow.mesh = gm
	glow.position = Vector3(0.0, -0.05, 0.4)
	furnace_mat = StandardMaterial3D.new()
	furnace_mat.albedo_color = Color(0.1, 0.05, 0.03)
	furnace_mat.emission_enabled = true
	furnace_mat.emission = Color(1.0, 0.45, 0.1)
	furnace_mat.emission_energy_multiplier = 0.0
	glow.material_override = furnace_mat
	furnace.add_child(glow)
	furnace_light = OmniLight3D.new()
	furnace_light.position = Vector3(0, 0.6, 0.6)
	furnace_light.light_color = Color(1.0, 0.6, 0.3)
	furnace_light.omni_range = 7.0
	furnace_light.light_energy = 0.0
	furnace.add_child(furnace_light)
	# bed and food crate
	bed = _box(self, Vector3(2.0, 0.35, -1.4), Vector3(1.0, 0.5, 2.0), Color(0.55, 0.25, 0.22))
	bed.add_to_group("bed")
	food = _box(self, Vector3(2.4, 0.3, 1.5), Vector3(0.6, 0.5, 0.6), Color(0.6, 0.5, 0.3))
	food.add_to_group("food")
	# a table to give the room some life
	_box(self, Vector3(-1.9, 0.45, 1.3), Vector3(1.0, 0.07, 0.7), dark)
	_box(self, Vector3(-1.9, 0.22, 1.3), Vector3(0.9, 0.4, 0.6), dark, false)

func _build_forest() -> void:
	var placed: Array[Vector2] = []
	var tries := 0
	while placed.size() < TREE_COUNT and tries < 4000:
		tries += 1
		var x := rng.randf_range(-WORLD * 0.46, WORLD * 0.46)
		var z := rng.randf_range(-WORLD * 0.46, WORLD * 0.46)
		var p := Vector2(x, z)
		if p.length() < 16.0:
			continue
		var ok := true
		for q in placed:
			if q.distance_to(p) < 4.0:
				ok = false
				break
		if not ok:
			continue
		placed.append(p)
		var tr := ChoppableTree.new()
		tr.position = Vector3(x, height_at(x, z) - 0.1, z)
		add_child(tr)
		tr.setup(rng.randf_range(0.9, 1.5))
		tr.rotation.y = rng.randf() * TAU
		tr.felled.connect(_on_felled)
		trees.append(tr)

func _on_felled(tree: ChoppableTree, count: int) -> void:
	var along := tree.global_transform.basis.y.normalized()      ## the fallen trunk's direction: the logs come off it one after another
	for i in count:
		spawn_log(tree.global_position + along * (1.2 + i * 1.5) + Vector3(0, 0.5, 0))

func spawn_log(pos: Vector3) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.position = pos
	rb.mass = 5.0
	rb.add_to_group("log")
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.14
	cm.bottom_radius = 0.14
	cm.height = 0.9
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.45, 0.3, 0.18)
	mi.material_override = m
	mi.rotation_degrees.z = 90.0
	rb.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.14
	sh.height = 0.9
	cs.shape = sh
	cs.rotation_degrees.z = 90.0
	rb.add_child(cs)
	add_child(rb)
	return rb

# ---- player, HUD, snow -------------------------------------------------------------------------------------------

func _build_player() -> void:
	player = FirstPerson.new()
	player.position = Vector3(0, 0.3, 7.5)
	player.survival = s
	add_child(player)
	player.swung.connect(func() -> void: apply_swing(_target()))
	player.interacted.connect(func() -> void: apply_interact(_target()))
	var snow := CPUParticles3D.new()
	snow.amount = 700
	snow.lifetime = 8.0
	snow.preprocess = 8.0
	snow.local_coords = false
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(14, 0.1, 14)
	snow.position = Vector3(0, 9, 0)
	snow.direction = Vector3(0.15, -1, 0.05)
	snow.spread = 12.0
	snow.initial_velocity_min = 1.0
	snow.initial_velocity_max = 1.6
	snow.gravity = Vector3.ZERO
	var qm := QuadMesh.new()
	qm.size = Vector2(0.035, 0.035)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(1, 1, 1, 0.9)
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.material = sm
	snow.mesh = qm
	player.add_child(snow)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.survival = s
	hud.log_cap = LOG_CAP
	layer.add_child(hud)
	hud.say("Day 1. Chop trees, haul logs to the furnace, keep warm.")

# ---- interaction -----------------------------------------------------------------------------------------------------

func _target() -> Object:
	var hit := player.look_at_thing()
	if hit.is_empty():
		return null
	return hit["collider"]

func prompt_for(o: Object) -> String:
	if o == null:
		return ""
	if o.is_in_group("tree"):
		return "Left click: chop"
	if o.is_in_group("log"):
		return "E: pick up log" if logs_carried < LOG_CAP else "Hands full"
	if o.is_in_group("furnace"):
		return "E: put a log in the furnace" if logs_carried > 0 else "Furnace: bring it logs"
	if o.is_in_group("bed"):
		return "E: sleep until morning"
	if o.is_in_group("food"):
		return "E: eat canned beans (%d left)" % cans if cans > 0 else "The crate is empty"
	return ""

## Axe swing at whatever the crosshair is on (null = air). Returns a short result word for tests.
func apply_swing(o: Object) -> String:
	if o == null or not o.is_in_group("tree"):
		return "air"
	if not s.spend_stamina(AXE_COST):
		hud.say("Too tired to swing. Catch your breath.")
		return "tired"
	var tr := o as ChoppableTree
	return "felled" if tr.chop(AXE_DAMAGE, player.global_position) else "hit"

func apply_interact(o: Object) -> String:
	if o == null:
		return "none"
	if o.is_in_group("log"):
		if logs_carried >= LOG_CAP:
			hud.say("Your hands are full.")
			return "full"
		logs_carried += 1
		o.queue_free()
		hud.logs = logs_carried
		return "picked"
	if o.is_in_group("furnace"):
		if logs_carried <= 0:
			hud.say("You need a log.")
			return "empty"
		if not s.add_log():
			hud.say("The furnace is full.")
			return "full"
		logs_carried -= 1
		hud.logs = logs_carried
		return "fed"
	if o.is_in_group("food"):
		if cans <= 0:
			hud.say("Nothing left. You'll need breakfast in town.")
			return "empty"
		cans -= 1
		s.eat(30.0)
		hud.say("Cold beans. Better than nothing.")
		return "ate"
	if o.is_in_group("bed"):
		if not s.sleep():
			hud.say("Too cold to sleep. Warm up first.")
			return "cold"
		hud.say("You slept. Day %d." % (s.day() + 1))
		_update_sky()
		return "slept"
	return "none"

func is_warm() -> bool:
	if not s.furnace_burning():
		return false
	var p := player.global_position
	var inside := absf(p.x) < CABIN_HALF.x and absf(p.z) < CABIN_HALF.y
	return inside or p.distance_to(furnace.global_position) < 3.5

# ---- loop ---------------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	s.step(delta, is_warm())
	if s.warmth <= 0.0:
		s.collapse()
		player.global_position = Vector3(0.6, 0.3, 0.0)
		hud.say("You collapsed from the cold, and woke up by the bed hours later.")
	var on := s.furnace_burning()
	furnace_mat.emission_energy_multiplier = (1.6 + sin(Time.get_ticks_msec() * 0.02) * 0.2) if on else 0.0
	furnace_light.light_energy = (1.4 + sin(Time.get_ticks_msec() * 0.017) * 0.15) if on else 0.0

func _process(_delta: float) -> void:
	_update_sky()
	hud.prompt = prompt_for(_target())
	hud.logs = logs_carried
