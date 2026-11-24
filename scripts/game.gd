extends Node3D
## Timberline prototype, "cozy realistic" look: a big snowy mountain valley with a log cabin (furnace, bed, food), a winding road down to a small
## town, and a thick tall pine forest. Trees are drawn as one MultiMesh (thousands of them); only the ones near the player get a collider so they
## can be chopped. Everything is built in code so the scene stays a single node. The numbers live in Survival.

const WORLD := 600.0
const STEP := 3.0
const PLATEAU := 14.0
const CABIN_HALF := Vector2(3.0, 2.5)
const CABIN_H := 2.6
const AXE_DAMAGE := 25.0
const AXE_COST := 8.0
const LOG_CAP := 2
const TREE_TRIES := 16000
const TREE_SPACING := 5.5
const ACTIVE_NEAR := 38.0
const ACTIVE_FAR := 52.0
const LIMIT := 265.0
const MAP_RADIUS := 70.0
const TOWN := Vector2(22, 200)
const ROAD: Array[Vector2] = [Vector2(0, 4), Vector2(0, 20), Vector2(-18, 45), Vector2(-28, 75), Vector2(-12, 105), Vector2(14, 125), Vector2(32, 150), Vector2(30, 175), Vector2(22, 198)]
const STREET: Array[Vector2] = [Vector2(-30, 200), Vector2(75, 200)]

var s: Survival = Survival.new()
var player: FirstPerson
var hud: Hud
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var furnace: StaticBody3D
var furnace_light: OmniLight3D
var furnace_mat: StandardMaterial3D
var smoke: CPUParticles3D
var bed: StaticBody3D
var food: StaticBody3D
var cans: int = 3
var logs_carried: int = 0
var noise: FastNoiseLite
var noise2: FastNoiseLite
var rng := RandomNumberGenerator.new()
var tree_mesh: ArrayMesh
var tree_mat: StandardMaterial3D
var mm: MultiMesh
var tree_pos: PackedVector3Array = PackedVector3Array()
var tree_scale: PackedFloat32Array = PackedFloat32Array()
var tree_yaw: PackedFloat32Array = PackedFloat32Array()
var tree_alive: PackedByteArray = PackedByteArray()
var active: Dictionary = {}             ## tree index -> its collider, for trees near the player
var refresh_t: float = 0.0
var mm_cam: Camera3D
var mm_vp: SubViewport
var shops: Array[String] = []
var boundary_cd: float = 0.0
var landmarks: Array = []

func _ready() -> void:
	rng.seed = 40
	noise = FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.012
	noise2 = FastNoiseLite.new()
	noise2.seed = 21
	noise2.frequency = 0.006
	_build_environment()
	_build_terrain()
	_build_roads()
	_build_cabin()
	_build_town()
	_build_forest()
	_build_player()
	_build_minimap()
	_build_hud()
	_refresh_trees()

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

func road_distance(p: Vector2) -> float:
	return minf(_dist_poly(p, ROAD), _dist_poly(p, STREET))

func height_at(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var b := smoothstep(PLATEAU, PLATEAU + 26.0, p.length())
	var bt := smoothstep(40.0, 78.0, p.distance_to(TOWN))
	var br := smoothstep(4.0, 24.0, road_distance(p))
	var amp := b * bt * br
	var h := noise.get_noise_2d(x, z) * 16.0 * amp + amp * 2.0
	var far := smoothstep(232.0, 292.0, maxf(absf(x), absf(z)))
	h += far * far * 75.0 * (0.6 + 0.4 * noise2.get_noise_2d(x + 100.0, z))
	return h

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
	var snow := Color(0.94, 0.96, 1.0)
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
	m.roughness = 0.92
	var gr := Gradient.new()
	gr.set_color(0, Color(0.86, 0.9, 0.97))
	gr.set_color(1, Color(1.0, 1.0, 1.0))
	var nt := NoiseTexture2D.new()
	var fn := FastNoiseLite.new()
	fn.frequency = 0.03
	nt.noise = fn
	nt.color_ramp = gr
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	m.albedo_texture = nt
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.12, 0.12, 0.12)
	m.normal_enabled = true
	var nn := NoiseTexture2D.new()
	var fn2 := FastNoiseLite.new()
	fn2.frequency = 0.07
	nn.noise = fn2
	nn.as_normal_map = true
	nn.bump_strength = 3.0
	nn.seamless = true
	nn.width = 256
	nn.height = 256
	m.normal_texture = nn
	m.normal_scale = 0.6
	mi.material_override = m
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)

