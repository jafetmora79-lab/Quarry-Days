extends Node3D
## The excavation playground: world, input, feedback, saving, and a self-running test (--bench).

var save_db := "user://terrain.sqlite"
var save_state := "user://state.json"
const REACH := 3.6

var geology: Geology
var terrain: Node
var excavator: Excavator
var player: CharacterBody3D
var tools: Array[DigTool] = [DigTool.shovel(), DigTool.pickaxe(), DigTool.rake()]
var planner: Planner
var gear: Equipment
var rake_level := 0.0
var rake_locked := false       ## the level was set by hand (Q, Z, X) and strokes keep it
var stroking := false
var stroke_surveyed := false   ## this stroke follows a marked platform or ramp
var rake_depth := 0.05         ## metres taken from a spot in one pass
var rake_rate := 0.08          ## m3 a second at most: far below the shovel
var pass_done := {}
var pass_clock := 0.0
var crumbs: CPUParticles3D
const RAKE_WIDTH := 0.5        ## half width and half length of the ground one stroke covers
const RAKE_LENGTH := 0.4
const RAKE_PASS := 0.7         ## seconds: one push and pull
var working := false
var current := 0
var mined := PackedFloat64Array([0, 0, 0, 0, 0])
var eco := Economy.new()
var station: Station
var bucket: Bucket                     ## the selected bucket (the one carried, last aimed at or last filled)
var buckets: Array[Bucket] = []
var aim_belt_hit := {}
var pour_stall := 0.0
var barrow: Barrow
var dumper: Dumper
var dumper_owned := false
var digger: Digger
var digger_owned := false
var industry: Industry
var _spill_clock := 0.0
var auto_dig := false     ## tests stand in for the left button with this
var pour_to: MaterialStore
const TIP_REACH := 5.4       ## how near the hopper the truck's middle must be to tip into it
var pour_from: MaterialStore      ## the container being poured into the hopper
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
	var eng := "--eng" in args
	var trans := "--trans" in args
	var testing := "--bench" in args or econ or eng or trans
	Site.engineering = not ("--bench" in args or econ or "--test-area" in args)
	save_db = Site.save_db()
	save_state = Site.save_state()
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
	player.position = Site.start()
	player.collision_mask = 1 | 8 | 16
	player.frozen = true
	var viewer: Node = ClassDB.instantiate("VoxelViewer")
	viewer.view_distance = 256
	player.add_child(viewer)
	excavator = Excavator.new(terrain, geology)
	_build_feedback()
	_build_hud()
	station = Station.new()
	add_child(station)
	for i in Economy.BUCKETS:
		var b := Bucket.new(eco.buckets[i], i + 1)
		add_child(b)
		b.position = Site.bucket_at() + Vector3(0.9 * i, 0.0, 0.0)
		buckets.append(b)
	bucket = buckets[0]
	eco.bucket = bucket.store
	planner = Planner.new()
	add_child(planner)
	barrow = Barrow.new(eco.barrow)
	add_child(barrow)
	barrow.position = barrow_home()
	dumper = Dumper.new(eco.dumper)
	add_child(dumper)
	dumper.position = dumper_home()
	digger = Digger.new(eco.digger, excavator)
	add_child(digger)
	digger.truck = dumper
	digger.said.connect(say)
	industry = Industry.new()
	industry.main = self
	industry.eco = eco
	industry.cash_in = Station.HOPPER_AT + Vector3(0, 1.5, 0)
	add_child(industry)
	industry.said.connect(say)
	digger.position = digger_home()
	_load_state()
	refresh_buckets()
	barrow.refresh()
	dumper.refresh()
	digger.refresh()
	if testing:
		bench = load("res://transport_test.gd" if trans else ("res://eng_test.gd" if eng else ("res://econ_test.gd" if econ else "res://bench.gd"))).new()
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
	terrain.bounds = AABB(Vector3(-128, -80, -128), Vector3(256, 96, 256)) if Site.engineering else AABB(Vector3(-80, -48, -80), Vector3(160, 64, 160))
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
	mat.set_shader_parameter("half_size", Site.half())
	terrain.material_override = mat
	add_child(terrain)
	# corner posts: the edge of what can be dug
	for x in [-Site.half(), Site.half()]:
		for z in [-Site.half(), Site.half()]:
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
	for c: Color in Economy.MATERIAL_COLORS:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = c
		rock_mats.append(mat)
	set_meta("rock_mats", rock_mats)
	for i in 36:
		var r := RigidBody3D.new()
		r.collision_layer = 2
		r.collision_mask = 1 | 32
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
	gear = Equipment.new()
	player.cam.add_child(gear)
	crumbs = CPUParticles3D.new()
	crumbs.emitting = false
	crumbs.one_shot = true
	crumbs.amount = 8
	crumbs.lifetime = 0.45
	crumbs.explosiveness = 0.7
	crumbs.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	crumbs.emission_box_extents = Vector3(0.28, 0.01, 0.12)
	crumbs.direction = Vector3.UP
	crumbs.spread = 60.0
	crumbs.initial_velocity_min = 0.3
	crumbs.initial_velocity_max = 0.9
	crumbs.gravity = Vector3(0, -9.8, 0)
	var crumb := BoxMesh.new()
	crumb.size = Vector3.ONE * 0.025
	var crumb_mat := StandardMaterial3D.new()
	crumb_mat.vertex_color_use_as_albedo = true
	crumb.material = crumb_mat
	crumbs.mesh = crumb
	add_child(crumbs)

func barrow_home() -> Vector3:
	return Vector3(6.6, 0.05, Site.yard_z() - 1.6)

func barrow_to_yard() -> void:
	release_barrow()
	barrow.velocity = Vector3.ZERO
	barrow.position = barrow_home()
	barrow.rotation = Vector3.ZERO

func grab_barrow() -> void:
	if bucket.carried:
		say("Put the bucket down first")
		return
	if player.position.distance_to(barrow.position) > 2.6:
		return
	planner.cancel()
	barrow.held = true
	barrow.stuck_for = 0.0
	player.add_collision_exception_with(barrow)
	player.rotation.y = atan2(-(barrow.position.x - player.position.x), -(barrow.position.z - player.position.z))
	barrow.rotation.y = player.rotation.y

func release_barrow() -> void:
	if not barrow.held:
		return
	barrow.held = false
	barrow.tipping = false
	barrow.lifting = false
	player.step_height = 0.4
	if pour_from == barrow.store:
		pouring = false
	player.remove_collision_exception_with(barrow)
	player.speed_scale = 1.0

