extends Node3D
## Timberline prototype, "cozy realistic" look. The cabin sits high on the mountain in a fenced yard; a switchback road drops to the town of
## Pinecrest in the valley (see TownBuilder); pines fill the slopes. Trees are drawn as a few MultiMeshes (thousands of them); only the ones near
## the player get a collider so they can be chopped. Everything is built in code so the scene stays a single node. The numbers live in Survival.

const WORLD := 1200.0
const STEP := 4.0
const TILE := 150.0                      ## the forest is drawn in tiles of this size so far ones are skipped
const PLATEAU := 20.0
const H_TOP := 48.0                      ## the cabin's height above the valley floor
const CABIN_HALF := Vector2(3.0, 2.5)
const CABIN_H := 2.6
const WIN_FRONT_X := 2.0                 ## the front windows' distance from the middle
const WIN_SIDE_Z := 1.25                 ## the middle of the side windows along the side walls (z)
const STOVE_OFFSET := Vector3(0.10, 0.10, 0.0)
const STOVE_YAW := 0.0
const BED_YAW := 0.0
const BED_SCALE := 1.95
const STOVE_SCALE := 1.45
## Where everything in the starting cabin goes (cabin coordinates, metres; the door is on +z). Furniture you can move keeps its own spots in MOVABLE.
const CABIN_LAYOUT := {
	"stove": Vector3(-2.2, 0.55, -1.7),          ## centre of its collider; pipe and chimney stand over it
	"bed": Vector3(2.0, 0.35, -1.4),
	"table": Vector3(-1.8, 0.0, 1.3),
	"table_height": 0.48,                        ## the lamp and radio upgrades stand on it
	"crate": Vector3(2.4, 0.0, 1.5),             ## the food store
	"crate_width": 0.6,
	"lantern": Vector3(0.0, 2.06, 0.3),          ## hangs from the ceiling
	"side_window": [1.15, 0.85, 1.85],           ## opening: width, sill height, head height (centred on WIN_SIDE_Z)
	"front_window": [1.0, 0.9, 1.75],            ## the same, centred on +-WIN_FRONT_X
}
const AXE_DAMAGE := 25.0
const AXE_COST := 8.0
const LOG_CAP := 3                       ## a grown man carries three logs
const PROPERTY_Z := 130.0                ## your land ends here; the woods beyond belong to the town
const FIREWOOD_CAP := 8                  ## split pieces he can carry
const SPLIT_COST := 8.0
const TREE_TRIES := 34000
const TREE_SPACING := 6.0
const ACTIVE_NEAR := 38.0
const ACTIVE_FAR := 52.0
const LIMIT := 565.0
const MAP_RADIUS := 80.0
const TOWN := Vector2(30, 425)
const ROAD: Array[Vector2] = [Vector2(0, 12), Vector2(0, 28), Vector2(60, 34), Vector2(120, 40), Vector2(135, 50), Vector2(130, 62), Vector2(60, 72), Vector2(-40, 70), Vector2(-110, 76), Vector2(-125, 88), Vector2(-118, 100), Vector2(-40, 104), Vector2(50, 100), Vector2(115, 108), Vector2(128, 120), Vector2(120, 132), Vector2(50, 136), Vector2(-40, 132), Vector2(-105, 140), Vector2(-118, 152), Vector2(-108, 164), Vector2(-30, 168), Vector2(60, 164), Vector2(110, 172), Vector2(122, 184), Vector2(100, 198), Vector2(70, 214), Vector2(20, 250), Vector2(-10, 285), Vector2(35, 320), Vector2(60, 352), Vector2(30, 389)]
const SOUTH: Array[Vector2] = [Vector2(30, 461), Vector2(30, 520), Vector2(30, 547)]          ## over the river bridge and on into the tunnel at the south hills (Waterways)
const TOWN_HALF := Vector2(182.0, 106.0)

var s: Survival = Survival.new()
var player: FirstPerson
var hud: Hud
var sun: DirectionalLight3D
var mountains: Node3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var cabin_y: float = 0.0
var cabin_root: Node3D
var furnace: StaticBody3D
var furnace_light: OmniLight3D
var furnace_mat: StandardMaterial3D
var smoke: CPUParticles3D
var bed: StaticBody3D
var food: StaticBody3D
var cans: int = 2
var econ: Economy = Economy.new()
var shop_menu: ShopMenu
var menu_open: bool = false
var fog: FogMap = FogMap.new()
var pause_menu: PauseMenu
var save_path: String = "user://timberline_save.json"
var fresh: bool = false                  ## set TIMBERLINE_FRESH=1 to ignore and never write saves (tests, screenshots)
var autosave_t: float = 0.0
var rescue_t: float = 0.0
var storm: float = 0.0                   ## how stormy it is now, 0..1, eased
var weather_kind: String = "clear"
var warned_day: int = -1
var warned_fuel_t: float = 0.0
var storm_snow: CPUParticles3D
var aim_pos: Vector3 = Vector3.INF
var wildlife: Wildlife
var audio: GameAudio
var sky_decor: SkyDecor
var snow_thrower: SnowThrower
var shovel_loaded: bool = false             ## snow on the shovel: the next swing throws it where you aim
var predators: Predators
var villagers: Villagers
var bunker: Bunker
var furn_pos: Dictionary = {}                  ## furniture id -> [x, z, yaw]: where you put each piece
var carrying := ""                            ## the furniture piece in your hands
var static_stats: Dictionary = {}              ## what the draw-call batching of the town did
var snow_node: CPUParticles3D
var terrain_h: PackedFloat32Array = PackedFloat32Array()
var terrain_n: int = 0
var breath: CPUParticles3D
var breath_t: float = 2.0
var sparks: CPUParticles3D       ## where the crosshair hits
var truck: Truck
var driving: bool = false
var look_yaw: float = 0.0
var look_pitch: float = 0.0
var blocks: Dictionary = {}              ## id -> RoadBlock: what the storm left on the road
var cleared_ids: Array[String] = []
var fog_t: float = 0.0
var placed: Dictionary = {}              ## furniture id -> its node in the cabin
var logs_carried: int = 0
var firewood: int = 0
var block: StaticBody3D                  ## the chopping block in the yard
var block_log: Node3D                    ## the log standing on it
var block_loaded: bool = false
const BLOCK_LOG_LEN := 0.6               ## the log as cut to length for the block
var noise: FastNoiseLite
var noise2: FastNoiseLite
var rng := RandomNumberGenerator.new()
var loop_world: Array[Vector2] = []
var tree_meshes: Array[ArrayMesh] = []       ## 0 spruce, 1 slim pine, 2 dead snag
var tree_mat: StandardMaterial3D
var tree_mats: Array[Material] = []            ## the material of each tree mesh slot
var mm_list: Array[MultiMesh] = []
var near_mm: Array[MultiMesh] = []             ## the real models of the trees near you, one per kind (see _update_near_trees)
var near_in: Dictionary = {}                   ## tree index -> its place in its kind's near MultiMesh
var near_last := Vector2(1e9, 1e9)
var tree_far_meshes: Array[ArrayMesh] = []
var tree_stump_meshes: Array[ArrayMesh] = []
var tree_fall_meshes: Array[ArrayMesh] = []
var stumps_node: Node3D
var stump_nodes: Dictionary = {}              ## tree index -> its solid stump
var felled_at: Dictionary = {}                ## tree index -> game minute it was felled (for regrowth)
var growing: Dictionary = {}                  ## tree index -> how grown it is (0.25..1) while it regrows
var ring_tex: ImageTexture
var stump_count := 0
var tree_far_mats: Array[Material] = []
var tree_mm: PackedInt32Array = PackedInt32Array()       ## which MultiMesh tile holds each tree
var tree_grid: Dictionary = {}                           ## 50 m cells -> the trees in them
var tree_pos: PackedVector3Array = PackedVector3Array()
var tree_scale: PackedFloat32Array = PackedFloat32Array()
var tree_yaw: PackedFloat32Array = PackedFloat32Array()
var tree_kind: PackedByteArray = PackedByteArray()       ## 0 spruce, 1 slim, 2 young spruce, 3 snag
var tree_slot: PackedInt32Array = PackedInt32Array()     ## which mesh it uses (0 spruce, 1 slim, 2 snag)
var tree_idx: PackedInt32Array = PackedInt32Array()      ## its instance number in that MultiMesh
var tree_alive: PackedByteArray = PackedByteArray()
var active: Dictionary = {}             ## tree index -> its collider, for trees near the player
var refresh_t: float = 0.0
var mm_cam: Camera3D
var mm_vp: SubViewport
var shops: Array = []
var footprints: Array[Rect2] = []        ## ground taken by town buildings, yards, the plaza and the lake (world x, z)
var boundary_cd: float = 0.0
var terrain_mat: Material
var water_fps: Array[Rect2] = []         ## the river's and lake's share of `footprints` (they keep houses, plants and snowbanks off the water)
var last_dry := Vector3.INF              ## where the player last stood out of the water
var last_dry_truck := Vector3.INF
var water_cd: float = 0.0
var landmarks: Array = []

func _ready() -> void:
	fresh = OS.get_environment("TIMBERLINE_FRESH") != ""
	rng.seed = 40
	noise = FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.012
	noise2 = FastNoiseLite.new()
	noise2.seed = 21
	noise2.frequency = 0.006
	for p in TownBuilder.loop_points():
		loop_world.append(Vector2(TOWN.x + p.x, TOWN.y + p.y))
	_build_environment()
	_build_terrain()
	water_fps = Waterways.footprints()
	footprints.append_array(water_fps)
	Waterways.build(self)
	Waterways.build_tunnel(self, terrain_mat)
	_build_roads()
	cabin_y = height_at(0.0, 0.0)
	_build_cabin()
	_build_cabin_yard()
	_build_cabin_details()
	_build_property_sign()
	_build_truck()
	TownBuilder.build(self, TOWN, Callable(self, "ground_at"), shops, footprints)
	landmarks = [
		{"pos": Vector2(0, 0), "col": Color(1.0, 0.7, 0.3), "name": "Cabin"},
		{"pos": TOWN, "col": Color(0.5, 0.85, 1.0), "name": "Town"},
	]
	_build_forest()
	_flush_decor()
	mountains = Mountains.build(self)
	add_child(mountains)
	_update_sky()
	_build_scatter()
	_build_forest_floor()
	_build_road_details()
	_build_town_streets()
	_build_dry_grass()
	_build_town_vegetation()
	_build_plaza_dressing()
	var town_node := get_node_or_null("Town") as Node3D
	if town_node != null:
		static_stats = StaticBatcher.merge(town_node)
	furnace.set_meta("no_batch", true)
	static_stats["cabin"] = StaticBatcher.merge(cabin_root, 20.0)
	_build_road_blocks()
	_build_player()
	_build_minimap()
	_build_hud()
	_build_warm_filter()
	wildlife = Wildlife.new()
	wildlife.setup(self)
	predators = Predators.new()
	predators.setup(self)
	audio = GameAudio.new()
	audio.setup(self)
	sky_decor = SkyDecor.new()
	sky_decor.setup(self)
	snow_thrower = SnowThrower.new()
	snow_thrower.setup(self)
	villagers = Villagers.new()
	villagers.setup(self)
	bunker = Bunker.new()
	bunker.setup(self)
	_refresh_trees()
	_apply_gear()
	_apply_furniture()
	fog.reveal(player.global_position.x, player.global_position.z, 60.0)
	fog.flush()
	var loaded := false
	if not fresh and FileAccess.file_exists(save_path):
		loaded = load_game()
	if not loaded:
		hud.say("A storm buried the road overnight. Get a shovel in Pinecrest, clear the road, and the truck will get you there.")
	Settings.load_settings()
	Settings.apply(self)
	if OS.has_feature("web"):
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		_web_flags()
		get_tree().create_timer(3.0, true).timeout.connect(_web_diag)
	intro_pending = not loaded and not fresh and Hero.exists()      ## a new game: the main character walks up to the cabin first
	if not fresh and not MainMenu.skip_next:
		_show_main_menu()
	elif intro_pending:
		call_deferred("_play_intro")                              ## a new game started straight in (after replacing a save)
	MainMenu.skip_next = false

var main_menu: MainMenu = null
var intro_pending := false

## The new-game intro (scripts/intro.gd): the main character walks up the yard, then play begins in his eyes.
func _play_intro() -> void:
	intro_pending = false
	var intro := Intro.new()
	add_child(intro)
	intro.setup(self)

var web_flags := ""

## Web build only, for finding what WebGL cannot draw: the page address can switch features off (?noadj&nofog&nosky&noshadow&nomap&notone).
func _web_flags() -> void:
	web_flags = str(JavaScriptBridge.eval("location.search", true))
	print("WEBDIAG flags=", web_flags)
	if web_flags.contains("noadj"):
		env.adjustment_enabled = false
	if web_flags.contains("notone"):
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	if web_flags.contains("nofog"):
		env.fog_enabled = false
	if web_flags.contains("nosky"):
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.5, 0.6, 0.8)
		env.sky = null
	if web_flags.contains("norad"):
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	if web_flags.contains("noshadow"):
		sun.shadow_enabled = false
	if web_flags.contains("nomap") and mm_vp != null:
		mm_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var hm := web_flags.find("hide=")
	if hm >= 0:
		var spec := web_flags.substr(hm + 5).split("&")[0].split("-")
		var lo := int(spec[0])
		var hi := int(spec[1]) if spec.size() > 1 else lo
		var kids := get_children()
		for i in kids.size():
			if i >= lo and i <= hi and kids[i] != player and kids[i] is Node3D:
				(kids[i] as Node3D).visible = false
		print("WEBDIAG hid ", lo, "-", hi, " of ", kids.size())
	var hc := web_flags.find("hidecls=")
	if hc >= 0:
		for cls in web_flags.substr(hc + 8).split("&")[0].split(","):
			var found := find_children("*", cls, true, false)
			for n in found:
				(n as Node3D).visible = false
			print("WEBDIAG hid class ", cls, " x", found.size())
	var hmi := web_flags.find("hidemi=")
	if hmi >= 0:
		var sp := web_flags.substr(hmi + 7).split("&")[0].split("-")
		var all_mi := find_children("*", "MeshInstance3D", true, false)
		for i in all_mi.size():
			if i >= int(sp[0]) and i <= int(sp[1]):
				(all_mi[i] as Node3D).visible = false
	var hmi2 := web_flags.find("hidemj=")
	if hmi2 >= 0:
		var sp2 := web_flags.substr(hmi2 + 7).split("&")[0].split("-")
		var all_mj := find_children("*", "MeshInstance3D", true, false)
		for i in all_mj.size():
			if i >= int(sp2[0]) and i <= int(sp2[1]):
				(all_mj[i] as Node3D).visible = false
	var smi := web_flags.find("showmi=")
	if smi >= 0:
		var k := int(web_flags.substr(smi + 7).split("&")[0])
		var all2 := find_children("*", "MeshInstance3D", true, false)
		var mi2 := all2[k] as MeshInstance3D
		var mat: Material = mi2.material_override if mi2.material_override else (mi2.mesh.surface_get_material(0) if mi2.mesh and mi2.mesh.get_surface_count() > 0 else null)
		print("WEBDIAG mesh ", k, " ", mi2.get_path(), " mesh=", mi2.mesh, " mat=", mat, " shader=", (mat as ShaderMaterial).shader.resource_path if mat is ShaderMaterial else "", " tex=", (mat as StandardMaterial3D).albedo_texture if mat is StandardMaterial3D else "")
	var mf := web_flags.find("matfix=")
	if mf >= 0:
		var fix := web_flags.substr(mf + 7).split("&")[0]
		var seen := {}
		var n_fixed := 0
		for gi in find_children("*", "GeometryInstance3D", true, false):
			var mats: Array = []
			if (gi as GeometryInstance3D).material_override:
				mats.append((gi as GeometryInstance3D).material_override)
			if gi is MeshInstance3D and (gi as MeshInstance3D).mesh:
				for si in (gi as MeshInstance3D).mesh.get_surface_count():
					var sm = (gi as MeshInstance3D).get_active_material(si)
					if sm:
						mats.append(sm)
			for m in mats:
				if not (m is StandardMaterial3D) or seen.has(m):
					continue
				seen[m] = true
				var stm := m as StandardMaterial3D
				if fix == "nowt" and stm.uv1_world_triplanar:
					stm.uv1_world_triplanar = false
					n_fixed += 1
				elif fix == "notri" and stm.uv1_triplanar:
					stm.uv1_triplanar = false
					n_fixed += 1
				elif fix == "nomip" and stm.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS:
					stm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
					n_fixed += 1
				elif fix == "notex" and stm.albedo_texture:
					stm.albedo_texture = null
					n_fixed += 1
		print("WEBDIAG matfix ", fix, " changed ", n_fixed)
	if web_flags.contains("list"):
		var kids2 := get_children()
		var line := ""
		for i in kids2.size():
			line += "%d:%s(%s) " % [i, kids2[i].name, kids2[i].get_class()]
		print("WEBDIAG children ", line)
	if web_flags.contains("autostart"):
		MainMenu.skip_next = true
	if web_flags.contains("fps"):
		var tick := Timer.new()
		tick.wait_time = 2.0
		tick.process_mode = Node.PROCESS_MODE_ALWAYS
		tick.timeout.connect(func() -> void:
			print("WEBDIAG fps=", Engine.get_frames_per_second(), " draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " t=", Time.get_ticks_msec()))
		add_child(tick)
		tick.start()
	if web_flags.contains("noenv"):
		for we in find_children("*", "WorldEnvironment", true, false):
			we.queue_free()
	if web_flags.contains("simplecam"):
		get_tree().create_timer(1.5, true).timeout.connect(func() -> void:
			var c := Camera3D.new()
			add_child(c)
			c.global_position = Vector3(0, cabin_y + 12.0, 30.0)
			c.look_at(Vector3(0, cabin_y, 0))
			c.current = true
			print("WEBDIAG simplecam on"))
	if web_flags.contains("probe"):
		get_tree().create_timer(1.0, true).timeout.connect(func() -> void:
			var cam := get_viewport().get_camera_3d()
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			mi.mesh = bm
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1, 0, 0)
			mi.material_override = m
			mi.position = Vector3(0, 0, -4)
			cam.add_child(mi)
			print("WEBDIAG probe added to ", cam.get_path(), " near=", cam.near, " far=", cam.far, " cull=", cam.cull_mask))

## Web build only: what the renderer is doing, printed to the browser console.
func _web_diag() -> void:
	var cam := get_viewport().get_camera_3d()
	print("WEBDIAG cam=", cam.get_path() if cam else "none", " campos=", cam.global_position if cam else Vector3.ZERO, " player=", player.global_position, " cabin_y=", cabin_y)
	print("WEBDIAG draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " objects=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME), " prims=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " vram=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576)
	print("WEBDIAG meshes=", find_children("*", "MeshInstance3D", true, false).size(), " terrain_n=", terrain_n, " ground=", ground_at(0, 20))

## The title screen over the frozen world (not in tests: TIMBERLINE_FRESH starts straight in).
func _show_main_menu() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	main_menu = MainMenu.new()
	main_menu.show_over(self)
	layer.add_child(main_menu)
	menu_open = true
	player.locked = true
	hud.hidden_ui = true
	hud.visible = false                                       ## the HUD's own process is frozen with the world: hide it outright

## Leaves the title screen: the player's own eyes, the HUD, and the world running.
func start_play() -> void:
	get_tree().paused = false
	player.cam.current = true
	hud.hidden_ui = false
	hud.visible = true
	menu_open = false
	player.locked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	main_menu = null
	if intro_pending:
		_play_intro()

# ---- terrain ---------------------------------------------------------------------------------------------------

func _dist_poly(p: Vector2, pts: Array[Vector2]) -> float:
	var best := 1e9
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best

## (distance to the nearest road, x and z of that nearest point).
func _road_probe(p: Vector2) -> Vector3:
	var best := Vector3(1e9, 0.0, 0.0)
	for pts: Array[Vector2] in [ROAD, loop_world, SOUTH]:
		for i in pts.size() - 1:
			var a := pts[i]
			var ab := pts[i + 1] - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			var q := a + ab * t
			var d := p.distance_to(q)
			if d < best.x:
				best = Vector3(d, q.x, q.y)
	return best

func road_distance(p: Vector2) -> float:
	return _road_probe(p).x

func in_town(p: Vector2, margin: float = 0.0) -> bool:
	return absf(p.x - TOWN.x) < TOWN_HALF.x + margin and absf(p.y - TOWN.y) < TOWN_HALF.y + margin

## The big shape of the land: the mountain behind the cabin, the long slope down, the flat valley with the town. Flat inside the town.
func _base_h(x: float, z: float) -> float:
	var base := H_TOP * (1.0 - smoothstep(24.0, 200.0, z)) + 70.0 * (1.0 - smoothstep(-170.0, -40.0, z))
	var d := Vector2(maxf(absf(x - TOWN.x) - TOWN_HALF.x, 0.0), maxf(absf(z - TOWN.y) - TOWN_HALF.y, 0.0)).length()
	return base * smoothstep(0.0, 40.0, d)

## The terrain height: the hills, valley, roads and world edge (_height_raw), then the river, the lake, the waterfall hill and the south tunnel cut (Waterways.shape).
func height_at(x: float, z: float) -> float:
	return Waterways.shape(x, z, _height_raw(x, z), true)

## The hillside as it was before the tunnel was cut into it (drawn back over the tunnel's roof).
func height_at_uncut(x: float, z: float) -> float:
	return Waterways.shape(x, z, _height_raw(x, z), false)

func _height_raw(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var b := smoothstep(PLATEAU, PLATEAU + 26.0, p.length())
	var d := Vector2(maxf(absf(x - TOWN.x) - TOWN_HALF.x, 0.0), maxf(absf(z - TOWN.y) - TOWN_HALF.y, 0.0)).length()
	var bt := smoothstep(0.0, 40.0, d)
	var probe := _road_probe(p)
	var br := smoothstep(4.0, 24.0, probe.x)
	var amp := b * bt * br
	var h := _base_h(x, z) + noise.get_noise_2d(x, z) * 16.0 * amp + amp * 2.0
	## the road bed is cut into the hillside: level across, following the slope along its line
	h = lerpf(h, _base_h(probe.y, probe.z), 1.0 - smoothstep(5.0, 18.0, probe.x))
	var far := smoothstep(WORLD * 0.5 - 68.0, WORLD * 0.5 - 8.0, maxf(absf(x), absf(z)))
	h += far * far * 75.0 * (0.6 + 0.4 * noise2.get_noise_2d(x + 100.0, z))
	return h

## The height of the terrain MESH at (x, z), triangle by triangle exactly as it is drawn and collided. Props are placed with this, so nothing floats or sinks
## (height_at is the smooth formula the mesh was sampled from; on a coarse grid next to a road cut they differ).
func ground_at(x: float, z: float) -> float:
	var half := WORLD * 0.5
	var fx := (x + half) / STEP
	var fz := (z + half) / STEP
	var ix := clampi(int(floor(fx)), 0, terrain_n - 2)
	var iz := clampi(int(floor(fz)), 0, terrain_n - 2)
	var u := clampf(fx - ix, 0.0, 1.0)
	var v := clampf(fz - iz, 0.0, 1.0)
	var n := terrain_n
	var h00 := terrain_h[iz * n + ix]
	var h10 := terrain_h[iz * n + ix + 1]
	var h01 := terrain_h[(iz + 1) * n + ix]
	var h11 := terrain_h[(iz + 1) * n + ix + 1]
	if u + v <= 1.0:
		return h00 + (h10 - h00) * u + (h01 - h00) * v
	return h11 + (h01 - h11) * (1.0 - u) + (h10 - h11) * (1.0 - v)

## Is a tree standing within r metres of p? (for animals keeping clear of trunks)
func tree_near(p: Vector2, r: float) -> bool:
	var gx := int(floor(p.x / 50.0))
	var gz := int(floor(p.y / 50.0))
	var r2 := r * r
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var lst = tree_grid.get(Vector2i(gx + dx, gz + dz))
			if lst == null:
				continue
			for i: int in lst:
				if tree_alive[i] == 1:
					var t := tree_pos[i]
					var ddx := t.x - p.x
					var ddz := t.z - p.y
					if ddx * ddx + ddz * ddz < r2:
						return true
	return false

func _build_terrain() -> void:
	var n := int(WORLD / STEP) + 1
	var half := WORLD * 0.5
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for iz in n:
		for ix in n:
			hs[iz * n + ix] = height_at(-half + ix * STEP, -half + iz * STEP)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	terrain_h = hs
	terrain_n = n
	var snow := Color(0.58, 0.59, 0.62)                      ## the pixel snow texture (mean ~0.77) carries the variation, so the surface lands near 0.63, not paper white; the vertices only say rock or snow
	var rock := Color(0.36, 0.34, 0.33)
	var nrm: Array[Vector3] = []
	var col: Array[Color] = []
	nrm.resize(n * n)
	col.resize(n * n)
	for iz in n:
		for ix in n:
			var hl := hs[iz * n + maxi(ix - 1, 0)]
			var hr := hs[iz * n + mini(ix + 1, n - 1)]
			var hd := hs[maxi(iz - 1, 0) * n + ix]
			var hu := hs[mini(iz + 1, n - 1) * n + ix]
			var nv := Vector3(hl - hr, 2.0 * STEP, hd - hu).normalized()
			nrm[iz * n + ix] = nv
			col[iz * n + ix] = rock.lerp(snow, smoothstep(0.58, 0.82, nv.y))
	for iz in n - 1:
		for ix in n - 1:
			var i00 := iz * n + ix
			var i10 := i00 + 1
			var i01 := i00 + n
			var i11 := i01 + 1
			for tri: Array in [[i00, i10, i01], [i10, i11, i01]]:
				for idx: int in tri:
					var gx := idx % n
					var gz := idx / n
					st.set_normal(nrm[idx])
					st.set_color(col[idx])
					st.add_vertex(Vector3(-half + gx * STEP, hs[idx], -half + gz * STEP))
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0                                        ## matte: snow does not shine
	m.metallic = 0.0
	m.metallic_specular = 0.0
	var snow_tex := load("res://assets/textures/T_snow_pixel.png") as Texture2D
	if snow_tex != null:
		m.albedo_texture = snow_tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.09, 0.09, 0.09)            ## 128 pixels over about 11 m: chunky pixels, about 9 cm each: clearly readable at walking distance
	mi.material_override = m
	if snow_tex != null:                                       ## fresh snow: faint pixels, soft swells, glints
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/snow_ground.gdshader")
		sm.set_shader_parameter("tex", snow_tex)
		mi.material_override = sm
	terrain_mat = mi.material_override
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)

