extends Node3D
## The excavation playground: world, input, feedback, saving, and a self-running test (--bench).

var save_db := "user://terrain.sqlite"
var save_state := "user://state.json"
const REACH := 3.6

var geology: Geology
var terrain: Node
var excavator: Excavator
var player: CharacterBody3D
var tools: Array[DigTool] = [DigTool.shovel(), DigTool.pickaxe()]
var current := 0
var mined := PackedFloat64Array([0, 0, 0, 0])
var eco := Economy.new()
var station: Station
var bucket: Bucket
var shovel_pile: Pile
var flyers: Array[MeshInstance3D] = []
var next_flyer := 0
var tip_time := 0.0
var pouring := false
var pending_sale := 0.0
var sale_clock := 0.0
var pour_clock := 0.0
var load_hud: Label
var prompt: Label
var free_dig := false   ## the excavation self-test digs without containers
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
var rock_life := PackedFloat32Array()   ## seconds each loose stone has left; 0 = back in the pool
const ROCK_FADE := 0.4                  ## it shrinks away over the last part of its life
var sounds := {}
var voices: Array[AudioStreamPlayer] = []
var next_voice := 0
var sound_wait := 0.0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var econ := "--econ" in args
	var testing := "--bench" in args or econ
	free_dig = "--bench" in args
	if testing:
		save_db = "user://test_terrain.sqlite"
		save_state = "user://test_state.json"
	get_tree().auto_accept_quit = false
	geology = Geology.new()
	_build_sky()
	if testing and "--verify" not in OS.get_cmdline_user_args():
		for f in [save_db, save_state]:
			DirAccess.remove_absolute(f)
	_build_terrain()
	player = preload("res://player.gd").new()
	add_child(player)
	player.position = Vector3(0, 0.3, 6.0)
	player.collision_mask = 1 | 8
	player.frozen = true
	var viewer: Node = ClassDB.instantiate("VoxelViewer")
	viewer.view_distance = 256
	player.add_child(viewer)
	excavator = Excavator.new(terrain, geology)
	_build_feedback()
	_build_hud()
	station = Station.new()
	add_child(station)
	bucket = Bucket.new(eco.bucket)
	add_child(bucket)
	bucket.position = Vector3(1.3, 0.05, 4.2)
	_load_state()
	bucket.refresh()
	if testing:
		bench = load("res://econ_test.gd" if econ else "res://bench.gd").new()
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
	stream.database_path = ProjectSettings.globalize_path(save_db)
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
		rock_life.append(0.0)
	for kind in ["pour_dirt", "pour_rock", "coin", "sell"]:
		var path := "res://audio/%s.wav" % (("dig_" + kind) if kind.begins_with("pour") else kind)
		sounds[kind] = [load(path), load(path), load(path)]
	for i in 48:
		var lump := _box(Vector3.ONE * 0.075, Color.WHITE)
		lump.visible = false
		add_child(lump)
		flyers.append(lump)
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
	shovel_pile = Pile.new(0.1, 0.075)
	shovel_pile.position = Vector3(0, 0.02, -0.4)
	shovel_pile.rotation.x = 0.2
	shovel.add_child(shovel_pile)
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
	load_hud = Label.new()
	load_hud.anchor_left = 1.0
	load_hud.anchor_right = 1.0
	load_hud.offset_left = -524.0
	load_hud.offset_right = -24.0
	load_hud.offset_top = 20.0
	load_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	load_hud.add_theme_font_size_override("font_size", 32)
	load_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	load_hud.add_theme_constant_override("outline_size", 8)
	layer.add_child(load_hud)
	prompt = Label.new()
	prompt.set_anchors_preset(Control.PRESET_CENTER)
	prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt.position.y += 40
	prompt.add_theme_font_size_override("font_size", 24)
	prompt.add_theme_color_override("font_outline_color", Color.BLACK)
	prompt.add_theme_constant_override("outline_size", 7)
	layer.add_child(prompt)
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
	_age_rocks(delta)
	if player.position.y < -14.0:
		player.position = Vector3(0, 1.0, 2.0)
		player.velocity = Vector3.ZERO
	cooldown -= delta
	sound_wait -= delta
	tip_time -= delta
	_work(delta)
	var clicking := bench == null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var holding := auto_hold or (clicking and aimed() == "")
	if holding and bucket.carried:
		if cooldown <= 0.0:
			cooldown = 1.0
			say("Put the bucket down (E) to dig")
	elif holding and cooldown <= 0.0 and tip_time <= 0.0:
		var tool := tools[current]
		cooldown = tool.interval
		var cam: Camera3D = player.cam
		var dir := -cam.global_basis.z
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + dir * REACH, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			strike(tool, hit["position"], dir, maxf(tool.interval, delta))