## Pushing: slower when loaded, no running or jumping.
func _push_barrow(delta: float) -> void:
	player.speed_scale = 1.0
	player.step_height = 0.4
	barrow.lifting = false
	if not barrow.held:
		return
	player.speed_scale = 0.85 - 0.3 * barrow.store.fraction()
	barrow.lifting = Input.is_physical_key_pressed(KEY_SPACE)
	if barrow.lifting:                    # slow going, but the player can clamber out after it
		player.speed_scale *= 0.55
		player.step_height = barrow.lift_height
	if not barrow.follow(player, delta):
		release_barrow()
		say("The wheelbarrow is stuck (N sends it back to the yard)", 3.0)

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
	if barrow.position.y < -14.0:
		barrow_to_yard()
	_push_barrow(delta)
	_drive_dumper()
	_run_digger(delta)
	industry.step(delta)
	cooldown -= delta
	sound_wait -= delta
	tip_time -= delta
	_work(delta)
	var clicking := bench == null and not industry.build_on and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var holding := auto_hold or (clicking and aimed() == "" and current != Equipment.SURVEY)
	working = holding and not bucket.carried and current != Equipment.SURVEY
	if not (working and current == Equipment.RAKE):
		stroking = false
	if current == Equipment.SURVEY or barrow.held or driving():
		holding = false
		working = false
	if holding and bucket.carried:
		if cooldown <= 0.0:
			cooldown = 1.0
			say("Put the bucket down (E) to dig")
	elif holding and cooldown <= 0.0 and tip_time <= 0.0 and current == Equipment.RAKE:
		cooldown = tools[current].interval
		var at: Variant = rake_point()
		if at != null:
			if not stroking:
				begin_stroke(at)
			strike(tools[current], at, Vector3.DOWN, maxf(tools[current].interval, delta))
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
		var on_belt := industry.belt_of_tray(pour_to) != null
		if not _pour_allowed() or pour_from.total() < 1e-6 or (pour_to != eco.hopper and not on_belt and pour_to.space() < 1e-6):
			pouring = false
		elif on_belt and pour_to.space() < 1e-6:
			pour_stall += delta                         # the belt takes it as fast as it can; if it is backed up the load stays in its container
			if pour_stall > 2.5:
				pouring = false
				say("The belt is backed up")
		else:
			pour_stall = 0.0
			var mat := pour_from.main_material()
			var moved := pour_from.move_to(pour_to, Economy.POUR_RATE * delta)
			pour_clock -= delta
			if moved[0] + moved[1] + moved[2] + moved[3] + moved[4] > 0.0 and pour_clock <= 0.0:
				pour_clock = 0.09
				fly(mouth_of(pour_from), mouth_of(pour_to), mat, 3)
				_play("pour_dirt" if mat == 0 or mat == 4 else "pour_rock", 1.0 + randf() * 0.1)
			refresh_containers()
	barrow.tipping = pouring and pour_from == barrow.store
	dumper.tipping = pouring and pour_from == dumper.store

## The container a click on this target tips into: a hopper, or the belt where the crosshair is.
func target_store(key: String) -> MaterialStore:
	var h := hopper_by_key(key)
	if not h.is_empty():
		return h["store"]
	if key.begins_with("bt:"):
		var bt := industry.belt_by_id(int(key.substr(3)))
		if bt == null:
			return null
		var d: float = aim_belt_hit["d"] if not aim_belt_hit.is_empty() and aim_belt_hit["belt"] == bt else bt.length * 0.5
		return industry.tray_for(bt, d)
	return null

## Every hopper material can be poured into: the Cash Hopper and the receiving hoppers.
func hoppers() -> Array:
	var out: Array = [{"store": eco.hopper, "at": Station.HOPPER_AT, "key": "hopper"}]
	for m: Industry.Machine in industry.receivers():
		out.append({"store": m.store, "at": m.pos, "key": "rh:%d" % m.id})
	return out

func hopper_by_key(key: String) -> Dictionary:
	for h: Dictionary in hoppers():
		if h["key"] == key:
			return h
	return {}

func hopper_of(s: MaterialStore) -> Dictionary:
	for h: Dictionary in hoppers():
		if h["store"] == s:
			return h
	return {}