func _road_strip(pts: Array[Vector2], w: float, mat: StandardMaterial3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var left: Array[Vector3] = []
	var right: Array[Vector3] = []
	var samples: Array[Vector2] = []
	for i in pts.size() - 1:
		var seg := pts[i + 1] - pts[i]
		var cnt := maxi(1, int(seg.length() / 3.0))
		for k in cnt:
			samples.append(pts[i] + seg * (float(k) / float(cnt)))
	samples.append(pts[pts.size() - 1])
	var en := FastNoiseLite.new()
	en.seed = 57
	en.frequency = 0.23
	for i in samples.size():
		var prev := samples[maxi(i - 1, 0)]
		var next := samples[mini(i + 1, samples.size() - 1)]
		var dir := (next - prev).normalized()
		var perp := Vector2(-dir.y, dir.x)
		var c := samples[i]
		var l := c + perp * (w * (0.9 + 0.1 * en.get_noise_2d(c.x, c.y)))          ## the road's edge wanders a little on each side
		var r := c - perp * (w * (0.9 + 0.1 * en.get_noise_2d(c.x + 311.0, c.y)))
		left.append(Vector3(l.x, ground_at(l.x, l.y) + 0.12, l.y))
		right.append(Vector3(r.x, ground_at(r.x, r.y) + 0.12, r.y))
	st.set_normal(Vector3.UP)
	for i in left.size() - 1:
		if Waterways.water_distance(samples[i]) < 2.0 and Waterways.water_distance(samples[i + 1]) < 2.0:
			continue                                         ## the bridge carries the road over the river; the strip would dive into the water
		for v: Vector3 in [left[i], right[i], left[i + 1], right[i], right[i + 1], left[i + 1]]:
			st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)

func _build_roads() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.93, 0.92)
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var road_tex := load("res://assets/textures/T_road_pixel.png") as Texture2D        ## compacted, trodden snow in the same pixel style as the ground
	if road_tex != null:
		mat.albedo_texture = road_tex
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3(0.12, 0.12, 0.12)
	_road_strip(ROAD, 3.4, mat)
	_road_strip(loop_world, 4.2, mat)
	_road_strip(SOUTH, 3.4, mat)
	for spec: Array in [[ROAD, 3.4], [loop_world, 4.2], [SOUTH, 3.4]]:
		_road_snow(spec[0], float(spec[1]))

## A thin skin of snow on the tarmac: heavy at the edges and the crown, patchy between, and two worn bands where wheels have run. Transparent, a hair above the road.
func _road_snow(pts: Array[Vector2], w: float) -> void:
	var gn := FastNoiseLite.new()
	gn.seed = 33
	gn.frequency = 0.11
	var samples: Array[Vector2] = []
	for i in pts.size() - 1:
		var seg := pts[i + 1] - pts[i]
		var cnt := maxi(1, int(seg.length() / 3.0))
		for k in cnt:
			samples.append(pts[i] + seg * (float(k) / float(cnt)))
	samples.append(pts[pts.size() - 1])
	var offs := [-1.3, -1.0, -0.62, 0.0, 0.62, 1.0, 1.3]    ## across the road, as a fraction of its half width (the outer lines are the snowbank beyond the edge, fading to nothing)
	var base := [0.0, 0.9, 0.12, 0.5, 0.12, 0.9, 0.0]      ## how much snow each line carries
	var rows: Array = []
	for i in samples.size():
		var prev := samples[maxi(i - 1, 0)]
		var next := samples[mini(i + 1, samples.size() - 1)]
		var dir := (next - prev).normalized()
		var perp := Vector2(-dir.y, dir.x)
		var row: Array = []
		for j in offs.size():
			var reach := 1.0 + (0.14 * gn.get_noise_2d(samples[i].x * 2.0 + 90.0, samples[i].y * 2.0) if absf(float(offs[j])) > 0.9 else 0.0)       ## irregular snowy edges
			var q := samples[i] + perp * (w * float(offs[j]) * reach)
			var patch := 0.55 + 0.45 * gn.get_noise_2d(q.x, q.y) * 2.0
			var a_ := clampf(float(base[j]) * clampf(patch, 0.25, 1.0), 0.0, 0.95)
			row.append([Vector3(q.x, ground_at(q.x, q.y) + 0.145, q.y), a_])
		rows.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in rows.size() - 1:
		if Waterways.water_distance(samples[i]) < 2.0 and Waterways.water_distance(samples[i + 1]) < 2.0:
			continue
		for j in offs.size() - 1:
			var p00: Array = rows[i][j]
			var p01: Array = rows[i][j + 1]
			var p10: Array = rows[i + 1][j]
			var p11: Array = rows[i + 1][j + 1]
			for v: Array in [p00, p01, p10, p01, p11, p10]:
				st.set_color(Color(0.62, 0.63, 0.66, float(v[1])))
				st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.set_meta("road_snow", true)
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 1.0
	m.metallic_specular = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rs_tex := load("res://assets/textures/T_snow_pixel.png") as Texture2D          ## the very same snow as the terrain, so the bank blends into it
	if rs_tex != null:
		m.albedo_texture = rs_tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(0.09, 0.09, 0.09)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

# ---- sky and light -----------------------------------------------------------------------------------------------

func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR      ## a violet-blue fill: shadows on the snow come out blue, the sun side stays warm
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.fog_enabled = true
	env.fog_density = 0.0007                 ## almost no haze close by in clear weather (the weather raises it); distant forests soften through it
	env.fog_sky_affect = 0.1
	env.glow_enabled = false                 ## glow only bloomed the snow: off, so daylight is calibrated on its own
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 0.94
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 75.0
	sun.shadow_blur = 2.6                   ## softer penumbra (a filter setting: no extra shadow cascades or maps)
	sun.shadow_opacity = 0.62              ## shade keeps some of the sky fill instead of a hard black cut-out
	sun.shadow_bias = 0.08
	sun.shadow_normal_bias = 1.6
	add_child(sun)
	_update_sky()

func _update_sky() -> void:
	var d := s.daylight()
	var t := s.time_of_day()
	var dusk := maxf(1.0 - clampf(absf(t - s.sunrise()) / 80.0, 0.0, 1.0), 1.0 - clampf(absf(t - s.sunset()) / 80.0, 0.0, 1.0))
	var day_top := Color(0.4, 0.55, 0.78)          ## a pale, high winter sky
	var day_hor := Color(0.86, 0.85, 0.89)
	var night_top := Color(0.015, 0.025, 0.06)
	var night_hor := Color(0.04, 0.06, 0.12)
	var k := clampf(d * 2.0, 0.0, 1.0)
	var top := night_top.lerp(day_top, k)
	var hor := night_hor.lerp(day_hor, k).lerp(Color(0.95, 0.6, 0.42), dusk * 0.5)
	top = top.lerp(Color(0.5, 0.52, 0.56) * (0.25 + 0.75 * k), storm * 0.7)
	hor = hor.lerp(Color(0.62, 0.64, 0.68) * (0.2 + 0.8 * k), storm * 0.85)
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor
	sky_mat.ground_bottom_color = top.darkened(0.4)
	sky_mat.sun_angle_max = 22.0
	sky_mat.sun_curve = 0.08                                ## a wide, soft glow round the sun
	env.fog_light_color = hor.lerp(Color(0.42, 0.5, 0.6), 0.6 * (1.0 - storm) * k)      ## muted blue-grey haze, not a bright white-blue veil
	var amb := Color(0.21, 0.26, 0.4).lerp(Color(0.72, 0.78, 0.86), k)           ## a soft cool grey-blue sky fill: shadows are shade, not blue paint
	amb = amb.lerp(Color(0.64, 0.66, 0.7), storm * 0.7)
	env.ambient_light_color = amb
	env.ambient_light_energy = lerpf(0.6, 0.54, k)
	var far_haze := env.fog_light_color.lerp(Color(0.4, 0.48, 0.58), 0.5)
	for fm in tree_far_mats:
		if fm is ShaderMaterial:
			(fm as ShaderMaterial).set_shader_parameter("haze_color", far_haze)
			(fm as ShaderMaterial).set_shader_parameter("haze_mix", 0.5 * (1.0 - 0.6 * storm))
	if mountains != null:
		Mountains.apply_light(mountains, hor, top, storm)
	if bunker != null and bunker.inside:
		env.ambient_light_energy = 0.1
	sun.light_energy = lerpf(0.3, 0.9, clampf(d * 1.6, 0.0, 1.0))      ## the 0.3 at night is the moon * (1.0 - 0.65 * storm)
	sun.light_color = Color(0.5, 0.6, 1.0).lerp(Color(1.0, 0.74, 0.5).lerp(Color(1.0, 0.92, 0.8), clampf(d * 1.5, 0.0, 1.0)), clampf(d * 3.0, 0.0, 1.0))
	sun.rotation_degrees.x = -(6.0 + 26.0 * d) if d > 0.0 else -35.0
	sun.rotation_degrees.y = 35.0 if d > 0.0 else 215.0

# ---- the cabin and its yard -----------------------------------------------------------------------------------------

func _build_cabin() -> void:
	cabin_root = Node3D.new()
	cabin_root.name = "Cabin"
	cabin_root.position = Vector3(0, cabin_y, 0)
	add_child(cabin_root)
	var r := cabin_root
	var cx := CABIN_HALF.x
	var cz := CABIN_HALF.y
	Kit.box(r, Vector3(0, 0.05, 0), Vector3(cx * 2 + 0.6, 0.1, cz * 2 + 0.6), Color(0.3, 0.2, 0.12), true, false)      ## the solid floor (the planks are kit slabs)
	var brick := Node3D.new()                                ## the old brick chimney: its own group, so the lodge can replace it with the stone one
	brick.name = "BrickChimney"
	brick.set_meta("no_batch", true)
	brick.add_to_group("brick_chimney")
	r.add_child(brick)
	var wins := Node3D.new()                                 ## the boarded windows: they come off when the glazed windows are installed
	wins.name = "WindowBoards"
	wins.set_meta("no_batch", true)
	wins.add_to_group("window_boards")
	r.add_child(wins)
	var fl_worn := Node3D.new()                              ## the bare cabin's old floor; the finished floor replaces it with the wall insulation
	fl_worn.name = "FloorWorn"
	fl_worn.set_meta("no_batch", true)
	fl_worn.add_to_group("floor_worn")
	r.add_child(fl_worn)
	for fx: float in [-1.5, 1.5]:
		for fz: float in [-1.25, 1.25]:
			HouseKit.place(fl_worn, "floor_worn", Vector3(fx, 0.0, fz), 0.0, Vector3(3.1, 0.1, 2.6))
	# the walls are kit panels: a door wall in front, a window wall on each side (front half), plain log panels elsewhere (the chinked ones replace them with the sealing project)
	var plain := Node3D.new()
	plain.name = "WallsPlain"
	plain.set_meta("no_batch", true)
	plain.add_to_group("walls_plain")
	r.add_child(plain)
	var chinked := Node3D.new()
	chinked.name = "WallsChinked"
	chinked.set_meta("no_batch", true)
	chinked.visible = false
	chinked.add_to_group("walls_chinked")
	r.add_child(chinked)
	var sw: Array = CABIN_LAYOUT["side_window"]
	var fw: Array = CABIN_LAYOUT["front_window"]
	var door_wall := HouseKit.place(r, "wall_door", Vector3(0, -0.12, cz), 0.0, Vector3(cx * 2 + 0.5, CABIN_H + 0.12, 0.4))
	for wx: float in [-WIN_FRONT_X, WIN_FRONT_X]:
		HouseKit.cut_opening(door_wall, r, 0, wx - float(fw[0]) * 0.5, wx + float(fw[0]) * 0.5, fw[1], fw[2])
	for bx: float in [-1.6, 1.6]:
		HouseKit.place(plain, "wall_plain", Vector3(bx, -0.12, -cz), PI, Vector3(3.3, CABIN_H + 0.12, 0.4))
		HouseKit.place(chinked, "wall_chinked", Vector3(bx, -0.12, -cz), PI, Vector3(3.3, CABIN_H + 0.12, 0.4))
	for sx: float in [-1.0, 1.0]:
		var side_wall := HouseKit.place(r, "wall_shop", Vector3(sx * cx, -0.12, WIN_SIDE_Z), sx * PI * 0.5, Vector3(2.5, CABIN_H + 0.12, 0.4))
		HouseKit.cut_opening(side_wall, r, 2, WIN_SIDE_Z - float(sw[0]) * 0.5, WIN_SIDE_Z + float(sw[0]) * 0.5, sw[1], sw[2])
		HouseKit.place(plain, "wall_plain", Vector3(sx * cx, -0.12, -1.25), sx * PI * 0.5, Vector3(2.55, CABIN_H + 0.12, 0.4))
		HouseKit.place(chinked, "wall_chinked", Vector3(sx * cx, -0.12, -1.25), sx * PI * 0.5, Vector3(2.55, CABIN_H + 0.12, 0.4))
		HouseKit.place(wins, "window_boarded", Vector3(sx * (cx + 0.08), 0.8, WIN_SIDE_Z), sx * PI * 0.5, Vector3(1.45, 1.1, 0.3))
		HouseKit.place(wins, "window_boarded", Vector3(sx * WIN_FRONT_X, 0.8, cz + 0.12), 0.0, Vector3(1.15, 1.0, 0.25))      ## the front windows are mounted on the door wall's logs
	# the inside of the walls: half-round logs, with frames round the door and the four windows (the kit panels are modelled from outside only)
	var side_ops: Array = [[WIN_SIDE_Z, sw[0], sw[1], sw[2]]]
	var lining := HouseKit.lining(r, [[Vector3(0, 0, -cz), true, cx * 2.0 - 0.42, Vector3(0, 0, 1), []],
		[Vector3(-cx, 0, 0), false, cz * 2.0 - 0.42, Vector3(1, 0, 0), side_ops],
		[Vector3(cx, 0, 0), false, cz * 2.0 - 0.42, Vector3(-1, 0, 0), side_ops],
		[Vector3(0, 0, cz), true, cx * 2.0 - 0.42, Vector3(0, 0, -1), [[0.0, 1.3, 0.0, 2.05], [-WIN_FRONT_X, fw[0], fw[1], fw[2]], [WIN_FRONT_X, fw[0], fw[1], fw[2]]]]], CABIN_H, "log", Vector2(cx * 2.0 + 0.1, cz * 2.0 + 0.1))      ## with a plank ceiling: it closes the joins to the roof
	var lm := lining.material_override as StandardMaterial3D
	if lm.albedo_texture != null:
		lm.albedo_texture = Kit.soften(lm.albedo_texture, 0.45, 1.12)            ## quieter dark bands between the logs
	for slab in fl_worn.find_children("*", "MeshInstance3D", true, false):
		Kit.soften_mesh(slab, 0.45, 1.25)                                        ## the old boards, without the black blotches
	# collision: boxes behind the panels (the door gap stays open)
	Kit.box(r, Vector3(0, CABIN_H * 0.5, -cz), Vector3(cx * 2 + 0.4, CABIN_H, 0.35), Color.WHITE, true, false)
	Kit.box(r, Vector3(-cx, CABIN_H * 0.5, 0), Vector3(0.35, CABIN_H, cz * 2 + 0.4), Color.WHITE, true, false)
	Kit.box(r, Vector3(cx, CABIN_H * 0.5, 0), Vector3(0.35, CABIN_H, cz * 2 + 0.4), Color.WHITE, true, false)
	Kit.box(r, Vector3(-(0.65 + (cx - 0.65) * 0.5), CABIN_H * 0.5, cz), Vector3(cx - 0.65 + 0.2, CABIN_H, 0.35), Color.WHITE, true, false)
	Kit.box(r, Vector3(0.65 + (cx - 0.65) * 0.5, CABIN_H * 0.5, cz), Vector3(cx - 0.65 + 0.2, CABIN_H, 0.35), Color.WHITE, true, false)
	# the roof: two kit roof sections along the ridge, and plank-clad gable ends
	for rx: float in [-1.65, 1.65]:
		HouseKit.place(r, "roof_section", Vector3(rx, CABIN_H - 0.4, 0.0), PI * 0.5, Vector3(cz * 2 + 1.0, 2.1, 3.4))
	for gs: float in [-1.0, 1.0]:
		var ge := Kit.gable(r, CABIN_H - 0.4, 0.0, cz + 0.42, 2.1, Color(0.8, 0.7, 0.58))
		ge.position = Vector3(gs * (cx + 0.02), CABIN_H - 0.4, 0.0)
		ge.rotation.y = gs * PI * 0.5
		var gmat := Kit._tex_mat("res://assets/textures/T_log_weathered_pixel.png", Color(0.9, 0.8, 0.7), 0.7)
		gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ge.material_override = gmat
	var stove_at: Vector3 = CABIN_LAYOUT["stove"]
	HouseKit.place(brick, "chimney_brick", Vector3(stove_at.x, CABIN_H, stove_at.z), 0.0, Vector3(0.8, 1.95, 0.8))      ## the brick stack stands on the ceiling, out of the room
	Kit.cyl(r, Vector3(stove_at.x, CABIN_H - 0.05, stove_at.z), 0.2, 0.06, Color(0.24, 0.22, 0.22), Vector3.ZERO, -1.0, 12).set_meta("no_batch", true)      ## the collar round the pipe
	Kit.cyl(r, Vector3(stove_at.x, 1.2 + (CABIN_H - 1.2) * 0.5, stove_at.z), 0.09, CABIN_H - 1.2, Color(0.16, 0.13, 0.15), Vector3.ZERO, -1.0, 10).set_meta("no_batch", true)      ## the stovepipe from the stove up to it
	smoke = CPUParticles3D.new()
	smoke.position = Vector3(-2.2, CABIN_H + 2.3, -1.7)
	smoke.amount = 40
	smoke.lifetime = 5.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.15
	smoke.direction = Vector3(0.2, 1, 0.1)
	smoke.spread = 12.0
	smoke.initial_velocity_min = 0.8
	smoke.initial_velocity_max = 1.3
	smoke.gravity = Vector3(0.3, 0.2, 0)
	smoke.scale_amount_min = 0.5
	smoke.scale_amount_max = 1.4
	var sq := SphereMesh.new()
	sq.radius = 0.3
	sq.height = 0.6
	sq.radial_segments = 8
	sq.rings = 4
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.7, 0.7, 0.72, 0.35)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sq.material = sm
	smoke.mesh = sq
	smoke.emitting = false
	r.add_child(smoke)
	sparks = CPUParticles3D.new()
	sparks.position = Vector3(-2.2, CABIN_H + 2.3, -1.7)
	sparks.amount = 14
	sparks.lifetime = 1.7
	sparks.direction = Vector3(0.15, 1, 0.05)
	sparks.spread = 14.0
	sparks.initial_velocity_min = 1.4
	sparks.initial_velocity_max = 2.6
	sparks.gravity = Vector3(0.2, 0.1, 0)
	var spq := QuadMesh.new()
	spq.size = Vector2(0.04, 0.04)
	var spm := StandardMaterial3D.new()
	spm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spm.albedo_color = Color(1.0, 0.55, 0.15, 1.0)
	spm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	spq.material = spm
	sparks.mesh = spq
	sparks.emitting = false
	sparks.layers = 2
	r.add_child(sparks)
	var hang: Vector3 = CABIN_LAYOUT["lantern"]                ## the one light indoors besides the stove: a lantern you can see
	HouseKit.place(r, "lantern", hang, 0.0, Vector3(0.3, 0, 0))
	Kit.cyl(r, Vector3(hang.x, (hang.y + 0.29 + CABIN_H) * 0.5, hang.z), 0.012, CABIN_H - hang.y - 0.29, Color(0.12, 0.1, 0.1), Vector3.ZERO, -1.0, 6)
	var lamp := OmniLight3D.new()
	lamp.position = hang + Vector3(0, -0.08, 0)
	lamp.light_color = Color(1.0, 0.82, 0.6)
	lamp.light_energy = 0.9
	lamp.omni_range = 5.0
	r.add_child(lamp)
	var stove_model := ResourceLoader.exists("res://assets/furniture/FURN_stove.glb")
	furnace = Kit.box(r, stove_at, Vector3(0.8, 0.9, 0.8), Color(0.16, 0.16, 0.18), true, not stove_model)
	furnace.add_to_group("furnace")
	if stove_model:
		# the Meshy cast-iron stove with its firewood rack and kettle (the box above stays as its collider)
		var sm_ := Kit.model(furnace, "res://assets/furniture/FURN_stove.glb", Vector3(STOVE_OFFSET.x, STOVE_OFFSET.y, STOVE_OFFSET.z), STOVE_YAW, STOVE_SCALE)
		if sm_ != null:
			var low_ := 1e9
			for mi2 in sm_.find_children("*", "MeshInstance3D", true, false):
				low_ = minf(low_, ((mi2 as MeshInstance3D).get_aabb()).position.y)
			sm_.position.y = (0.1 - furnace.position.y) - low_ * STOVE_SCALE
		if sm_ != null:
			for mi_ in sm_.find_children("*", "MeshInstance3D", true, false):
				(mi_ as MeshInstance3D).set_meta("no_batch", true)
	var glow := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.4, 0.24, 0.02) if stove_model else Vector3(0.5, 0.35, 0.05)
	glow.mesh = gm
	glow.position = Vector3(0.0, 0.075, 0.325) if stove_model else Vector3(0.0, -0.05, 0.4)
	furnace_mat = StandardMaterial3D.new()
	furnace_mat.albedo_color = Color(0.1, 0.05, 0.03)
	furnace_mat.emission_enabled = true
	furnace_mat.emission = Color(1.0, 0.36, 0.06)
	furnace_mat.emission_energy_multiplier = 0.0
	glow.material_override = furnace_mat
	furnace.add_child(glow)
	furnace_light = OmniLight3D.new()
	furnace_light.position = Vector3(0, 0.6, 0.6)
	furnace_light.light_color = Color(1.0, 0.6, 0.3)
	furnace_light.omni_range = 4.5
	furnace_light.light_energy = 0.0
	furnace.add_child(furnace_light)
	var bed_model := ResourceLoader.exists("res://assets/furniture/FURN_bed.glb")
	bed = Kit.box(r, CABIN_LAYOUT["bed"], Vector3(1.0, 0.5, 2.0), Color(0.55, 0.25, 0.22), true, not bed_model)
	bed.add_to_group("bed")
	if bed_model:
		Kit.model_on(bed, "res://assets/furniture/FURN_bed.glb", Vector2(0.0, 0.0), 0.1 - bed.position.y, BED_YAW, BED_SCALE)
	var crate_at: Vector3 = CABIN_LAYOUT["crate"]
	var crate_w: float = CABIN_LAYOUT["crate_width"]
	food = Kit.box(r, crate_at + Vector3(0, 0.3, 0), Vector3(crate_w, 0.5, crate_w), Color.WHITE, true, false)
	food.add_to_group("food")
	HouseKit.place(r, "barrel_crate", crate_at + Vector3(0, 0.1, 0), 0.0, Vector3(crate_w, 0, 0))
	var table_at: Vector3 = CABIN_LAYOUT["table"]
	var table_h: float = CABIN_LAYOUT["table_height"]
	HouseKit.place(r, "workbench", table_at, 0.0, Vector3(0, table_h, 0))
	Kit.box(r, table_at + Vector3(0, table_h * 0.5, 0), Vector3(0.78, table_h, 0.38), Color.WHITE, true, false)

## What makes the starting cabin look lived in (after the reference picture): a brick chimney with a snowy cap, icicles hanging from the front eave, framed windows with sills
## and a warm glow that spills onto the snow, a lantern by the door, door trim, two steps up to it and firewood stacked against the wall. Purely visual (no collision).
func _build_cabin_details() -> void:
	var r := cabin_root
	var cz := CABIN_HALF.y
	# the two front windows: a snowy sill each, and warm light falling out onto the snow
	var frame := Color(0.2, 0.13, 0.09)
	for wx0: float in [-WIN_FRONT_X, WIN_FRONT_X]:
		var spill := OmniLight3D.new()
		spill.position = Vector3(wx0, 1.3, cz + 1.4)
		spill.light_color = Color(1.0, 0.68, 0.38)
		spill.light_energy = 0.3
		spill.omni_range = 2.4
		spill.shadow_enabled = false
		r.add_child(spill)
	# the stone foundation, and the kit steps up to the door
	var cxh := CABIN_HALF.x
	Kit.plinth_ring(r, cxh, cz)
	var stp := HouseKit.place(r, "steps", Vector3(0, 0.0, cz + 0.95), 0.0, Vector3(1.9, 0.6, 1.5))
	if stp != null:
		stp.add_to_group("cabin_steps")
	# the kit lantern on its bracket beside the door
	var lx := 1.15
	HouseKit.place(r, "lantern", Vector3(lx, 1.7, cz + 0.28), 0.0, Vector3(0.45, 0.5, 0.5))
	var lan := OmniLight3D.new()
	lan.position = Vector3(lx, 1.9, cz + 0.7)
	lan.light_color = Color(1.0, 0.72, 0.4)
	lan.light_energy = 0.8
	lan.omni_range = 3.0
	lan.shadow_enabled = false
	r.add_child(lan)
	# firewood stacked against the west wall by the door: the Meshy woodshed with its snowy roof and chopping block
	if ResourceLoader.exists("res://assets/furniture/FURN_woodshed.glb"):
		var shed := Kit.model_on(r, "res://assets/furniture/FURN_woodshed.glb", Vector2(-4.0, 0.8), ground_at(-4.0, 0.8) - cabin_y - 0.03, -PI * 0.5, 2.0)
		Kit.box(r, Vector3(-4.0, 0.6, 0.8), Vector3(1.0, 1.2, 1.9), Color(0.4, 0.3, 0.2), true, false)
	else:
		HouseKit.place(r, "log_pile", Vector3(-3.75, 0, 1.15), 0.0, Vector3(2.3, 1.7, 1.4))
		Kit.box(r, Vector3(-3.75, 0, 1.15) + Vector3(0, 0.83, 0), Vector3(2.3, 1.7, 1.4), Color.WHITE, true, false).rotation.y = 0.0
	# the snow shovel stuck in the snow by the door
	if ResourceLoader.exists("res://assets/tools/TOOL_shovel.glb"):
		var sh_ := Kit.model(r, "res://assets/tools/TOOL_shovel.glb", Vector3(1.55, 0.55, cz + 0.55), 0.6, 1.1)
		if sh_ != null:
			sh_.rotation_degrees = Vector3(0.0, 35.0, 80.0)

