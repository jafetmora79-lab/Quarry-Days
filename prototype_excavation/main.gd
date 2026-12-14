extends Node3D
## The excavation playground: world, input, feedback, saving, and a self-running test (--bench).

const SAVE_DB := "user://terrain.sqlite"
const SAVE_STATE := "user://state.json"
const REACH := 3.6

var geology: Geology
var terrain: Node
var excavator: Excavator
var player: CharacterBody3D
var tools: Array[DigTool] = [DigTool.shovel(), DigTool.pickaxe()]
var current := 0
var mined := PackedFloat32Array([0, 0, 0, 0])
var cooldown := 0.0
var ready_to_play := false
var auto_hold := false   ## the self-test holds the dig button through the same path a player does
var warmed := 0
var bench: Node

var hud: Label
var note: Label
var model: Node3D
var model_tools: Array = []
var swing := 0.0
var dirt: Array[CPUParticles3D] = []
var next_dirt := 0
var rocks: Array[RigidBody3D] = []
var next_rock := 0
var rock_budget := 0.0
var sounds := {}
var voices: Array[AudioStreamPlayer] = []
var next_voice := 0
var sound_wait := 0.0

func _ready() -> void:
	var testing := "--bench" in OS.get_cmdline_user_args()
	get_tree().auto_accept_quit = false
	geology = Geology.new()
	_build_sky()
	if testing and "--verify" not in OS.get_cmdline_user_args():
		for f in [SAVE_DB, SAVE_STATE]:
			DirAccess.remove_absolute(f)
	_build_terrain()
	player = preload("res://player.gd").new()
	add_child(player)
	player.position = Vector3(0, 0.3, 2.0)
	player.frozen = true
	var viewer: Node = ClassDB.instantiate("VoxelViewer")
	viewer.view_distance = 256
	player.add_child(viewer)
	excavator = Excavator.new(terrain, geology)
	_build_feedback()
	_build_hud()
	_load_state()
	if testing:
		bench = preload("res://bench.gd").new()
		bench.main = self
		add_child(bench)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_sky() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.32, 0.55, 0.9)
	mat.sky_horizon_color = Color(0.85, 0.88, 0.9)
	mat.ground_horizon_color = Color(0.7, 0.7, 0.65)
	sky.sky_material = mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.76, 0.86)
	env.ambient_light_energy = 0.72
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-52.0), deg_to_rad(35.0), 0.0)
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)

func _build_terrain() -> void:
	terrain = ClassDB.instantiate("VoxelTerrain")
	var gen: Object = ClassDB.instantiate("VoxelGeneratorFlat")
	gen.channel = VoxelBuffer.CHANNEL_SDF
	gen.height = 0.01
	terrain.generator = gen
	var stream: Object = ClassDB.instantiate("VoxelStreamSQLite")
	stream.database_path = ProjectSettings.globalize_path(SAVE_DB)
	terrain.stream = stream
	terrain.mesher = ClassDB.instantiate("VoxelMesherTransvoxel")
	terrain.scale = Vector3.ONE * Excavator.VOXEL
	terrain.bounds = AABB(Vector3(-80, -48, -80), Vector3(160, 64, 160))
	terrain.max_view_distance = 256
	terrain.collision_layer = 1
	var mat := ShaderMaterial.new()
	mat.shader = load("res://terrain.gdshader")
	mat.set_shader_parameter("materials", geology.texture())
	mat.set_shader_parameter("grid_min", Geology.MIN)
	mat.set_shader_parameter("grid_size", Vector3(Geology.SIZE) * Geology.CELL)
	var cols := PackedVector3Array()
	for c: Color in Geology.COLORS:
		cols.append(Vector3(c.r, c.g, c.b))
	mat.set_shader_parameter("colors", cols)
	terrain.material_override = mat
	add_child(terrain)
	# corner posts: the edge of what can be dug
	for x in [-10.0, 10.0]:
		for z in [-10.0, 10.0]:
			var post := _box(Vector3(0.12, 1.0, 0.12), Color(0.95, 0.75, 0.15))
			post.position = Vector3(x, 0.5, z)
			add_child(post)