func nearest_hopper(p: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var bd := INF
	for h: Dictionary in hoppers():
		var d := Vector2(h["at"].x - p.x, h["at"].z - p.z).length()
		if d < bd:
			bd = d
			best = h
	return best

## Where material leaves or enters a container.
func mouth_of(s: MaterialStore) -> Vector3:
	var pb := bucket_of(s)
	if pb != null:
		return pb.mouth()
	if industry.belt_of_tray(s) != null:
		return industry.tray_mouth(s)
	if s == eco.digger:
		return digger.mouth()
	if s == eco.barrow:
		return barrow.mouth()
	if s == eco.dumper:
		return dumper.mouth()
	var h := hopper_of(s)
	if not h.is_empty() and h["key"] != "hopper":
		return h["at"] + Vector3(0, 1.25, 0)
	return station.mouth()

func _bucket_hud() -> String:
	var lines: Array = []
	for i in buckets.size():
		lines.append("%sBucket %d%s  %s" % [">" if buckets[i] == bucket else "", i + 1, " (carried)" if buckets[i].carried else "", _fill(buckets[i].store)])
	return "\n".join(lines)

func refresh_buckets() -> void:
	for b in buckets:
		b.refresh()

func bucket_of(s: MaterialStore) -> Bucket:
	for b in buckets:
		if b.store == s:
			return b
	return null

## Makes this the selected bucket (a bucket in the hands stays selected until it is put down).
func select_bucket(b: Bucket) -> void:
	if bucket != null and bucket.carried:
		return
	bucket = b
	eco.bucket = b.store

## The nearest bucket standing within reach, preferring one with room.
func reach_bucket(need_space: bool) -> Bucket:
	var best: Bucket = null
	var bd := 2.6
	for b in buckets:
		if b.carried or (need_space and b.store.space() <= 0.004):
			continue
		var d := player.position.distance_to(b.position)
		if d < bd:
			bd = d
			best = b
	return best

func refresh_containers() -> void:
	refresh_buckets()
	barrow.refresh()
	dumper.refresh()
	digger.refresh()

## The one way material moves between containers over time (bucket or barrow or dumper, into the dump truck or the hopper).
func start_pour(from: MaterialStore, to: MaterialStore) -> void:
	if from.total() < 1e-6:
		say("It is empty")
	elif to != eco.hopper and to.space() < 1e-6 and industry.belt_of_tray(to) == null:
		say("No room")
	else:
		pour_from = from
		pour_to = to
		pouring = true

func _pour_allowed() -> bool:
	var at := player.position
	if pour_from == eco.barrow:
		if not barrow.held:
			return false
		at = barrow.position
	elif bucket_of(pour_from) != null and not bucket_of(pour_from).carried:
		return false
	elif pour_from == eco.dumper:
		var hp: Vector3 = hopper_of(pour_to).get("at", Station.HOPPER_AT)
		return dumper.occupied and backed_up(hp) and dumper.position.distance_to(hp) < TIP_REACH and absf(dumper.speed) < 0.3
	var hh := hopper_of(pour_to)
	if hh.is_empty() and industry.belt_of_tray(pour_to) != null:
		hh = {"at": industry.tray_mouth(pour_to)}
	var target: Vector3 = hh["at"] if not hh.is_empty() else dumper.position
	if not hh.is_empty():
		return at.distance_to(target) < 3.8
	return dumper.gap(at) < 1.8

# ---------------------------------------------------------------- the dump truck

func dumper_home() -> Vector3:
	return Vector3(-9.0, 0.05, Site.yard_z() - 3.2)

func driving() -> bool:
	return ride() != null

## The vehicle being driven, if any.
func ride() -> CharacterBody3D:
	if dumper.occupied:
		return dumper
	return digger if digger.occupied else null

func dumper_in_reach() -> bool:
	return dumper_owned and not driving() and dumper.gap(player.position) < 1.8

func use_dumper() -> void:
	if not dumper_owned:
		var price: int = Dumper.SPEC["price"]
		if eco.money + 1e-9 < price:
			say("The dump truck costs $%d" % price)
			return
		eco.money -= price
		dumper_owned = true
		_play("sell", 1.0, true)
		say("The dump truck is yours: E to climb aboard", 3.0)
		return
	_board(dumper)

func _board(v: CharacterBody3D) -> void:
	if bucket.carried or barrow.held:
		say("Put that down first")
		return
	planner.cancel()
	pouring = false
	v.board(player.cam.global_transform)
	player.frozen = true
	player.driving = true
	player.visible = false
	player.collision_layer = 0
	player.collision_mask = 0

## Steps out beside the cab, wherever there is room.
func leave_vehicle() -> void:
	var v := ride()
	if v == null or v.boarding():
		return
	var b := v.global_basis
	# beside the cab first, then further out: on broken ground the near spots can be a bank or a drop
	var found := Vector3.INF
	player.collision_mask = 1 | 8 | 16
	for far: float in [0.0, 0.8, 1.8]:
		for off: Vector3 in [-b.x * (1.9 + far), b.x * (1.9 + far), b.z * (3.2 + far), -b.z * (3.2 + far)]:
			var at := v.position + Vector3(off.x, 0.0, off.z)
			var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.5, at + Vector3.DOWN * 3.0, 1)
			var ground := get_world_3d().direct_space_state.intersect_ray(down)
			if not ground or ground["position"].y > v.position.y + 1.8:
				continue
			var spot: Vector3 = ground["position"] + Vector3.UP * 0.15      # clear of a sloping floor; gravity sets them down
			if not player.test_move(Transform3D(Basis(), spot), Vector3.UP * 0.02):
				found = spot
				break
		if found != Vector3.INF:
			break
	if found == Vector3.INF:
		say("No room to climb out here")
		player.collision_mask = 0
		return
	pouring = false
	player.position = found
	player.velocity = Vector3.ZERO
	player.rotation.y = v.rotation.y
	player.collision_layer = 32
	player.collision_mask = 1 | 8 | 16
	player.driving = false
	player.frozen = bench != null
	player.visible = true
	v.leave(player.cam)

## The bed tips backwards, so the hopper has to be behind it.
func backed_up(at := Station.HOPPER_AT) -> bool:
	var to := at - dumper.position
	to.y = 0.0
	return dumper.global_basis.z.dot(to.normalized()) > 0.5

## For a stuck or lost dumper (debug): back to the yard, upright, load and ownership untouched.
func dumper_to_yard() -> void:
	leave_vehicle()
	dumper.speed = 0.0
	dumper.velocity = Vector3.ZERO
	dumper.position = dumper_home()
	dumper.rotation = Vector3.ZERO

# ---------------------------------------------------------------- the excavator

func digger_home() -> Vector3:
	return Vector3(-14.0, 0.05, Site.yard_z() - 3.0)

func digger_in_reach() -> bool:
	return digger_owned and not driving() and digger.gap(player.position) < 1.8

func use_digger() -> void:
	if not digger_owned:
		var price: int = Digger.SPEC["price"]
		if eco.money + 1e-9 < price:
			say("The excavator costs $%d" % price)
			return
		eco.money -= price
		digger_owned = true
		_play("sell", 1.0, true)
		say("The excavator is yours: E to climb aboard", 3.0)
		return
	_board(digger)

func digger_to_yard() -> void:
	if digger.occupied:
		leave_vehicle()
	digger.speed = 0.0
	digger.velocity = Vector3.ZERO
	digger.position = digger_home()
	digger.rotation = Vector3.ZERO

func _key(code: Key) -> float:
	return float(Input.is_physical_key_pressed(code))

func _run_digger(delta: float) -> void:
	digger.protect(Callable(planner, "floor_at") if planner.assist else Callable())
	if digger.position.y < -14.0:
		digger_to_yard()
	_spill(delta)
	if not digger.occupied:
		return
	digger.drive = _key(KEY_W) - _key(KEY_S)
	digger.turn = _key(KEY_D) - _key(KEY_A)
	digger.braking = Input.is_physical_key_pressed(KEY_SPACE)
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	# the left button digs (hold to keep digging) and the right button unloads: see _unhandled_input; the keys are a manual fallback
	digger.dig_held = (captured and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)) or auto_dig
	digger.arm_in["swing"] = _key(KEY_LEFT) - _key(KEY_RIGHT)
	digger.arm_in["boom"] = _key(KEY_UP) - _key(KEY_DOWN)
	digger.arm_in["stick"] = clampf(_key(KEY_X) - _key(KEY_Z) + _key(KEY_F) - _key(KEY_R), -1.0, 1.0)
	digger.arm_in["curl"] = clampf(_key(KEY_V) - _key(KEY_C), -1.0, 1.0)
	digger.drop_points.clear()
	for bt in industry.belts:
		var dd := 0.5
		while dd < bt.length - 0.2:
			digger.drop_points.append(industry.pos_at(bt, dd))
			dd += 0.9
	digger.hopper_points.clear()
	for h: Dictionary in hoppers():
		digger.hopper_points.append(h["at"])
	player.position = digger.position