## The fenced yard around the cabin: a driveway, a woodpile, stumps and logs from the chopped trees, trash, an old bicycle under the snow.
func _build_cabin_yard() -> void:
	var r := cabin_root
	Kit.fence_rect(r, Vector3(0, 0, 0), Vector2(26, 24), 1, 4.5, Color(0.4, 0.28, 0.17), true)
	var drive := Kit.box(r, Vector3(0, 0.075, 7.6), Vector3(4.6, 0.04, 9.6), Color(0.95, 0.93, 0.92), false)      ## compacted snow, the same texture as the roads
	var drive_tex := load("res://assets/textures/T_road_pixel.png") as Texture2D
	if drive_tex != null and drive.get_child_count() > 0:
		var dm := Kit.mat(Color(0.95, 0.93, 0.92), 1.0)
		dm.albedo_texture = drive_tex
		dm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		dm.uv1_triplanar = true
		dm.uv1_world_triplanar = true
		dm.uv1_scale = Vector3(0.12, 0.12, 0.12)
		dm.metallic_specular = 0.0
		(drive.get_child(0) as MeshInstance3D).material_override = dm
	# woodpile along the back fence and by the cabin wall
	HouseKit.place(r, "log_pile", Vector3(0, 0, -10.3), PI * 0.5, Vector3(9.0, 2.1, 3.6))
	Kit.box(r, Vector3(0, 0, -10.3) + Vector3(0, 1.05, 0), Vector3(9.0, 2.1, 3.6), Color.WHITE, true, false).rotation.y = PI * 0.5
	HouseKit.place(r, "log_pile", Vector3(-8.2, 0, -7.6), 0.0, Vector3(3.6, 1.7, 1.4))
	Kit.box(r, Vector3(-8.2, 0, -7.6) + Vector3(0, 0.83, 0), Vector3(3.6, 1.7, 1.4), Color.WHITE, true, false).rotation.y = 0.0
	HouseKit.place(r, "log_pile", Vector3(5.0, 0, -4.6), 0.0, Vector3(2.6, 1.2, 1.4))
	Kit.box(r, Vector3(5.0, 0, -4.6) + Vector3(0, 0.60, 0), Vector3(2.6, 1.2, 1.4), Color.WHITE, true, false).rotation.y = 0.0
	# stumps of trees already cut, a chopping block, logs on the ground
	for p in [Vector3(-8.5, 0, 0.5), Vector3(-9.8, 0, 6.0), Vector3(8.5, 0, -7.5), Vector3(10.2, 0, 2.5), Vector3(-4.5, 0, 9.0), Vector3(10.8, 0, -5.0)]:
		decor_piece(r, "tree:stump", p, p.x * 0.7, 1.0)
	decor_piece(r, "tree:stump", Vector3(-5.0, 0, 3.8), 0.0, 0.85)
	for p in [Vector3(-8.0, 0, 3.2), Vector3(-10.2, 0, 9.4), Vector3(-2.5, 0, 9.8)]:
		decor_piece(r, "tree:log", p, p.z * 0.8, 1.2)
	# trash, bins and the bicycle
	Kit.model(r, "res://assets/veil/Street_Props/SP_TrashBin_Public.glb", Vector3(10.2, 0, 9.4), 0.4)
	Kit.model(r, "res://assets/veil/Street_Props/SP_TrashBin_Public.glb", Vector3(11.4, 0, 8.4), 0.9)
	Kit.trash_bag(r, Vector3(9.4, 0, 10.4))
	Kit.trash_bag(r, Vector3(8.7, 0, 9.7))
	Kit.crate(r, Vector3(-10.8, 0, -4.6), 0.8, 0.2)
	Kit.barrel(r, Vector3(5.4, 0, 2.2))
	Kit.barrel(r, Vector3(6.2, 0, 1.4), Color(0.2, 0.2, 0.24))
	Kit.bicycle(r, Vector3(-11.3, 0, 8.0), 1.5)
	# snow drifted against the walls
	for p in [Vector3(-3.6, 0, 2.2), Vector3(3.6, 0, 3.0), Vector3(-3.6, 0, -2.8), Vector3(3.8, 0, -3.4), Vector3(0, 0, -3.5)]:
		Kit.snow_pile(r, p, 1.1, 0.6)
	# a yard light by the gate and a mailbox
	Kit.lamp_post(r, Vector3(-6.4, 0, 8.6), false)             ## moved to the west side of the gate: it stood in front of the truck in the first view
	Kit.box(r, Vector3(-3.2, 0.6, 12.6), Vector3(0.12, 1.2, 0.12), Color(0.3, 0.2, 0.12), false)
	Kit.box(r, Vector3(-3.2, 1.3, 12.6), Vector3(0.4, 0.3, 0.55), Color(0.2, 0.3, 0.45), false)
	Kit.box(r, Vector3(-3.2, 1.48, 12.6), Vector3(0.44, 0.07, 0.6), Color(0.6, 0.62, 0.66), false)
	_build_chopping_block(Vector3(-6.5, 0, 6.5))

## The old tree stump you split firewood on: set a log upright on it, then swing the axe.
func _build_chopping_block(pos: Vector3) -> void:
	block = StaticBody3D.new()
	block.position = pos
	block.add_to_group("block")
	cabin_root.add_child(block)
	var block_model := ResourceLoader.exists("res://assets/furniture/FURN_chopping_block.glb")
	if block_model:
		# the Meshy chopping block with its split pieces lying around it (about 0.55 m high), standing on the ground
		var bm_ := Kit.model_on(block, "res://assets/furniture/FURN_chopping_block.glb", Vector2(0.0, 0.0), 0.0, 0.6, 2.7)
		if bm_ != null:
			bm_.set_meta("no_batch", true)
			# the model is centred on all its parts (the split pieces too), not on the stump: shift it so the middle of the stump's top is exactly the block's centre
			var off := Basis(Vector3.UP, 0.6) * Vector3(0.0009, 0.0, -0.0612) * 2.7
			bm_.position.x = -off.x
			bm_.position.z = -off.z
	else:
		Kit.cyl(block, Vector3(0, 0.3, 0), 0.5, 0.6, Color(0.36, 0.25, 0.16), Vector3.ZERO, 0.45, 12)
		Kit.cyl(block, Vector3(0, 0.61, 0), 0.43, 0.03, Color(0.62, 0.48, 0.3), Vector3.ZERO, -1.0, 12)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.5
	sh.height = 0.6
	cs.shape = sh
	cs.position.y = 0.3
	block.add_child(cs)
	block_log = Node3D.new()
	block_log.position = Vector3(0, 0.56 if block_model else 0.62, 0)
	block_log.visible = false
	block.add_child(block_log)
	var upright := MeshInstance3D.new()                  ## the bark log you carry, cut short, standing upright in the middle of the block
	upright.mesh = _log_mesh()
	upright.scale = Vector3(1.0, BLOCK_LOG_LEN / 1.2, 1.0)
	upright.position = Vector3(0, BLOCK_LOG_LEN * 0.5, 0)
	block_log.add_child(upright)
	# a few chips of wood already scattered around it (the Meshy block has its own)
	for i in (0 if block_model else 6):
		var a := i * 1.05
		Kit.box(cabin_root, pos + Vector3(cos(a) * 0.8, 0.04, sin(a) * 0.8), Vector3(0.18, 0.06, 0.07), Color(0.6, 0.45, 0.28), false).rotation.y = a * 2.0

## The axe comes down through the middle of the log: it splits down its length, the halves topple off both sides of the block and stay on the
## ground until you pick them up.
func _split_log(pieces: int = 2) -> void:
	block_loaded = false
	block_log.visible = false
	var across := block_log.global_transform.basis.x.normalized()     ## to your right
	var toward := block_log.global_transform.basis.z.normalized()     ## toward you
	var yaw := block_log.global_rotation.y
	for i in pieces:
		var sgn := 1.0 if i % 2 == 0 else -1.0
		var away := across * sgn if i < 2 else toward
		var at := block_log.global_position + Vector3(0, BLOCK_LOG_LEN * 0.5 + 0.03, 0) + away * 0.07
		_drop_wood(at, yaw + (0.0 if sgn > 0.0 else PI), away * 1.7 + Vector3(0, 1.4, 0))

## Half of a log split lengthwise: the bark half of the log's own mesh (the +x side), with the pale split face across it.
var _half_cache: ArrayMesh = null
func _half_log_mesh() -> ArrayMesh:
	if _half_cache != null:
		return _half_cache
	var whole := _log_mesh()
	_half_cache = ArrayMesh.new()
	for si in whole.get_surface_count():
		var a := whole.surface_get_arrays(si)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var index := PackedInt32Array()
		if a[Mesh.ARRAY_INDEX] != null:
			index = a[Mesh.ARRAY_INDEX]
		if index.is_empty():
			index = PackedInt32Array(range(v.size()))
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for t in range(0, index.size(), 3):
			if minf(v[index[t]].x, minf(v[index[t + 1]].x, v[index[t + 2]].x)) < -0.001:
				continue
			for k in 3:
				st.set_normal(nr[index[t + k]])
				st.set_uv(uv[index[t + k]])
				st.add_vertex(v[index[t + k]])
		st.commit(_half_cache)
		_half_cache.surface_set_material(_half_cache.get_surface_count() - 1, whole.surface_get_material(si))
	var face := SurfaceTool.new()
	face.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: Vector2 in [Vector2(-0.2, -0.6), Vector2(0.2, 0.6), Vector2(0.2, -0.6), Vector2(-0.2, -0.6), Vector2(-0.2, 0.6), Vector2(0.2, 0.6)]:
		face.set_normal(Vector3.LEFT)
		face.add_vertex(Vector3(0.0, q.y, q.x))
	face.commit(_half_cache)
	var pale := StandardMaterial3D.new()
	pale.albedo_color = Color(0.86, 0.68, 0.43)
	pale.roughness = 1.0
	pale.cull_mode = BaseMaterial3D.CULL_DISABLED
	_half_cache.surface_set_material(_half_cache.get_surface_count() - 1, pale)
	return _half_cache

## One half of a split log: a loose body with real physics, like the felled logs. `push` (world) sends it toppling off the block.
func _drop_wood(at: Vector3, yaw: float, push: Vector3 = Vector3.ZERO) -> void:
	var rb := RigidBody3D.new()
	rb.mass = 4.0
	rb.linear_damp = 0.5
	rb.angular_damp = 1.5
	rb.continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.friction = 1.0
	pm.bounce = 0.04
	rb.physics_material_override = pm
	rb.add_to_group("split_wood")
	var size := Vector3(1.0, BLOCK_LOG_LEN / 1.2, 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _half_log_mesh()
	mi.scale = size
	rb.add_child(mi)
	var pts := PackedVector3Array()
	for v: Vector3 in _half_log_mesh().get_faces():
		pts.append(v * size)
	var hull := ConvexPolygonShape3D.new()
	hull.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = hull
	rb.add_child(cs)
	add_child(rb)
	rb.global_position = at
	rb.rotation.y = yaw
	if push != Vector3.ZERO:
		rb.linear_velocity = push
		rb.angular_velocity = push.cross(Vector3.DOWN).normalized() * 3.5        ## the top tips outward

## Split pieces still lying on the ground.
func wood_on_ground() -> int:
	var n := 0
	for w in get_tree().get_nodes_in_group("split_wood"):
		if not w.is_queued_for_deletion():
			n += 1
	return n

# ---- forest ------------------------------------------------------------------------------------------------------------

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, outward: bool = true) -> void:
	var n := (b - a).cross(c - a)
	if outward:
		var mid := (a + b + c) / 3.0
		if n.dot(Vector3(mid.x, 0.0, mid.z)) < 0.0:
			var t := b
			b = c
			c = t
			var tc := cb
			cb = cc
			cc = tc
			n = -n
	elif n.y > 0.0:
		var t2 := b
		b = c
		c = t2
		var tc2 := cb
		cb = cc
		cc = tc2
		n = -n
	n = n.normalized()
	st.set_normal(n)
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_color(cc)
	st.add_vertex(c)

## A conifer: a tapering trunk and tiers of drooping branches, each closed underneath so the crown is never hollow from below.
func _make_pine(tiers: int, rad0: float, rad1: float, y0: float, y1: float, trunk_h: float, seed_v: int, snow_k: float = 1.0, pal: Array = []) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var bark_a := Color(0.28, 0.19, 0.12)
	var bark_b := Color(0.2, 0.13, 0.09)
	var sides := 7
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		var ya := -0.4
		var yb := trunk_h
		var ra := 0.42
		var rb := 0.1
		_tri(st, p0 * ra + Vector3(0, ya, 0), p1 * ra + Vector3(0, ya, 0), p0 * rb + Vector3(0, yb, 0), bark_b, bark_b, bark_a)
		_tri(st, p1 * ra + Vector3(0, ya, 0), p1 * rb + Vector3(0, yb, 0), p0 * rb + Vector3(0, yb, 0), bark_b, bark_a, bark_a)
	for k in tiers:
		var f := float(k) / float(tiers - 1)
		var y := lerpf(y0, y1, f)
		var rad := lerpf(rad0, rad1, pow(f, 0.85))
		var apex_y := y + lerpf(3.2, 1.8, f)
		var green := Color(0.05, 0.3, 0.08).lerp(Color(0.1, 0.42, 0.12), r.randf())
		if not pal.is_empty():
			green = (pal[0] as Color).lerp(pal[1] as Color, r.randf())
		var tip := green.darkened(0.12)                       ## inner part, near the trunk: the darkest, like it is shaded by the branches above
		var snow_c := (pal[2] as Color) if not pal.is_empty() else Color(0.9, 0.93, 0.94)
		var ring := green.lerp(snow_c, lerpf(0.22, 0.5, f) * snow_k)   ## outer edge: where the snow lies on the branches (less of it on the far copies)
		var under := green.darkened(0.2)
		var pts: Array[Vector3] = []
		for i in 9:
			var a := TAU * i / 9.0 + r.randf_range(-0.12, 0.12)
			var rr := rad * r.randf_range(0.78, 1.15)
			pts.append(Vector3(cos(a) * rr, y - rad * 0.28 + r.randf_range(-0.2, 0.15), sin(a) * rr))
		var apex := Vector3(0, apex_y, 0)
		var belly := Vector3(0, y - rad * 0.28 + 0.5, 0)
		for i in 9:
			_tri(st, pts[i], pts[(i + 1) % 9], apex, ring, ring, tip)
			_tri(st, pts[i], pts[(i + 1) % 9], belly, under, under, under.darkened(0.2), false)
	var mesh := st.commit()
	return mesh

func _make_snag() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark_a := Color(0.34, 0.27, 0.2)
	var bark_b := Color(0.22, 0.17, 0.13)
	var sides := 6
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		_tri(st, p0 * 0.4 + Vector3(0, -0.4, 0), p1 * 0.4 + Vector3(0, -0.4, 0), p0 * 0.12 + Vector3(0, 11.5, 0), bark_b, bark_b, bark_a)
		_tri(st, p1 * 0.4 + Vector3(0, -0.4, 0), p1 * 0.12 + Vector3(0, 11.5, 0), p0 * 0.12 + Vector3(0, 11.5, 0), bark_b, bark_a, bark_a)
	for k in 6:
		var y := 3.0 + k * 1.4
		var a := k * 2.4
		var dir := Vector3(cos(a), 0.5, sin(a)).normalized()
		var base := Vector3(0, y, 0)
		var tip := base + dir * (1.8 - k * 0.15)
		var side := dir.cross(Vector3.UP).normalized() * 0.1
		_tri(st, base + side, base - side, tip, bark_b, bark_b, bark_a)
		_tri(st, base + Vector3(0, 0.1, 0), base - Vector3(0, 0.1, 0), tip, bark_b, bark_b, bark_a)
	return st.commit()

## The forest's trees are the Blender-made, painted-snow models when their files are there (slots: 0 pine, 1 tall pine, 2 dead tree, 3 young pine, 4 autumn birch,
## 5 bare snowy tree); otherwise the old generated ones.
const TREE_FILES := ["TREE_pine_medium", "TREE_pine_large", "TREE_dead", "TREE_pine_small", "TREE_autumn", "TREE_bare_snowy"]

func _make_tree_meshes() -> void:
	var loaded := true
	for f in TREE_FILES:
		var m := Kit.merged_mesh("res://assets/world/%s.glb" % f)
		if m == null:
			loaded = false
			break
		tree_meshes.append(m as ArrayMesh)
	if not loaded:
		tree_meshes.clear()
		tree_meshes.append(_make_pine(8, 3.0, 0.7, 3.2, 12.5, 13.6, 5))
		tree_meshes.append(_make_pine(10, 1.9, 0.5, 4.0, 15.5, 16.5, 9))
		tree_meshes.append(_make_snag())
		tree_meshes.append(tree_meshes[0])
		tree_meshes.append(tree_meshes[0])
		tree_meshes.append(tree_meshes[2])
	tree_mat = StandardMaterial3D.new()
	tree_mat.vertex_color_use_as_albedo = true
	tree_mat.roughness = 0.95
	tree_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tree_mat.metallic_specular = 0.0
	tree_mats.clear()
	for i in tree_meshes.size():
		tree_mats.append(tree_mat)
	# the pines are the Meshy snowy pine itself (its painted texture); only its highlights are tamed (matte, no shine, a touch of shade)
	var meshy := _meshy_pine(12.5, 1.0)
	if meshy != null:
		var mm: StandardMaterial3D = (meshy.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
		mm.roughness = 1.0
		mm.metallic = 0.0
		mm.metallic_specular = 0.0
		mm.cull_mode = BaseMaterial3D.CULL_DISABLED
		mm.albedo_color = Color(0.9, 0.92, 0.9)
		mm = Kit.pixelate(mm, 128) as StandardMaterial3D
		mm = Kit.grade(mm, 1.0, 1.0, 0.5, 0.74, 0.36, 0.84) as StandardMaterial3D      ## the painted texture's lime highlights become muted forest greens (hue pulled to blue-green, half the saturation, darker); the far pines read the same texture
		mm.cull_mode = BaseMaterial3D.CULL_DISABLED
		var tall := _meshy_pine(16.5, 0.85)
		var young := _meshy_pine(7.5, 1.0)
		tree_meshes[0] = meshy
		tree_meshes[1] = tall
		tree_meshes[3] = young
		for slot in [0, 1, 3]:
			tree_mats[slot] = mm

## The Meshy snowy pine, scaled to `height` metres (and thinned by `slim`), standing on its own base 0.25 m into the ground, baked into a mesh.
func _meshy_pine(height: float, slim: float) -> ArrayMesh:
	var src := Kit.merged_mesh("res://assets/world/TREE_meshy_pine.glb")
	if src == null or src.get_surface_count() == 0:
		return null
	var bb := src.get_aabb()
	var k := (height + ROOT_SINK) / bb.size.y
	var xf := Transform3D(Basis.from_scale(Vector3(k * slim, k, k * slim)), Vector3(-(bb.position.x + bb.size.x * 0.5) * k * slim, -bb.position.y * k - 0.25, -(bb.position.z + bb.size.z * 0.5) * k * slim))
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		var arr := src.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			verts[i] = xf * verts[i]
		arr[Mesh.ARRAY_VERTEX] = verts
		if arr[Mesh.ARRAY_NORMAL] != null:
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var nb := xf.basis.inverse().transposed()
			for i in norms.size():
				norms[i] = (nb * norms[i]).normalized()
			arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(si, src.surface_get_material(si))
	# cut the root flare off (everything below ROOT_CUT) and sink the plain trunk below that: the roots are never seen, only a clean trunk leaving the snow
	return _clip_mesh(out, ROOT_CUT, true, Color.WHITE, -ROOT_SINK, false)

## Cheap stand-ins for the trees beyond TREE_NEAR metres (the Meshy pines have over 5,000 triangles each and a dead tree 32,000; a few hundred will do at a distance).
const NEAR_CAP := 160                        ## trees of one kind in one sector
const NEAR_SECTORS := 16
const ROOT_CUT := 0.5                        ## the Meshy pine's root flare lies below this height (metres above its lowest point, before sinking)
const ROOT_SINK := 1.05                      ## what is cut off and sunk: the trunk then starts 0.55 m underground
const STUMP_H := 0.55                        ## a felled tree leaves a stump this high
const TREE_NEAR := 78.0                      ## the real models inside this; one swap to cheap stand-ins beyond (far enough that it is not noticed)

## The model with its triangles cut down (mesh simplification; the pines are about half as many, the autumn tree a fraction). Falls back to the model itself.
func _simplified(src: ArrayMesh, keep: float) -> ArrayMesh:
	if src == null or src.get_surface_count() == 0:
		return src
	var arr := src.surface_get_arrays(0)
	if arr[Mesh.ARRAY_INDEX] == null:
		return src
	var total := (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size()
	var st := SurfaceTool.new()
	st.create_from(src, 0)
	st.index()
	var lod := st.generate_lod(0.5, maxi(30, int(float(total) * keep)))
	if lod.size() < 30 or lod.size() >= total:
		return src
	var arrays := st.commit_to_arrays()
	arrays[Mesh.ARRAY_INDEX] = lod
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(0, src.surface_get_material(0))
	return out

## The average dark green, light green and snow colours of the near pine's own texture, so the far copies are painted from the same palette (sRGB, to be used as vertex colours).
func _pine_palette() -> Array:
	var m := tree_mats[0] as StandardMaterial3D
	var img: Image = null
	if m != null and m.albedo_texture != null:
		img = m.albedo_texture.get_image()
		if img != null and img.is_compressed():
			img.decompress()
	if img == null:
		return []
	var dark := Color(0, 0, 0)
	var light := Color(0, 0, 0)
	var snow := Color(0, 0, 0)
	var nd := 0
	var nl_ := 0
	var ns := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var lum := c.get_luminance()
			if c.g > c.r * 1.1 and c.g > c.b * 1.1:
				if lum < 0.3:
					dark += c
					nd += 1
				else:
					light += c
					nl_ += 1
			elif lum > 0.62 and c.b >= c.r * 0.95:
				snow += c
				ns += 1
	if nd < 4 or nl_ < 4 or ns < 4:
		return []
	var tint := m.albedo_color
	return [Color(dark.r / nd * tint.r, dark.g / nd * tint.g, dark.b / nd * tint.b), Color(light.r / nl_ * tint.r, light.g / nl_ * tint.g, light.b / nl_ * tint.b), Color(snow.r / ns * tint.r, snow.g / ns * tint.g, snow.b / ns * tint.b)]

func _make_far_trees() -> void:
	tree_far_meshes.clear()
	var pal := _pine_palette()
	# the leafy autumn tree is 32,000 triangles: thin it everywhere (there are few of them, and the rest is untouched)
	var slim := _simplified(tree_meshes[4], 0.1)
	tree_meshes[4] = slim
	tree_far_mats.clear()
	# the far copies are shaded by distance (shaders/far_tree.gdshader): the vertex greens are read as sRGB, and contrast and saturation fade into a blue-grey with range
	var far_green := ShaderMaterial.new()
	far_green.shader = load("res://shaders/far_tree.gdshader")
	var far_autumn: ShaderMaterial = far_green.duplicate() as ShaderMaterial
	far_autumn.set_shader_parameter("tint", Vector3(1.0, 0.78, 0.55))               ## a gentle autumn tint on the dark vertex greens
	var snow_far := 0.45 if pal.is_empty() else 1.1
	var pine_a := _make_pine(6, 3.0, 0.5, 3.2, 12.5, 13.0, 5, snow_far, pal)
	var pine_b := _make_pine(7, 1.9, 0.4, 4.0, 16.5, 17.0, 9, snow_far, pal)
	var pine_c := _make_pine(5, 2.0, 0.4, 2.0, 7.5, 7.9, 3, snow_far, pal)
	var snag := _make_snag()
	tree_far_meshes.append_array([pine_a, pine_b, snag, pine_c, pine_a, snag])
	for i in 6:
		tree_far_mats.append(far_autumn if i == 4 else far_green)

## Cuts a one-surface mesh with the horizontal plane y = cut, keeping the part above (or below). Triangles crossing the plane are clipped (normals, uvs and colours interpolated) and,
## if `cap` is set, the cut is closed with a flat disc of `cap_col`. The result is moved by `shift_y`. Used to cut the roots off, to make stumps and to make the felled tree.
func _clip_mesh(src: ArrayMesh, cut: float, keep_above: bool, cap_col: Color, shift_y: float, cap: bool) -> ArrayMesh:
	if src == null or src.get_surface_count() == 0:
		return src
	var arr := src.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var us: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var idx := PackedInt32Array()
	if arr[Mesh.ARRAY_INDEX] != null:
		idx = arr[Mesh.ARRAY_INDEX]
	else:
		for i in vs.size():
			idx.append(i)
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var ou := PackedVector2Array()
	var oc := PackedColorArray()
	var edge: Array[Vector3] = []
	var sgn := 1.0 if keep_above else -1.0
	for t in range(0, idx.size(), 3):
		var poly: Array = []
		for k in 3:
			var i := idx[t + k]
			poly.append([vs[i], ns[i] if i < ns.size() else Vector3.UP, us[i] if i < us.size() else Vector2.ZERO, cs[i] if i < cs.size() else Color.WHITE])
		var res: Array = []
		for k in 3:
			var a: Array = poly[k]
			var b: Array = poly[(k + 1) % 3]
			var da: float = ((a[0] as Vector3).y - cut) * sgn
			var db: float = ((b[0] as Vector3).y - cut) * sgn
			if da >= 0.0:
				res.append(a)
			if (da >= 0.0) != (db >= 0.0):
				var f: float = da / (da - db)
				var pt: Vector3 = (a[0] as Vector3).lerp(b[0] as Vector3, f)
				res.append([pt, ((a[1] as Vector3).lerp(b[1] as Vector3, f)).normalized(), (a[2] as Vector2).lerp(b[2] as Vector2, f), (a[3] as Color).lerp(b[3] as Color, f)])
				edge.append(pt)
		if res.size() < 3:
			continue
		for k in range(1, res.size() - 1):
			for e: Array in [res[0], res[k], res[k + 1]]:
				ov.append((e[0] as Vector3) + Vector3(0, shift_y, 0))
				on.append(e[1])
				ou.append(e[2])
				oc.append(e[3])
	var out := ArrayMesh.new()
	var a0 := []
	a0.resize(Mesh.ARRAY_MAX)
	a0[Mesh.ARRAY_VERTEX] = ov
	a0[Mesh.ARRAY_NORMAL] = on
	if us.size() > 0:
		a0[Mesh.ARRAY_TEX_UV] = ou
	if cs.size() > 0:
		a0[Mesh.ARRAY_COLOR] = oc
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a0)
	out.surface_set_material(0, src.surface_get_material(0))
	if cap and edge.size() >= 3:
		var cen := Vector3.ZERO
		for e in edge:
			cen += e
		cen /= float(edge.size())
		edge.sort_custom(func(a: Vector3, b: Vector3) -> bool: return atan2(a.z - cen.z, a.x - cen.x) < atan2(b.z - cen.z, b.x - cen.x))
		var cv := PackedVector3Array()
		var cn := PackedVector3Array()
		var cuv := PackedVector2Array()
		var reach := 0.01
		for e in edge:
			reach = maxf(reach, Vector2(e.x - cen.x, e.z - cen.z).length())
		var up := Vector3.UP if not keep_above else Vector3.DOWN              ## stump top faces up; the felled piece's cut end faces down
		var c0 := Vector3(cen.x, cut + shift_y, cen.z)
		for i in edge.size():
			var pa := edge[i]
			var pb := edge[(i + 1) % edge.size()]
			if pa.distance_to(pb) < 0.001:
				continue
			cv.append(c0)
			cv.append(Vector3(pa.x, cut + shift_y, pa.z))
			cv.append(Vector3(pb.x, cut + shift_y, pb.z))
			cuv.append(Vector2(0.5, 0.5))
			cuv.append(Vector2(0.5 + (pa.x - cen.x) / (2.0 * reach), 0.5 + (pa.z - cen.z) / (2.0 * reach)))
			cuv.append(Vector2(0.5 + (pb.x - cen.x) / (2.0 * reach), 0.5 + (pb.z - cen.z) / (2.0 * reach)))
			for k in 3:
				cn.append(up)
		var a1 := []
		a1.resize(Mesh.ARRAY_MAX)
		a1[Mesh.ARRAY_VERTEX] = cv
		a1[Mesh.ARRAY_NORMAL] = cn
		a1[Mesh.ARRAY_TEX_UV] = cuv
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a1)
		var wm := StandardMaterial3D.new()
		wm.albedo_color = cap_col
		wm.albedo_texture = _ring_texture()
		wm.roughness = 0.95
		wm.cull_mode = BaseMaterial3D.CULL_DISABLED
		out.surface_set_material(1, wm)
	return out