func _box(size: Vector3, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	m.material_override = mat
	return m

func _build_feedback() -> void:
	for i in 10:
		var p := CPUParticles3D.new()
		p.one_shot = true
		p.emitting = false
		p.amount = 18
		p.lifetime = 0.6
		p.explosiveness = 0.85
		p.spread = 50.0
		p.initial_velocity_min = 1.0
		p.initial_velocity_max = 3.2
		p.gravity = Vector3(0, -9.8, 0)
		p.scale_amount_min = 0.4
		p.scale_amount_max = 1.3
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE * 0.055
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		cube.material = mat
		p.mesh = cube
		add_child(p)
		dirt.append(p)
	var rock_mats: Array = []
	for c: Color in Geology.COLORS:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = c
		rock_mats.append(mat)
	set_meta("rock_mats", rock_mats)
	for i in 36:
		var r := RigidBody3D.new()
		r.collision_layer = 2
		r.collision_mask = 1
		var s := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = 0.06
		s.shape = sh
		r.add_child(s)
		var mi := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.075
		mesh.height = 0.12
		mesh.radial_segments = 5
		mesh.rings = 3
		mi.mesh = mesh
		r.add_child(mi)
		r.visible = false
		r.freeze = true
		r.position = Vector3(0, -40, 0)
		add_child(r)
		rocks.append(r)
	for kind in ["thud_soil", "crunch_gravel", "crack_rock", "chink"]:
		sounds[kind] = []
		for i in 3:
			sounds[kind].append(load("res://audio/dig_%s_%d.wav" % [kind, i]))
	for i in 5:
		var a := AudioStreamPlayer.new()
		add_child(a)
		voices.append(a)
	model = Node3D.new()
	player.cam.add_child(model)
	var shovel := Node3D.new()
	var shaft := _box(Vector3(0.035, 0.035, 0.6), Color(0.62, 0.42, 0.22))
	shovel.add_child(shaft)
	var blade := _box(Vector3(0.18, 0.02, 0.2), Color(0.72, 0.75, 0.8))
	blade.position.z = -0.39
	blade.rotation.x = 0.2
	shovel.add_child(blade)
	var pick := Node3D.new()
	pick.add_child(_box(Vector3(0.035, 0.035, 0.55), Color(0.62, 0.42, 0.22)))
	var head := _box(Vector3(0.04, 0.36, 0.05), Color(0.45, 0.48, 0.55))
	head.position.z = -0.27
	pick.add_child(head)
	for t in [shovel, pick]:
		model.add_child(t)
		model_tools.append(t)
		for c in t.get_children():
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pick.visible = false

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(24, 20)
	hud.add_theme_font_size_override("font_size", 26)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 8)
	layer.add_child(hud)
	var dot := Label.new()
	dot.text = "+"
	dot.add_theme_font_size_override("font_size", 30)
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.position -= Vector2(8, 22)
	layer.add_child(dot)
	note = Label.new()
	note.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	note.position.y -= 90
	note.add_theme_font_size_override("font_size", 30)
	note.add_theme_color_override("font_outline_color", Color.BLACK)
	note.add_theme_constant_override("outline_size", 8)
	layer.add_child(note)

func say(text: String, secs := 2.0) -> void:
	note.text = text
	get_tree().create_timer(secs).timeout.connect(func() -> void:
		if note.text == text:
			note.text = "")