## An open bucket lets its load fall: into the truck bed or the hopper if that is what is under it, otherwise it stays put.
func _spill(delta: float) -> void:
	if digger.att <= Digger.SPILL or eco.digger.total() < 1e-6 or not digger.occupied:
		return
	var lip := digger.tip_point()
	var to: MaterialStore = null
	# the lip over the bed, with the bucket's hinge clear of the sides
	if dumper.over_bed(Vector3(lip.x, dumper.position.y + 2.0, lip.z)) and digger.rig.bucket.global_position.y > dumper.position.y + 1.5:
		to = eco.dumper
	else:
		for h: Dictionary in hoppers():
			var cash: bool = h["key"] == "hopper"
			if Vector2(lip.x - h["at"].x, lip.z - h["at"].z).length() < (1.2 if cash else 1.1) and lip.y > h["at"].y + (1.2 if cash else 0.9):
				to = h["store"]
		if to == null:
			var bu := industry.belt_under(lip, 0.9)
			if not bu.is_empty() and lip.y > industry.pos_at(bu["belt"], bu["d"]).y + 0.3:
				to = industry.tray_for(bu["belt"], bu["d"])
	_spill_clock -= delta
	if to == null or to.space() < 1e-6:
		if _spill_clock <= 0.0:
			_spill_clock = 1.5
			say("No room in there" if to != null else "Hold the bucket over the truck bed to tip it")
		return
	var mat := eco.digger.main_material()
	eco.digger.move_to(to, Digger.DUMP_RATE * delta)
	if _spill_clock <= 0.0:
		_spill_clock = 0.09
		fly(digger.mouth(), Vector3(lip.x, mouth_of(to).y - 0.3, lip.z), mat, 4)
		_play("pour_dirt" if mat == 0 or mat == 4 else "pour_rock", 1.0 + randf() * 0.1)
	refresh_containers()

func _drive_dumper() -> void:
	if dumper.position.y < -14.0:
		dumper_to_yard()
	if not dumper.occupied:
		return
	var forward := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	dumper.throttle = forward
	dumper.steer = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	dumper.braking = Input.is_physical_key_pressed(KEY_SPACE)
	if pouring and forward != 0.0:
		pouring = false                      # driving off lowers the bed
	player.position = dumper.position        # the ground keeps loading around whoever is aboard

## One bite where the player (or the test) is aiming: dig no more than the shovel can still hold, load it, and show it.
func strike(tool: DigTool, point: Vector3, dir: Vector3, dt: float) -> Dictionary:
	if tool.shape == DigTool.Shape.BLADE:
		return rake_bite(point, dt)
	var side := dir.cross(Vector3.UP)
	side = Vector3.RIGHT if side.length() < 0.01 else side.normalized()
	var basis := Basis(side, side.cross(dir).normalized(), -dir)
	var room := INF if free_dig else eco.hand.space()
	if room < 0.004:
		_full()
		return {"total": 0.0, "capped": true, "removed": PackedFloat64Array([0, 0, 0, 0]), "blocked": -1}
	var base := tool.strength
	tool.strength = base * (1.0 if free_dig else eco.value("speed"))
	var centre := point + dir * tool.radius * 0.3
	var floor_at := Callable(planner, "floor_at") if planner.assist else Callable()
	var res := excavator.dig(tool, centre, basis, dt, room, floor_at)
	tool.strength = base
	var got: PackedFloat64Array = res["removed"]
	var main_mat := 0
	for m in 5:
		mined[m] += got[m]
		if got[m] > got[main_mat]:
			main_mat = m
	if not free_dig:
		eco.hand.add(got)
	if tool.shape == DigTool.Shape.SPIKE:
		gear.struck()
	if res["total"] > 0.0005:
		_throw(point, -dir, main_mat, res["total"])
		_play(["thud_soil", "crunch_gravel", "crack_rock", "crack_rock", "thud_soil"][main_mat], 0.95 + randf() * 0.15)
	elif int(res["blocked"]) >= 0:
		_play("chink", 1.0)
		say("%s is too hard for the %s: press 2 for the pickaxe" % [Geology.NAMES[res["blocked"]], tool.name.to_lower()])
	if not free_dig and (res["capped"] or eco.hand.space() < 0.004):
		_full()
	return res

func bucket_in_reach() -> bool:
	if bucket.carried:
		return false
	var b := reach_bucket(true)
	if b == null:
		b = reach_bucket(false)
	if b != null:
		select_bucket(b)
	return b != null

func barrow_in_reach() -> bool:
	return not barrow.held and player.position.distance_to(barrow.position) < 2.4

## The shovel is full: it empties itself into a bucket standing close by, otherwise it says so.
func _full() -> void:
	if bucket_in_reach() and eco.bucket.space() > 0.004:
		tip("bucket")
	elif barrow_in_reach() and eco.barrow.space() > 0.004:
		tip("barrow")
	elif dumper_in_reach() and eco.dumper.space() > 0.004:
		tip("dumper")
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
	var to: MaterialStore = {"bucket": eco.bucket, "barrow": eco.barrow, "hopper": eco.hopper, "dumper": eco.dumper}.get(where)
	if to == null:
		to = target_store(where)
	if to == null:
		say("The belt is still taking the last load: give it a moment" if where.begins_with("bt:") else "Nothing there")
		return false
	var mat := eco.hand.main_material()
	var moved := eco.hand.move_to(to)
	if moved[0] + moved[1] + moved[2] + moved[3] + moved[4] <= 0.0:
		say("No room on the belt there" if where.begins_with("bt:") else "The %s is full" % where)
		return false
	tip_time = Economy.TIP_SECONDS
	var from: Vector3 = player.cam.global_transform * Vector3(0.22, -0.3, -0.85)
	fly(from, mouth_of(to), mat, 8)
	_play("pour_dirt" if mat == 0 or mat == 4 else "pour_rock", 1.1, true)
	refresh_containers()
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

## Where the crosshair meets the ground (or null).
func ground_aim(reach := 40.0) -> Variant:
	var cam: Camera3D = player.cam
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position - cam.global_basis.z * reach, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"] if hit else null

## The rake only works ground that is within arm's reach.
func rake_point() -> Variant:
	return ground_aim(REACH)

## The planned surface at (x, z) while plans are protected, else NAN.
func planned_at(x: float, z: float) -> float:
	return planner.floor_at(x, z) if planner.assist else NAN