## The cut face of a trunk: growth rings (pale spring wood, darker summer wood, a little wobble), a dark pith in the middle, a few radial cracks and a rim of bark.
func _ring_texture() -> ImageTexture:
	if ring_tex != null:
		return ring_tex
	var n := 256
	var img := Image.create(n, n, true, Image.FORMAT_RGB8)
	var wob := FastNoiseLite.new()
	wob.seed = 11
	wob.frequency = 0.012
	var crack := FastNoiseLite.new()
	crack.seed = 5
	crack.frequency = 0.03
	var light := Color(0.86, 0.74, 0.56)
	var dark := Color(0.7, 0.52, 0.34)
	var bark := Color(0.27, 0.18, 0.12)
	for y in n:
		for x in n:
			var dx := (float(x) + 0.5) / float(n) - 0.5
			var dy := (float(y) + 0.5) / float(n) - 0.5
			var r := sqrt(dx * dx + dy * dy) * 2.0                         ## 0 centre, 1 the edge of the disc
			var rr := r + 0.025 * wob.get_noise_2d(float(x), float(y))
			var band := 0.5 + 0.5 * sin(rr * 34.0)
			band = smoothstep(0.25, 0.8, band)
			var c := light.lerp(dark, band * 0.85)
			c = c.lerp(dark.darkened(0.25), smoothstep(0.1, 0.0, rr))      ## the pith
			var ang := atan2(dy, dx)
			var cr := crack.get_noise_2d(cos(ang) * 40.0, sin(ang) * 40.0)
			if cr > 0.45 and rr > 0.12 and rr < 0.85:
				c = c.darkened(0.3)
			c = c.lerp(bark, smoothstep(0.86, 0.94, rr))                   ## bark at the rim
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	ring_tex = ImageTexture.create_from_image(img)
	return ring_tex

## What a felled tree leaves: a stump (the real trunk, cut flat, its top the colour of fresh wood) and the tree itself without the stump, hinged at the cut.
func _make_felled_meshes() -> void:
	tree_stump_meshes.clear()
	tree_fall_meshes.clear()
	var cache := {}
	for slot in tree_meshes.size():
		var m: ArrayMesh = tree_meshes[slot]
		if not cache.has(m):
			var wood := Color(0.82, 0.66, 0.44)
			cache[m] = [_clip_mesh(m, STUMP_H, false, wood, 0.0, true), _clip_mesh(m, STUMP_H, true, wood, -STUMP_H, true)]
		tree_stump_meshes.append(cache[m][0])
		tree_fall_meshes.append(cache[m][1])

const REGROW_DAYS := 4                       ## a felled tree grows back after this many days
const GROW_SECONDS := 150.0                  ## and takes this long (real seconds, while you are about) to reach full size

func _spawn_stump(i: int) -> void:
	if tree_stump_meshes.is_empty() or stump_nodes.has(i):
		return
	if stumps_node == null:
		stumps_node = Node3D.new()
		stumps_node.name = "Stumps"
		add_child(stumps_node)
	var body := StaticBody3D.new()                                     ## solid: a stump is something you bump into and can climb onto
	body.position = tree_pos[i]
	body.rotation.y = tree_yaw[i]
	body.add_to_group("stump")
	var mi := MeshInstance3D.new()
	mi.mesh = tree_stump_meshes[tree_slot[i]]
	mi.scale = Vector3.ONE * tree_scale[i]
	mi.visibility_range_end = 160.0
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.55 * tree_scale[i]
	sh.height = STUMP_H * tree_scale[i]
	cs.shape = sh
	cs.position.y = STUMP_H * tree_scale[i] * 0.5
	body.add_child(cs)
	stumps_node.add_child(body)
	stump_nodes[i] = body
	stump_count += 1

## Called every refresh: trees felled REGROW_DAYS days ago grow back from a sapling (the stump goes, the tree rises to full size over GROW_SECONDS).
func _check_regrowth() -> void:
	if felled_at.is_empty():
		return
	var now: float = s.minutes
	for i in felled_at.keys():
		if now - float(felled_at[i]) >= float(REGROW_DAYS) * 1440.0:
			_regrow_tree(int(i))

func _regrow_tree(i: int) -> void:
	felled_at.erase(i)
	if tree_alive[i] == 1:
		return
	tree_alive[i] = 1
	if stump_nodes.has(i):
		(stump_nodes[i] as Node).queue_free()
		stump_nodes.erase(i)
		stump_count = maxi(0, stump_count - 1)
	growing[i] = 0.25
	_set_tree(i, _tree_xform(i))
	near_last = Vector2(1e9, 1e9)                                    ## let the near-tree pass pick it up
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void:
		growing[i] = f
		if tree_alive[i] == 1:
			_set_tree(i, _tree_xform(i)), 0.25, 1.0, GROW_SECONDS)
	tw.tween_callback(func() -> void:
		growing.erase(i)
		if tree_alive[i] == 1:
			_set_tree(i, _tree_xform(i)))

func _forest_ok(p: Vector2) -> bool:
	if absf(p.x) < 17.0 and p.y > -17.0 and p.y < 22.0:
		return false
	if in_town(p, 8.0):
		return false
	if Waterways.water_distance(p) < 3.0 or Waterways.near_tunnel(p):
		return false
	return road_distance(p) > 7.0

func _build_forest() -> void:
	_make_tree_meshes()
	_make_far_trees()
	_make_felled_meshes()
	var grid := {}
	var cell := TREE_SPACING
	var limit := WORLD * 0.5 - 12.0
	for t in TREE_TRIES:
		var x := rng.randf_range(-limit, limit)
		var z := rng.randf_range(-limit, limit)
		var p := Vector2(x, z)
		if not _forest_ok(p):
			continue
		var gx := int(floor(x / cell))
		var gz := int(floor(z / cell))
		var ok := true
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var key := Vector2i(gx + dx, gz + dz)
				if grid.has(key):
					for q: Vector2 in grid[key]:
						if q.distance_to(p) < cell:
							ok = false
							break
				if not ok:
					break
			if not ok:
				break
		if not ok:
			continue
		var kk := Vector2i(gx, gz)
		if not grid.has(kk):
			grid[kk] = []
		(grid[kk] as Array).append(p)
		var h := ground_at(x, z)
		if h > 150.0:
			continue
		var roll := rng.randf()
		var kind := 0
		var sc := rng.randf_range(0.85, 1.35)
		if roll > 0.965:
			kind = 4
			sc = rng.randf_range(0.9, 1.2)
		elif roll > 0.935:
			kind = 5
			sc = rng.randf_range(0.9, 1.2)
		elif roll > 0.90:
			kind = 3
			sc = rng.randf_range(0.9, 1.3)
		elif roll > 0.8:
			kind = 2
			sc = rng.randf_range(0.5, 0.8)
		elif roll > 0.55:
			kind = 1
			sc = rng.randf_range(0.85, 1.3)
		var slot := 0
		if kind == 1:
			slot = 1
		elif kind == 3:
			slot = 2
		elif kind == 2:
			slot = 3
		elif kind == 4:
			slot = 4
		elif kind == 5:
			slot = 5
		var ti := tree_pos.size()
		tree_pos.append(Vector3(x, h, z))
		tree_scale.append(sc)
		tree_yaw.append(rng.randf() * TAU)
		tree_kind.append(kind)
		tree_slot.append(slot)
		tree_alive.append(1)
		var gk := Vector2i(int(floor(x / 50.0)), int(floor(z / 50.0)))
		if not tree_grid.has(gk):
			tree_grid[gk] = []
		(tree_grid[gk] as Array).append(ti)
	# one MultiMesh per 150 m tile and mesh, so the ones out of view or far away are not drawn
	var buckets := {}
	for i in tree_pos.size():
		var key := Vector3i(int(floor(tree_pos[i].x / TILE)), int(floor(tree_pos[i].z / TILE)), tree_slot[i])
		if not buckets.has(key):
			buckets[key] = []
		(buckets[key] as Array).append(i)
	tree_mm.resize(tree_pos.size())
	tree_idx.resize(tree_pos.size())
	for key: Vector3i in buckets:
		var lst: Array = buckets[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = tree_far_meshes[key.z]
		mm.instance_count = lst.size()
		var mi := mm_list.size()
		mm_list.append(mm)
		for n in lst.size():
			var tj: int = lst[n]
			tree_mm[tj] = mi
			tree_idx[tj] = n
			mm.set_instance_transform(n, _tree_xform(tj))
		var far := MultiMeshInstance3D.new()
		far.multimesh = mm
		far.material_override = tree_far_mats[key.z]
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		far.visibility_range_end = 300.0
		far.visibility_range_end_margin = 30.0
		add_child(far)
	_build_near_trees()

func _tree_xform(i: int) -> Transform3D:
	var sc: float = tree_scale[i] * float(growing.get(i, 1.0))
	return Transform3D(Basis(Vector3.UP, tree_yaw[i]).scaled(Vector3(sc, sc, sc)), tree_pos[i])

func _set_tree(i: int, t: Transform3D) -> void:
	if near_in.has(i):
		var ref: Vector2i = near_in[i]
		near_mm[ref.x].set_instance_transform(ref.y, t)                    ## a tree near you is the real model
	else:
		mm_list[tree_mm[i]].set_instance_transform(tree_idx[i], t)

## Real tree models: for each kind of tree and each of 16 compass sectors round you, one MultiMesh, refilled every so often with exactly the living trees within TREE_NEAR metres
## in that sector (so the ones behind you are not drawn, and each tree decides for itself: nothing swaps in tiles or changes in front of you). The same trees are taken out of the
## far tiles while they are drawn here and go back in when you walk away.
func _build_near_trees() -> void:
	near_mm.clear()
	for slot in tree_meshes.size():
		for sector in NEAR_SECTORS:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = tree_meshes[slot]
			mm.instance_count = NEAR_CAP
			mm.visible_instance_count = 0
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = tree_mats[slot]
			add_child(mmi)
			near_mm.append(mm)
	near_last = Vector2(1e9, 1e9)

func _update_near_trees(force: bool = false) -> void:
	if near_mm.is_empty() or player == null:
		return
	var p := player.global_position
	var p2 := Vector2(p.x, p.z)
	if not force and p2.distance_to(near_last) < 3.0:
		return
	near_last = p2
	var counts: Array[int] = []
	counts.resize(near_mm.size())
	counts.fill(0)
	var lo: Array[Vector3] = []
	var hi: Array[Vector3] = []
	for k in near_mm.size():
		lo.append(Vector3(1e9, 1e9, 1e9))
		hi.append(Vector3(-1e9, -1e9, -1e9))
	var now := {}
	var gx := int(floor(p.x / 50.0))
	var gz := int(floor(p.z / 50.0))
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var lst = tree_grid.get(Vector2i(gx + dx, gz + dz))
			if lst == null:
				continue
			for i: int in lst:
				if tree_alive[i] == 0:
					continue
				var tp: Vector3 = tree_pos[i]
				var off := Vector2(tp.x - p.x, tp.z - p.z)
				if off.length() >= TREE_NEAR:
					continue
				var sector := int(floor(fposmod(atan2(off.x, off.y), TAU) / TAU * float(NEAR_SECTORS))) % NEAR_SECTORS
				var g_ := int(tree_slot[i]) * NEAR_SECTORS + sector
				if counts[g_] >= NEAR_CAP:
					continue
				now[i] = Vector2i(g_, counts[g_])
				near_mm[g_].set_instance_transform(counts[g_], _tree_xform(i))
				counts[g_] += 1
				lo[g_] = Vector3(minf(lo[g_].x, tp.x - 6.0), minf(lo[g_].y, tp.y - 2.0), minf(lo[g_].z, tp.z - 6.0))
				hi[g_] = Vector3(maxf(hi[g_].x, tp.x + 6.0), maxf(hi[g_].y, tp.y + 24.0), maxf(hi[g_].z, tp.z + 6.0))
	# trees that left the near set are drawn by the far tiles again; trees that joined it are taken out of them
	for i in near_in.keys():
		if not now.has(i) and tree_alive[i] == 1:
			mm_list[tree_mm[i]].set_instance_transform(tree_idx[i], _tree_xform(i))
	for i in now.keys():
		if not near_in.has(i):
			mm_list[tree_mm[i]].set_instance_transform(tree_idx[i], Transform3D(Basis().scaled(Vector3(0.0001, 0.0001, 0.0001)), tree_pos[i]))
	near_in = now
	for k in near_mm.size():
		near_mm[k].visible_instance_count = counts[k]
		if counts[k] > 0:
			near_mm[k].custom_aabb = AABB(lo[k], hi[k] - lo[k])

## Small things on the ground: bushes, ferns, grass, stones, old stumps and fallen logs, drawn as MultiMeshes (they fade out with distance).
func _build_scatter() -> void:
	var specs := [
		## the Meshy plants (PL_*): the two numbers are the height in metres, not a scale
		["res://assets/nature/PL_evergreen.glb", 180, 0.9, 1.4],
		["res://assets/nature/PL_berry.glb", 45, 1.0, 1.3],                 ## pickable: each one its own node (see _add_berry_bush)
		["res://assets/nature/PL_twig.glb", 110, 1.0, 1.6],
		["res://assets/nature/PL_juniper.glb", 240, 0.55, 0.85],          ## (the green "lego" ferns and grass and the faceted rocks are gone: notes 15, 16)
		["res://assets/nature/PL_snowbush.glb", 200, 0.8, 1.2],
		["tree:stump", 150, 0.8, 1.2],                                    ## the stump a felled tree leaves, and the log you carry (notes 17, 18)
		["tree:log", 90, 1.0, 1.5],
	]
	var limit := WORLD * 0.5 - 20.0
	for spec: Array in specs:
		var path := String(spec[0])
		var berry := path.ends_with("PL_berry.glb")
		var mesh: Mesh = null if berry else _decor_mesh(path)
		if mesh == null and not berry:
			continue
		var plant := path.contains("/PL_")
		var box := mesh.get_aabb() if mesh != null else AABB()
		var count: int = spec[1]
		var xs: Array[Transform3D] = []
		var tries := 0
		while xs.size() < count and tries < count * 12:
			tries += 1
			var x := rng.randf_range(-limit, limit)
			var z := rng.randf_range(-limit, limit)
			var p := Vector2(x, z)
			if not _forest_ok(p):
				continue
			var h := ground_at(x, z)
			if h > 120.0:
				continue
			var sc := rng.randf_range(float(spec[2]), float(spec[3]))
			if berry:
				_add_berry_bush(Vector3(x, h - 0.05, z), rng.randf() * TAU, sc)
				xs.append(Transform3D())
				continue
			var lift := 0.0
			if plant:                                              ## height in metres -> scale, standing on its lowest point
				sc /= maxf(box.size.y, 0.01)
				lift = -box.position.y * sc
			if path == "tree:log":
				lift = 0.17 * sc
			xs.append(Transform3D(_decor_basis(path, rng.randf() * TAU, sc), Vector3(x, h - 0.05 + lift, z)))
		if berry:
			continue
		_add_tiled_multimesh(mesh, xs, 130.0, _nature_mat() if path.contains("/nature/") and not plant else null)

## Adds instances of `mesh` as MultiMeshes in tiles of `tile` metres, each visible only within `range_end` metres of its own middle. (One MultiMesh for the whole map has its middle in
## the middle of the map, so a visibility range on it would hide everything whenever you are far from the centre.)
func _add_tiled_multimesh(mesh: Mesh, xs: Array[Transform3D], range_end: float, material: Material = null, shadows: bool = true, tile: float = 120.0) -> void:
	var buckets := {}
	for t: Transform3D in xs:
		var key := Vector2i(int(floor(t.origin.x / tile)), int(floor(t.origin.z / tile)))
		if not buckets.has(key):
			buckets[key] = []
		(buckets[key] as Array).append(t)
	for key: Vector2i in buckets:
		var lst: Array = buckets[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = lst.size()
		for i in lst.size():
			mm.set_instance_transform(i, lst[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.visibility_range_end = range_end + tile * 0.75
		mmi.visibility_range_end_margin = 10.0
		if material != null:
			mmi.material_override = material
		if not shadows:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

## Things from the forest floor (modelled by Meshy, cut out of one patch of ground): rocks, bundles of sticks, pinecones and three kinds of mushroom, scattered over the map. Most lie
## at the foot of a tree (that is where the snow is thin and things gather), the rest out in the open. Each is a MultiMesh, so they cost next to nothing.
const FOREST_FLOOR := [
	["res://assets/forest_floor/FF_rock.glb", 140, 2.0, 5.5, 0.35, 85.0],
	["res://assets/forest_floor/FF_sticks.glb", 170, 1.6, 3.2, 0.7, 70.0],
	["res://assets/forest_floor/FF_pinecone.glb", 260, 1.4, 2.4, 0.9, 45.0],
	["res://assets/forest_floor/FF_mushroom_orange_a.glb", 90, 1.8, 2.8, 0.95, 55.0],
	["res://assets/forest_floor/FF_mushroom_orange_b.glb", 90, 1.8, 2.8, 0.95, 55.0],
	["res://assets/forest_floor/FF_mushroom_red.glb", 110, 1.8, 2.8, 0.95, 55.0],
]
var forest_floor_counts: Dictionary = {}
var forest_floor_samples: Dictionary = {}     ## one position of each kind (for tests and screenshots)

## Believable little scenes instead of a uniform sprinkle: a litter of pinecones and sticks at the foot of a tree, a small group of rocks (a big one, some small ones) out in the open
## with a patch of compacted snow under it, and a few mushrooms by a trunk. Kept off the roads, the yard, the town and every building.
const FLOOR_CLUSTERS := [
	{"name": "litter", "count": 120, "near_tree": true, "spread": 1.7, "items": [["FF_pinecone", 2, 4], ["FF_sticks", 1, 2]], "patch": 0.6},
	{"name": "rocks", "count": 75, "near_tree": false, "spread": 1.9, "items": [["FF_rock", 1, 3], ["FF_sticks", 0, 1]], "patch": 1.0},
	{"name": "mushrooms", "count": 42, "near_tree": true, "spread": 0.9, "items": [["FF_mushroom_orange_a", 1, 2], ["FF_mushroom_orange_b", 0, 2], ["FF_mushroom_red", 1, 2]], "patch": 0.0},
]

func _floor_spot_ok(p: Vector2, margin: float) -> bool:
	if absf(p.x) > WORLD * 0.5 - 20.0 or absf(p.y) > WORLD * 0.5 - 20.0:
		return false
	if not _forest_ok(p) or tree_near(p, 0.9) or in_yard(p) or in_town(p, 14.0):
		return false
	if road_distance(p) < 6.0 + margin:
		return false
	for fp in footprints:
		if fp.grow(3.0 + margin).has_point(p):
			return false
	return true

func _build_forest_floor() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4401
	var by_mesh := {}
	var meshes := {}
	var scales := {}
	for spec: Array in FOREST_FLOOR:
		var path := String(spec[0])
		var key := path.get_file().get_basename()
		var mesh := Kit.merged_mesh(path)
		if mesh != null:
			meshes[key] = mesh
			scales[key] = Vector2(float(spec[2]), float(spec[3]))
			by_mesh[key] = [] as Array[Transform3D]
	var patches: Array[Transform3D] = []
	for cl: Dictionary in FLOOR_CLUSTERS:
		var made := 0
		var tries := 0
		while made < int(cl["count"]) and tries < int(cl["count"]) * 30:
			tries += 1
			var c: Vector2
			if bool(cl["near_tree"]) and tree_pos.size() > 0:
				var ti := r.randi() % tree_pos.size()
				var a := r.randf() * TAU
				c = Vector2(tree_pos[ti].x, tree_pos[ti].z) + Vector2(cos(a), sin(a)) * r.randf_range(1.3, 2.4)
			else:
				c = Vector2(r.randf_range(-WORLD * 0.5, WORLD * 0.5), r.randf_range(-WORLD * 0.5, WORLD * 0.5))
			if not _floor_spot_ok(c, float(cl["spread"])):
				continue
			var gh := ground_at(c.x, c.y)
			if gh > 120.0:
				continue
			made += 1
			var first := true
			for it: Array in cl["items"]:
				var key := String(it[0])
				if not meshes.has(key):
					continue
				var n := r.randi_range(int(it[1]), int(it[2]))
				for k in n:
					var off := Vector2(r.randf_range(-1.0, 1.0), r.randf_range(-1.0, 1.0)).normalized() * r.randf_range(0.0 if first else 0.3, float(cl["spread"]))
					var q := c + off
					if not _floor_spot_ok(q, 0.0):
						continue
					var sr: Vector2 = scales[key]
					var sc := r.randf_range(sr.x, sr.y)
					if first and key == "FF_rock":
						sc = sr.y * r.randf_range(0.9, 1.25)                ## the big rock of the group
					elif key == "FF_rock":
						sc = sr.x * r.randf_range(0.5, 0.9)                 ## its small neighbours
					first = false
					var tilt := Basis(Vector3.RIGHT, r.randf_range(-0.12, 0.12)) * Basis(Vector3.BACK, r.randf_range(-0.12, 0.12))
					(by_mesh[key] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, r.randf() * TAU) * tilt * Basis.from_scale(Vector3(sc, sc, sc)), Vector3(q.x, ground_at(q.x, q.y) - 0.03 * sc, q.y)))
			if float(cl["patch"]) > 0.0:
				var pr := r.randf_range(1.1, 2.4) * float(cl["patch"])
				patches.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU) * Basis.from_scale(Vector3(pr, 0.05, pr * r.randf_range(0.7, 1.1))), Vector3(c.x, ground_at(c.x, c.y) - 0.01, c.y)))
	for key: String in meshes:
		var mesh: Mesh = meshes[key]
		var xs: Array[Transform3D] = by_mesh[key]
		var range_end := 55.0
		if key == "FF_rock":
			range_end = 85.0
			var rb_k := mesh.get_aabb()
			for xr: Transform3D in xs:
				var sr_k := xr.basis.get_scale().x
				var rad_k := minf(rb_k.size.x, rb_k.size.z) * 0.5 * sr_k * 0.8
				if rad_k >= 0.35 and rb_k.size.y * sr_k >= 0.35:       ## the big rocks are solid; pebbles are not
					_solid_post(xr.origin, rad_k, rb_k.size.y * sr_k)
		elif key == "FF_sticks":
			range_end = 70.0
		elif key == "FF_pinecone":
			range_end = 45.0
		_add_tiled_multimesh(mesh, xs, range_end, Kit.pixelate(mesh.surface_get_material(0), 64), false)
		forest_floor_counts["res://assets/forest_floor/%s.glb" % key] = xs.size()
		if xs.size() > 0:
			forest_floor_samples["res://assets/forest_floor/%s.glb" % key] = xs[0].origin
	# patches of compacted, slightly grey snow (flattened discs) break up the white round the groups
	if not patches.is_empty():
		var pm := SphereMesh.new()
		pm.radius = 1.0
		pm.height = 2.0
		pm.radial_segments = 10
		pm.rings = 3
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.74, 0.77, 0.82)
		pmat.roughness = 1.0
		pmat.metallic_specular = 0.0
		_add_tiled_multimesh(pm, patches, 60.0, pmat, false)
		forest_floor_counts["snow_patches"] = patches.size()

## ---- decor stumps and logs: the very stump a felled tree leaves and the log you carry (the old WLD_QD stump and log models looked like toys).
var _pending_decor: Array = []

func _decor_mesh(path: String) -> Mesh:
	if path == "tree:stump":
		return tree_stump_meshes[0] if not tree_stump_meshes.is_empty() else null
	if path == "tree:log":
		return _log_mesh()
	return _plant_mesh(path) if path.contains("/PL_") else Kit.merged_mesh(path)

## The log mesh stands on end (y is its length): lay it down.
func _decor_basis(path: String, yaw: float, sc: float) -> Basis:
	var b := Basis(Vector3.UP, yaw)
	if path == "tree:log":
		b = b * Basis(Vector3.BACK, PI * 0.5)
	return b.scaled(Vector3(sc, sc, sc))

## One solid stump or log under `parent` at local `pos`. Built before the forest exists (cabin yard, town) it waits until the stump mesh is there.
func decor_piece(parent: Node3D, path: String, pos: Vector3, yaw: float, sc: float) -> void:
	if path == "tree:stump" and tree_stump_meshes.is_empty():
		_pending_decor.append([parent, path, pos, yaw, sc])
		return
	var body := StaticBody3D.new()
	body.position = pos + (Vector3(0, 0.17 * sc, 0) if path == "tree:log" else Vector3.ZERO)
	body.add_to_group("decor_solid")
	var mi := MeshInstance3D.new()
	mi.mesh = _decor_mesh(path)
	mi.basis = _decor_basis(path, yaw, sc)
	mi.visibility_range_end = 160.0
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	if path == "tree:log":
		sh.radius = 0.2 * sc
		sh.height = 1.2 * sc
		cs.basis = mi.basis.orthonormalized()
	else:
		sh.radius = 0.5 * sc
		sh.height = STUMP_H * sc
		cs.position.y = STUMP_H * sc * 0.5
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)

func _flush_decor() -> void:
	for d: Array in _pending_decor:
		if is_instance_valid(d[0]):
			decor_piece(d[0], d[1], d[2], d[3], d[4])
	_pending_decor.clear()

## ---- berry bushes: walk up, press E, eat a handful (a little hunger back). The berries are gone until they grow back BERRY_REGROW_DAYS later.
const BERRY_HUNGER := 6.0
const BERRY_REGROW_DAYS := 3
var berry_bushes: Array[StaticBody3D] = []
var _plant_meshes := {}

## The merged mesh of a plant model, loaded once.
func _plant_mesh(path: String) -> Mesh:
	if not _plant_meshes.has(path):
		_plant_meshes[path] = Kit.merged_mesh(path)
	return _plant_meshes[path]

func _plant_box(path: String) -> AABB:
	var m := _plant_mesh(path)
	return m.get_aabb() if m != null else AABB(Vector3.ZERO, Vector3.ONE)

## One berry bush `height` metres tall: the full bush and the picked one (same model with the berries cut out), and a solid body you aim at.
func _add_berry_bush(at: Vector3, yaw: float, height: float) -> void:
	var full := _plant_mesh("res://assets/nature/PL_berry.glb")
	var bare := _plant_mesh("res://assets/nature/PL_berry_picked.glb")
	if full == null:
		return
	var box := full.get_aabb()
	var sc := height / maxf(box.size.y, 0.01)
	var body := StaticBody3D.new()
	body.position = at
	body.rotation.y = yaw
	body.add_to_group("berry_bush")
	body.add_to_group("decor_solid")
	body.set_meta("picked_at", -1.0)
	for pair: Array in [["Full", full], ["Picked", bare]]:
		if pair[1] == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = pair[0]
		mi.mesh = pair[1]
		mi.scale = Vector3(sc, sc, sc)
		mi.position = Vector3(-(box.position.x + box.size.x * 0.5) * sc, -box.position.y * sc, -(box.position.z + box.size.z * 0.5) * sc)
		mi.visibility_range_end = 140.0
		mi.visible = pair[0] == "Full"
		body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = maxf(minf(box.size.x, box.size.z) * 0.5 * sc * 0.7, 0.3)
	sh.height = height
	cs.shape = sh
	cs.position.y = height * 0.5
	body.add_child(cs)
	add_child(body)
	berry_bushes.append(body)

