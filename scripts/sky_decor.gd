extends Node3D
class_name SkyDecor
## What fills the sky besides the colour: low-poly clouds that drift (few on a clear day, many and grey in a snowfall or a blizzard, pink at dusk, dark at night),
## stars that come out when the sun is gone (hidden by storms), and the moon. Everything is unshaded, never fogged, kept off the minimap's layer, and follows the player
## so the sky has no edge. The moon sits where the night light comes from, so the shadows it casts fall the right way.

const CLOUD_COUNT := 24
const STAR_COUNT := 650
const SKY_R := 3400.0

var game
var clouds: Node3D
var cloud_items: Array[MeshInstance3D] = []
var cloud_mat: StandardMaterial3D
var star_mat: StandardMaterial3D
var stars: MultiMeshInstance3D
var moon: MeshInstance3D
var moon_mat: StandardMaterial3D
var glow_mat: StandardMaterial3D
var moon_glow: MeshInstance3D
var drift := 0.0
var shown := 0                                ## how many clouds are visible right now (read by the tests)

func setup(g) -> void:
	game = g
	name = "SkyDecor"
	g.add_child(self)
	_build_clouds()
	_build_stars()
	_build_moon()

func _unshaded(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.disable_fog = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	return m

# ---- clouds -------------------------------------------------------------------------------------------------------------------

## One cloud: a long, low bank of lumpy puffs with a flat grey-blue base, brighter on top and in the middle, not a heap of white balls. The puffs are noise-displaced so no two look alike.
func _cloud_mesh(seed_v: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var nz := FastNoiseLite.new()
	nz.seed = seed_v
	nz.frequency = 1.3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Color(0.93, 0.95, 0.98)
	var under := Color(0.6, 0.67, 0.77)
	var puffs := r.randi_range(11, 17)
	var length := r.randf_range(110.0, 190.0)
	var bend := r.randf_range(-30.0, 30.0)
	for p in puffs:
		var u := r.randf_range(-1.0, 1.0)
		var mid := 1.0 - absf(u)                                   ## biggest and tallest in the middle of the bank
		var centre := Vector3(u * length, r.randf_range(-3.0, 5.0) + mid * 7.0, bend * u * u + r.randf_range(-16.0, 16.0))
		var rad := r.randf_range(15.0, 32.0) * (0.55 + 0.7 * mid)
		var sm := SphereMesh.new()
		sm.radial_segments = 10
		sm.rings = 5
		sm.radius = 1.0
		sm.height = 2.0
		var arr := sm.get_mesh_arrays()
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for i in idx:
			var v := verts[i]
			v *= 1.0 + 0.22 * nz.get_noise_3dv(v * 1.7 + centre * 0.05)
			v.y = maxf(v.y, -0.3)                                      ## a flat base
			var c := under.lerp(top, smoothstep(-0.3, 0.7, norms[i].y))
			st.set_color(c)
			st.add_vertex(centre + Vector3(v.x * rad, v.y * rad * 0.5, v.z * rad * 0.85))
	return st.commit()

func _build_clouds() -> void:
	clouds = Node3D.new()
	clouds.name = "Clouds"
	add_child(clouds)
	cloud_mat = _unshaded(Color.WHITE)
	cloud_mat.vertex_color_use_as_albedo = true
	var meshes: Array[ArrayMesh] = []
	for k in 4:
		meshes.append(_cloud_mesh(100 + k * 17))
	var r := RandomNumberGenerator.new()
	r.seed = 77
	for i in CLOUD_COUNT:
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[i % meshes.size()]
		mi.material_override = cloud_mat
		mi.layers = 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ang := (float(i) + r.randf_range(-0.4, 0.4)) / CLOUD_COUNT * TAU
		var dist := r.randf_range(900.0, 2700.0)
		var sc := r.randf_range(0.8, 1.7)
		mi.position = Vector3(sin(ang) * dist, r.randf_range(680.0, 1050.0), -cos(ang) * dist)
		mi.rotation.y = r.randf() * TAU
		mi.scale = Vector3(sc, sc * r.randf_range(0.8, 1.2), sc)
		clouds.add_child(mi)
		cloud_items.append(mi)

# ---- stars and the moon -------------------------------------------------------------------------------------------------------

func _build_stars() -> void:
	star_mat = _unshaded(Color(1, 1, 1, 0.0))
	star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	star_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	star_mat.albedo_texture = Kit.new_soft_dot()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = qm
	mm.instance_count = STAR_COUNT
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	for i in STAR_COUNT:
		var d := Vector3(r.randf_range(-1, 1), r.randf_range(0.04, 1.0), r.randf_range(-1, 1)).normalized()
		var sz := r.randf_range(16.0, 34.0) * (1.0 if r.randf() > 0.12 else 1.8)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(sz, sz, sz)), d * SKY_R))
	stars = MultiMeshInstance3D.new()
	stars.multimesh = mm
	stars.material_override = star_mat
	stars.layers = 2
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stars)