## A stroke takes its level from where it starts, unless one is locked or a plan marks the place.
func begin_stroke(point: Vector3) -> void:
	stroking = true
	stroke_surveyed = not is_nan(planned_at(point.x, point.z))
	if not stroke_surveyed and not rake_locked:
		rake_level = point.y
	pass_done.clear()
	pass_clock = 0.0

## The height the rake works to at (x, z); NAN where this stroke must not cut.
func rake_target(x: float, z: float) -> float:
	var planned := planned_at(x, z)
	if stroke_surveyed:
		return planned
	return rake_level if is_nan(planned) else maxf(rake_level, planned)

func rake_forward() -> Vector3:
	var f: Vector3 = -player.cam.global_basis.z
	f.y = 0.0
	return f.normalized() if f.length() > 0.05 else -player.global_basis.z

## One small step of a stroke: a shallow skim, limited per pass and per second.
func rake_bite(point: Vector3, dt: float) -> Dictionary:
	var none := {"total": 0.0, "capped": false, "removed": PackedFloat64Array([0, 0, 0, 0, 0])}
	if not stroking:
		begin_stroke(point)
	pass_clock += dt
	if pass_clock >= RAKE_PASS:
		pass_clock = 0.0
		pass_done.clear()
	var room := INF if free_dig else eco.hand.space()
	if room < 0.0005:
		_full()
		return none
	var res := excavator.skim(point, rake_forward(), RAKE_WIDTH, RAKE_LENGTH, Callable(self, "rake_target"), rake_depth, pass_done,
		tools[Equipment.RAKE].power, minf(room, rake_rate * dt))
	var got: PackedFloat64Array = res["removed"]
	var main_mat := 0
	for m in 5:
		mined[m] += got[m]
		if got[m] > got[main_mat]:
			main_mat = m
	eco.hand.add(got)
	if res["total"] > 0.0002:
		crumbs.position = point + Vector3.UP * 0.04
		crumbs.color = Geology.COLORS[main_mat]
		crumbs.emitting = true
		_play(["thud_soil", "crunch_gravel", "crunch_gravel", "crunch_gravel", "thud_soil"][main_mat], 1.35 + randf() * 0.2)
	elif int(res.get("tall", 0)) > 3 and sound_wait <= 0.0:
		sound_wait = 0.8
		say("Too high for the rake: dig it down with the shovel first", 1.5)
	if eco.hand.space() < 0.0005:
		_full()
	return res

func rake_mode() -> String:
	var at: Variant = rake_point()
	if stroke_surveyed if stroking else (at != null and not is_nan(planned_at(at.x, at.z))):
		return "SURVEYED"
	return "LOCKED" if rake_locked else "AUTO"

## The rake's guide: a thin outline of the strip it covers, at the height it works to.
func rake_guide() -> void:
	var at: Variant = rake_point()
	if at == null:
		planner.show_guide([], Color.WHITE)
		return
	var mode := rake_mode()
	var forward := rake_forward()
	var right := forward.cross(Vector3.UP)
	var corners: Array = []
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var p: Vector3 = at + right * c.x * RAKE_WIDTH + forward * c.y * RAKE_LENGTH
		var h: float = planned_at(p.x, p.z) if mode == "SURVEYED" else NAN
		if is_nan(h):
			h = at.y if mode == "AUTO" and not stroking else rake_level
			if mode == "SURVEYED":
				h = planned_at(at.x, at.z)
		corners.append(Vector3(p.x, h + 0.015, p.z))
	planner.show_guide(corners, {"AUTO": Color(0.4, 0.9, 1.0), "LOCKED": Color(1.0, 0.65, 0.15), "SURVEYED": Color(0.4, 1.0, 0.45)}[mode])

## Where the rake's teeth rest at (x, z): on the ground there, or on the level if the ground is lower.
func rake_contact(x: float, z: float) -> float:
	var g := planner.ground_at(x, z)
	return g if not is_nan(g) and absf(g - player.position.y) < 2.0 else player.position.y

## Survey tool: a click drives a stake.
func survey_click() -> void:
	var at: Variant = ground_aim()
	if at != null:
		say(planner.place_stake(at), 3.0)
		_play("chink", 0.7, true)

func focused_plan() -> int:
	return planner.focused(ground_aim())

## Keys for leveling and surveying. Returns whether the key was one of them.
func engineering_key(code: Key) -> bool:
	match code:
		KEY_G:
			planner.assist = not planner.assist
			say("Planned levels %s" % ("protected" if planner.assist else "ignored"))
		KEY_Q:
			var at: Variant = ground_aim()
			if current == Equipment.RAKE:
				if rake_locked:
					rake_locked = false
					say("Rake level: AUTO, taken where each stroke starts")
				elif at != null:
					rake_locked = true
					rake_level = at.y
					say("Rake level LOCKED at %.2f m" % rake_level)
		KEY_Z, KEY_X:
			var dy := -0.05 if code == KEY_Z else 0.05
			if current == Equipment.RAKE:
				var at: Variant = rake_point()
				if not rake_locked and at != null:
					rake_level = at.y
				rake_locked = true
				rake_level = clampf(snappedf(rake_level + dy, 0.01), Site.dig_floor() + 0.5, 1.0)
				say("Rake level LOCKED at %.2f m" % rake_level)
			elif current == Equipment.SURVEY:
				say(planner.adjust(focused_plan(), dy * 5.0))
		KEY_V:
			planner.cancel()
			planner.mode = (planner.mode + 1) % 3
			say("Marking: %s" % Planner.MODES[planner.mode])
		KEY_T:
			var at: Variant = ground_aim()
			if current == Equipment.SURVEY and at != null:
				planner.place_tripod(at)
				say("Level set up: heights are read from here")
		KEY_COMMA, KEY_PERIOD:
			planner.road_width = clampf(planner.road_width + (-0.5 if code == KEY_COMMA else 0.5), 2.0, 6.0)
			say("New ramps: %.1f m wide" % planner.road_width)
		KEY_SEMICOLON, KEY_APOSTROPHE:
			planner.max_grade = clampf(planner.max_grade + (-0.05 if code == KEY_SEMICOLON else 0.05), 0.05, 0.4)
			say("Steepest ramp allowed: %d%%" % roundi(planner.max_grade * 100.0))
		_:
			return false
	return true