func berries_on(b: Node) -> bool:
	return float(b.get_meta("picked_at", -1.0)) < 0.0

func _set_berries(b: Node, on: bool, picked_at: float = -1.0) -> void:
	b.set_meta("picked_at", -1.0 if on else picked_at)
	var f := b.get_node_or_null("Full")
	var p := b.get_node_or_null("Picked")
	if f != null:
		f.visible = on
	if p != null:
		p.visible = not on

## Called with the tree regrowth: picked bushes fruit again after a few days.
func _check_berries() -> void:
	for b in berry_bushes:
		if not berries_on(b) and s.minutes - float(b.get_meta("picked_at")) >= BERRY_REGROW_DAYS * 1440.0:
			_set_berries(b, true)

func pick_berries(b: Node) -> String:
	if not berries_on(b):
		hud.say("Already picked. The berries will come back in a few days.")
		return "bare"
	s.eat(BERRY_HUNGER)
	_set_berries(b, false, s.minutes)
	hud.say("A handful of winterberries. Tart, but it takes the edge off.")
	return "berries"

## An invisible solid cylinder, so a rock, bush or small tree cannot be walked through (the thing itself is drawn by a MultiMesh).
func _solid_post(at: Vector3, radius: float, height: float) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.add_to_group("decor_solid")
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	cs.position.y = height * 0.5
	body.add_child(cs)
	add_child(body)

## Tufts of dry golden grass standing up through the snow: round the cabin yard (thick along the fences and the driveway), and thinner across the open slopes nearby.
func _dry_grass_mesh() -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = 3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base_c := Color(0.32, 0.26, 0.17)
	for i in 7:
		var a := TAU * i / 7.0 + r.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-out.z, 0.0, out.x)
		var h := r.randf_range(0.22, 0.55)
		var lean := r.randf_range(0.1, 0.38)
		var b0 := out * r.randf_range(0.0, 0.07)
		var tip := b0 + out * lean * h + Vector3(0, h, 0)
		var w := r.randf_range(0.028, 0.05)
		var top_c := Color(0.62, 0.55, 0.38).lerp(Color(0.5, 0.42, 0.27), r.randf())      ## dull straw and brown, not gold
		var mid := b0 + out * lean * h * 0.4 + Vector3(0, h * 0.5, 0)
		for tri: Array in [[b0 - side * w, b0 + side * w, mid - side * w * 0.6, base_c, base_c, base_c.lerp(top_c, 0.5)], [b0 + side * w, mid + side * w * 0.6, mid - side * w * 0.6, base_c, base_c.lerp(top_c, 0.5), base_c.lerp(top_c, 0.5)], [mid - side * w * 0.6, mid + side * w * 0.6, tip, base_c.lerp(top_c, 0.5), base_c.lerp(top_c, 0.5), top_c]]:
			var n: Vector3 = ((tri[1] as Vector3) - (tri[0] as Vector3)).cross((tri[2] as Vector3) - (tri[0] as Vector3)).normalized()
			for k in 3:
				st.set_normal(Vector3.UP.lerp(n, 0.4).normalized())
				st.set_color(tri[3 + k])
				st.add_vertex(tri[k])
	return st.commit()

func _build_dry_grass() -> void:
	var mesh := _dry_grass_mesh()
	var xs: Array[Transform3D] = []
	var gr := RandomNumberGenerator.new()
	gr.seed = 909
	# the yard: along the fences and the driveway edges, and scattered
	var gnoise := FastNoiseLite.new()
	gnoise.seed = 41
	gnoise.frequency = 0.07
	for k in 190:
		var x := gr.randf_range(-12.4, 12.4)
		var z := gr.randf_range(-11.4, 11.4)
		if absf(x) < 4.2 and z > -3.4 and z < 4.8:
			continue                                          ## the cabin and its steps
		if absf(x) < 2.6 and z > 2.0:
			if gr.randf() < 0.85:
				continue                                      ## the driveway stays mostly clear
		var edge := minf(12.4 - absf(x), 11.4 - absf(z))
		if edge > 3.0 and gr.randf() < 0.45:
			continue                                          ## thicker along the fence
		var dens := gnoise.get_noise_2d(x * 3.0, z * 3.0)              ## clumps: some corners are thick, others bare
		if dens < -0.05 and gr.randf() < 0.75:
			continue
		var sc := gr.randf_range(0.5, 1.15) * (0.8 + 0.5 * clampf(dens + 0.5, 0.0, 1.0))
		xs.append(Transform3D(Basis(Vector3.UP, gr.randf() * TAU).scaled(Vector3(sc, sc * gr.randf_range(0.7, 1.3), sc)), Vector3(x, ground_at(x, z) - 0.03, z)))
	# the open slopes within a couple of hundred metres
	var tries := 0
	var added := 0
	while added < 380 and tries < 6000:
		tries += 1
		var x2 := gr.randf_range(-200.0, 200.0)
		var z2 := gr.randf_range(-170.0, 240.0)
		var p2 := Vector2(x2, z2)
		if not _forest_ok(p2) or in_yard(p2):
			continue
		if tree_near(p2, 2.0) and gr.randf() < 0.7:
			continue
		var dens2 := gnoise.get_noise_2d(x2, z2)
		if dens2 < 0.0 and gr.randf() < 0.8:
			continue
		var sc2 := gr.randf_range(0.5, 1.2)
		xs.append(Transform3D(Basis(Vector3.UP, gr.randf() * TAU).scaled(Vector3(sc2, sc2, sc2)), Vector3(x2, ground_at(x2, z2) - 0.03, z2)))
		added += 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "DryGrass"
	mmi.multimesh = mm
	var gm := StandardMaterial3D.new()
	gm.vertex_color_use_as_albedo = true
	gm.roughness = 1.0
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	gm.disable_receive_shadows = true
	mmi.material_override = gm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 110.0
	mmi.visibility_range_end_margin = 20.0
	add_child(mmi)

var _nature: StandardMaterial3D

## The shared material of the painted rocks and shrubs (their colours are in the vertices).
var _bank: StandardMaterial3D = null

## The ploughed snow heaped along the roads: the very same pixel snow as the ground (triplanar in world space), matte, not the lifted rock material.
func _bank_mat() -> StandardMaterial3D:
	if _bank == null:
		_bank = StandardMaterial3D.new()
		_bank.vertex_color_use_as_albedo = true
		_bank.roughness = 1.0
		_bank.metallic_specular = 0.0
		_bank.cull_mode = BaseMaterial3D.CULL_DISABLED
		_bank.albedo_color = Color(0.7, 0.71, 0.74)
		var tex := load("res://assets/textures/T_snow_pixel.png") as Texture2D
		if tex != null:
			_bank.albedo_texture = tex
			_bank.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			_bank.uv1_triplanar = true
			_bank.uv1_world_triplanar = true
			_bank.uv1_scale = Vector3(0.09, 0.09, 0.09)
	return _bank

func _nature_mat() -> StandardMaterial3D:
	if _nature == null:
		_nature = StandardMaterial3D.new()
		_nature.vertex_color_use_as_albedo = true
		_nature.roughness = 0.95
		_nature.cull_mode = BaseMaterial3D.CULL_DISABLED
	_nature.albedo_color = Color(1.7, 1.7, 1.75)            ## the painted rocks and shrubs were near-black in the shade of the trees under the calmer light: lifted to a readable grey
	return _nature

## The town's own streets (the loop round the plaza and the south road): ploughed snow heaped along both kerbs with gaps at junctions, doors and yards, and a lamp post every
## so often. Uses the same banks as the cabin road.
func _build_town_streets() -> void:
	var gn := FastNoiseLite.new()
	gn.seed = 97
	gn.frequency = 0.07
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(0.82, 0.83, 0.87)
	var blue := Color(0.64, 0.7, 0.8)
	var lamps := 0
	for pts: Array[Vector2] in [loop_world, SOUTH]:
		var half := 2.4 if pts == loop_world else 2.0
		var travelled := 0.0
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var seg := a.distance_to(b)
			if seg < 0.01:
				continue
			var tg := (b - a) / seg
			for sgn: float in [-1.0, 1.0]:
				var nr := Vector2(-tg.y, tg.x) * sgn
				var prev: Array = []
				## first pass: which samples may carry a heap (not on a road, a tree or a yard); the second pass tapers every run to nothing at both of its ends,
				## so a bank never stops as an open cut (it used to end at full height wherever a tree, yard or gap in the noise broke it)
				var count := int(floor(seg / 1.8)) + 1
				var ok: Array[bool] = []
				for k in count:
					var pk := a + tg * (k * 1.8) + nr * (half + 1.2)
					var good := gn.get_noise_1d((travelled + k * 1.8) * 1.0 + sgn * 70.0) >= -0.35 and road_distance(pk) >= 3.0 and not tree_near(pk, 1.0)
					if good:
						for fp in footprints:
							if fp.grow(1.2).has_point(pk):
								good = false
								break
					ok.append(good)
				for k in count:
					var d := k * 1.8
					var pos := a + tg * d
					var amp := gn.get_noise_1d((travelled + d) * 1.0 + sgn * 70.0)
					var c1 := pos + nr * (half + 1.2)
					if not ok[k]:
						prev = []
						continue
					var r1 := 0
					while r1 < 3 and k - r1 - 1 >= 0 and ok[k - r1 - 1]:
						r1 += 1
					var r2 := 0
					while r2 < 3 and k + r2 + 1 < count and ok[k + r2 + 1]:
						r2 += 1
					var run_fade := smoothstep(0.0, 3.0, float(mini(r1, r2)))
					## At a corner each segment's banks used to stop dead (a dark angular slab) and overlap on the inside of the turn: fade the heap out toward the ends
					var fade := 1.0
					if i > 0:
						fade = minf(fade, d / 3.0)
					if i < pts.size() - 2:
						fade = minf(fade, (seg - d) / 3.0)
						var tg2 := (pts[i + 2] - pts[i + 1]).normalized()
						if nr.dot(tg2) > 0.2:                      ## inside of the turn: the neighbour's bank already covers it
							fade = minf(fade, (seg - d) / 6.0 - 0.3)
					if fade < 0.12:
						prev = []
						continue
					var hgt := (0.3 + 0.28 * (amp + 1.0) * 0.5 + 0.1 * gn.get_noise_1d((travelled + d) * 3.0)) * smoothstep(0.0, 1.0, fade) * run_fade
					var c0 := pos + nr * (half + 0.15)
					var c2 := pos + nr * (half + 2.3)
					var jit := nr * (0.3 * gn.get_noise_1d((travelled + d) * 4.0 + sgn * 31.0))
					c1 += jit
					c2 += jit * 0.6
					hgt *= 0.75 + 0.5 * (gn.get_noise_1d((travelled + d) * 6.0 + sgn * 9.0) * 0.5 + 0.5)
					var row := [Vector3(c0.x, ground_at(c0.x, c0.y) + 0.02, c0.y), Vector3(c1.x, ground_at(c1.x, c1.y) + hgt, c1.y), Vector3(c2.x, ground_at(c2.x, c2.y) - 0.05, c2.y)]
					if prev.size() == 3:
						for e in 2:
							var qa: Vector3 = prev[e]
							var qb: Vector3 = prev[e + 1]
							var qc: Vector3 = row[e]
							var qd: Vector3 = row[e + 1]
							var col_a := blue if e == 0 else white
							var col_b := white if e == 0 else blue
							for tri: Array in [[qa, qc, qb, col_a, col_a, col_b], [qb, qc, qd, col_b, col_a, col_b]]:
								var n: Vector3 = ((tri[1] as Vector3) - (tri[0] as Vector3)).cross((tri[2] as Vector3) - (tri[0] as Vector3)).normalized()
								if n.y < 0.0:
									n = -n
									var t1: Vector3 = tri[1]
									tri[1] = tri[2]
									tri[2] = t1
									var t2: Color = tri[4]
									tri[4] = tri[5]
									tri[5] = t2
								for j: int in [0, 2, 1]:             ## Godot front faces are clockwise seen from outside: the old order drew the heap as back faces lit from below (a dark slab)
									st.set_normal((n + Vector3.UP * 0.45).normalized())            ## leaned up a little: the sides shade as a heap you can see, not flat like the ground (note 22) and not as a dark wall
									st.set_color(tri[3 + j])
									st.add_vertex(tri[j])
					prev = row
			# a lamp every ~30 m on the outer kerb of the loop
			var lamp_at := 14.0
			while lamp_at < seg and pts == loop_world:
				var lp := a + tg * lamp_at + Vector2(tg.y, -tg.x) * (half + 0.6)
				var blocked2 := road_distance(lp) < 2.6
				for fp in footprints:
					if fp.grow(1.0).has_point(lp):
						blocked2 = true
						break
				if not blocked2:
					Kit.lamp_post(self, Vector3(lp.x, ground_at(lp.x, lp.y), lp.y), false)
					lamps += 1
				lamp_at += 30.0
			travelled += seg
	var bank := MeshInstance3D.new()
	bank.name = "TownBanks"
	bank.mesh = st.commit()
	bank.material_override = _bank_mat()
	bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF          ## a long low heap threw a hard dark band across its own road-side slope
	bank.set_meta("lamps", lamps)
	add_child(bank)

## Snow banks along both sides of the cabin road (heaped by the ploughs, uneven, with gaps), reflector posts every few metres (white on the left, red on the right) and a
## yellow warning sign before each sharp bend.
func _build_road_details() -> void:
	var len_total := road_length()
	var gn := FastNoiseLite.new()
	gn.seed = 61
	gn.frequency = 0.09
	var half := 2.3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var white := Color(0.82, 0.83, 0.87)
	var blue := Color(0.64, 0.7, 0.8)
	var step := 2.0
	var count := int(ceilf(len_total / step))
	for sgn: float in [-1.0, 1.0]:
		## first pass: where a heap may stand. Gaps where the plough left the verge bare, and wherever the heap would land on another road (the junction with the
		## town streets, the inside of a sharp bend), so it never runs across a road or stops dead as a dark slab there.
		var ok: Array[bool] = []
		for k in count:
			var s := k * step
			var rp0 := road_point(s)
			var nr0 := Vector2(-(rp0["tan"] as Vector2).y, (rp0["tan"] as Vector2).x) * sgn
			var heap: Vector2 = (rp0["pos"] as Vector2) + nr0 * (half + 1.25)
			ok.append(gn.get_noise_1d(s * 1.0 + sgn * 100.0) >= -0.45 and road_distance(heap) > half + 0.6 and road_distance(heap + nr0 * 0.85) > half + 0.6)
		var prev: Array = []
		for k in count:
			var s_d := k * step
			if not ok[k]:
				prev = []
				continue
			## fade the heap down toward both ends of each run (~5 m), so it tapers into the snow instead of ending in a wall
			var run_end := 0
			while run_end < 3 and k - run_end - 1 >= 0 and ok[k - run_end - 1]:
				run_end += 1
			var run_end2 := 0
			while run_end2 < 3 and k + run_end2 + 1 < count and ok[k + run_end2 + 1]:
				run_end2 += 1
			var fade := smoothstep(0.0, 3.0, float(mini(run_end, run_end2)))
			if fade < 0.05:
				fade = 0.05
			var rp := road_point(s_d)
			var pos: Vector2 = rp["pos"]
			var tg: Vector2 = rp["tan"]
			var nr := Vector2(-tg.y, tg.x) * sgn
			var amp := gn.get_noise_1d(s_d * 1.0 + sgn * 100.0)
			var hgt := (0.35 + 0.32 * (amp + 1.0) * 0.5 + 0.12 * gn.get_noise_1d(s_d * 3.0)) * fade
			var c0 := pos + nr * (half + 0.15)
			var c1 := pos + nr * (half + 1.25)
			var c2 := pos + nr * (half + 2.4)
			var jit := nr * (0.3 * gn.get_noise_1d(s_d * 4.0 + sgn * 31.0))             ## the heap wanders sideways and in height: irregular, not an extruded strip
			c1 += jit
			c2 += jit * 0.6
			hgt *= 0.75 + 0.5 * (gn.get_noise_1d(s_d * 6.0 + sgn * 9.0) * 0.5 + 0.5)
			var row := [Vector3(c0.x, ground_at(c0.x, c0.y) + 0.02, c0.y), Vector3(c1.x, ground_at(c1.x, c1.y) + hgt, c1.y), Vector3(c2.x, ground_at(c2.x, c2.y) - 0.05, c2.y)]
			if prev.size() == 3:
				for e in 2:
					var a: Vector3 = prev[e]
					var b: Vector3 = prev[e + 1]
					var c: Vector3 = row[e]
					var d: Vector3 = row[e + 1]
					var col_a := blue if e == 0 else white
					var col_b := white if e == 0 else blue
					for tri: Array in [[a, c, b, col_a, col_a, col_b], [b, c, d, col_b, col_a, col_b]]:
						var n: Vector3 = ((tri[1] as Vector3) - (tri[0] as Vector3)).cross((tri[2] as Vector3) - (tri[0] as Vector3)).normalized()
						if n.y < 0.0:
							n = -n
							var t1: Vector3 = tri[1]
							tri[1] = tri[2]
							tri[2] = t1
							var t2: Color = tri[4]
							tri[4] = tri[5]
							tri[5] = t2
						for j: int in [0, 2, 1]:
							st.set_normal((n + Vector3.UP * 0.45).normalized())
							st.set_color(tri[3 + j])
							st.add_vertex(tri[j])
			prev = row
	var bank := MeshInstance3D.new()
	bank.name = "SnowBanks"
	bank.mesh = st.commit()
	bank.material_override = _bank_mat()
	bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF          ## a long low heap threw a hard dark band across its own road-side slope
	add_child(bank)
	# reflector posts
	var wood := Color(0.36, 0.25, 0.16)
	var pm := BoxMesh.new()
	pm.size = Vector3(0.12, 1.3, 0.12)
	var post_mm := MultiMesh.new()
	post_mm.transform_format = MultiMesh.TRANSFORM_3D
	post_mm.mesh = pm
	var refl_mm := MultiMesh.new()
	refl_mm.transform_format = MultiMesh.TRANSFORM_3D
	var rq := BoxMesh.new()
	rq.size = Vector3(0.16, 0.16, 0.03)
	refl_mm.mesh = rq
	var posts: Array[Transform3D] = []
	var refl: Array[Transform3D] = []
	var refl_col: Array[Color] = []
	var d := 14.0
	var side := 1.0
	while d < len_total - 10.0:
		var rp2 := road_point(d)
		var pp: Vector2 = rp2["pos"]
		var tt: Vector2 = rp2["tan"]
		var nn := Vector2(-tt.y, tt.x) * side
		var q := pp + nn * (half + 0.45)
		if road_distance(pp) < 3.0:
			var gy := ground_at(q.x, q.y)
			var yaw := atan2(tt.x, tt.y)
			posts.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(q.x, gy + 0.65, q.y)))
			refl.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(q.x, gy + 1.0, q.y) - Vector3(tt.x, 0, tt.y) * 0.0 + Vector3(0, 0, 0)))
			refl_col.append(Color(0.9, 0.12, 0.1) if side > 0.0 else Color(0.95, 0.95, 0.9))
		side = -side
		d += 22.0
	post_mm.instance_count = posts.size()
	refl_mm.use_colors = true
	refl_mm.instance_count = refl.size()
	for i in posts.size():
		post_mm.set_instance_transform(i, posts[i])
		refl_mm.set_instance_transform(i, refl[i])
		refl_mm.set_instance_color(i, refl_col[i])
	var pmi := MultiMeshInstance3D.new()
	pmi.multimesh = post_mm
	pmi.material_override = Kit.mat(wood)
	pmi.visibility_range_end = 180.0
	add_child(pmi)
	var rmi := MultiMeshInstance3D.new()
	rmi.multimesh = refl_mm
	var rm := StandardMaterial3D.new()
	rm.vertex_color_use_as_albedo = true
	rm.emission_enabled = true
	rm.emission = Color(0.6, 0.3, 0.3)
	rm.emission_energy_multiplier = 0.25
	rmi.material_override = rm
	rmi.visibility_range_end = 180.0
	add_child(rmi)
	# warning signs before the sharp bends
	var s_w := 20.0
	var last_sign := -100.0
	while s_w < len_total - 30.0:
		var ta: Vector2 = road_point(s_w)["tan"]
		var tb: Vector2 = road_point(s_w + 26.0)["tan"]
		if absf(ta.angle_to(tb)) > 0.8 and s_w - last_sign > 40.0:
			last_sign = s_w
			var rp3 := road_point(s_w)
			var p3: Vector2 = rp3["pos"]
			var nrm3 := Vector2(-ta.y, ta.x) * (-1.0 if ta.angle_to(tb) > 0.0 else 1.0)
			var sp := p3 + nrm3 * (half + 0.9)
			var sy := ground_at(sp.x, sp.y)
			var sign_root := Node3D.new()
			sign_root.position = Vector3(sp.x, sy, sp.y)
			sign_root.rotation.y = atan2(ta.x, ta.y) + PI
			add_child(sign_root)
			Kit.box(sign_root, Vector3(0, 1.0, 0), Vector3(0.1, 2.0, 0.1), Color(0.32, 0.32, 0.34), false)
			var dia := Kit.box(sign_root, Vector3(0, 2.1, 0.07), Vector3(0.75, 0.75, 0.04), Color(0.95, 0.75, 0.12), false)
			dia.rotation_degrees.z = 45.0
			var arrow := Kit.box(sign_root, Vector3(0, 2.1, 0.1), Vector3(0.1, 0.42, 0.02), Color(0.1, 0.1, 0.1), false)
			arrow.rotation_degrees.z = -35.0 if ta.angle_to(tb) > 0.0 else 35.0
			Kit.box(sign_root, Vector3(0, 2.48, 0.07), Vector3(0.42, 0.06, 0.05), Color(0.6, 0.62, 0.66), false)
		s_w += 6.0

## The town square (note 31): four small spruces at its corners, two more picnic tables, and two little cafe tables with chairs, all with snow
## on them. Everything is solid.
func _build_plaza_dressing() -> void:
	var town := get_node_or_null("Town") as Node3D
	if town == null:
		return
	var pz := Vector3(TOWN.x, ground_at(TOWN.x, TOWN.y) + 0.16, TOWN.y)
	var spruces: Array = []
	for c: Vector2 in [Vector2(-12.5, -6.5), Vector2(12.5, -6.5), Vector2(-12.5, 6.5), Vector2(12.5, 6.5)]:
		var sc := 0.55 + 0.1 * absf(sin(c.x + c.y))
		spruces.append(Transform3D(Basis(Vector3.UP, c.x * 0.37).scaled(Vector3(sc, sc, sc)), pz + Vector3(c.x, -0.04, c.y)))
		_solid_post(pz + Vector3(c.x, 0, c.y), 0.45, 3.0)
		Kit.snow_pile(town, pz + Vector3(c.x, -0.1, c.y), 1.1, 0.35)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tree_meshes[0]
	mm.instance_count = spruces.size()
	for i in spruces.size():
		mm.set_instance_transform(i, spruces[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "PlazaSpruces"
	mmi.multimesh = mm
	mmi.material_override = tree_mats[0]
	add_child(mmi)
	for spec: Vector3 in [Vector3(-8.5, 3.5, 0.2), Vector3(-2.0, -6.0, -0.15)]:
		HouseKit.place(town, "picnic", pz + Vector3(spec.x, -0.02, spec.y), spec.z, Vector3(2.4, 1.1, 1.8))
		Kit.box(town, pz + Vector3(spec.x, 0.45, spec.y), Vector3(2.2, 0.9, 1.6), Color.WHITE, true, false).rotation.y = spec.z
	var wood := Color(0.42, 0.3, 0.2)
	for t: Vector3 in [Vector3(9.0, 4.5, 0.3), Vector3(-10.5, -2.5, 1.1)]:
		var root := Node3D.new()
		root.position = pz + Vector3(t.x, 0.0, t.y)
		root.rotation.y = t.z
		town.add_child(root)
		Kit.cyl(root, Vector3(0, 0.38, 0), 0.06, 0.76, Color(0.2, 0.2, 0.22))
		Kit.cyl(root, Vector3(0, 0.03, 0), 0.28, 0.06, Color(0.2, 0.2, 0.22))
		Kit.cyl(root, Vector3(0, 0.78, 0), 0.5, 0.05, wood)
		Kit.cyl(root, Vector3(0, 0.82, 0), 0.47, 0.04, Kit.SNOW_C)
		for k in 3:
			var a := TAU * k / 3.0 + 0.4
			var ch := Node3D.new()
			ch.position = Vector3(cos(a) * 0.85, 0, sin(a) * 0.85)
			ch.rotation.y = -a - PI * 0.5
			root.add_child(ch)
			Kit.box(ch, Vector3(0, 0.45, 0), Vector3(0.44, 0.05, 0.44), wood, false)
			Kit.box(ch, Vector3(0, 0.49, 0), Vector3(0.4, 0.04, 0.4), Kit.SNOW_C, false)
			Kit.box(ch, Vector3(0, 0.74, 0.2), Vector3(0.44, 0.5, 0.05), wood, false)
			Kit.box(ch, Vector3(0, 1.0, 0.2), Vector3(0.46, 0.04, 0.08), Kit.SNOW_C, false)
			for lx: float in [-0.18, 0.18]:
				for lz: float in [-0.18, 0.18]:
					Kit.box(ch, Vector3(lx, 0.22, lz), Vector3(0.05, 0.45, 0.05), wood, false)
		Kit.box(root, Vector3(0, 0.5, 0), Vector3(2.0, 1.0, 2.0), Color.WHITE, true, false)

## Greenery in town, not crazy like the forest: bushes, ferns, grass, stones, stumps, fallen logs and a few small trees clustered around the buildings.
func _build_town_vegetation() -> void:
	var specs := {
		"bush": ["res://assets/nature/PL_evergreen.glb", 0.9, 1.3],        ## PL_ plants: height in metres
		"snowbush": ["res://assets/nature/PL_snowbush.glb", 0.8, 1.1],
		"fern": ["res://assets/nature/PL_juniper.glb", 0.5, 0.8],
		"grass": ["res://assets/nature/PL_twig.glb", 0.8, 1.2],
		"stump": ["tree:stump", 0.8, 1.1],
		"log": ["tree:log", 1.0, 1.3],
	}
	var plaza := Rect2(TOWN.x - 20.0, TOWN.y - 13.0, 40.0, 26.0)
	var lists := {}
	for k in specs:
		lists[k] = []
	lists["spruce"] = []
	lists["snag"] = []
	var kinds := ["bush", "snowbush", "berry", "fern", "grass", "grass", "stump", "stump", "spruce", "spruce", "log", "snag"]
	var pts: Array[Vector2] = []
	for fp in footprints:
		if water_fps.has(fp):
			continue                                         ## the river's footprints keep plants off the water; they are not yards to plant round
		for k in 14:
			pts.append(Vector2(rng.randf_range(fp.position.x - 9.0, fp.end.x + 9.0), rng.randf_range(fp.position.y - 9.0, fp.end.y + 9.0)))
	for k in 220:
		pts.append(Vector2(rng.randf_range(TOWN.x - TOWN_HALF.x, TOWN.x + TOWN_HALF.x), rng.randf_range(TOWN.y - TOWN_HALF.y, TOWN.y + TOWN_HALF.y)))
	for q in pts:
		if not in_town(q, -4.0) or plaza.grow(3.0).has_point(q) or road_distance(q) < 6.0 or Waterways.water_distance(q) < 2.5:
			continue
		var blocked := false
		for fp in footprints:
			if fp.grow(4.5).has_point(q):                  ## well clear of walls and doorways: the bushes and stones are solid
				blocked = true
				break
		if blocked:
			continue
		var kind: String = kinds[rng.randi() % kinds.size()]
		var y := ground_at(q.x, q.y)
		var yaw := rng.randf() * TAU
		if kind == "spruce":
			var sc := rng.randf_range(0.4, 0.8)
			(lists[kind] as Array).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(q.x, y, q.y)))
		elif kind == "snag":
			var sc2 := rng.randf_range(0.35, 0.6)
			(lists[kind] as Array).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc2, sc2, sc2)), Vector3(q.x, y, q.y)))
		elif kind == "berry":
			_add_berry_bush(Vector3(q.x, y - 0.03, q.y), yaw, rng.randf_range(1.0, 1.25))
		else:
			var sp: Array = specs[kind]
			var sc3 := rng.randf_range(float(sp[1]), float(sp[2]))
			var lift := 0.0
			if String(sp[0]).contains("/PL_"):
				var pbox := _plant_box(String(sp[0]))
				sc3 /= maxf(pbox.size.y, 0.01)
				lift = -pbox.position.y * sc3
			if kind == "log":
				lift = 0.17 * sc3
			(lists[kind] as Array).append(Transform3D(_decor_basis(String(sp[0]), yaw, sc3), Vector3(q.x, y - 0.03 + lift, q.y)))
	for kind: String in lists:
		var xs: Array = lists[kind]
		if xs.is_empty():
			continue
		var mesh: Mesh = null
		var material: Material = null
		if kind == "spruce":
			mesh = tree_meshes[0]
			material = tree_mats[0]
		elif kind == "snag":
			mesh = tree_meshes[2]
			material = tree_mat
		else:
			mesh = _decor_mesh(String((specs[kind] as Array)[0]))
			if String((specs[kind] as Array)[0]).contains("/nature/") and not String((specs[kind] as Array)[0]).contains("/PL_"):
				material = _nature_mat()
		if mesh == null:
			continue
		if kind in ["spruce", "snag"]:
			for xf: Transform3D in xs:
				_solid_post(xf.origin, 0.45, 3.0)                      ## a small tree: you walk round its trunk
		elif kind in ["bush", "snowbush", "mossy", "stone", "stump", "log"]:
			var box_k := mesh.get_aabb()
			for xf2: Transform3D in xs:
				var sk := xf2.basis.get_scale().x
				var rad := minf(box_k.size.x, box_k.size.z) * 0.5 * sk * 0.8
				if rad >= 0.25 and box_k.size.y * sk >= 0.3:            ## only what is big enough to bump into
					_solid_post(xf2.origin, rad, maxf(box_k.size.y * sk, 0.5))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if material != null:
			mmi.material_override = material
		mmi.visibility_range_end = 220.0
		add_child(mmi)