func _build_roads() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.46, 0.44, 0.45)
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for pts: Array[Vector2] in [ROAD, STREET]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var w := 3.2 if pts == ROAD else 4.5
		var left: Array[Vector3] = []
		var right: Array[Vector3] = []
		var samples: Array[Vector2] = []
		for i in pts.size() - 1:
			var seg := pts[i + 1] - pts[i]
			var cnt := maxi(1, int(seg.length() / 3.0))
			for k in cnt:
				samples.append(pts[i] + seg * (float(k) / float(cnt)))
		samples.append(pts[pts.size() - 1])
		for i in samples.size():
			var prev := samples[maxi(i - 1, 0)]
			var next := samples[mini(i + 1, samples.size() - 1)]
			var dir := (next - prev).normalized()
			var perp := Vector2(-dir.y, dir.x)
			var c := samples[i]
			var l := c + perp * w
			var r := c - perp * w
			left.append(Vector3(l.x, height_at(l.x, l.y) + 0.06, l.y))
			right.append(Vector3(r.x, height_at(r.x, r.y) + 0.06, r.y))
		st.set_normal(Vector3.UP)
		for i in left.size() - 1:
			for v: Vector3 in [left[i], right[i], left[i + 1], right[i], right[i + 1], left[i + 1]]:
				st.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		add_child(mi)

# ---- sky and light -----------------------------------------------------------------------------------------------

func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_density = 0.011
	env.fog_sky_affect = 0.25
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 110.0
	sun.shadow_blur = 1.5
	add_child(sun)
	_update_sky()

func _update_sky() -> void:
	var d := s.daylight()
	var t := s.time_of_day()
	var dusk := maxf(1.0 - clampf(absf(t - Survival.SUNRISE) / 80.0, 0.0, 1.0), 1.0 - clampf(absf(t - Survival.SUNSET) / 80.0, 0.0, 1.0))
	var day_top := Color(0.32, 0.5, 0.78)
	var day_hor := Color(0.78, 0.85, 0.93)
	var night_top := Color(0.015, 0.025, 0.06)
	var night_hor := Color(0.04, 0.06, 0.12)
	var k := clampf(d * 2.0, 0.0, 1.0)
	var top := night_top.lerp(day_top, k)
	var hor := night_hor.lerp(day_hor, k).lerp(Color(0.95, 0.6, 0.42), dusk * 0.5)
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor
	sky_mat.ground_bottom_color = top.darkened(0.4)
	sky_mat.sun_angle_max = 18.0
	env.fog_light_color = hor
	env.ambient_light_energy = lerpf(0.35, 1.0, k)
	sun.light_energy = lerpf(0.05, 1.25, clampf(d * 1.6, 0.0, 1.0))
	sun.light_color = Color(0.5, 0.6, 1.0).lerp(Color(1.0, 0.82, 0.62).lerp(Color(1.0, 0.95, 0.88), clampf(d * 1.5, 0.0, 1.0)), clampf(d * 3.0, 0.0, 1.0))
	## low winter sun: long shadows. Night: a pale moon light from the other side.
	sun.rotation_degrees.x = -(6.0 + 34.0 * d) if d > 0.0 else -35.0
	sun.rotation_degrees.y = 35.0 if d > 0.0 else 215.0

# ---- cabin -----------------------------------------------------------------------------------------------------------