func _physics_process(delta: float) -> void:
	if not ready_to_play:
		if terrain.is_area_meshed(AABB(Vector3(-24, -16, -24), Vector3(48, 24, 48))):
			ready_to_play = true
			player.frozen = bench != null
		elif warmed < 3:
			warmed += 1
			_throw(player.position + Vector3(0, 0.4, -1.5), Vector3.UP, warmed, 0.04)
		return
	if player.position.y < -14.0:
		player.position = Vector3(0, 1.0, 2.0)
		player.velocity = Vector3.ZERO
	cooldown -= delta
	sound_wait -= delta
	var holding := auto_hold or (bench == null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	if holding and cooldown <= 0.0:
		var tool := tools[current]
		cooldown = tool.interval
		var cam: Camera3D = player.cam
		var dir := -cam.global_basis.z
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + dir * REACH, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			strike(tool, hit["position"], dir, maxf(tool.interval, delta))

## One bite where the player (or the test) is aiming: dig, pay, and show it.
func strike(tool: DigTool, point: Vector3, dir: Vector3, dt: float) -> Dictionary:
	var side := dir.cross(Vector3.UP)
	side = Vector3.RIGHT if side.length() < 0.01 else side.normalized()
	var basis := Basis(side, side.cross(dir).normalized(), -dir)
	var res := excavator.dig(tool, point + dir * tool.radius * 0.3, basis, dt)
	var got: PackedFloat32Array = res["removed"]
	var main_mat := 0
	for m in 4:
		mined[m] += got[m]
		if got[m] > got[main_mat]:
			main_mat = m
	swing = 1.0
	if res["total"] > 0.0005:
		_throw(point, -dir, main_mat, res["total"])
		_play(["thud_soil", "crunch_gravel", "crack_rock", "crack_rock"][main_mat], 0.95 + randf() * 0.15)
	elif int(res["blocked"]) >= 0:
		_play("chink", 1.0)
		say("%s is too hard for the %s: press 2 for the pickaxe" % [Geology.NAMES[res["blocked"]], tool.name.to_lower()])
	return res

func _throw(at: Vector3, back: Vector3, mat: int, volume: float) -> void:
	var p := dirt[next_dirt]
	if not p.emitting:
		next_dirt = (next_dirt + 1) % dirt.size()
		p.position = at
		p.direction = (back + Vector3.UP).normalized()
		p.color = Geology.COLORS[mat]
		p.restart()
	rock_budget += volume
	while rock_budget > 0.035:
		rock_budget -= 0.035
		var r := rocks[next_rock]
		next_rock = (next_rock + 1) % rocks.size()
		r.freeze = false
		r.visible = true
		r.get_child(1).material_override = get_meta("rock_mats")[mat]
		r.global_position = at + back * 0.15
		r.linear_velocity = (back + Vector3.UP * 1.3 + Vector3(randf() - 0.5, 0, randf() - 0.5)) * 1.7
		r.angular_velocity = Vector3(randf(), randf(), randf()) * 9.0

func _play(kind: String, pitch: float) -> void:
	if sound_wait > 0.0:
		return
	sound_wait = 0.13
	var a := voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	a.stream = sounds[kind][randi() % 3]
	a.pitch_scale = pitch
	a.volume_db = -6.0
	a.play()

func _process(delta: float) -> void:
	swing = maxf(0.0, swing - delta * 5.0)
	var k := sin(swing * PI)
	model.position = Vector3(0.24, -0.24 - 0.02 * k, -0.45 - 0.14 * k)
	model.rotation = Vector3(-0.15 - (0.55 if current == 1 else 0.28) * k, 0.18, 0)
	if not ready_to_play:
		hud.text = "Preparing the ground..."
		return
	var tool := tools[current]
	var total := 0.0
	var lines := ""
	for m in 4:
		total += mined[m]
		lines += "\n%s: %.2f m3" % [Geology.NAMES[m], mined[m]]
	hud.text = "%s   size %.2f m   strength %d%%   %d fps\nDug %.2f m3%s\n\n[1] shovel  [2] pickaxe  [ and ] size  - and = strength\nF5 save   R new ground (press twice)   Esc frees the mouse" % [
		tool.name, tool.radius, roundi(tool.strength * 100.0), Engine.get_frames_per_second(), total, lines]

var _reset_armed := 0.0

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			select(1 - current)
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	var tool := tools[current]
	match e.physical_keycode:
		KEY_1: select(0)
		KEY_2: select(1)
		KEY_BRACKETLEFT: tool.radius = maxf(0.25, tool.radius - 0.05)
		KEY_BRACKETRIGHT: tool.radius = minf(1.3, tool.radius + 0.05)
		KEY_MINUS: tool.strength = maxf(0.25, tool.strength - 0.25)
		KEY_EQUAL: tool.strength = minf(4.0, tool.strength + 0.25)
		KEY_F5:
			save()
			say("Saved")
		KEY_R:
			if Time.get_ticks_msec() / 1000.0 - _reset_armed < 3.0:
				new_ground()
			else:
				_reset_armed = Time.get_ticks_msec() / 1000.0
				say("Press R again to throw this quarry away", 3.0)
		KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func select(i: int) -> void:
	current = i
	for n in model_tools.size():
		model_tools[n].visible = n == i

func save() -> Object:
	var f := FileAccess.open(SAVE_STATE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"mined": Array(mined), "pos": [player.position.x, player.position.y, player.position.z],
		"yaw": player.rotation.y, "radius": [tools[0].radius, tools[1].radius], "strength": [tools[0].strength, tools[1].strength]}))
	f.close()
	return terrain.save_modified_blocks()

func _load_state() -> void:
	if not FileAccess.file_exists(SAVE_STATE):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_STATE))
	if typeof(d) != TYPE_DICTIONARY:
		return
	mined = PackedFloat32Array(d["mined"])
	player.position = Vector3(d["pos"][0], d["pos"][1] + 0.1, d["pos"][2])
	player.rotation.y = d["yaw"]
	for i in 2:
		tools[i].radius = d["radius"][i]
		tools[i].strength = d["strength"][i]

func new_ground() -> void:
	terrain.stream = null
	terrain.queue_free()
	DirAccess.remove_absolute(SAVE_STATE)
	await get_tree().create_timer(0.5).timeout
	DirAccess.remove_absolute(SAVE_DB)
	get_tree().reload_current_scene()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if bench == null and ready_to_play:
			var tracker := save()
			for i in 200:
				if tracker == null or tracker.is_complete():
					break
				await get_tree().process_frame
		get_tree().quit()