## Gives trees close to the player a collider (so the crosshair can hit them) and drops the ones left behind.
func _refresh_trees() -> void:
	_check_regrowth()
	_check_berries()
	_update_near_trees()
	var p := player.global_position
	var p2 := Vector2(p.x, p.z)
	var gx := int(floor(p.x / 50.0))
	var gz := int(floor(p.z / 50.0))
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var lst = tree_grid.get(Vector2i(gx + dx, gz + dz))
			if lst == null:
				continue
			for i: int in lst:
				if tree_alive[i] == 0 or active.has(i):
					continue
				if p2.distance_to(Vector2(tree_pos[i].x, tree_pos[i].z)) >= ACTIVE_NEAR:
					continue
				var t := ChoppableTree.new()
				var kind := tree_kind[i]
				var sc := tree_scale[i]
				var ht := 12.0 * sc
				var hp := 110.0 * sc
				var lg := 3 if sc < 1.0 else 4
				if kind == 1:
					ht = 16.0 * sc
				elif kind == 2:
					hp = 70.0 * sc
					lg = 1
				elif kind == 3:
					ht = 11.0 * sc
					hp = 80.0 * sc
					lg = 2
				t.setup(i, ht, hp, lg)
				t.position = tree_pos[i]
				t.felled.connect(_on_felled)
				t.hit.connect(_on_tree_hit)
				add_child(t)
				active[i] = t
	for i in active.keys():
		if p2.distance_to(Vector2(tree_pos[i].x, tree_pos[i].z)) > ACTIVE_FAR:
			(active[i] as ChoppableTree).queue_free()
			active.erase(i)

func _on_tree_hit(tree: ChoppableTree, from: Vector3) -> void:
	var i := tree.index
	var away := tree.global_position - from
	away.y = 0.0
	away = away.normalized()
	var axis := Vector3.UP.cross(away).normalized()
	var base := _tree_xform(i)
	var tw := create_tween()
	tw.tween_method(func(t: float) -> void:
		if tree_alive[i] == 1:
			_set_tree(i, Transform3D(Basis(axis, sin(t * TAU * 3.0) * 0.025 * (1.0 - t)) * base.basis, base.origin)), 0.0, 1.0, 0.3)
	tw.tween_callback(func() -> void:
		if tree_alive[i] == 1:
			_set_tree(i, base))

func _on_felled(tree: ChoppableTree, from: Vector3) -> void:
	if audio != null:
		audio.tree_fall()
	var i := tree.index
	tree_alive[i] = 0
	felled_at[i] = s.minutes
	active.erase(i)
	var away := tree.global_position - from
	away.y = 0.0
	away = away.normalized()
	var base := _tree_xform(i)
	_set_tree(i, Transform3D(Basis().scaled(Vector3(0.0001, 0.0001, 0.0001)), base.origin))
	var count := tree.log_count
	tree.queue_free()
	_spawn_stump(i)
	# the felled tree is a heavy rigid body hinged on its own stump: it topples under its weight, hits the ground (hills, bumps and all), bounces and settles; then it is cut into logs
	var sc: float = tree_scale[i]
	var hinge_pos := base.origin + Vector3(0, STUMP_H * sc, 0)
	var fell := RigidBody3D.new()
	fell.mass = 350.0 * sc
	fell.collision_layer = 8
	fell.collision_mask = 1
	fell.linear_damp = 0.25
	fell.angular_damp = 0.8
	fell.continuous_cd = true
	var fpm := PhysicsMaterial.new()
	fpm.friction = 0.9
	fpm.bounce = 0.06
	fell.physics_material_override = fpm
	add_child(fell)
	fell.global_transform = Transform3D(Basis(Vector3.UP, tree_yaw[i]), hinge_pos)
	var fmi := MeshInstance3D.new()
	fmi.mesh = tree_fall_meshes[tree_slot[i]]
	fmi.scale = Vector3.ONE * sc
	fell.add_child(fmi)
	var tree_len := maxf(4.0, (tree_fall_meshes[tree_slot[i]] as ArrayMesh).get_aabb().size.y * sc)
	var fcs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45 * sc
	cap.height = tree_len * 0.92
	fcs.shape = cap
	fcs.position.y = tree_len * 0.46
	fell.add_child(fcs)
	var axis := Vector3.UP.cross(away).normalized()
	var joint := PinJoint3D.new()
	add_child(joint)
	joint.global_position = hinge_pos
	if stump_nodes.has(i):
		joint.node_a = (stump_nodes[i] as Node).get_path()
	joint.node_b = fell.get_path()
	fell.angular_velocity = axis * 0.45
	fall_bodies += 1
	_settle_felled(fell, joint, hinge_pos, away, count, 0.0)

var fall_bodies := 0                                   ## trees felled so far (read by the tests)

## Polls the falling tree: the hinge lets go once it has tipped well over, and when it has come to rest (or a few seconds have passed) it is cut into logs where it lies.
func _settle_felled(fell: RigidBody3D, joint: PinJoint3D, hinge_pos: Vector3, away: Vector3, count: int, elapsed: float) -> void:
	get_tree().create_timer(0.2).timeout.connect(func() -> void:
		if not is_instance_valid(fell):
			return
		var t := elapsed + 0.2
		var up := fell.global_transform.basis.y
		if is_instance_valid(joint) and (up.y < 0.3 or t > 1.6):
			joint.queue_free()                         ## it has tipped over: let it go, so it can land and roll
		var still := fell.linear_velocity.length() < 0.4 and fell.angular_velocity.length() < 0.35
		if (still and t > 1.6) or t > 3.4:
			var origin := fell.global_position
			var dir := up
			if dir.y > 0.8:
				dir = (Vector3(away.x, 0.0, away.z).normalized() * 0.9 + Vector3.UP * 0.1).normalized()      ## stuck upright (should not happen): lay it down
			var flat := Vector3(dir.x, 0.0, dir.z).normalized()
			if is_instance_valid(joint):
				joint.queue_free()
			fell.queue_free()
			if audio != null:
				audio.chop()
			for k in count:
				var lp := origin + (flat if flat.length() > 0.1 else away) * (1.6 + k * 1.5)
				spawn_log(Vector3(lp.x, ground_at(lp.x, lp.z) + 0.8, lp.z))
		else:
			_settle_felled(fell, joint, hinge_pos, away, count, t))

## A log cut from the tree itself: the pine's own bark texture (a patch of it, taken from the trunk's UVs) round the sides, and the pale rings of the cut on both ends.
var _log_mesh_cache: ArrayMesh = null

func _log_mesh() -> ArrayMesh:
	if _log_mesh_cache != null:
		return _log_mesh_cache
	var radius := 0.2
	var length := 1.2
	var sides := 12
	# where the trunk's bark lies in the tree texture
	var umin := 0.0
	var umax := 1.0
	var vmin := 0.0
	var vmax := 1.0
	var has_uv := false
	if not tree_stump_meshes.is_empty():
		var sa := (tree_stump_meshes[0] as ArrayMesh).surface_get_arrays(0)
		if sa[Mesh.ARRAY_TEX_UV] != null:
			var uvs: PackedVector2Array = sa[Mesh.ARRAY_TEX_UV]
			var vv: PackedVector3Array = sa[Mesh.ARRAY_VERTEX]
			# the bark: the middle of the UVs of the trunk just above the ground (a small patch, so it reads as bark and not as the needles around it)
			var sum := Vector2.ZERO
			var cnt := 0
			for k in vv.size():
				if vv[k].y > 0.05 and vv[k].y < 0.5:
					sum += uvs[k]
					cnt += 1
			if cnt > 3:
				var mid := sum / float(cnt)
				var spread := 0.0
				for k in vv.size():
					if vv[k].y > 0.05 and vv[k].y < 0.5:
						spread = maxf(spread, (uvs[k] - mid).length())
				var half := clampf(spread, 0.012, 0.045)
				umin = mid.x - half
				umax = mid.x + half
				vmin = mid.y - half
				vmax = mid.y + half
				has_uv = true
	var side_v := PackedVector3Array()
	var side_n := PackedVector3Array()
	var side_uv := PackedVector2Array()
	for k in sides:
		var a0 := TAU * float(k) / float(sides)
		var a1 := TAU * float(k + 1) / float(sides)
		var p00 := Vector3(cos(a0) * radius, -length * 0.5, sin(a0) * radius)
		var p10 := Vector3(cos(a1) * radius, -length * 0.5, sin(a1) * radius)
		var p01 := Vector3(cos(a0) * radius, length * 0.5, sin(a0) * radius)
		var p11 := Vector3(cos(a1) * radius, length * 0.5, sin(a1) * radius)
		var n0 := Vector3(cos(a0), 0, sin(a0))
		var n1 := Vector3(cos(a1), 0, sin(a1))
		var u0 := 2.0 * float(k) / float(sides)                 ## the bark texture wraps twice round the log and 1.5 times along it
		var u1 := 2.0 * float(k + 1) / float(sides)
		var vmax_ := 1.5
		for e: Array in [[p00, n0, Vector2(u0, vmax_)], [p10, n1, Vector2(u1, vmax_)], [p01, n0, Vector2(u0, 0.0)], [p10, n1, Vector2(u1, vmax_)], [p11, n1, Vector2(u1, 0.0)], [p01, n0, Vector2(u0, 0.0)]]:      ## clockwise seen from outside (Godot's front face): the sides were wound the other way, so only their insides showed
			side_v.append(e[0])
			side_n.append(e[1])
			side_uv.append(e[2])
	var out := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = side_v
	arrays[Mesh.ARRAY_NORMAL] = side_n
	arrays[Mesh.ARRAY_TEX_UV] = side_uv
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var bark := StandardMaterial3D.new()
	var bark_tex := load("res://assets/textures/T_bark_pixel.png") as Texture2D
	if bark_tex != null:
		bark.albedo_texture = bark_tex
		bark.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	else:
		bark.albedo_color = Color(0.5, 0.35, 0.22)
	bark.roughness = 1.0
	bark.metallic_specular = 0.0
	out.surface_set_material(0, bark)
	var cap_v := PackedVector3Array()
	var cap_n := PackedVector3Array()
	var cap_uv := PackedVector2Array()
	for end in [-1.0, 1.0]:
		var yy: float = end * length * 0.5
		for k in sides:
			var a0 := TAU * float(k) / float(sides)
			var a1 := TAU * float(k + 1) / float(sides)
			var pts := [Vector3(0, yy, 0), Vector3(cos(a0) * radius, yy, sin(a0) * radius), Vector3(cos(a1) * radius, yy, sin(a1) * radius)]
			if end < 0.0:
				pts = [pts[0], pts[2], pts[1]]
			for pt: Vector3 in pts:
				cap_v.append(pt)
				cap_n.append(Vector3(0, end, 0))
				cap_uv.append(Vector2(0.5 + pt.x / (2.0 * radius), 0.5 + pt.z / (2.0 * radius)))
	var carr := []
	carr.resize(Mesh.ARRAY_MAX)
	carr[Mesh.ARRAY_VERTEX] = cap_v
	carr[Mesh.ARRAY_NORMAL] = cap_n
	carr[Mesh.ARRAY_TEX_UV] = cap_uv
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, carr)
	var wm := StandardMaterial3D.new()
	wm.albedo_texture = _ring_texture()
	wm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	wm.roughness = 1.0
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	out.surface_set_material(1, wm)
	_log_mesh_cache = out
	return out

func spawn_log(pos: Vector3) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.position = pos
	rb.mass = 8.0
	rb.linear_damp = 1.1                                 ## logs drop, roll a little and stop: slow enough to catch
	rb.angular_damp = 4.5
	rb.continuous_cd = true
	var lpm := PhysicsMaterial.new()
	lpm.friction = 1.0
	lpm.bounce = 0.04
	rb.physics_material_override = lpm
	rb.add_to_group("log")
	var mi := MeshInstance3D.new()
	mi.mesh = _log_mesh()
	mi.rotation_degrees.z = 90.0
	rb.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.2
	sh.height = 1.2
	cs.shape = sh
	cs.rotation_degrees.z = 90.0
	rb.add_child(cs)
	add_child(rb)
	return rb

# ---- player, minimap, HUD -----------------------------------------------------------------------------------------

func _build_player() -> void:
	player = FirstPerson.new()
	player.position = Vector3(0, cabin_y + 0.4, 9.0)
	player.survival = s
	add_child(player)
	player.swung.connect(func() -> void:
		var res := apply_swing(_target())
		if audio != null and res in ["hit", "felled", "cleared", "dug", "split"]:
			audio.chop())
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
	snow.layers = 2
	snow_node = snow
	var qm := QuadMesh.new()
	qm.size = Vector2(0.07, 0.07)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_texture = Kit.new_soft_dot()                   ## round, soft flakes instead of hard squares
	sm.albedo_color = Color(1, 1, 1, 0.95)
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.material = sm
	snow.mesh = qm
	snow.scale_amount_min = 0.6
	snow.scale_amount_max = 1.7
	player.add_child(snow)
	storm_snow = CPUParticles3D.new()
	storm_snow.amount = 5000
	storm_snow.lifetime = 2.2
	storm_snow.local_coords = false
	storm_snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	storm_snow.emission_box_extents = Vector3(9, 5, 9)
	storm_snow.position = Vector3(-6, 3, 0)
	storm_snow.direction = Vector3(1.0, -0.25, 0.25)
	storm_snow.spread = 10.0
	storm_snow.initial_velocity_min = 10.0
	storm_snow.initial_velocity_max = 15.0
	storm_snow.gravity = Vector3.ZERO
	storm_snow.layers = 2
	storm_snow.emitting = false
	var sq := QuadMesh.new()
	sq.size = Vector2(0.1, 0.1)
	var sqm := StandardMaterial3D.new()
	sqm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sqm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sqm.albedo_texture = Kit.new_soft_dot()
	sqm.albedo_color = Color(1, 1, 1, 0.85)
	sqm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sq.material = sqm
	storm_snow.mesh = sq
	storm_snow.scale_amount_min = 0.6
	storm_snow.scale_amount_max = 1.5
	player.add_child(storm_snow)
	breath = CPUParticles3D.new()
	breath.one_shot = true
	breath.emitting = false
	breath.amount = 8
	breath.lifetime = 1.5
	breath.explosiveness = 1.0
	breath.local_coords = true                   ## the puff travels with the face: it does not stay where you breathed it out
	breath.position = Vector3(0, -0.2, -0.4)
	breath.direction = Vector3(0, 0.12, -1)
	breath.spread = 22.0
	breath.initial_velocity_min = 0.3
	breath.initial_velocity_max = 0.6
	breath.gravity = Vector3(0, 0.06, 0)
	breath.scale_amount_min = 0.7
	breath.scale_amount_max = 1.5
	var bq := QuadMesh.new()
	bq.size = Vector2(0.09, 0.09)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.albedo_texture = Kit.new_soft_dot()
	bm.albedo_color = Color(1, 1, 1, 0.16)
	bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bq.material = bm
	breath.mesh = bq
	breath.layers = 2
	player.cam.add_child(breath)

## The corner map is a real picture from above: an orthographic camera follows the player (north up) into a small viewport.
func _build_minimap() -> void:
	mm_vp = SubViewport.new()
	mm_vp.size = Vector2i(256, 256)
	mm_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	mm_vp.msaa_3d = Viewport.MSAA_DISABLED
	add_child(mm_vp)
	mm_cam = Camera3D.new()
	mm_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	mm_cam.size = MAP_RADIUS * 2.0
	mm_cam.near = 1.0
	mm_cam.far = 900.0
	mm_cam.cull_mask = 1
	mm_cam.rotation_degrees = Vector3(-90, 0, 0)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.18, 0.2, 0.25)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.9, 0.92, 1.0)
	e.ambient_light_energy = 0.55
	mm_cam.environment = e
	mm_vp.add_child(mm_cam)
	_update_minimap()

func _update_minimap() -> void:
	var p := player.global_position
	mm_cam.global_position = Vector3(p.x, 500.0, p.z)

const WarmFilter := preload("res://scripts/warm_filter.gd")
var warm_filter: CanvasLayer

## The ambiance filter (warm grade, vignette, halation, grain). It is a layer under the HUD, so only the 3D view is graded. F9 toggles it.
func _build_warm_filter() -> void:
	if OS.has_feature("web"):
		return                                   ## the filter reads a mipmapped copy of the screen, which breaks 3D drawing in WebGL on Godot 4.3
	warm_filter = WarmFilter.new()
	warm_filter.name = "WarmFilter"
	warm_filter.game = self
	add_child(warm_filter)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.survival = s
	hud.log_cap = econ.log_cap()
	hud.firewood_cap = econ.firewood_cap()
	hud.map_tex = mm_vp.get_texture()
	hud.map_radius = MAP_RADIUS
	hud.landmarks = landmarks
	hud.player = player
	hud.fog = fog
	layer.add_child(hud)
	var review := TimberlineReviewMode.new()                 ## F2: review mode, sticky notes about what is wrong (read with tools/review_notes.py)
	review.name = "ReviewMode"
	add_child(review)
	var layer2 := CanvasLayer.new()
	layer2.layer = 20
	add_child(layer2)
	shop_menu = ShopMenu.new()
	layer2.add_child(shop_menu)
	shop_menu.closed.connect(_on_menu_closed)
	pause_menu = PauseMenu.new()
	layer2.add_child(pause_menu)
	pause_menu.closed.connect(_on_menu_closed)
	hud.say("Day 1. Chop trees, haul logs to the furnace, keep warm. Pinecrest is down the road.")

# ---- interaction -----------------------------------------------------------------------------------------------------

func _target() -> Object:
	var hit := player.look_at_thing()
	if hit.is_empty():
		aim_pos = Vector3.INF
		return null
	aim_pos = hit["position"]
	return hit["collider"]

func prompt_for(o: Object) -> String:
	if shovel_loaded:
		return "Left click: throw the snow"
	if o == null:
		return ""
	if o.is_in_group("truck"):
		if truck_zone() == "bed":
			if logs_carried > 0:
				return "E: load logs into the bed (%d / %d)" % [truck.bed_logs, Truck.BED_CAP]
			if truck.bed_logs > 0:
				return "E: take logs from the bed (%d)" % truck.bed_logs
			return "The truck bed is empty"
		return "E: get in the truck"
	if o.is_in_group("blockage"):
		var bb := o as RoadBlock
		if bb.kind == "drift":
			return "Left click: dig out the snow" if econ.has("shovel") else "Packed snow. You need a shovel."
		return "Left click: chop up the fallen tree"
	if o.is_in_group("mound"):
		return "Left click: dig away the snow" if econ.has("shovel") else "A hump of snow and roots. You need a shovel."
	if o.is_in_group("stash"):
		return "E: store or take wood (%d firewood, %d logs kept)" % [bunker.stash_firewood, bunker.stash_logs]
	if o.is_in_group("bench"):
		return "E: use the bench saw (logs into firewood)" if bunker.powered() else "A bench saw. It needs the generator."
	if o.is_in_group("hatch"):
		return "E: open the hatch and climb down"
	if o.is_in_group("bunker_ladder"):
		return "E: climb up to the surface"
	if o.is_in_group("note"):
		return "E: read"
	if o.is_in_group("generator"):
		if not bunker.parts_fitted:
			return "E: look at the generator"
		return "E: stop the generator" if bunker.gen_on else "E: start the generator (%d L)" % int(bunker.fuel)
	if o.is_in_group("tree"):
		return "Left click: chop" if on_own_land((o as Node3D).global_position) else "Not your land"
	if o.is_in_group("counter"):
		return "E: talk (%s)" % String(o.get_meta("shop")).to_upper()
	if o.is_in_group("log"):
		return "E: pick up log" if logs_carried < econ.log_cap() else "Hands full"
	if o.is_in_group("split_wood"):
		return "E: pick up firewood" if firewood < econ.firewood_cap() else "Arms full"
	if o.is_in_group("furnace"):
		if firewood > 0:
			return "E: put firewood in the furnace"
		return "Furnace: it burns split firewood" if logs_carried > 0 else "Furnace: bring it firewood"
	if o.is_in_group("block"):
		if block_loaded:
			return "Left click: split the log"
		return "E: set a log on the block" if logs_carried > 0 else "Chopping block: bring it a log"
	if o.is_in_group("bed"):
		return "E: sleep until morning"
	if o.is_in_group("food"):
		return "E: eat canned beans (%d left)" % cans if cans > 0 else "The crate is empty"
	if o.is_in_group("berry_bush"):
		return "E: pick berries" if berries_on(o) else "Picked clean. The berries grow back in a few days."
	return ""

## Step one of shovelling: the blade bites into the snow and comes up loaded. (The shovel shows a heap; a second swing throws it.)
func _load_shovel() -> void:
	var first := not shovel_loaded
	shovel_loaded = true
	player.set_loaded(true)
	if audio != null:
		audio.dig()
	if first and not shovel_hint_shown:
		shovel_hint_shown = true
		hud.say("Scooped. Swing again to throw it: it goes where you aim, so heap it beside the road.")

var shovel_hint_shown: bool = false

## Step two: the load leaves the shovel in an arc (real physics) toward whatever the crosshair points at, up to 18 m; it melts into a pile where it lands (a bank, beside the road).
func _throw_load() -> String:
	if not s.spend_stamina(2.0):
		hud.say("Too tired to throw it. Catch your breath.")
		return "tired"
	var from := player.cam.global_position
	var dir := -player.cam.global_transform.basis.z
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 18.0)
	q.exclude = [player.get_rid()]
	q.collision_mask = 1
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var tgt: Vector3
	if hit.is_empty():
		var f := from + dir * 12.0
		tgt = Vector3(f.x, ground_at(f.x, f.z), f.z)
	else:
		tgt = hit["position"]
	var flat := Vector2(tgt.x - from.x, tgt.z - from.z)
	if flat.length() < 3.0 and flat.length() > 0.01:                 ## not at your own feet
		var pushed := Vector2(from.x, from.z) + flat.normalized() * 3.0
		tgt = Vector3(pushed.x, ground_at(pushed.x, pushed.y), pushed.y)
	var hand := from + dir * 0.7 + Vector3(0, -0.45, 0)
	snow_thrower.throw_at(hand, tgt, 11)
	shovel_loaded = false
	player.set_loaded(false)
	if audio != null:
		audio.dig()
	return "thrown"

## Axe swing at whatever the crosshair is on
## Axe swing at whatever the crosshair is on (null = air). Returns a short result word for tests.
func apply_swing(o: Object) -> String:
	if shovel_loaded:
		return _throw_load()
	if o != null and o.is_in_group("blockage"):
		var bk := o as RoadBlock
		if bk.kind == "drift":
			if not econ.has("shovel"):
				hud.say("It's packed solid. You'd need a shovel to dig this out. Pinecrest's tool shop has them.")
				return "needs_shovel"
			if not s.spend_stamina(5.0):
				hud.say("Too tired to dig. Catch your breath.")
				return "tired"
			var done := bk.hit(18.0)
			_load_shovel()
			return "cleared" if done else "dug"
		if not s.spend_stamina(econ.axe_cost()):
			hud.say("Too tired to swing. Catch your breath.")
			return "tired"
		return "cleared" if bk.hit(econ.axe_damage()) else "hit"
	if o != null and o.is_in_group("block"):
		if not block_loaded:
			return "empty"
		if firewood + wood_on_ground() + econ.split_yield() > econ.firewood_cap():
			hud.say("Your arms are full of firewood. Feed the furnace first.")
			return "full"
		if not s.spend_stamina(econ.split_cost()):
			hud.say("Too tired to swing. Catch your breath.")
			return "tired"
		_split_log(econ.split_yield())
		hud.firewood = firewood
		return "split"
	if econ.has("shovel") and o != null and o is StaticBody3D and o.get_parent() == self and not o.is_in_group("tree"):
		if not s.spend_stamina(4.0):
			hud.say("Too tired to dig. Catch your breath.")
			return "tired"
		_load_shovel()                       ## the shovel also scoops snow straight off the ground (or the road)
		return "scooped"
	if o != null and o.is_in_group("mound"):
		return bunker.dig()
	if o == null or not o.is_in_group("tree"):
		return "air"
	if not on_own_land((o as Node3D).global_position):
		hud.say("These woods belong to the town. Only the trees on your own land are yours to cut.")
		return "not_yours"
	if not s.spend_stamina(econ.axe_cost()):
		hud.say("Too tired to swing. Catch your breath.")
		return "tired"
	var tr := o as ChoppableTree
	return "felled" if tr.chop(econ.axe_damage(), player.global_position) else "hit"