func _mat(c: Color, rough: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func _box(parent: Node, pos: Vector3, size: Vector3, col: Color, solid: bool = true, shown: bool = true) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.position = pos
	if shown:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = _mat(col)
		b.add_child(mi)
	if solid:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		b.add_child(cs)
	parent.add_child(b)
	return b

## Horizontal logs stacked to make a wall. `along_x` walls run along x, else along z. Collision is one box.
func _log_wall(parent: Node, centre: Vector3, length: float, along_x: bool, height: float, from_y: float = 0.0, solid: bool = true) -> void:
	var r := 0.17
	var rows := int(ceil((height - from_y) / (r * 1.9)))
	for i in rows:
		var y := from_y + r + i * r * 1.9
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = r
		cm.bottom_radius = r
		cm.height = length + 0.25
		cm.radial_segments = 8
		cm.rings = 1
		mi.mesh = cm
		var shade := 0.88 + 0.12 * float(i % 3) / 2.0
		mi.material_override = _mat(Color(0.46, 0.3, 0.17) * shade)
		mi.position = Vector3(centre.x, y, centre.z)
		if along_x:
			mi.rotation_degrees.z = 90.0
		else:
			mi.rotation_degrees.x = 90.0
		parent.add_child(mi)
	if solid:
		var size := Vector3(length, height - from_y, 0.34) if along_x else Vector3(0.34, height - from_y, length)
		_box(parent, Vector3(centre.x, from_y + (height - from_y) * 0.5, centre.z), size, Color.WHITE, true, false)

func _gable(parent: Node, y: float, z: float, hw: float, rise: float, col: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3(0, 0, 1))
	for v: Vector3 in [Vector3(-hw, 0, 0), Vector3(hw, 0, 0), Vector3(0, rise, 0)]:
		st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := _mat(col)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.position = Vector3(0, y, z)
	parent.add_child(mi)

## A pitched roof with its ridge along x: two slabs and a layer of snow on top, plus gable walls at both ends.
func _roof(parent: Node, base_y: float, width_x: float, depth_z: float, wood: Color, wall_col: Color) -> void:
	var th := deg_to_rad(24.0)
	var run := depth_z * 0.5 + 0.5
	var rise := tan(th) * run
	var length := run / cos(th) + 0.15
	for sgn in [-1.0, 1.0]:
		var slab := Node3D.new()
		slab.position = Vector3(0, base_y + rise * 0.5, sgn * run * 0.5)
		slab.rotation.x = th if sgn > 0.0 else -th
		parent.add_child(slab)
		var wood_mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(width_x + 0.9, 0.16, length)
		wood_mi.mesh = bm
		wood_mi.material_override = _mat(wood)
		slab.add_child(wood_mi)
		var snow_mi := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(width_x + 0.8, 0.22, length - 0.1)
		snow_mi.mesh = sm
		snow_mi.position.y = 0.17
		snow_mi.material_override = _mat(Color(0.95, 0.97, 1.0), 0.8)
		slab.add_child(snow_mi)
	_gable(parent, base_y - 0.02, depth_z * 0.5 - 0.02, depth_z * 0.5 + 0.25, rise * 0.95, wall_col)
	_gable(parent, base_y - 0.02, -depth_z * 0.5 + 0.02, depth_z * 0.5 + 0.25, rise * 0.95, wall_col)

func _glow(parent: Node, pos: Vector3, size: Vector2) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, size.y, 0.06)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.15, 0.08)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.7, 0.35)
	m.emission_energy_multiplier = 1.4
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)

func _build_cabin() -> void:
	var cx := CABIN_HALF.x
	var cz := CABIN_HALF.y
	_box(self, Vector3(0, 0.05, 0), Vector3(cx * 2 + 0.6, 0.1, cz * 2 + 0.6), Color(0.3, 0.2, 0.12))
	_log_wall(self, Vector3(0, 0, -cz), cx * 2, true, CABIN_H)
	_log_wall(self, Vector3(-cx, 0, 0), cz * 2, false, CABIN_H)
	_log_wall(self, Vector3(cx, 0, 0), cz * 2, false, CABIN_H)
	var door := 1.3
	var seg := (cx * 2 - door) * 0.5
	_log_wall(self, Vector3(-(door * 0.5 + seg * 0.5), 0, cz), seg, true, CABIN_H)
	_log_wall(self, Vector3(door * 0.5 + seg * 0.5, 0, cz), seg, true, CABIN_H)
	_log_wall(self, Vector3(0, 0, cz), door, true, CABIN_H, 2.1, false)
	_roof(self, CABIN_H, cx * 2, cz * 2, Color(0.28, 0.18, 0.11), Color(0.4, 0.27, 0.16))
	_box(self, Vector3(-2.2, CABIN_H + 1.1, -1.7), Vector3(0.6, 2.2, 0.6), Color(0.35, 0.32, 0.3), false)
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
	add_child(smoke)
	_glow(self, Vector3(-2.0, 1.5, cz + 0.12), Vector2(0.9, 0.7))
	_glow(self, Vector3(2.0, 1.5, cz + 0.12), Vector2(0.9, 0.7))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.2, cz + 0.6)
	lamp.light_color = Color(1.0, 0.75, 0.45)
	lamp.light_energy = 1.2
	lamp.omni_range = 7.0
	add_child(lamp)
	furnace = _box(self, Vector3(-2.2, 0.55, -1.7), Vector3(0.8, 0.9, 0.8), Color(0.16, 0.16, 0.18))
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
	bed = _box(self, Vector3(2.0, 0.35, -1.4), Vector3(1.0, 0.5, 2.0), Color(0.55, 0.25, 0.22))
	bed.add_to_group("bed")
	food = _box(self, Vector3(2.4, 0.3, 1.5), Vector3(0.6, 0.5, 0.6), Color(0.6, 0.5, 0.3))
	food.add_to_group("food")
	_box(self, Vector3(-1.9, 0.45, 1.3), Vector3(1.0, 0.07, 0.7), Color(0.3, 0.2, 0.12))
	_box(self, Vector3(-1.9, 0.22, 1.3), Vector3(0.9, 0.4, 0.6), Color(0.3, 0.2, 0.12), false)