## The hopper sells, and a pour that was started keeps running.
func _work(delta: float) -> void:
	pending_sale += eco.sell(delta)
	sale_clock += delta
	if pending_sale > 0.0 and (eco.hopper.total() < 1e-6 or sale_clock > 2.5):
		if pending_sale >= 0.5:
			station.sale(pending_sale)
			_play("coin", 1.0, true)
		pending_sale = 0.0
		sale_clock = 0.0
	if pouring:
		if not bucket.carried or bucket.store.total() < 1e-6 or player.position.distance_to(Station.HOPPER_AT) > 3.6:
			pouring = false
		else:
			var moved := bucket.store.move_to(eco.hopper, Economy.POUR_RATE * delta)
			pour_clock -= delta
			if moved[0] + moved[1] + moved[2] + moved[3] > 0.0 and pour_clock <= 0.0:
				pour_clock = 0.09
				var mat := eco.hopper.main_material()
				fly(bucket.mouth(), station.mouth(), mat, 3)
				_play("pour_dirt" if mat == 0 else "pour_rock", 1.0 + randf() * 0.1)
			bucket.refresh()

## One bite where the player (or the test) is aiming: dig no more than the shovel can still hold, load it, and show it.
func strike(tool: DigTool, point: Vector3, dir: Vector3, dt: float) -> Dictionary:
	var side := dir.cross(Vector3.UP)
	side = Vector3.RIGHT if side.length() < 0.01 else side.normalized()
	var basis := Basis(side, side.cross(dir).normalized(), -dir)
	var room := INF if free_dig else eco.hand.space()
	if room < 0.004:
		_full()
		return {"total": 0.0, "capped": true, "removed": PackedFloat64Array([0, 0, 0, 0]), "blocked": -1}
	var base := tool.strength
	tool.strength = base * (1.0 if free_dig else eco.value("speed"))
	var res := excavator.dig(tool, point + dir * tool.radius * 0.3, basis, dt, room)
	tool.strength = base
	var got: PackedFloat64Array = res["removed"]
	var main_mat := 0
	for m in 4:
		mined[m] += got[m]
		if got[m] > got[main_mat]:
			main_mat = m
	if not free_dig:
		eco.hand.add(got)
	swing = 1.0
	if res["total"] > 0.0005:
		_throw(point, -dir, main_mat, res["total"])
		_play(["thud_soil", "crunch_gravel", "crack_rock", "crack_rock"][main_mat], 0.95 + randf() * 0.15)
	elif int(res["blocked"]) >= 0:
		_play("chink", 1.0)
		say("%s is too hard for the %s: press 2 for the pickaxe" % [Geology.NAMES[res["blocked"]], tool.name.to_lower()])
	if not free_dig and (res["capped"] or eco.hand.space() < 0.004):
		_full()
	return res

func bucket_in_reach() -> bool:
	return not bucket.carried and player.position.distance_to(bucket.position) < 2.6

## The shovel is full: it empties itself into a bucket standing close by, otherwise it says so.
func _full() -> void:
	if bucket_in_reach() and eco.bucket.space() > 0.004:
		tip("bucket")
	elif sound_wait <= 0.0:
		sound_wait = 0.5
		if bucket_in_reach():
			say("The bucket is full: E picks it up, take it to the Cash Hopper")
		else:
			say("The shovel is full: B brings the bucket to you")

## Empties the shovel into the bucket or the hopper, as far as there is room.
func tip(where: String) -> bool:
	if tip_time > 0.0 or eco.hand.total() < 1e-6:
		return false
	var to: MaterialStore = eco.bucket if where == "bucket" else eco.hopper
	var mat := eco.hand.main_material()
	var moved := eco.hand.move_to(to)
	if moved[0] + moved[1] + moved[2] + moved[3] <= 0.0:
		say("The %s is full" % where)
		return false
	tip_time = Economy.TIP_SECONDS
	var from: Vector3 = player.cam.global_transform * Vector3(0.22, -0.3, -0.85)
	fly(from, bucket.mouth() if where == "bucket" else station.mouth(), mat, 8)
	_play("pour_dirt" if mat == 0 else "pour_rock", 1.1, true)
	bucket.refresh()
	return true