func survey_text() -> String:
	var out := "Marking: %s  [V]   ramp width %.1f m [, .]   max gradient %d%% [; ']" % [Planner.MODES[planner.mode], planner.road_width, roundi(planner.max_grade * 100.0)]
	var at: Variant = ground_aim()
	if at != null:
		out += "\nHeight here %+.2f m from the level, %+.2f m from grade zero, %.1f m away" % [at.y - planner.tripod_at.y, at.y, player.position.distance_to(at)]
	var i := focused_plan()
	if i >= 0:
		var s := planner.status(i)
		var p: Dictionary = planner.plans[i]
		match int(p["type"]):
			Planner.BOUNDARY:
				out += "\nBoundary: %.1f x %.1f m" % [absf(p["b"].x - p["a"].x), absf(p["b"].z - p["a"].z)]
			Planner.PLATFORM:
				out += "\nPlatform at %.2f m: %.1f m3 left to cut, %d%% level" % [p["a"].y, s["cut"], roundi(s["done"] * 100.0)]
			Planner.RAMP:
				out += "\nRamp %.2f to %.2f m, %.1f m long, %.1f m wide, gradient %d%%\n%s: %.1f m3 left to cut, %d%% built" % [p["a"].y, p["b"].y,
					s["length"], p["width"], roundi(s["grade"] * 100.0), "VALID" if s["valid"] else "INVALID, " + s["reason"], s["cut"], roundi(s["done"] * 100.0)]
	return out

## What the crosshair is on: "bucket", "hopper", an upgrade key, or "".
func aimed() -> String:
	var cam: Camera3D = player.cam
	var from := cam.global_position
	var dir := -cam.global_basis.z
	var things := {}
	for i in buckets.size():
		if not buckets[i].carried:
			things["bucket:%d" % i] = [buckets[i].position + Vector3(0, 0.22, 0), 0.34, 3.2]
	if not barrow.held:
		things["barrow"] = [barrow.position + Vector3(0, 0.45, 0), 0.55, 2.8]
	if not driving():
		things["digger"] = [digger.position + Vector3(0, 1.4, 0), 1.9, 4.5]
		things["dumper"] = [dumper.position + Vector3(0, 1.4, 0), 2.1, 4.5]
	things["hopper"] = [Station.HOPPER_AT + Vector3(0, 0.95, 0), 0.8, 4.0]
	for m: Industry.Machine in industry.receivers():
		things["rh:%d" % m.id] = [m.pos + Vector3(0, 0.7, 0), 0.9, 4.0]
	for m: Industry.Machine in industry.machines:
		if m.kind == "crusher":
			things["cr:%d" % m.id] = [m.pos + Vector3(0, 0.9, 0), 1.2, 4.0]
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
	aim_belt_hit = {}
	if not driving() and industry.belts.size() > 0:
		var bh := industry.aim_belt(from, dir, 4.5)
		if not bh.is_empty() and float(bh["along"]) < nearest:
			aim_belt_hit = bh
			return "bt:%d" % bh["belt"].id
	if best.begins_with("bucket:"):
		select_bucket(buckets[int(best.substr(7))])
		return "bucket"
	return best

## E or left click on something.
func use(target: String, with_e: bool) -> void:
	if target.begins_with("bt:") and not with_e and not driving():
		var store := target_store(target)
		if store == null:
			say("The belt is still taking the last load: give it a moment")
		elif barrow.held:
			start_pour(eco.barrow, store)
		elif bucket.carried:
			start_pour(eco.bucket, store)
		elif eco.hand.total() > 1e-6:
			tip(target)
		else:
			say("Tip a shovelful, a bucket or a barrow of material onto the belt")
		return
	if digger.occupied:
		if with_e:
			if absf(digger.speed) > 0.8:
				say("Stop before climbing out")
			else:
				leave_vehicle()
	elif target == "digger" and not barrow.held and not driving():
		if with_e:
			use_digger()
	elif driving():
		if with_e:
			if absf(dumper.speed) > 0.8:
				say("Stop before climbing out")
			else:
				leave_vehicle()
		else:
			var h := nearest_hopper(dumper.position)
			if dumper.position.distance_to(h["at"]) > TIP_REACH:
				say("Back up to a hopper to tip")
			elif not backed_up(h["at"]):
				say("Turn around: the bed tips out of the back")
			else:
				start_pour(eco.dumper, h["store"])
	elif barrow.held:
		if with_e:
			release_barrow()
		elif nearest_hopper(barrow.position)["at"].distance_to(barrow.position) <= 3.4:
			start_pour(eco.barrow, nearest_hopper(barrow.position)["store"])
		elif dumper_owned and dumper.gap(barrow.position) <= 1.6:
			start_pour(eco.barrow, eco.dumper)
		else:
			say("Push it to the Cash Hopper or the dump truck to tip it out")
	elif target.begins_with("up:"):
		_buy(target.substr(3))
	elif target == "dumper":
		if with_e or not dumper_owned:
			if with_e:
				use_dumper()
		elif bucket.carried:
			start_pour(eco.bucket, eco.dumper)
		elif not tip("dumper") and eco.hand.total() < 1e-6:
			say("Bring a shovel, bucket or wheelbarrow of material")
	elif target == "barrow":
		if with_e:
			grab_barrow()
		elif bucket.carried:
			var moved := eco.bucket.move_to(eco.barrow)
			if moved[0] + moved[1] + moved[2] + moved[3] + moved[4] > 0.0:
				fly(bucket.mouth(), barrow.mouth(), eco.barrow.main_material(), 8)
				_play("pour_dirt", 1.0, true)
				bucket.refresh()
				barrow.refresh()
			else:
				say("Nothing to move" if eco.bucket.total() < 1e-6 else "The wheelbarrow is full")
		else:
			tip("barrow")
	elif bucket.carried:
		if not hopper_by_key(target).is_empty():
			if eco.bucket.total() < 1e-6:
				say("The bucket is empty")
			else:
				start_pour(eco.bucket, hopper_by_key(target)["store"])
		elif with_e:
			place_bucket()
	elif target == "bucket":
		if with_e and not barrow.held:
			bucket.carried = true
			bucket.reparent(player.cam, false)
			bucket.position = Vector3(-0.55, -0.66, -1.0)
			bucket.body.scale = Vector3.ONE * 0.7
			bucket.rotation = Vector3.ZERO
		else:
			tip("bucket")
	elif not hopper_by_key(target).is_empty():
		if not tip(target) and eco.hand.total() < 1e-6:
			say("Bring a full bucket or shovel here")
	elif target.begins_with("cr:"):
		if with_e:
			say(industry.flush(industry.machine_by_id(int(target.substr(3)))))

func _buy(key: String) -> void:
	if eco.buy(key):
		refresh_buckets()
		_play("sell", 1.0, true)
		say("%s upgraded" % Economy.UPGRADES[key]["name"])
	elif eco.cost(key) < 0:
		say("Already at the top level")
	else:
		say("Not enough money: $%d" % eco.cost(key))