# ---- town ------------------------------------------------------------------------------------------------------------

func _sign(parent: Node, text: String, pos: Vector3, facing_pos_z: bool) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 72
	l.pixel_size = 0.012
	l.modulate = Color(0.98, 0.93, 0.8)
	l.outline_modulate = Color(0.12, 0.08, 0.05)
	l.outline_size = 14
	l.position = pos
	l.rotation_degrees.y = 0.0 if facing_pos_z else 180.0
	parent.add_child(l)

## A walk-in building: log walls, a door gap on the street side, a pitched snowy roof and a sign. `door_south` is the +z side.
func _building(center: Vector2, size: Vector2, door_south: bool, title: String, roof_col: Color) -> void:
	var root := Node3D.new()
	var gy := height_at(center.x, center.y)
	root.position = Vector3(center.x, gy, center.y)
	add_child(root)
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var h := 3.0
	var sgn := 1.0 if door_south else -1.0
	_box(root, Vector3(0, 0.05, 0), Vector3(size.x + 0.4, 0.1, size.y + 0.4), Color(0.3, 0.2, 0.12))
	_log_wall(root, Vector3(0, 0, -sgn * hz), size.x, true, h)
	_log_wall(root, Vector3(-hx, 0, 0), size.y, false, h)
	_log_wall(root, Vector3(hx, 0, 0), size.y, false, h)
	var door := 1.6
	var seg := (size.x - door) * 0.5
	_log_wall(root, Vector3(-(door * 0.5 + seg * 0.5), 0, sgn * hz), seg, true, h)
	_log_wall(root, Vector3(door * 0.5 + seg * 0.5, 0, sgn * hz), seg, true, h)
	_log_wall(root, Vector3(0, 0, sgn * hz), door, true, h, 2.2, false)
	_roof(root, h, size.x, size.y, roof_col.darkened(0.3), Color(0.4, 0.27, 0.16))
	_glow(root, Vector3(-hx * 0.55, 1.6, sgn * (hz + 0.12)), Vector2(1.0, 0.8))
	_glow(root, Vector3(hx * 0.55, 1.6, sgn * (hz + 0.12)), Vector2(1.0, 0.8))
	if title != "":
		_sign(root, title, Vector3(0, h + 1.35, sgn * (hz + 0.3)), door_south)
		shops.append(title)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.4, sgn * (hz + 0.8))
	lamp.light_color = Color(1.0, 0.75, 0.45)
	lamp.light_energy = 0.9
	lamp.omni_range = 8.0
	root.add_child(lamp)

func _build_town() -> void:
	_building(Vector2(2, 190), Vector2(11, 8), true, "DINER", Color(0.7, 0.25, 0.2))
	_building(Vector2(16, 190), Vector2(8, 7), true, "TOOLS & SAWS", Color(0.3, 0.38, 0.5))
	_building(Vector2(28, 190), Vector2(8, 7), true, "CLOTHING", Color(0.5, 0.3, 0.45))
	_building(Vector2(40, 190), Vector2(9, 7), true, "FURNITURE", Color(0.62, 0.45, 0.2))
	_building(Vector2(6, 211), Vector2(7, 6), false, "", Color(0.4, 0.45, 0.35))
	_building(Vector2(20, 211), Vector2(7, 6), false, "", Color(0.5, 0.4, 0.35))
	_building(Vector2(34, 211), Vector2(7, 6), false, "", Color(0.35, 0.4, 0.5))
	_building(Vector2(48, 211), Vector2(7, 6), false, "", Color(0.45, 0.35, 0.3))
	landmarks = [
		{"pos": Vector2(0, 0), "col": Color(1.0, 0.7, 0.3), "name": "Cabin"},
		{"pos": TOWN, "col": Color(0.5, 0.85, 1.0), "name": "Town"},
	]