func apply_interact(o: Object) -> String:
	if o == null:
		return "none"
	if o.is_in_group("truck"):
		if truck_zone() == "bed":
			return _bed_logs()
		enter_truck()
		return "truck"
	if o.is_in_group("stash"):
		return bunker.use_stash()
	if o.is_in_group("bench"):
		return bunker.use_bench()
	if o.is_in_group("hatch"):
		return bunker.enter()
	if o.is_in_group("bunker_ladder"):
		return bunker.leave()
	if o.is_in_group("note"):
		return bunker.read_note(int(o.get_meta("idx", 0)))
	if o.is_in_group("generator"):
		return bunker.use_generator()
	if o.is_in_group("log"):
		if logs_carried >= econ.log_cap():
			hud.say("Your hands are full.")
			return "full"
		logs_carried += 1
		o.queue_free()
		hud.logs = logs_carried
		return "picked"
	if o.is_in_group("counter"):
		open_shop(String(o.get_meta("shop")))
		return "shop"
	if o.is_in_group("berry_bush"):
		return pick_berries(o)
	if o.is_in_group("split_wood"):
		if firewood >= econ.firewood_cap():
			hud.say("Your arms are full of firewood. Feed the furnace first.")
			return "full"
		firewood += 1
		o.remove_from_group("split_wood")
		o.queue_free()
		hud.firewood = firewood
		return "picked"
	if o.is_in_group("block"):
		if block_loaded:
			hud.say("Swing the axe to split it.")
			return "loaded"
		if logs_carried <= 0:
			hud.say("Bring a log to split.")
			return "empty"
		logs_carried -= 1
		block_loaded = true
		block_log.visible = true
		block_log.global_rotation.y = player.rotation.y        ## the split will run away from you, under the axe
		hud.logs = logs_carried
		return "placed"
	if o.is_in_group("furnace"):
		if firewood <= 0:
			hud.say("It needs split firewood. Split a log on the chopping block." if logs_carried > 0 else "You need firewood.")
			return "empty"
		if not s.add_piece():
			hud.say("The furnace is full.")
			return "full"
		firewood -= 1
		hud.firewood = firewood
		return "fed"
	if o.is_in_group("food"):
		if cans <= 0:
			hud.say("Nothing left. You'll need breakfast in town.")
			return "empty"
		cans -= 1
		if s.furnace_burning():
			s.eat(32.0)
			s.warmth = minf(100.0, s.warmth + 6.0)
			hud.say("Beans warmed on the furnace. Much better, and you feel it in your hands.")
			return "cooked"
		s.eat(20.0)
		hud.say("Cold beans. Light the furnace and they would taste better.")
		return "ate"
	if o.is_in_group("bed"):
		s.shelter_warm = bunker != null and bunker.inside and bunker.powered()
		var slept := s.sleep()
		s.shelter_warm = false
		if not slept:
			if s.can_sleep() == "early":
				hud.say("You're not tired yet. There's work to do. Evening is the time for bed.")
				return "early"
			hud.say("Too cold to sleep. Warm up first.")
			return "cold"
		if s.last_night_cold:
			hud.say("The fire went out in the night. You wake up freezing and worn out.")
		else:
			hud.say("You slept. Day %d. You wake up hungry: breakfast in Pinecrest." % (s.day() + 1))
		_update_sky()
		autosave()
		return "slept"
	return "none"

func is_warm() -> bool:
	if driving:
		return true                           ## the cab heater
	if s.furnace_burning() and player.global_position.distance_to(furnace.global_position) < 3.5:
		return true
	if bunker != null and bunker.inside:
		return bunker.powered()                  ## the generator heats the room; without it the shelter is only out of the wind
	return player_indoors() and (s.furnace_burning() or s.heated())          ## a cabin the fire has warmed keeps you warm for a while after it dies

## In the cabin (out of the wind and the snow). The truck's cab counts too.
func player_indoors() -> bool:
	if driving:
		return true
	if bunker != null and bunker.inside:
		return true
	var p := player.global_position
	return absf(p.x) < CABIN_HALF.x and absf(p.z) < CABIN_HALF.y and absf(p.y - cabin_y) < 3.0

## How hard it is snowing where the player stands, 0..1, from the day's weather.
func precip_now() -> float:
	var base := 0.0
	match weather_kind:
		"snow":
			base = 0.35
		"heavy":
			base = 0.65
		"wind":
			base = 0.4
		"blizzard":
			base = 1.0
	return base * (0.4 + 0.6 * minf(1.0, storm * 1.5))

# ---- shops, gear, furniture --------------------------------------------------------------------------------------

const GREETINGS := {
	"sawmill": "Bring me what you've cut. I pay by the log, and a bit more for split firewood.",
	"tools": "Axes, saws, shovels. Good tools make a winter shorter.",
	"clothing": "Winter up there is no joke. Dress for it.",
	"furniture": "A cabin isn't a home until it has a few things in it.",
}

func open_shop(shop: String) -> void:
	if not econ.is_open(shop, s.time_of_day()):
		hud.say("%s is closed. Open %s." % [ShopMenu.TITLES.get(shop, shop).capitalize(), econ.hours_text(shop)])
		return
	var greeting: String = GREETINGS.get(shop, "")
	if shop == "diner":
		greeting = econ.owner_line() if econ.trust > 0 else Economy.OWNER_LINES[0]
	menu_open = true
	player.locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	shop_menu.open_shop(shop, self, greeting)

func _on_menu_closed() -> void:
	menu_open = false
	player.locked = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	autosave()

## What happens when a button in a shop window is pressed. Returns the message to show.
func shop_action(shop: String, action: String) -> String:
	var day := s.day()
	if shop == "tools" and action == "fuel_fill":
		if not truck_at_pumps():
			return "Bring the truck to the pumps outside first."
		var liters := int(Truck.TANK - truck.fuel)
		if liters <= 0:
			return "The tank is already full."
		liters = mini(liters, econ.money / Economy.FUEL_PRICE)
		if liters <= 0:
			return "You can't afford fuel right now."
		econ.money -= liters * Economy.FUEL_PRICE
		truck.fuel += liters
		return "Filled %d litres for $%d. The tank has %d L." % [liters, liters * Economy.FUEL_PRICE, int(truck.fuel)]
	if shop == "tools" and action == "genparts":
		if not econ.has("found_shelter"):
			return "Nobody has asked for those."
		if econ.money < Economy.GENPARTS_PRICE:
			return "You can't afford that yet."
		econ.money -= Economy.GENPARTS_PRICE
		econ.owned["genparts"] = true
		return "A belt, plugs, a carburettor and gaskets for an old generator. Take them down the hatch."
	if shop == "tools" and action == "flare":
		if econ.money < Economy.FLARE_PRICE:
			return "You can't afford that yet."
		econ.money -= Economy.FLARE_PRICE
		econ.flares += 1
		return "A signal flare. Press F to light it. You have %d." % econ.flares
	if shop == "tools" and action == "spray":
		if econ.money < Economy.SPRAY_PRICE:
			return "You can't afford that yet."
		econ.money -= Economy.SPRAY_PRICE
		econ.sprays += 1
		return "Bear spray. Press G to use it on something ahead. You have %d." % econ.sprays
	if shop == "tools" and action == "jerry":
		if econ.money < Economy.JERRY_PRICE:
			return "You can't afford that yet."
		econ.money -= Economy.JERRY_PRICE
		econ.jerry += 1
		return "A jerry can of fuel. Press R next to the truck to pour it in. You have %d." % econ.jerry
	if shop == "sawmill" and action == "saw_logs":
		var n := mill_logs()
		if n <= 0:
			return "You've no logs to saw."
		_take_mill_logs(n)
		econ.planks += n * 2
		hud.logs = logs_carried
		return "Sawed %d logs into %d planks. Your stock at the mill: %d planks." % [n, n * 2, econ.planks]
	if shop == "sawmill":
		var lp := econ.log_price(day)
		var pp := econ.piece_price(day)
		var earned := 0
		var sold := 0
		if action == "sell_logs" or action == "sell_all":
			var nl := mill_logs()
			earned += econ.mill_pay(nl, lp, day)
			sold += nl
			_take_mill_logs(nl)
		if action == "sell_pieces" or action == "sell_all":
			earned += econ.mill_pay(firewood, pp, day)
			sold += firewood
			firewood = 0
		if sold == 0:
			return "You've nothing to sell."
		econ.money += earned
		hud.logs = logs_carried
		hud.firewood = firewood
		var left := econ.mill_left(day)
		var tail := "The mill is full for today. It only pays a third now." if left <= 0 else "The mill will take %d more at full price today." % left
		return "Sold %d for $%d. %s" % [sold, earned, tail]
	if shop == "diner":
		var free := econ.money < Economy.BREAKFAST_PRICE
		if not free:
			econ.money -= Economy.BREAKFAST_PRICE
		s.eat(30.0 if free else 70.0)
		s.buff = 120.0 if free else 240.0
		s.minutes += 20.0
		if econ.last_visit_day != s.day():
			econ.trust += 1
			econ.last_visit_day = s.day()
		var line := econ.owner_line()
		return line + "\n\n" + ("(On the house. You look like you need it.)" if free else "(Hunger restored. You'll stay warm a few hours.)")
	var r := econ.buy(action)
	var item := econ.find(action)
	match r:
		"ok":
			if action == "cellar":
				cans += 3
			_apply_gear()
			_apply_furniture()
			return "Bought: %s." % item.get("name", action)
		"poor":
			return "You can't afford that yet."
		"planks":
			return "You need %d planks for that (you have %d). Saw your logs into planks at the sawmill." % [int(item.get("planks", 0)), econ.planks]
		"locked":
			return "You'll need the earlier one first."
		"owned":
			return "You already have that."
	return "Nothing happened."

## What you own changes how you play: the coat slows the cold, the carrier raises the log limit.
func _apply_gear() -> void:
	s.cold_mult = econ.cold_mult()
	s.wet_mult = econ.wet_mult()
	if truck != null:
		truck.apply_upgrades(econ)
	s.fuel_rate = econ.fuel_rate()
	s.fuel_max = econ.fuel_max()
	s.warm_mult = econ.warm_mult()
	s.sleep_buff = econ.sleep_buff()
	hud.log_cap = econ.log_cap()
	hud.firewood_cap = econ.firewood_cap()

## Puts bought furniture into the cabin.
func _apply_furniture() -> void:
	for id in econ.owned.keys():
		if placed.has(id) or econ.find(id).is_empty():
			continue
		var r := cabin_root
		var n := Node3D.new()
		r.add_child(n)
		placed[id] = n
		call_deferred("_furn_apply", id)
		match id:
			"clock":
				Kit.cyl(n, Vector3(0, 1.9, -2.27), 0.26, 0.05, Color(0.95, 0.93, 0.85), Vector3(90, 0, 0), -1.0, 16)
				Kit.box(n, Vector3(0, 1.94, -2.24), Vector3(0.03, 0.2, 0.02), Color(0.1, 0.1, 0.1), false)
				Kit.box(n, Vector3(0.05, 1.9, -2.24), Vector3(0.14, 0.03, 0.02), Color(0.1, 0.1, 0.1), false)
			"rug":
				Kit.box(n, Vector3(0, 0.115, 0.3), Vector3(2.4, 0.02, 1.7), Color(0.36, 0.14, 0.13), false)
				Kit.box(n, Vector3(0, 0.126, 0.3), Vector3(2.0, 0.01, 1.3), Color(0.5, 0.38, 0.26), false)
			"lamp":
				Kit.cyl(n, Vector3(-1.9, 0.52, 1.3), 0.07, 0.1, Color(0.25, 0.2, 0.15))
				var sh := Kit.cyl(n, Vector3(-1.9, 0.68, 1.3), 0.2, 0.2, Color(1.0, 0.85, 0.55), Vector3.ZERO, 0.12, 10)
				var m := sh.material_override as StandardMaterial3D
				m.emission_enabled = true
				m.emission = Color(1.0, 0.7, 0.35)
				m.emission_energy_multiplier = 1.2
				var l := OmniLight3D.new()
				l.position = Vector3(-1.9, 0.9, 1.3)
				l.light_color = Color(1.0, 0.75, 0.45)
				l.light_energy = 0.8
				l.omni_range = 5.0
				n.add_child(l)
			"shelf":
				Kit.box(n, Vector3(-2.78, 1.2, -0.2), Vector3(0.28, 1.5, 1.4), Color(0.34, 0.22, 0.13), false)
				for i in 3:
					Kit.box(n, Vector3(-2.6, 0.7 + i * 0.45, -0.2), Vector3(0.32, 0.04, 1.35), Color(0.45, 0.3, 0.18), false)
					for k in 5:
						Kit.box(n, Vector3(-2.62, 0.82 + i * 0.45, -0.7 + k * 0.22), Vector3(0.18, 0.24, 0.09), [Color(0.6, 0.2, 0.2), Color(0.2, 0.35, 0.5), Color(0.5, 0.45, 0.2), Color(0.25, 0.4, 0.25), Color(0.5, 0.3, 0.45)][k], false)
			"radio":
				Kit.box(n, Vector3(-1.55, 0.58, 1.15), Vector3(0.38, 0.22, 0.16), Color(0.25, 0.18, 0.12), false)
				Kit.box(n, Vector3(-1.62, 0.58, 1.235), Vector3(0.18, 0.12, 0.01), Color(0.75, 0.7, 0.5), false)
				Kit.cyl(n, Vector3(-1.45, 0.58, 1.24), 0.03, 0.02, Color(0.8, 0.8, 0.8), Vector3(90, 0, 0))
			"armchair":
				if ResourceLoader.exists("res://assets/furniture/FURN_armchair.glb"):
					Kit.box(n, Vector3(-0.9, 0.3, -1.4), Vector3(0.8, 0.4, 0.8), Color(0.5, 0.22, 0.2), true, false)
					Kit.model_on(n, "res://assets/furniture/FURN_armchair.glb", Vector2(-0.9, -1.4), 0.1, 0.35, 1.25)
				else:
					Kit.box(n, Vector3(-0.9, 0.3, -1.4), Vector3(0.8, 0.4, 0.8), Color(0.5, 0.22, 0.2))
					Kit.box(n, Vector3(-0.9, 0.75, -1.75), Vector3(0.8, 0.6, 0.15), Color(0.45, 0.2, 0.18), false)
					for sx in [-0.45, 0.45]:
						Kit.box(n, Vector3(-0.9 + sx, 0.5, -1.4), Vector3(0.12, 0.4, 0.8), Color(0.42, 0.18, 0.16), false)

			"bedroom":
				# the sleeping corner becomes a room of its own: a hanging curtain wall with a doorway, a nightstand with a lamp, a quilt and a rug by the bed
				HouseKit.place(n, "partition", Vector3(0.9, 0.1, -0.3), PI * 0.5, Vector3(1.4, 2.0, 0.14))      ## two runs with a 0.9 m doorway between
				HouseKit.place(n, "partition", Vector3(0.9, 0.1, -2.2), PI * 0.5, Vector3(0.6, 2.0, 0.14))
				Kit.box(n, Vector3(2.0, 0.64, -1.4), Vector3(0.96, 0.05, 1.95), Color(0.3, 0.4, 0.55), false)
				Kit.box(n, Vector3(2.0, 0.7, -2.1), Vector3(0.8, 0.12, 0.4), Color(0.9, 0.88, 0.82), false)
				Kit.box(n, Vector3(2.4, 0.3, -2.3), Vector3(0.45, 0.6, 0.4), Color(0.4, 0.28, 0.18))
				var bl := Kit.cyl(n, Vector3(2.4, 0.7, -2.3), 0.09, 0.2, Color(1.0, 0.85, 0.55), Vector3.ZERO, 0.1, 8)
				var blm := bl.material_override as StandardMaterial3D
				blm.emission_enabled = true
				blm.emission = Color(1.0, 0.7, 0.35)
				blm.emission_energy_multiplier = 1.0
				var bll := OmniLight3D.new()
				bll.position = Vector3(2.4, 1.0, -2.3)
				bll.light_color = Color(1.0, 0.75, 0.45)
				bll.light_energy = 0.6
				bll.omni_range = 4.0
				n.add_child(bll)
				Kit.box(n, Vector3(1.45, 0.125, -1.0), Vector3(1.0, 0.02, 1.5), Color(0.32, 0.4, 0.3), false)
			"seal":
				# chinking: the plain log panels are replaced by chinked ones
				for pw in get_tree().get_nodes_in_group("walls_plain"):
					(pw as Node3D).visible = false
				for cw in get_tree().get_nodes_in_group("walls_chinked"):
					(cw as Node3D).visible = true
			"seal_old":
				# chinking: pale mortar packed into the grooves between the logs, inside and out (one mesh)
				var chink := Color(0.52, 0.45, 0.34)
				var specs: Array = []
				var half_c := CABIN_HALF
				for ri in 8:
					var gy := 0.33 + ri * 0.323 + 0.16
					if gy > CABIN_H - 0.1:
						break
					for zs: float in [-1.0, 1.0]:
						for off: float in [-0.13, 0.13]:
							var zz := zs * half_c.y + off
							if zs > 0.0:
								# the front wall: either side of the door (not across the window openings)
								if gy > WIN_OPEN_LO and gy < WIN_OPEN_HI:
									continue
								for xs: float in [-1.0, 1.0]:
									specs.append([Vector3(xs * (0.65 + 1.175), gy, zz), Vector3(2.35, 0.04, 0.03), chink])
							else:
								specs.append([Vector3(0.0, gy, zz), Vector3(half_c.x * 2.0, 0.04, 0.03), chink])
					for xs2: float in [-1.0, 1.0]:
						for off2: float in [-0.13, 0.13]:
							var xx := xs2 * half_c.x + off2
							if gy > WIN_OPEN_LO and gy < WIN_OPEN_HI:
								specs.append([Vector3(xx, gy, -1.45), Vector3(0.03, 0.04, 2.1), chink])
								specs.append([Vector3(xx, gy, 1.7), Vector3(0.03, 0.04, 1.6), chink])
							else:
								specs.append([Vector3(xx, gy, 0.0), Vector3(0.03, 0.04, half_c.y * 2.0), chink])
				var chm := Kit.box_batch(n, specs)
				chm.name = "Chinking"
			"insul":
				# the finished plank floor replaces the old one, and the insulated walls show warm interior panelling
				for ow in get_tree().get_nodes_in_group("floor_worn"):
					(ow as Node3D).visible = false
				for fx2: float in [-1.5, 1.5]:
					for fz2: float in [-1.25, 1.25]:
						HouseKit.place(n, "floor_finished", Vector3(fx2, 0.0, fz2), 0.0, Vector3(3.1, 0.1, 2.6))
				HouseKit.place(n, "wall_interior", Vector3(0, 0, -CABIN_HALF.y + 0.28), 0.0, Vector3(CABIN_HALF.x * 2 - 0.5, 2.4, 0.2))
				HouseKit.place(n, "wall_interior", Vector3(-1.85, 0, CABIN_HALF.y - 0.28), PI, Vector3(2.0, 2.4, 0.2))
				HouseKit.place(n, "wall_interior", Vector3(1.85, 0, CABIN_HALF.y - 0.28), PI, Vector3(2.0, 2.4, 0.2))
			"insul_old":
				# real insulation shows as warm wainscot panelling on the inside of the walls, with a rail
				var pm := Kit.mat(Color(0.9, 0.78, 0.66), 1.0)
				var ptex := load("res://assets/textures/T_log_weathered_pixel.png") as Texture2D
				if ptex != null:
					pm.albedo_texture = ptex
					pm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
					pm.uv1_triplanar = true
					pm.uv1_scale = Vector3(0.9, 0.9, 0.9)
				var cxp := CABIN_HALF.x - 0.2
				var czp := CABIN_HALF.y - 0.2
				var panels: Array = [[Vector3(0, 0.45, -czp), Vector3(cxp * 2.0, 0.9, 0.06)], [Vector3(-cxp, 0.45, 0), Vector3(0.06, 0.9, czp * 2.0)], [Vector3(cxp, 0.45, 0), Vector3(0.06, 0.9, czp * 2.0)], [Vector3(-1.75, 0.45, czp), Vector3(2.1, 0.9, 0.06)], [Vector3(1.75, 0.45, czp), Vector3(2.1, 0.9, 0.06)]]
				for pn: Array in panels:
					var pb := MeshInstance3D.new()
					var pbm := BoxMesh.new()
					pbm.size = pn[1]
					pb.mesh = pbm
					pb.material_override = pm
					pb.position = pn[0]
					n.add_child(pb)
				var rail := Color(0.28, 0.19, 0.12)
				Kit.box(n, Vector3(0, 0.92, -czp), Vector3(cxp * 2.0 + 0.1, 0.06, 0.1), rail, false)
				Kit.box(n, Vector3(-cxp, 0.92, 0), Vector3(0.1, 0.06, czp * 2.0 + 0.1), rail, false)
				Kit.box(n, Vector3(cxp, 0.92, 0), Vector3(0.1, 0.06, czp * 2.0 + 0.1), rail, false)
			"porch":
				# the kit porch: deck, steps, posts with braces, railing and its own snowy roof
				HouseKit.place(n, "porch", Vector3(0, 0.0, CABIN_HALF.y + 1.75), 0.0, Vector3(4.6, 2.6, 3.3))
				for sp in get_tree().get_nodes_in_group("cabin_steps"):
					(sp as Node3D).visible = false                          ## the porch has its own steps
				HouseKit.place(n, "log_pile", Vector3(-5.3, 0, -0.4), 0.0, Vector3(3.0, 2.1, 1.4))
				Kit.box(n, Vector3(-5.3, 0, -0.4) + Vector3(0, 1.05, 0), Vector3(3.0, 2.1, 1.4), Color.WHITE, true, false).rotation.y = 0.0
				for cx2 in [-6.4, -4.2]:
					for cz2 in [-1.9, 1.1]:
						Kit.box(n, Vector3(cx2, 1.1, cz2), Vector3(0.16, 2.2, 0.16), Color(0.35, 0.24, 0.15), false)
				Kit.box(n, Vector3(-5.3, 2.28, -0.4), Vector3(2.7, 0.12, 3.6), Color(0.3, 0.2, 0.12), false)
				Kit.box(n, Vector3(-5.3, 2.42, -0.4), Vector3(2.8, 0.16, 3.7), Color(0.6, 0.62, 0.66), false)
			"windows":
				# the boards come off and glazed windows with shutters go into all four openings
				for bd in get_tree().get_nodes_in_group("window_boards"):
					(bd as Node).queue_free()
				for wsg: float in [-1.0, 1.0]:
					HouseKit.place(n, "window", Vector3(wsg * (CABIN_HALF.x + 0.12), 0.7, WIN_SIDE_Z), wsg * PI * 0.5, Vector3(1.9, 1.5, 0.3))
					HouseKit.place(n, "window", Vector3(wsg * WIN_FRONT_X, 0.75, CABIN_HALF.y + 0.12), 0.0, Vector3(1.6, 1.3, 0.25))
			"workshop":
				Kit.box(n, Vector3(-4.4, 0.9, 6.5), Vector3(1.8, 0.12, 0.8), Color(0.45, 0.3, 0.18))
				for lx in [-5.2, -3.6]:
					Kit.box(n, Vector3(lx, 0.45, 6.5), Vector3(0.12, 0.9, 0.7), Color(0.35, 0.24, 0.15), false)
				Kit.box(n, Vector3(-3.9, 1.02, 6.5), Vector3(0.3, 0.14, 0.2), Color(0.25, 0.25, 0.28), false)
				Kit.box(n, Vector3(-4.8, 0.98, 6.4), Vector3(0.7, 0.05, 0.1), Color(0.6, 0.62, 0.65), false)
			"furnace2":
				furnace.scale = Vector3(1.2, 1.25, 1.2)
				Kit.box(n, Vector3(-2.2, 2.0, -1.7), Vector3(0.18, 2.0, 0.18), Color(0.3, 0.3, 0.33), false)
			"cellar":
				Kit.box(n, Vector3(9.5, 0.08, -3.5), Vector3(1.6, 0.14, 1.2), Color(0.38, 0.27, 0.17), false)
				Kit.box(n, Vector3(9.5, 0.2, -3.2), Vector3(0.5, 0.06, 0.08), Color(0.2, 0.2, 0.22), false)
			"lodge":
				Kit.sign_text(n, "TIMBERLINE LODGE", Vector3(0, CABIN_H + 1.3, CABIN_HALF.y + 0.6), 60)
				for bk in get_tree().get_nodes_in_group("brick_chimney"):
					(bk as Node3D).visible = false
				HouseKit.place(n, "chimney", Vector3(-2.2, CABIN_H, -1.7), 0.0, Vector3(1.0, 2.05, 1.0))       ## the fieldstone chimney replaces the brick one
				for li in 9:
					Kit.glow(n, Vector3(-3.6 + li * 0.9, 2.6, CABIN_HALF.y + 3.05), Vector2(0.16, 0.16))

# ---- saving and pausing ------------------------------------------------------------------------------------------------

## The floor spot each movable piece is built around (cabin coordinates); you can pick them up and set them elsewhere inside the cabin.
const WIN_OPEN_LO := 0.95
const WIN_OPEN_HI := 1.9
const MOVABLE := {"rug": Vector2(0.0, 0.3), "lamp": Vector2(-1.9, 1.3), "shelf": Vector2(-2.78, -0.2), "radio": Vector2(-1.55, 1.15), "armchair": Vector2(-0.9, -1.4)}

func _furn_apply(id: String) -> void:
	if not placed.has(id) or not MOVABLE.has(id):
		return
	var spec: Array = furn_pos.get(id, [0.0, 0.0, 0.0])
	var c: Vector2 = MOVABLE[id]
	var centre := Vector3(c.x, 0.0, c.y)
	var b := Basis(Vector3.UP, float(spec[2]))
	var off := Vector3(float(spec[0]), 0.0, float(spec[1]))
	(placed[id] as Node3D).transform = Transform3D(b, centre + off - b * centre)