## B brings the selected bucket to you; if it is already here, the next one.
func fetch_bucket() -> void:
	var spot := player.position - player.global_basis.z * 1.0 + Vector3(0, 0.6, 0)
	if Vector2(bucket.position.x - spot.x, bucket.position.z - spot.z).length() < 1.4:
		select_bucket(buckets[(buckets.find(bucket) + 1) % buckets.size()])
	place_bucket(spot)
	say("Bucket %d" % (buckets.find(bucket) + 1))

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
	var tk := sin(clampf(tip_time / Economy.TIP_SECONDS, 0.0, 1.0) * PI)
	gear.current = current
	gear.visible = not bucket.carried and not barrow.held and not driving()
	gear.set_tiers(eco.levels["shovel"], eco.levels["speed"])
	for b in buckets:
		b.set_tier(eco.levels["bucket"])
		b.pouring = pouring and b == bucket
	var raking := current == Equipment.RAKE and ready_to_play and not bucket.carried
	var on_ground: Variant = null
	if raking:
		rake_guide()
		on_ground = rake_point()
	else:
		planner.show_guide([], Color.WHITE)
	planner.aim_tripod(ground_aim() if current == Equipment.SURVEY and ready_to_play else null)
	gear.animate(delta, working, tk, eco.hand, on_ground, clampf(Vector2(player.velocity.x, player.velocity.z).length() / 3.8, 0.0, 1.0), Callable(self, "rake_contact"))
	if not ready_to_play:
		hud.text = "Preparing the ground..."
		return
	station.refresh(eco, pending_sale, delta)
	load_hud.text = "$%d\nShovel  %s\n%s\nBarrow  %s\nTruck  %s\nExcavator  %s\nHopper  %s" % [floori(eco.money + 1e-6), _fill(eco.hand),
		_bucket_hud(), _fill(eco.barrow), _fill(eco.dumper), _fill(eco.digger), _fill(eco.hopper)]
	var head: String = Equipment.NAMES[current]
	var keys := "[LMB] dig   [RMB] tip shovel"
	if current == Equipment.RAKE:
		var mode := rake_mode()
		head += "   %s" % mode
		if mode == "SURVEYED":
			head += " (follows the marked plan)"
		elif mode == "LOCKED" or stroking:
			head += "   level %.2f m" % rake_level
		keys = "[hold LMB] level from where you start   [Q] lock / unlock level   [Z X] fine adjust   [RMB] tip load"
	elif current == Equipment.SURVEY:
		keys = "[LMB] stake   [RMB] remove   [V] type   [Z X] height   [T] set up level\n" + survey_text()
	else:
		head += "   size %.2f m   strength %d%%" % [tools[current].radius, roundi(tools[current].strength * 100.0)]
	hud.text = "%s   %d fps   planned levels %s [G]\n\n%s\n[1] shovel [2] pickaxe [3] rake [4] survey   [E] bucket, upgrades   [B] fetch bucket   [N K L] to yard: barrow, truck, excavator\n[ and ] size  - and = strength (testing)   F5 save   R new game (twice)   Esc frees the mouse" % [
		head, Engine.get_frames_per_second(), "protected" if planner.assist else "ignored", keys]
	var aim := aimed()
	var text := ""
	if digger.occupied:
		hud.text = "Excavator   bucket %d / %d L   %d fps\n\n[W S A D] tracks   [mouse] look and aim   [LMB] dig (hold to keep digging)   [RMB] on the truck or hopper: unload   [wheel] zoom\n[Tab] view   [E] get out   [K] to yard (debug)   F5 save     green ring: go   red: out of reach   orange: bucket full" % [roundi(eco.digger.total() * 1000.0), roundi(eco.digger.capacity * 1000.0), Engine.get_frames_per_second()]
		if eco.digger.space() < 0.001:
			text = "bucket full: aim at the truck or hopper and right-click"
		elif digger.cutting and digger.last_blocked == Geology.BEDROCK:
			text = "hard rock: it cuts slowly"
	elif driving():
		hud.text = "Dump Truck   %.0f km/h   %d fps\n\n[W S] drive / reverse   [A D] steer   [Space] brake   [Tab] view   [E] get out\n[LMB] tip into the hopper   [K] send back to the yard (debug)   F5 save" % [absf(dumper.speed) * 3.6, Engine.get_frames_per_second()]
		if dumper.position.distance_to(Station.HOPPER_AT) < TIP_REACH:
			text = "stop and click to tip" if backed_up() else "back up to the hopper to tip"
	elif aim == "digger":
		text = "E  climb aboard" if digger_owned else "E  take the excavator (free while testing)"
	elif aim == "dumper":
		var price: int = Dumper.SPEC["price"]
		text = ("E  take the dump truck (free while testing)" if price == 0 else "E  buy the dump truck  $%d" % price) if not dumper_owned else "E  climb aboard" + ("      click  load it" if bucket.carried or eco.hand.total() > 1e-6 else "")
	elif barrow.held:
		text = "click  tip into the hopper      E  let go" if barrow.position.distance_to(Station.HOPPER_AT) < 3.4 else "E  let go      hold Space  lift"
	elif aim == "barrow":
		text = "E  take the handles" + ("      click  pour the bucket in" if bucket.carried else ("      click  tip shovel in" if eco.hand.total() > 1e-6 else ""))
	elif aim == "bucket":
		text = "E  pick up" + ("      click  tip shovel in" if eco.hand.total() > 1e-6 else "")
	elif aim.begins_with("bt:"):
		text = "click  tip onto the belt"
	elif aim.begins_with("cr:"):
		text = "E  empty its aggregate and rejects into the Cash Hopper"
	elif aim == "hopper" or aim.begins_with("rh:"):
		if bucket.carried:
			text = "click  pour the bucket in"
		elif eco.hand.total() > 1e-6:
			text = "click  tip shovel in"
	elif aim.begins_with("up:"):
		if eco.cost(aim.substr(3)) >= 0:
			text = "E  buy " + String(Economy.UPGRADES[aim.substr(3)]["name"]).to_lower()
	elif bucket.carried:
		text = "E  set the bucket down"
	if industry.build_on:
		hud.text = industry.hud_text()
	prompt.text = text

func _fill(s: MaterialStore) -> String:
	return "%d / %d L" % [roundi(s.total() * 1000.0), roundi(s.capacity * 1000.0)]

var _reset_armed := 0.0