# ---- forest ------------------------------------------------------------------------------------------------------------

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (b - a).cross(c - a)
	var mid := (a + b + c) / 3.0
	if n.dot(Vector3(mid.x, 0.0, mid.z)) < 0.0:
		var t := b
		b = c
		c = t
		var tc := cb
		cb = cc
		cc = tc
		n = -n
	n = n.normalized()
	st.set_normal(n)
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_color(cc)
	st.add_vertex(c)

func _make_tree_mesh() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var bark_a := Color(0.28, 0.19, 0.12)
	var bark_b := Color(0.2, 0.13, 0.09)
	var sides := 7
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		var y0 := -0.4
		var y1 := 13.6
		var r0 := 0.42
		var r1 := 0.1
		_tri(st, p0 * r0 + Vector3(0, y0, 0), p1 * r0 + Vector3(0, y0, 0), p0 * r1 + Vector3(0, y1, 0), bark_b, bark_b, bark_a)
		_tri(st, p1 * r0 + Vector3(0, y0, 0), p1 * r1 + Vector3(0, y1, 0), p0 * r1 + Vector3(0, y1, 0), bark_b, bark_a, bark_a)
	var tiers := 8
	for k in tiers:
		var f := float(k) / float(tiers - 1)
		var y := 3.2 + f * 9.3
		var rad := lerpf(3.0, 0.7, pow(f, 0.85))
		var apex_y := y + lerpf(3.2, 1.8, f)
		var green := Color(0.05, 0.17, 0.1).lerp(Color(0.1, 0.27, 0.16), r.randf())
		var tip := green.lerp(Color(0.86, 0.92, 0.94), lerpf(0.45, 0.8, f))
		var ring := green.lerp(Color(0.86, 0.92, 0.94), 0.12)
		var pts: Array[Vector3] = []
		for i in 9:
			var a := TAU * i / 9.0 + r.randf_range(-0.12, 0.12)
			var rr := rad * r.randf_range(0.78, 1.15)
			pts.append(Vector3(cos(a) * rr, y - rad * 0.28 + r.randf_range(-0.2, 0.15), sin(a) * rr))
		var apex := Vector3(0, apex_y, 0)
		for i in 9:
			_tri(st, pts[i], pts[(i + 1) % 9], apex, ring, ring, tip)
	tree_mesh = st.commit()
	tree_mat = StandardMaterial3D.new()
	tree_mat.vertex_color_use_as_albedo = true
	tree_mat.roughness = 0.95
	tree_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

func _build_forest() -> void:
	_make_tree_mesh()
	var grid := {}
	var cell := TREE_SPACING
	var limit := WORLD * 0.5 - 12.0
	for t in TREE_TRIES:
		var x := rng.randf_range(-limit, limit)
		var z := rng.randf_range(-limit, limit)
		var p := Vector2(x, z)
		if p.length() < 17.0 or p.distance_to(TOWN) < 44.0 or road_distance(p) < 6.0:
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
		var h := height_at(x, z)
		if h > 42.0:
			continue
		tree_pos.append(Vector3(x, h, z))
		tree_scale.append(rng.randf_range(0.8, 1.35))
		tree_yaw.append(rng.randf() * TAU)
		tree_alive.append(1)
	mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tree_mesh
	mm.instance_count = tree_pos.size()
	for i in tree_pos.size():
		mm.set_instance_transform(i, _tree_xform(i))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = tree_mat
	add_child(mmi)

func _tree_xform(i: int) -> Transform3D:
	var sc := tree_scale[i]
	return Transform3D(Basis(Vector3.UP, tree_yaw[i]).scaled(Vector3(sc, sc, sc)), tree_pos[i])