## M: pick up the nearest piece of furniture (or set it down); R turns it while you hold it. Pieces stay where you leave them.
func toggle_furniture() -> String:
	if not player_indoors() or driving:
		return "outside"
	if carrying != "":
		var id := carrying
		carrying = ""
		hud.say("Set down. It stays there.")
		_furn_apply(id)
		return "placed"
	var best := ""
	var bd := 3.6
	var pl := cabin_root.to_local(player.global_position)
	for id: String in MOVABLE.keys():
		if not placed.has(id):
			continue
		var c: Vector2 = MOVABLE[id]
		var spec: Array = furn_pos.get(id, [0.0, 0.0, 0.0])
		var d := Vector2(pl.x, pl.z).distance_to(c + Vector2(float(spec[0]), float(spec[1])))
		if d < bd:
			bd = d
			best = id
	if best == "":
		hud.say("No furniture within reach. Stand next to a piece and press M to move it.")
		return "none"
	carrying = best
	hud.say("You pick it up. Walk to where you want it: M sets it down, R turns it.")
	return "picked"

func _carry_furniture() -> void:
	if carrying == "":
		return
	if not player_indoors():
		carrying = ""
		return
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	var tgt := cabin_root.to_local(player.global_position + fwd.normalized() * 1.7)
	var c: Vector2 = MOVABLE[carrying]
	var spec: Array = furn_pos.get(carrying, [0.0, 0.0, 0.0])
	spec[0] = clampf(snappedf(tgt.x, 0.1), -CABIN_HALF.x + 0.7, CABIN_HALF.x - 0.7) - c.x
	spec[1] = clampf(snappedf(tgt.z, 0.1), -CABIN_HALF.y + 0.7, CABIN_HALF.y - 0.7) - c.y
	furn_pos[carrying] = spec
	_furn_apply(carrying)

func rotate_carried() -> bool:
	if carrying == "":
		return false
	var spec: Array = furn_pos.get(carrying, [0.0, 0.0, 0.0])
	spec[2] = fposmod(float(spec[2]) + PI * 0.5, TAU)
	furn_pos[carrying] = spec
	_furn_apply(carrying)
	return true

func felled_at_save() -> Dictionary:
	var d := {}
	for i in felled_at.keys():
		d[str(i)] = felled_at[i]
	return d

func autosave() -> void:
	if not fresh:
		save_game()

## Picked berry bushes: index -> the game minute they were picked.
func berries_save() -> Dictionary:
	var out := {}
	for i in berry_bushes.size():
		if not berries_on(berry_bushes[i]):
			out[str(i)] = float(berry_bushes[i].get_meta("picked_at"))
	return out

func save_game() -> bool:
	var felled: Array = []
	for i in tree_alive.size():
		if tree_alive[i] == 0:
			felled.append(i)
	var d := {
		"version": 1,
		"survival": {"minutes": s.minutes, "warmth": s.warmth, "hunger": s.hunger, "stamina": s.stamina, "fuel": s.fuel, "buff": s.buff, "wet": s.wet, "cabin_heat": s.cabin_heat},
		"econ": econ.to_dict(),
		"cans": cans,
		"logs": logs_carried,
		"firewood": firewood, "ground_wood": wood_on_ground(),
		"player": {"x": player.global_position.x, "y": player.global_position.y, "z": player.global_position.z, "yaw": player.rotation.y, "pitch": player.pitch},
		"felled": felled,
		"fog": fog.to_base64(),
		"cleared": cleared_ids,
		"felled_at": felled_at_save(),
		"furniture": furn_pos,
		"bunker": bunker.to_dict(),
		"berries": berries_save(),
		"truck": {"x": truck.global_position.x, "y": truck.global_position.y, "z": truck.global_position.z, "yaw": truck.rotation.y, "fuel": truck.fuel, "bed": truck.bed_logs},
	}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d))
	return true

func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return false
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return false
	var sv: Dictionary = d.get("survival", {})
	s.minutes = float(sv.get("minutes", s.minutes))
	s.warmth = float(sv.get("warmth", s.warmth))
	s.hunger = float(sv.get("hunger", s.hunger))
	s.stamina = float(sv.get("stamina", s.stamina))
	s.fuel = float(sv.get("fuel", s.fuel))
	s.buff = float(sv.get("buff", 0.0))
	s.wet = float(sv.get("wet", 0.0))
	s.cabin_heat = float(sv.get("cabin_heat", 25.0))
	econ.from_dict(d.get("econ", {}))
	cans = int(d.get("cans", cans))
	logs_carried = int(d.get("logs", 0))
	firewood = int(d.get("firewood", 0))
	for i in int(d.get("ground_wood", 0)):              ## split wood left lying by the block
		var at := block.global_position + Vector3(cos(i * 1.3) * 0.85, 0.0, sin(i * 1.3) * 0.85)
		_drop_wood(at + Vector3(0, 0.4, 0), i * 1.3)
	for k in (d.get("berries", {}) as Dictionary):
		var bi := int(k)
		if bi >= 0 and bi < berry_bushes.size():
			_set_berries(berry_bushes[bi], false, float(d["berries"][k]))
	for v in d.get("felled", []):
		var i := int(v)
		if i >= 0 and i < tree_alive.size() and tree_alive[i] == 1:
			tree_alive[i] = 0
			felled_at[i] = float((d.get("felled_at", {}) as Dictionary).get(str(i), s.minutes))
			_set_tree(i, Transform3D(Basis().scaled(Vector3(0.0001, 0.0001, 0.0001)), tree_pos[i]))
			_spawn_stump(i)
			if active.has(i):
				(active[i] as ChoppableTree).queue_free()
				active.erase(i)
	for bid_v in d.get("cleared", []):
		var bid := str(bid_v)
		if blocks.has(bid):
			_remove_block(blocks[bid])
		if not cleared_ids.has(bid):
			cleared_ids.append(bid)
	var tr: Dictionary = d.get("truck", {})
	if tr.has("x"):
		truck.global_position = Vector3(float(tr["x"]), float(tr["y"]) + 0.3, float(tr["z"]))
		truck.rotation.y = float(tr.get("yaw", 0.0))
		truck.v = 0.0
		truck.fuel = float(tr.get("fuel", truck.fuel))
		truck.set_bed(int(tr.get("bed", 0)))
	bunker.from_dict(d.get("bunker", {}))
	furn_pos = (d.get("furniture", {}) as Dictionary).duplicate()
	fog.from_base64(String(d.get("fog", "")))
	var pl: Dictionary = d.get("player", {})
	if pl.has("x"):
		player.global_position = Vector3(float(pl["x"]), float(pl["y"]) + 0.2, float(pl["z"]))
		player.rotation.y = float(pl.get("yaw", 0.0))
		player.pitch = float(pl.get("pitch", 0.0))
		player.cam.rotation.x = player.pitch
	_apply_gear()
	_apply_furniture()
	hud.logs = logs_carried
	hud.firewood = firewood
	_update_sky()
	_refresh_trees()
	return true

func delete_save() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))

func new_game() -> void:
	delete_save()
	get_tree().paused = false
	get_tree().reload_current_scene()

func open_pause() -> void:
	if menu_open:
		return
	menu_open = true
	player.locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	pause_menu.open_menu(self)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not menu_open:
		open_pause()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("refuel") and not driving and not menu_open:
		if rotate_carried():
			return
		pour_jerry()
		return
	if event is InputEventKey and event.pressed and not event.echo and not driving and not menu_open:
		if event.physical_keycode == KEY_F:
			light_flare()
			return
		if event.physical_keycode == KEY_G:
			use_spray()
			return
		if event.physical_keycode == KEY_M:
			toggle_furniture()
			return
	if driving and not menu_open:
		if event.is_action_pressed("interact"):
			exit_truck()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("horn"):
			wildlife.honk(truck.global_position)
			hud.say("Honk!")
		elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			look_yaw = clampf(look_yaw - event.relative.x * 0.0025, -2.4, 2.4)
			look_pitch = clampf(look_pitch - event.relative.y * 0.0025, -1.0, 0.8)

# ---- land, signs, rescue -----------------------------------------------------------------------------------------------

## Only the woods on the old Harlan land are the player's to cut; down the road they belong to the town.
func on_own_land(pos: Vector3) -> bool:
	return pos.z < PROPERTY_Z

func _build_property_sign() -> void:
	var pts: Array[Vector2] = ROAD
	var s_at := 0.0
	while float((road_point(s_at)["pos"] as Vector2).y) < PROPERTY_Z and s_at < 1500.0:
		s_at += 2.0
	var p: Vector2 = (road_point(s_at)["pos"] as Vector2) + Vector2(-6.0, 0.0)
	var y := height_at(p.x, p.y)
	var root := Node3D.new()
	root.position = Vector3(p.x, y, p.y)
	add_child(root)
	Kit.box(root, Vector3(-3.4, 1.3, 0), Vector3(0.2, 2.6, 0.2), Color(0.35, 0.24, 0.15), false)
	Kit.box(root, Vector3(3.4, 1.3, 0), Vector3(0.2, 2.6, 0.2), Color(0.35, 0.24, 0.15), false)
	Kit.box(root, Vector3(0, 2.0, 0), Vector3(7.0, 1.3, 0.15), Color(0.3, 0.2, 0.12), false)
	var lbl := Node3D.new()
	lbl.position = Vector3(0, 2.1, -0.12)
	lbl.rotation.y = PI
	root.add_child(lbl)
	Kit.sign_text(lbl, "END OF HARLAN LAND", Vector3(0, 0.25, 0), 44)
	Kit.sign_text(lbl, "woods beyond belong to the town", Vector3(0, -0.2, 0), 28)

## Logs that ended up inside the snow or the ground are lifted back out.
func rescue_logs() -> void:
	for n in get_tree().get_nodes_in_group("log"):
		var rb := n as RigidBody3D
		if rb == null:
			continue
		var gp := rb.global_position
		var gy := ground_at(gp.x, gp.z)
		if gp.y < gy - 0.4:
			rb.global_position = Vector3(gp.x, gy + 0.8, gp.z)
			rb.linear_velocity = Vector3.ZERO
			rb.angular_velocity = Vector3.ZERO

# ---- the truck and the storm-blocked road ----------------------------------------------------------------------------

## What the overnight storm left on the road: [id, metres down the road, kind].
const BLOCKS := [["d1", 100.0, "drift"], ["t1", 200.0, "tree"], ["d2", 290.0, "drift"], ["d3", 380.0, "drift"], ["t2", 480.0, "tree"], ["d4", 565.0, "drift"], ["t3", 820.0, "tree"], ["d5", 1000.0, "drift"], ["d6", 1090.0, "drift"], ["t4", 1390.0, "tree"]]

## The point `dist` metres down the cabin road, and which way the road runs there.
func road_point(dist: float) -> Dictionary:
	var left := dist
	for i in ROAD.size() - 1:
		var a := ROAD[i]
		var b := ROAD[i + 1]
		var seg := a.distance_to(b)
		if left <= seg:
			return {"pos": a.lerp(b, left / seg), "tan": (b - a).normalized()}
		left -= seg
	var n := ROAD.size()
	return {"pos": ROAD[n - 1], "tan": (ROAD[n - 1] - ROAD[n - 2]).normalized()}

## The closest point on any road to p.
func road_nearest(p: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var bd := 1e9
	for pts: Array[Vector2] in [ROAD, loop_world, SOUTH]:
		for i in pts.size() - 1:
			var a := pts[i]
			var ab := pts[i + 1] - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			var q := a + ab * t
			var d := p.distance_to(q)
			if d < bd:
				bd = d
				best = q
	return best

func road_length() -> float:
	var total := 0.0
	for i in ROAD.size() - 1:
		total += ROAD[i].distance_to(ROAD[i + 1])
	return total

## How far down the cabin road a block lies, in metres.
func block_s(id: String) -> float:
	for spec in BLOCKS:
		if spec[0] == id:
			return float(spec[1])
	return -1.0

func in_yard(p: Vector2) -> bool:
	return absf(p.x) < 12.4 and p.y > -11.4 and p.y < 12.6

func _build_truck() -> void:
	truck = Truck.new()
	truck.game = self
	add_child(truck)
	truck.global_position = Vector3(8.4, cabin_y + 0.3, 5.6)            ## parked beside the driveway, clear of the door
	truck.rotation.y = 2.65

func _build_road_blocks() -> void:
	for spec in BLOCKS:
		var rp := road_point(float(spec[1]))
		var pos: Vector2 = rp["pos"]
		var tg: Vector2 = rp["tan"]
		var b := RoadBlock.new()
		b.setup(String(spec[0]), String(spec[2]), tree_meshes[0], tree_mats[0])
		add_child(b)
		b.position = Vector3(pos.x, ground_at(pos.x, pos.y), pos.y)
		b.rotation.y = atan2(-tg.x, -tg.y)
		b.cleared.connect(_on_block_cleared)
		blocks[b.id] = b

func _remove_block(b: RoadBlock) -> void:
	blocks.erase(b.id)
	b.queue_free()

## The one thing to do next, shown under the day card. "" once the story is over.
func goal_text() -> String:
	if s.fuel <= 0.0 and (s.is_night() or fmod(s.minutes, 1440.0) >= 15.0 * 60.0):
		if firewood > 0:
			return "Feed the furnace before the cold sets in."
		return "The furnace is out. Split logs on the chopping block for firewood."
	if not blocks.is_empty():
		if econ.has("shovel"):
			return "Dig out the road: %d blockage%s left." % [blocks.size(), "" if blocks.size() == 1 else "s"]
		var price: int = econ.find("shovel").get("price", 30)
		if econ.money >= price:
			return "Buy a snow shovel at the tool shop in Pinecrest ($%d)." % price
		return "Chop wood and sell it at the sawmill to buy a shovel ($%d of $%d)." % [econ.money, price]
	if bunker == null or bunker.story_done:
		return ""
	if bunker.stage == 0:
		return "Something is buried in the forest. Listen for ground that sounds hollow."
	if not bunker.parts_fitted:
		return "Repair the shelter's generator. The tool shop sells parts."
	return "Fuel the generator and read the last note in the shelter."

func _on_block_cleared(b: RoadBlock) -> void:
	var pos := b.global_position
	var kind := b.kind
	if not cleared_ids.has(b.id):
		cleared_ids.append(b.id)
	_remove_block(b)
	if kind == "tree":
		for k in 3:
			var lp := pos + Vector3((k - 1) * 1.8, 0.0, (k - 1) * 0.6)
			spawn_log(Vector3(lp.x, ground_at(lp.x, lp.z) + 0.9, lp.z))
	if blocks.is_empty():
		hud.say("The road is clear all the way to Pinecrest. The truck can make it now.")
	else:
		hud.say("Cleared. %d more on the road." % blocks.size())

func enter_truck() -> void:
	if driving or truck == null:
		return
	driving = true
	shovel_loaded = false
	player.set_loaded(false)
	look_yaw = 0.0
	look_pitch = 0.0
	truck.active = true
	player.locked = true
	player.frozen = true
	player.body_shape.disabled = true
	player.axe.visible = false
	hud.say("Engine on. W and S drive, A and D steer, Space brakes, E gets you out." if blocks.is_empty() else "Engine on. The road is blocked further down: drive up to each drift or fallen tree, step out (E), clear it, and drive on.")
	sync_driver()

func exit_truck() -> void:
	if not driving:
		return
	if absf(truck.v) > 3.0:
		hud.say("Stop the truck first.")
		return
	driving = false
	truck.active = false
	truck.v = 0.0
	var side := truck.to_global(Vector3(-2.4, 0.0, -0.2))
	player.global_position = Vector3(side.x, ground_at(side.x, side.z) + 0.3, side.z)
	player.rotation.y = truck.rotation.y
	player.pitch = 0.0
	player.cam.rotation.x = 0.0
	player.cam.position.y = FirstPerson.EYE
	player.velocity = Vector3.ZERO
	player.body_shape.disabled = false
	player.axe.visible = true
	player.frozen = false
	player.locked = false

## While driving, the player's eyes sit in the driver's seat.
func sync_driver() -> void:
	if not driving:
		return
	var seat := truck.to_global(Vector3(-0.45, 1.55, -0.12))
	player.global_position = seat - Vector3(0, FirstPerson.EYE, 0)
	player.rotation.y = truck.rotation.y + look_yaw
	player.pitch = look_pitch
	player.cam.rotation.x = look_pitch
	player.cam.position.y = FirstPerson.EYE

# ---- weather, fuel and the truck bed -------------------------------------------------------------------------------

## Weather for the day, eased into the sky, the fog, the wind-blown snow and the cold. A blizzard warns you before it hits.
func _update_weather(delta: float) -> void:
	var day := s.day()
	var minute := s.time_of_day()
	weather_kind = Weather.kind_for_day(day)
	var target := Weather.intensity(weather_kind, minute, day)
	storm = move_toward(storm, target, delta * 0.12)
	s.outside_cold = s.base_cold() * Weather.cold_factor(weather_kind, storm)
	env.fog_density = 0.0007 + 0.058 * storm * storm
	storm_snow.emitting = storm > 0.45
	## what you can see of the weather: no flakes at all on a clear day, a light fall, a heavy straight fall, a gusting wind, a wind-driven white-out
	var blizz := clampf((storm - 0.55) / 0.45, 0.0, 1.0)
	var gust := 0.7 if weather_kind == "wind" else blizz
	snow_node.emitting = weather_kind != "clear"
	snow_node.direction = Vector3(0.15 + 0.9 * gust, -1.0, 0.05 + 0.25 * gust)
	snow_node.initial_velocity_min = 1.0 + 2.2 * gust
	snow_node.initial_velocity_max = 1.6 + 3.0 * gust
	storm_snow.direction = Vector3(lerpf(0.08, 1.0, blizz), lerpf(-1.0, -0.25, blizz), 0.2)
	storm_snow.initial_velocity_min = lerpf(4.0, 10.0, blizz)
	storm_snow.initial_velocity_max = lerpf(6.0, 15.0, blizz)
	truck.speed_mult = 1.0 - (0.2 if truck.has_chains else 0.4) * clampf((storm - 0.3) / 0.7, 0.0, 1.0)
	if Weather.is_warning(weather_kind, minute, day) and warned_day != day:
		warned_day = day
		hud.say("The wind is rising and the sky is darkening. A blizzard is coming. Get to shelter: the cabin or the truck.")
	var label: String = Weather.NAMES[weather_kind]
	if Weather.in_blizzard(weather_kind, minute, day):
		label = "BLIZZARD"
	elif Weather.is_warning(weather_kind, minute, day):
		label = "Storm coming"
	hud.weather_text = label
	hud.forecast_text = ("Tomorrow: %s" % Weather.NAMES[Weather.forecast(day + 1)]) if econ.has("radio") or (bunker != null and bunker.inside and bunker.powered()) else ""

func mill_logs() -> int:
	return logs_carried + (truck.bed_logs if _truck_near(25.0) else 0)

## Logs for the mill come from your hands first, then from the truck's bed.
func _take_mill_logs(n: int) -> void:
	var from_hand := mini(n, logs_carried)
	logs_carried -= from_hand
	var rest := n - from_hand
	if rest > 0:
		truck.set_bed(truck.bed_logs - rest)
	hud.logs = logs_carried

func _truck_near(dist: float) -> bool:
	return truck.global_position.distance_to(player.global_position) < dist

func truck_zone() -> String:
	if aim_pos == Vector3.INF:
		return "cab"
	var local := truck.to_local(aim_pos)
	return "bed" if local.z > 0.7 and absf(local.x) < 1.3 else "cab"

func _bed_logs() -> String:
	if logs_carried > 0:
		var room := Truck.BED_CAP - truck.bed_logs
		var n := mini(room, logs_carried)
		if n <= 0:
			hud.say("The bed is full.")
			return "full"
		logs_carried -= n
		truck.set_bed(truck.bed_logs + n)
		hud.logs = logs_carried
		return "loaded"
	if truck.bed_logs > 0:
		var take := mini(truck.bed_logs, econ.log_cap() - logs_carried)
		if take <= 0:
			hud.say("Your hands are full.")
			return "full"
		truck.set_bed(truck.bed_logs - take)
		logs_carried += take
		hud.logs = logs_carried
		return "unloaded"
	return "empty"

func truck_at_pumps() -> bool:
	return truck.global_position.distance_to(Vector3(TOWN.x - 76.0, truck.global_position.y, TOWN.y)) < 22.0

## R next to the truck: pour in a jerry can (8 litres).
func pour_jerry() -> String:
	if bunker != null and bunker.inside and bunker.near_generator():
		return bunker.pour()
	if econ.jerry <= 0:
		hud.say("You have no jerry can. The pumps in Pinecrest sell them.")
		return "none"
	if not _truck_near(5.0):
		return "far"
	if truck.fuel > Truck.TANK - 1.0:
		hud.say("The tank is already full.")
		return "full"
	econ.jerry -= 1
	truck.fuel = minf(Truck.TANK, truck.fuel + 8.0)
	hud.say("Poured in a can. The tank has %d L." % int(truck.fuel))
	return "poured"

# ---- loop ---------------------------------------------------------------------------------------------------------------

## F: light a signal flare a few metres ahead. Wolves and bears stay clear of it while it burns.
func light_flare() -> String:
	if econ.flares <= 0:
		hud.say("You have no flares. The tool shop sells them.")
		return "none"
	if predators.flare_count() >= 3:
		return "enough"
	econ.flares -= 1
	var fwd := -player.cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var at: Vector3 = player.global_position + fwd * 2.5
	at.y = ground_at(at.x, at.z)
	predators.add_flare(at)
	hud.say("Flare lit. Hold your ground, the animals will not come near it. %d left." % econ.flares)
	return "lit"

## G: bear spray at whatever is straight ahead within 9 metres.
func use_spray() -> String:
	if econ.sprays <= 0:
		hud.say("You have no bear spray. The tool shop sells it.")
		return "none"
	econ.sprays -= 1
	var fwd := -player.cam.global_transform.basis.z
	var hit: bool = predators.spray(player.global_position, fwd)
	if hit:
		hud.say("A cloud of spray. It bolts. %d cans left." % econ.sprays)
	else:
		hud.say("Nothing in range. The can hisses and empties. %d left." % econ.sprays)
	return "hit" if hit else "miss"

func _physics_process(delta: float) -> void:
	_carry_furniture()
	s.indoors = player_indoors()
	s.at_fire = s.furnace_burning() and player.global_position.distance_to(furnace.global_position) < 3.5
	s.precip = precip_now()
	s.step(delta, is_warm())
	rescue_t -= delta
	if rescue_t <= 0.0:
		rescue_t = 1.0
		rescue_logs()
	if s.warmth <= 0.0:
		s.collapse()
		var near_shelter: bool = bunker != null and bunker.stage >= 1 and Vector2(player.global_position.x - bunker.site.x, player.global_position.z - bunker.site.z).length() < Vector2(player.global_position.x, player.global_position.z).length()
		if near_shelter:
			bunker.wake_here()
		else:
			if bunker != null and bunker.inside:
				bunker.inside = false
			player.global_position = Vector3(0.6, cabin_y + 0.3, 0.0)
		var lost := mini(econ.money, clampi(int(econ.money * 0.1), 5, 150))
		econ.money -= lost
		logs_carried -= (logs_carried + 1) / 2
		firewood -= (firewood + 1) / 2
		hud.say("You collapsed from the cold. You woke %s at dawn, $%d short and with half the wood you carried gone%s." % ["on the old bunk in the shelter" if near_shelter else "by the bed", lost, " (the stash is safe)" if near_shelter and (bunker.stash_firewood + bunker.stash_logs) > 0 else ""])
	var on := s.furnace_burning()
	furnace_mat.emission_energy_multiplier = (0.7 + sin(Time.get_ticks_msec() * 0.02) * 0.12) if on else 0.0
	furnace_light.light_energy = (1.4 + sin(Time.get_ticks_msec() * 0.017) * 0.15) if on else 0.0
	smoke.emitting = on
	sparks.emitting = on
	boundary_cd = maxf(0.0, boundary_cd - delta)
	_keep_out_of_water(delta)
	var p := player.global_position
	if absf(p.x) > LIMIT or absf(p.z) > LIMIT:
		player.global_position = Vector3(clampf(p.x, -LIMIT, LIMIT), p.y, clampf(p.z, -LIMIT, LIMIT))
		if boundary_cd <= 0.0:
			hud.say("That's too far. You could get lost out here.")
			boundary_cd = 4.0

## No swimming (note 26), and no leaving through the south tunnel (note 24). On foot or in the truck, wading in past the waterline or walking into the
## tunnel mouth puts you back where you last stood, with a line of text.
func _keep_out_of_water(delta: float) -> void:
	water_cd = maxf(0.0, water_cd - delta)
	var body: Node3D = truck if driving else player
	var bp := body.global_position
	var p2 := Vector2(bp.x, bp.z)
	var lv := Waterways.water_level(p2)
	var wet := not is_nan(lv) and bp.y < lv + (0.35 if driving else 0.12)
	var portal := Waterways.at_portal(p2) and bp.y < Waterways.TUNNEL_FLOOR + 3.0
	var last: Vector3 = last_dry_truck if driving else last_dry
	if not wet and not portal:
		## only a spot you stood on counts as dry: mid-jump off the dock or the bridge, the air over the water is not somewhere to be put back to
		if (body as CharacterBody3D).is_on_floor():
			if driving:
				last_dry_truck = bp
			else:
				last_dry = bp
		return
	if last != Vector3.INF:
		body.global_position = last
		if body is CharacterBody3D:
			(body as CharacterBody3D).velocity = Vector3.ZERO
	if water_cd <= 0.0:
		hud.say("No need to leave. The next town is miles away." if portal else "The water is ice cold. You'd freeze in minutes, so no swimming.")
		water_cd = 4.0

func _process(delta: float) -> void:
	Kit.set_halo(clampf(1.0 - s.daylight() * 2.4, 0.0, 1.0) + storm * 0.35)
	breath_t -= delta
	if breath_t <= 0.0:
		breath_t = 3.2
		if not driving and not menu_open and not is_warm():
			breath.restart()
			breath.emitting = true
	_update_weather(delta)
	_update_sky()
	truck.set_lights(s.daylight() < 0.2)
	hud.drive_text = ("%d km/h    Fuel %d L    H: horn" % [int(absf(truck.v) * 3.6), int(round(truck.fuel))]) if driving else ""
	hud.driving = driving
	hud.speed_kmh = absf(truck.v) * 3.6
	hud.fuel_l = truck.fuel
	hud.fuel_max_l = Truck.TANK
	if driving and truck.out_of_fuel and warned_fuel_t <= 0.0:
		warned_fuel_t = 6.0
		hud.say("Out of fuel. The engine died. Walk to the pumps in Pinecrest for a jerry can.")
	warned_fuel_t = maxf(0.0, warned_fuel_t - delta)
	fog_t -= delta
	if fog_t <= 0.0:
		fog_t = 0.4
		fog.reveal(player.global_position.x, player.global_position.z, 48.0)
		fog.flush()
	autosave_t += delta
	if autosave_t > 120.0:
		autosave_t = 0.0
		autosave()
	_update_minimap()
	refresh_t -= delta
	if refresh_t <= 0.0:
		refresh_t = 0.4
		_refresh_trees()
	hud.prompt = "E: get out of the truck" if driving else prompt_for(_target())
	hud.logs = logs_carried
	hud.firewood = firewood
	hud.money = econ.money
	hud.goal = goal_text()
	var aimed := _target()
	player.overhead = block_loaded and aimed != null and aimed.is_in_group("block")
	hud.planks = econ.planks