func _unhandled_input(e: InputEvent) -> void:
	if industry.build_on and not driving() and industry.handle_input(e):
		return
	if e is InputEventMouseMotion and dumper and driving() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		ride().turn_head(e.relative)
		return
	if e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if digger.occupied and not digger.boarding():
			if e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				digger.wheel(1.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
			elif e.button_index == MOUSE_BUTTON_LEFT:
				digger.request_dig()
			elif e.button_index == MOUSE_BUTTON_RIGHT:
				digger.request_unload()
			return
		if e.button_index == MOUSE_BUTTON_WHEEL_UP or e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			select(posmod(current + (1 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1), 4))
		if ready_to_play and e.button_index == MOUSE_BUTTON_LEFT:
			var on := aimed()
			if on != "" or barrow.held or driving():
				use(on, false)
			elif current == Equipment.SURVEY:
				survey_click()
		if driving():
			return
		if ready_to_play and e.button_index == MOUSE_BUTTON_RIGHT and current == Equipment.SURVEY:
			say(planner.remove(focused_plan()))
		elif ready_to_play and e.button_index == MOUSE_BUTTON_RIGHT:
			var at := aimed()
			if not hopper_by_key(at).is_empty():
				tip(at)
			elif at == "barrow":
				tip("barrow")
			elif bucket_in_reach() or at == "bucket":
				tip("bucket")
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	if driving():
		match e.physical_keycode:
			KEY_E: use("", true)
			KEY_TAB: ride().set_view(not ride().cab_view)
			KEY_K:
				if digger.occupied:
					digger_to_yard()
					say("Excavator sent back to the yard")
				else:
					dumper_to_yard()
					say("Dump truck sent back to the yard")
			KEY_F5:
				save()
				say("Saved")
			KEY_ESCAPE: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if ready_to_play and engineering_key(e.physical_keycode):
		return
	var tool := tools[mini(current, tools.size() - 1)]
	match e.physical_keycode:
		KEY_E:
			if ready_to_play:
				use(aimed(), true)
		KEY_I:
			if ready_to_play:
				industry.toggle(not industry.build_on)
				say("Build mode: 1 hopper, 2 crusher, 3 conveyor, 4 remove" if industry.build_on else "Build mode off")
		KEY_L:
			if ready_to_play:
				digger_to_yard()
				say("Excavator sent back to the yard")
		KEY_K:
			if ready_to_play:
				dumper_to_yard()
				say("Dump truck sent back to the yard")
		KEY_N:
			if ready_to_play:
				barrow_to_yard()
				say("Wheelbarrow sent back to the yard")
		KEY_B:
			if ready_to_play and not bucket.carried:
				fetch_bucket()
		KEY_1: select(0)
		KEY_2: select(1)
		KEY_3: select(2)
		KEY_4: select(3)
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
	if planner:
		planner.cancel()

## Saved aboard, the player wakes beside the dump truck.
func _foot_position() -> Array:
	var p := player.position
	if driving():
		p = ride().position - ride().global_basis.x * 1.9 + Vector3.UP * 0.5
	return [p.x, p.y, p.z]

func save() -> Object:
	var f := FileAccess.open(save_state, FileAccess.WRITE)
	var spots: Array = []
	for b in buckets:
		var sp: Vector3 = player.position - player.global_basis.z * 0.8 + Vector3(0, 0.5, 0) if b.carried else b.position
		spots.append([sp.x, sp.y, sp.z])
	var at := Vector3(spots[0][0], spots[0][1], spots[0][2])
	f.store_string(JSON.stringify({"mined": Array(mined), "pos": _foot_position(),
		"yaw": player.rotation.y, "radius": [tools[0].radius, tools[1].radius], "strength": [tools[0].strength, tools[1].strength],
		"economy": eco.to_dict(), "bucket_at": [at.x, at.y, at.z], "bucket_spots": spots, "bucket_sel": buckets.find(bucket), "digger_owned": digger_owned, "digger_at": [digger.position.x, digger.position.y, digger.position.z, digger.rotation.y], "dumper_owned": dumper_owned, "dumper_at": [dumper.position.x, dumper.position.y, dumper.position.z, dumper.rotation.y], "barrow_at": [barrow.position.x, barrow.position.y, barrow.position.z, barrow.rotation.y], "industry": industry.to_dict(), "tool": current, "rake_level": rake_level, "rake_locked": rake_locked,
		"survey": planner.to_dict()}, "", true, true))
	f.close()
	var roads := FileAccess.open(save_state.replace("state.json", "road_data.json"), FileAccess.WRITE)
	roads.store_string(JSON.stringify(planner.roads(), " "))
	roads.close()
	return terrain.save_modified_blocks()

func _load_state() -> void:
	if not FileAccess.file_exists(save_state):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_state))
	if typeof(d) != TYPE_DICTIONARY:
		return
	mined = PackedFloat64Array(d["mined"])
	eco.from_dict(d["economy"])
	if d.has("bucket_spots"):
		for i in mini(buckets.size(), (d["bucket_spots"] as Array).size()):
			var sp: Array = d["bucket_spots"][i]
			buckets[i].position = Vector3(sp[0], sp[1] + 0.05, sp[2])
		select_bucket(buckets[clampi(int(d.get("bucket_sel", 0)), 0, buckets.size() - 1)])
	else:
		buckets[0].position = Vector3(d["bucket_at"][0], d["bucket_at"][1] + 0.05, d["bucket_at"][2])
	player.position = Vector3(d["pos"][0], d["pos"][1] + 0.1, d["pos"][2])
	player.rotation.y = d["yaw"]
	while mined.size() < 5:
		mined.append(0.0)
	if d.has("barrow_at"):
		barrow.position = Vector3(d["barrow_at"][0], d["barrow_at"][1] + 0.05, d["barrow_at"][2])
		barrow.rotation.y = d["barrow_at"][3]
	digger_owned = d.get("digger_owned", false)
	if d.has("digger_at"):
		digger.position = Vector3(d["digger_at"][0], d["digger_at"][1] + 0.05, d["digger_at"][2])
		digger.rotation.y = d["digger_at"][3]
	dumper_owned = d.get("dumper_owned", false)
	if d.has("dumper_at"):
		dumper.position = Vector3(d["dumper_at"][0], d["dumper_at"][1] + 0.05, d["dumper_at"][2])
		dumper.rotation.y = d["dumper_at"][3]
	if d.has("industry"):
		industry.pending = d["industry"]
	rake_level = d.get("rake_level", 0.0)
	rake_locked = d.get("rake_locked", false)
	select(int(d.get("tool", 0)))
	if d.has("survey"):
		planner.from_dict(d["survey"])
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