func _build_moon() -> void:
	var g := Gradient.new()
	g.set_offset(0, 0.82)
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_offset(1, 0.9)
	g.set_color(1, Color(1, 1, 1, 0))
	var disc := GradientTexture2D.new()
	disc.gradient = g
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	disc.width = 128
	disc.height = 128
	moon_mat = _unshaded(Color(0.93, 0.95, 1.0, 0.0))
	moon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	moon_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	moon_mat.albedo_texture = disc
	var qm := QuadMesh.new()
	qm.size = Vector2(300.0, 300.0)
	moon = MeshInstance3D.new()
	moon.mesh = qm
	moon.material_override = moon_mat
	moon.layers = 2
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(moon)
	glow_mat = _unshaded(Color(0.6, 0.72, 1.0, 0.0))
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow_mat.albedo_texture = Kit.new_soft_dot()
	var gq := QuadMesh.new()
	gq.size = Vector2(1100.0, 1100.0)
	moon_glow = MeshInstance3D.new()
	moon_glow.mesh = gq
	moon_glow.material_override = glow_mat
	moon_glow.layers = 2
	moon_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(moon_glow)

# ---- every frame -------------------------------------------------------------------------------------------------------------

func update(delta: float) -> void:
	if game == null or game.player == null:
		return
	var g = game
	global_position = g.player.global_position
	var day: float = g.s.daylight()
	var k := clampf(day * 2.0, 0.0, 1.0)
	var storm: float = clampf(g.storm, 0.0, 1.0)
	var night := clampf(1.0 - day * 3.0, 0.0, 1.0)
	# how many clouds: a few on a clear day, more in snowfall, a full sky in a blizzard
	var cover := 0.0
	match g.weather_kind:
		"snow":
			cover = 0.55
		"heavy":
			cover = 0.8
		"wind":
			cover = 0.45
		"blizzard":
			cover = 1.0
	cover = maxf(cover, storm)
	shown = int(round(lerpf(7.0, float(CLOUD_COUNT), cover)))
	for i in cloud_items.size():
		cloud_items[i].visible = i < shown
	drift += delta * 0.0007
	clouds.rotation.y = drift
	# the colour of the clouds: white by day, pink at dusk and dawn, dark blue at night, grey in a storm
	var dusk := clampf(1.0 - absf(day - 0.12) / 0.2, 0.0, 1.0) if day < 0.35 else 0.0
	var tint := Color(0.1, 0.13, 0.26).lerp(Color(0.95, 0.96, 0.98), k)
	tint = tint.lerp(Color(1.0, 0.72, 0.62), dusk * 0.55 * (1.0 - night))
	tint = tint.lerp(Color(0.74, 0.76, 0.8) * (0.2 + 0.8 * k), clampf(storm * 1.2 + (0.35 if g.weather_kind in ["heavy", "blizzard"] else 0.0), 0.0, 0.9))
	cloud_mat.albedo_color = tint
	# stars appear as the light goes and storms hide them
	star_mat.albedo_color = Color(1.0, 1.0, 1.0, night * (1.0 - storm * 1.5) * 0.9 if storm < 0.66 else 0.0)
	# the moon sits where the night light comes from, high enough to see
	var toward_light: Vector3 = g.sun.global_transform.basis.z
	var moon_dir := Vector3(toward_light.x, maxf(toward_light.y, 0.38), toward_light.z).normalized()
	var m_alpha := night * (1.0 - storm * 1.6)
	moon.position = moon_dir * (SKY_R - 100.0)
	moon_glow.position = moon.position
	moon_mat.albedo_color = Color(0.93, 0.95, 1.0, clampf(m_alpha, 0.0, 1.0))
	glow_mat.albedo_color = Color(0.5, 0.64, 1.0, clampf(m_alpha, 0.0, 1.0) * 0.22)
	moon.visible = m_alpha > 0.02
	moon_glow.visible = m_alpha > 0.02
	stars.visible = night > 0.02 and storm < 0.66

func _process(delta: float) -> void:
	update(minf(delta, 0.1))