## Cosmetic lumps thrown from one container to another.
func fly(from: Vector3, to: Vector3, mat: int, n: int) -> void:
	for i in n:
		var lump := flyers[next_flyer]
		next_flyer = (next_flyer + 1) % flyers.size()
		lump.material_override = get_meta("rock_mats")[mat]
		var jitter := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.18
		var a := from + jitter
		var b := to + jitter * 0.6
		var arc := func(t: float) -> void:
			lump.position = a.lerp(b, t) + Vector3.UP * sin(t * PI) * 0.45
		if lump.has_meta("flight"):
			(lump.get_meta("flight") as Tween).kill()
		lump.hide()
		var tw := create_tween()
		lump.set_meta("flight", tw)
		tw.tween_interval(0.001 + i * 0.025)
		tw.tween_callback(lump.show)
		tw.tween_method(arc, 0.0, 1.0, 0.3)
		tw.tween_callback(lump.hide)

## What the crosshair is on: "bucket", "hopper", an upgrade key, or "".
func aimed() -> String:
	var cam: Camera3D = player.cam
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var things := {}
	if not bucket.carried:
		things["bucket"] = [bucket.position + Vector3(0, 0.22, 0), 0.34, 3.2]
	things["hopper"] = [Station.HOPPER_AT + Vector3(0, 0.95, 0), 0.8, 4.0]
	for key in station.posts:
		things["up:" + key] = [station.posts[key]["at"], 0.5, 3.4]     # (prefixed: "bucket" is also an upgrade)
	var best := ""
	var nearest := INF
	for k in things:
		var t: Array = things[k]
		var along: float = (t[0] - from).dot(dir)
		if along > 0.0 and along < t[2] + t[1] and along < nearest and (from + dir * along).distance_to(t[0]) < t[1]:
			best = k
			nearest = along
	return best

## E or left click on something.
func use(target: String, with_e: bool) -> void:
	if target.begins_with("up:"):
		_buy(target.substr(3))
	elif bucket.carried:
		if target == "hopper":
			if eco.bucket.total() < 1e-6:
				say("The bucket is empty")
			else:
				pouring = true
		elif with_e:
			place_bucket()
	elif target == "bucket":
		if with_e:
			bucket.carried = true
			bucket.reparent(player.cam, false)
			bucket.position = Vector3(-0.55, -0.66, -1.0)
			bucket.body.scale = Vector3.ONE * 0.7
			bucket.rotation = Vector3.ZERO
		else:
			tip("bucket")
	elif target == "hopper":
		if not tip("hopper") and eco.hand.total() < 1e-6:
			say("Bring a full bucket or shovel here")

func _buy(key: String) -> void:
	if eco.buy(key):
		bucket.refresh()
		_play("sell", 1.0, true)
		say("%s upgraded" % Economy.UPGRADES[key]["name"])
	elif eco.cost(key) < 0:
		say("Already at the top level")
	else:
		say("Not enough money: $%d" % eco.cost(key))

func place_bucket(at: Variant = null) -> void:
	if at == null:
		var cam: Camera3D = player.cam
		var from := cam.global_position
		var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * 2.6, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit and hit["normal"].y > 0.5:
			at = hit["position"]
		else:
			at = player.position - player.global_basis.z * 0.8 + Vector3(0, 0.6, 0)
	bucket.carried = false
	bucket.body.scale = Vector3.ONE
	pouring = false
	bucket.reparent(self, false)
	bucket.position = at
	bucket.rotation = Vector3.ZERO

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
		rock_life[rocks.find(r)] = randf_range(2.0, 4.0)
		r.freeze = false
		r.visible = true
		r.get_child(1).scale = Vector3.ONE
		r.get_child(1).material_override = get_meta("rock_mats")[mat]
		r.global_position = at + back * 0.15
		r.linear_velocity = (back + Vector3.UP * 1.3 + Vector3(randf() - 0.5, 0, randf() - 0.5)) * 1.7
		r.angular_velocity = Vector3(randf(), randf(), randf()) * 9.0

## Loose stones disappear and return to the pool.
func _age_rocks(delta: float) -> void:
	for i in rocks.size():
		if rock_life[i] <= 0.0:
			continue
		rock_life[i] -= delta
		var r := rocks[i]
		if rock_life[i] <= 0.0:
			r.freeze = true
			r.visible = false
			r.position = Vector3(0, -40, 0)
		elif rock_life[i] < ROCK_FADE:
			r.get_child(1).scale = Vector3.ONE * (rock_life[i] / ROCK_FADE)