## Gives trees close to the player a collider (so the crosshair can hit them) and drops the ones left behind.
func _refresh_trees() -> void:
	var p := player.global_position
	var p2 := Vector2(p.x, p.z)
	for i in tree_pos.size():
		if tree_alive[i] == 0:
			continue
		var d := p2.distance_to(Vector2(tree_pos[i].x, tree_pos[i].z))
		if d < ACTIVE_NEAR and not active.has(i):
			var t := ChoppableTree.new()
			t.setup(i, tree_scale[i])
			t.position = tree_pos[i]
			t.felled.connect(_on_felled)
			t.hit.connect(_on_tree_hit)
			add_child(t)
			active[i] = t
		elif d > ACTIVE_FAR and active.has(i):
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
			mm.set_instance_transform(i, Transform3D(Basis(axis, sin(t * TAU * 3.0) * 0.025 * (1.0 - t)) * base.basis, base.origin)), 0.0, 1.0, 0.3)
	tw.tween_callback(func() -> void:
		if tree_alive[i] == 1:
			mm.set_instance_transform(i, base))

func _on_felled(tree: ChoppableTree, from: Vector3) -> void:
	var i := tree.index
	tree_alive[i] = 0
	active.erase(i)
	var away := tree.global_position - from
	away.y = 0.0
	away = away.normalized()
	var base := _tree_xform(i)
	mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(0.0001, 0.0001, 0.0001)), base.origin))
	var count := 3 if tree_scale[i] < 1.0 else 4
	tree.queue_free()
	var fall := MeshInstance3D.new()
	fall.mesh = tree_mesh
	fall.material_override = tree_mat
	fall.transform = base
	add_child(fall)
	var axis := Vector3.UP.cross(away).normalized()
	var tw := create_tween()
	## tips over from the base like a real tree: slow start, a thump at the end, a small bounce, then it lies there a moment
	tw.tween_method(func(a: float) -> void: fall.transform = Transform3D(Basis(axis, a) * base.basis, base.origin), 0.0, PI * 0.5 - 0.06, 2.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_method(func(a: float) -> void: fall.transform = Transform3D(Basis(axis, a) * base.basis, base.origin), PI * 0.5 - 0.06, PI * 0.5 - 0.12, 0.12)
	tw.tween_method(func(a: float) -> void: fall.transform = Transform3D(Basis(axis, a) * base.basis, base.origin), PI * 0.5 - 0.12, PI * 0.5 - 0.06, 0.12)
	tw.tween_interval(0.9)
	tw.tween_callback(func() -> void:
		fall.queue_free()
		for k in count:
			spawn_log(base.origin + away * (2.0 + k * 3.0) + Vector3(0, 0.7, 0)))

func spawn_log(pos: Vector3) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.position = pos
	rb.mass = 5.0
	rb.add_to_group("log")
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.17
	cm.bottom_radius = 0.17
	cm.height = 1.2
	cm.radial_segments = 8
	mi.mesh = cm
	mi.material_override = _mat(Color(0.45, 0.3, 0.18))
	mi.rotation_degrees.z = 90.0
	rb.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.17
	sh.height = 1.2
	cs.shape = sh
	cs.rotation_degrees.z = 90.0
	rb.add_child(cs)
	add_child(rb)
	return rb

# ---- player, minimap, HUD -----------------------------------------------------------------------------------------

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
	snow.layers = 2
	var qm := QuadMesh.new()
	qm.size = Vector2(0.035, 0.035)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.albedo_color = Color(1, 1, 1, 0.9)
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.material = sm
	snow.mesh = qm
	player.add_child(snow)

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
	mm_cam.global_position = Vector3(p.x, 400.0, p.z)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.survival = s
	hud.log_cap = LOG_CAP
	hud.map_tex = mm_vp.get_texture()
	hud.map_radius = MAP_RADIUS
	hud.landmarks = landmarks
	hud.player = player
	layer.add_child(hud)
	hud.say("Day 1. Chop trees, haul logs to the furnace, keep warm. The town is down the road.")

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
	var inside := absf(p.x) < CABIN_HALF.x and absf(p.z) < CABIN_HALF.y and p.y < 3.0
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
	smoke.emitting = on
	boundary_cd = maxf(0.0, boundary_cd - delta)
	var p := player.global_position
	if absf(p.x) > LIMIT or absf(p.z) > LIMIT:
		player.global_position = Vector3(clampf(p.x, -LIMIT, LIMIT), p.y, clampf(p.z, -LIMIT, LIMIT))
		if boundary_cd <= 0.0:
			hud.say("That's too far. You could get lost out here.")
			boundary_cd = 4.0

func _process(delta: float) -> void:
	_update_sky()
	_update_minimap()
	refresh_t -= delta
	if refresh_t <= 0.0:
		refresh_t = 0.4
		_refresh_trees()
	hud.prompt = prompt_for(_target())
	hud.logs = logs_carried