func _play(kind: String, pitch: float, at_once := false) -> void:
	if sound_wait > 0.0 and not at_once:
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
	var tk := sin(clampf(tip_time / Economy.TIP_SECONDS, 0.0, 1.0) * PI)
	model.position = Vector3(0.24 - 0.12 * tk, -0.24 - 0.02 * k + 0.07 * tk, -0.45 - 0.14 * k)
	model.rotation = Vector3(-0.15 - (0.55 if current == 1 else 0.28) * k + 0.3 * tk, 0.18 + 0.35 * tk, 0.9 * tk)
	model.visible = not bucket.carried
	if not ready_to_play:
		hud.text = "Preparing the ground..."
		return
	shovel_pile.show_mix(eco.hand)
	shovel_pile.scale = Vector3.ONE * (0.45 + 0.75 * eco.hand.fraction())
	station.refresh(eco, pending_sale, delta)
	var tool := tools[current]
	load_hud.text = "$%d\nShovel  %s\nBucket%s  %s\nHopper  %s" % [floori(eco.money + 1e-6), _fill(eco.hand),
		" (carried)" if bucket.carried else "", _fill(eco.bucket), _fill(eco.hopper)]
	hud.text = "%s   size %.2f m   strength %d%%   %d fps\n\n[LMB] dig / use   [E] bucket, upgrades   [RMB] tip shovel\n[B] fetch bucket   [1] shovel  [2] pickaxe\n[ and ] size  - and = strength (testing)\nF5 save   R new game (press twice)   Esc frees the mouse" % [
		tool.name, tool.radius, roundi(tool.strength * 100.0), Engine.get_frames_per_second()]
	var aim := aimed()
	var text := ""
	if aim == "bucket":
		text = "E  pick up" + ("      click  tip shovel in" if eco.hand.total() > 1e-6 else "")
	elif aim == "hopper":
		if bucket.carried:
			text = "click  pour the bucket in"
		elif eco.hand.total() > 1e-6:
			text = "click  tip shovel in"
	elif aim.begins_with("up:"):
		if eco.cost(aim.substr(3)) >= 0:
			text = "E  buy " + String(Economy.UPGRADES[aim.substr(3)]["name"]).to_lower()
	elif bucket.carried:
		text = "E  set the bucket down"
	prompt.text = text

func _fill(s: MaterialStore) -> String:
	return "%d / %d L" % [roundi(s.total() * 1000.0), roundi(s.capacity * 1000.0)]

var _reset_armed := 0.0

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			select(1 - current)
		if ready_to_play and e.button_index == MOUSE_BUTTON_LEFT:
			var on := aimed()
			if on != "":
				use(on, false)
		if ready_to_play and e.button_index == MOUSE_BUTTON_RIGHT:
			var at := aimed()
			if at == "hopper":
				tip("hopper")
			elif bucket_in_reach() or at == "bucket":
				tip("bucket")
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	var tool := tools[current]
	match e.physical_keycode:
		KEY_E:
			if ready_to_play:
				use(aimed(), true)
		KEY_B:
			if ready_to_play and not bucket.carried:
				place_bucket(player.position - player.global_basis.z * 1.0 + Vector3(0, 0.6, 0))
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
	var f := FileAccess.open(save_state, FileAccess.WRITE)
	var at: Vector3 = player.position - player.global_basis.z * 0.8 + Vector3(0, 0.5, 0) if bucket.carried else bucket.position
	f.store_string(JSON.stringify({"mined": Array(mined), "pos": [player.position.x, player.position.y, player.position.z],
		"yaw": player.rotation.y, "radius": [tools[0].radius, tools[1].radius], "strength": [tools[0].strength, tools[1].strength],
		"economy": eco.to_dict(), "bucket_at": [at.x, at.y, at.z]}, "", true, true))
	f.close()
	return terrain.save_modified_blocks()

func _load_state() -> void:
	if not FileAccess.file_exists(save_state):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_state))
	if typeof(d) != TYPE_DICTIONARY:
		return
	mined = PackedFloat64Array(d["mined"])
	eco.from_dict(d["economy"])
	bucket.position = Vector3(d["bucket_at"][0], d["bucket_at"][1] + 0.05, d["bucket_at"][2])
	player.position = Vector3(d["pos"][0], d["pos"][1] + 0.1, d["pos"][2])
	player.rotation.y = d["yaw"]
	for i in 2:
		tools[i].radius = d["radius"][i]
		tools[i].strength = d["strength"][i]

func new_ground() -> void:
	terrain.stream = null
	terrain.queue_free()
	DirAccess.remove_absolute(save_state)
	await get_tree().create_timer(0.5).timeout
	DirAccess.remove_absolute(save_db)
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
