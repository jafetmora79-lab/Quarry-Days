extends RefCounted
class_name Mountains
## The mountain country round the valley (all decorative: no collision, never drawn on the minimap).
## assets/mountains/ holds four sector meshes sculpted in Blender (tools: make_ranges.py): one continuous, eroded landscape split along the diagonals into the NORTH sector
## (Timberlane's signature mountain, with its long west arete, short steep east arete and the buttress that runs down toward the cabin), the EAST range (jagged arêtes
## running north to south), the SOUTH sector (lower and broader, with a pass left open behind Pinecrest) and the WEST massif (rounded, with snowfields). Heights are absolute:
## nothing is scaled here. Every sector rises out of the same broad foothills, so the ranges are joined by passes and ridges; their inner border sinks under the valley floor.
## The valley floor (built here) continues the playable terrain's own edge heights outward and carries a thin decorative pine forest; more decorative pines stand on the
## mountain slopes (positions baked in far_trees.json), dense in the foothills and thinning to nothing at the tree line.
## Colours are albedo only (blue-grey rock, snow that gathers by elevation, slope, orientation and gullies); the light is the world's own, and the haze shader
## (shaders/mountain.gdshader) is steered by apply_light() from the sky colour and the weather.

const DIR := "res://assets/mountains/"
const SECTORS := ["north", "east", "south", "west"]
const PLAY := 600.0                          ## half the playable terrain (WORLD / 2)
const RING_END := 4300.0

# ---- the valley floor under the mountains -------------------------------------------------------------------------------------

## Ground height outside the playable square: the terrain's own edge height, easing out to the average edge height so the floor is nearly level where the mountains stand.
static func floor_height(g, x: float, z: float, avg: float, noise: FastNoiseLite) -> float:
	var cx := clampf(x, -PLAY + 1.0, PLAY - 1.0)
	var cz := clampf(z, -PLAY + 1.0, PLAY - 1.0)
	var e0: float = g.ground_at(cx, cz)
	var beyond := Vector2(x - cx, z - cz).length()
	var w := smoothstep(0.0, 900.0, beyond)
	return lerpf(e0 - 1.5, avg, w) + noise.get_noise_2d(x, z) * 14.0 * w

static func _axis() -> Array[float]:
	var pos: Array[float] = [0.0]
	var x := 0.0
	var step := 70.0
	while x < RING_END:
		x += step
		pos.append(x)
		if x > 560.0:
			step *= 1.16
	var full: Array[float] = []
	for i in range(pos.size() - 1, 0, -1):
		full.append(-pos[i])
	for p in pos:
		full.append(p)
	return full

static func _lin(c: Color) -> Color:
	return Color(pow(c.r, 2.2), pow(c.g, 2.2), pow(c.b, 2.2))

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.y < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	n = n.normalized()
	for v: Vector3 in [a, c, b]:              ## clockwise seen from above (Godot's front face): the other order drew the foothills as back faces lit from below, a dark band
		st.set_normal(n)
		st.set_color(col)
		st.add_vertex(v)

static func _build_floor(g, avg: float, noise: FastNoiseLite, mat: Material, rng: RandomNumberGenerator) -> MeshInstance3D:
	var axis := _axis()
	var n := axis.size()
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		for i in n:
			var x := axis[i]
			var z := axis[j]
			if maxf(absf(x), absf(z)) < PLAY:
				hs[j * n + i] = g.ground_at(x, z) - 4.0           ## under the real terrain, never seen
			else:
				hs[j * n + i] = floor_height(g, x, z, avg, noise)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var forest := _lin(Color(0.7, 0.75, 0.76))          ## snowy ground between the far pines: pale and cool (the old teal-green read as a dark lake once the light was calmer)
	var forest_b := _lin(Color(0.76, 0.8, 0.82))
	var snow := _lin(Color(0.86, 0.89, 0.94))
	for j in n - 1:
		for i in n - 1:
			var x0 := axis[i]
			var x1 := axis[i + 1]
			var z0 := axis[j]
			var z1 := axis[j + 1]
			# cells deep inside the playable ground are covered by the real terrain
			if maxf(maxf(absf(x0), absf(x1)), maxf(absf(z0), absf(z1))) < PLAY - 100.0:
				continue
			if Waterways.far_cell_over_tunnel(x0, x1, z0, z1):
				continue
			var p00 := Vector3(x0, hs[j * n + i], z0)
			var p10 := Vector3(x1, hs[j * n + i + 1], z0)
			var p01 := Vector3(x0, hs[(j + 1) * n + i], z1)
			var p11 := Vector3(x1, hs[(j + 1) * n + i + 1], z1)
			for t: Array in [[p00, p10, p01], [p10, p11, p01]]:
				var mid: Vector3 = ((t[0] as Vector3) + (t[1] as Vector3) + (t[2] as Vector3)) / 3.0
				var line := 105.0 + 55.0 * noise.get_noise_2d(mid.x * 2.1, mid.z * 2.1)
				var col := forest.lerp(forest_b, rng.randf())
				col = col.lerp(snow, smoothstep(line - 15.0, line + 45.0, mid.y))
				col = col * rng.randf_range(0.92, 1.08)
				_tri(st, t[0], t[1], t[2], col)
	var mi := MeshInstance3D.new()
	mi.name = "ValleyFloor"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.layers = 2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# ---- decorative far forest (a cheap cone pine) ---------------------------------------------------------------------------------

static func _pine_mesh() -> ArrayMesh:
	# dark green boughs with a separate cap of snow near the top of each tier (not snow mixed through the green), so the far forest is the same colour as the near one
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var green := _lin(Color(0.1, 0.24, 0.16))
	var green_b := _lin(Color(0.14, 0.3, 0.19))
	var snow := _lin(Color(0.84, 0.87, 0.9))
	var sides := 7
	for tier in 3:
		var y0 := 2.0 + tier * 3.0
		var rad := 3.3 - tier * 0.85
		var apex := Vector3(0, y0 + 4.2, 0)
		for k in sides:
			var a0 := TAU * k / sides
			var a1 := TAU * (k + 1) / sides
			var b0 := Vector3(cos(a0) * rad, y0, sin(a0) * rad)
			var b1 := Vector3(cos(a1) * rad, y0, sin(a1) * rad)
			var m0 := b0.lerp(apex, 0.6)
			var m1 := b1.lerp(apex, 0.6)
			var col := green if k % 2 == 0 else green_b
			_tri(st, b0, b1, m0, col)
			_tri(st, b1, m1, m0, col)
			_tri(st, m0, m1, apex, snow)
	return st.commit()

static func _add_trees(root: Node3D, mesh: Mesh, mat: Material, buckets: Dictionary, range_end: float) -> void:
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
		mmi.material_override = mat
		mmi.layers = 2
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = range_end
		mmi.visibility_range_end_margin = 150.0
		root.add_child(mmi)

## Pines on the valley floor just outside the playable ground, thinning with altitude and distance.
static func _floor_forest(g, avg: float, noise: FastNoiseLite, mat: Material, rng: RandomNumberGenerator, mesh: Mesh) -> Node3D:
	var root := Node3D.new()
	root.name = "FloorForest"
	var buckets := {}
	var spacing := 26.0
	var lim := 1000.0
	var x := -lim
	while x < lim:
		var z := -lim
		while z < lim:
			var px := x + rng.randf_range(-10.0, 10.0)
			var pz := z + rng.randf_range(-10.0, 10.0)
			z += spacing
			var cheb := maxf(absf(px), absf(pz))
			if cheb < PLAY + 4.0:
				continue
			var y := floor_height(g, px, pz, avg, noise)
			var p := (1.0 - smoothstep(95.0, 175.0, y)) * (0.55 + 0.25 * (noise.get_noise_2d(px * 1.7, pz * 1.7) + 1.0))
			p *= 1.0 - smoothstep(800.0, 1000.0, cheb)
			if rng.randf() > p:
				continue
			var key := Vector2i(int(floor(px / 400.0)), int(floor(pz / 400.0)))
			if not buckets.has(key):
				buckets[key] = []
			(buckets[key] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.9, 1.9)), Vector3(px, y - 0.3, pz)))
		x += spacing
	_add_trees(root, mesh, mat, buckets, 1500.0)
	return root

## Pines on the mountain slopes, from the positions baked in Blender (dense in the foothills, none above the tree line).
static func _slope_forest(y0: float, mat: Material, rng: RandomNumberGenerator, mesh: Mesh) -> Node3D:
	var root := Node3D.new()
	root.name = "SlopeForest"
	var f := FileAccess.open(DIR + "far_trees.json", FileAccess.READ)
	if f == null:
		return root
	var data = JSON.parse_string(f.get_as_text())
	if not (data is Array):
		return root
	var buckets := {}
	for p in data:
		var px := float(p[0])
		var pz := float(p[2])
		if maxf(absf(px), absf(pz)) < PLAY + 250.0:
			continue
		var key := Vector2i(int(floor(px / 600.0)), int(floor(pz / 600.0)))
		if not buckets.has(key):
			buckets[key] = []
		(buckets[key] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(1.1, 2.6)), Vector3(px, y0 + float(p[1]) - 0.4, pz)))
	_add_trees(root, mesh, mat, buckets, 3600.0)
	return root

# ---- everything ---------------------------------------------------------------------------------------------------------------

## Builds the whole range; `g` is the game (it needs ground_at). Returns a Node3D holding the sector meshes, the valley floor and the two decorative forests.
const MESHY := DIR + "MTN_meshy_range.glb"

## The mountains as Meshy modelled them: a cluster of four snowy peaks, copied round the valley in three rings (and one big signature cluster to the north), each copy turned and
## stretched differently, so near foothills grade into a high far skyline. They stand on a wide pale floor that runs out to the horizon, and take the same soft haze as before.
static func _meshy_ring(root: Node3D, y0: float, tex_mat: ShaderMaterial, floor_mat: Material) -> int:
	var mesh: Mesh = Kit.merged_mesh(MESHY)
	if mesh == null:
		return 0
	var sm := mesh.surface_get_material(0)
	if sm is StandardMaterial3D and (sm as StandardMaterial3D).albedo_texture != null:
		var pm := Kit.pixelate(sm, 256) as StandardMaterial3D                  ## crisp 256-pixel texture, sampled without smoothing in the shader
		tex_mat.set_shader_parameter("albedo_tex", pm.albedo_texture)
	var bb := mesh.get_aabb()
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var placed := 0
	# [count, radius from, radius to, width from, width to, height from, height to] (metres; the cluster is 0.93 wide and 0.23 high before scaling)
	var rings := [
		[16, 1500.0, 2300.0, 800.0, 1300.0, 230.0, 360.0],
		[14, 2400.0, 3100.0, 1500.0, 2200.0, 420.0, 640.0],
		[10, 3200.0, 3650.0, 2400.0, 3200.0, 800.0, 1100.0],
	]
	for ring: Array in rings:
		for i in int(ring[0]):
			var a := (float(i) + rng.randf_range(-0.3, 0.3)) / float(ring[0]) * TAU
			var r := rng.randf_range(float(ring[1]), float(ring[2]))
			var w := rng.randf_range(float(ring[3]), float(ring[4]))
			var h := rng.randf_range(float(ring[5]), float(ring[6]))
			_meshy_instance(root, mesh, bb, y0, Vector2(sin(a) * r, -cos(a) * r), w, h, rng.randf() * TAU, tex_mat)
			placed += 1
	# the signature: one huge cluster to the north, behind the rest
	_meshy_instance(root, mesh, bb, y0, Vector2(150.0, -3450.0), 4200.0, 1500.0, 0.4, tex_mat)
	placed += 1
	# a pale floor out to the horizon for the bases to stand on
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 48
	var col := Color(0.84, 0.9, 0.98)
	for k in segs:
		var a0 := TAU * float(k) / float(segs)
		var a1 := TAU * float(k + 1) / float(segs)
		var i0 := Vector3(sin(a0) * 700.0, y0 - 6.0, -cos(a0) * 700.0)
		var i1 := Vector3(sin(a1) * 700.0, y0 - 6.0, -cos(a1) * 700.0)
		var o0 := Vector3(sin(a0) * 4700.0, y0 - 6.0, -cos(a0) * 4700.0)
		var o1 := Vector3(sin(a1) * 4700.0, y0 - 6.0, -cos(a1) * 4700.0)
		for tri: Array in [[i0, o0, i1], [i1, o0, o1]]:
			for v: Vector3 in tri:
				st.set_normal(Vector3.UP)
				st.set_color(col)
				st.add_vertex(v)
	var fl := MeshInstance3D.new()
	fl.name = "FarFloor"
	fl.mesh = st.commit()
	fl.material_override = floor_mat
	fl.layers = 2
	fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(fl)
	return placed

static func _meshy_instance(root: Node3D, mesh: Mesh, bb: AABB, y0: float, at: Vector2, width: float, height: float, yaw: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.set_meta("range", true)
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = 2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sx := width / maxf(bb.size.x, 0.01)
	var sy := height / maxf(bb.size.y, 0.01)
	mi.scale = Vector3(sx, sy, sx)
	mi.rotation.y = yaw
	# the lowest point of the model sits a little below the floor, so its ragged base is buried
	mi.position = Vector3(at.x, y0 - 6.0 - bb.position.y * sy - height * 0.06, at.y)
	root.add_child(mi)

static func build(g) -> Node3D:
	var root := Node3D.new()
	root.name = "Mountains"
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/mountain.gdshader")
	root.set_meta("material", mat)
	var tex_mat := ShaderMaterial.new()
	tex_mat.shader = load("res://shaders/mountain_tex.gdshader")
	root.set_meta("materials", [mat, tex_mat])
	var use_meshy := ResourceLoader.exists(MESHY)
	var use_v3 := use_meshy and ResourceLoader.exists(DIR + "MTN_peak_0.glb")
	root.set_meta("env", g.env)
	# the valley floor and its pines stand within a kilometre or two of the playable ground, in the world's own fog; only the sector meshes, far beyond the fog's reach, use the haze shader
	var near_mat := StandardMaterial3D.new()
	near_mat.vertex_color_use_as_albedo = true
	near_mat.roughness = 1.0
	near_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var noise := FastNoiseLite.new()
	noise.seed = 19
	noise.frequency = 0.0028
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var avg := 0.0                                           ## the average height of the playable terrain's edge: where the far floor settles
	for k in 64:
		var a := TAU * k / 64.0
		avg += g.ground_at(sin(a) * 560.0, -cos(a) * 560.0)
	avg /= 64.0
	var y0 := avg - 20.0                                     ## the sector meshes are modelled from this level
	root.set_meta("base_y", y0)
	var placed := 0
	if use_v3:
		# one continuous range: four different peaks along irregular ridges, undulating foothills under them, and a decorative forest placed from the real heights
		var msm := (Kit.merged_mesh(MESHY) as Mesh).surface_get_material(0)
		if msm is StandardMaterial3D and (msm as StandardMaterial3D).albedo_texture != null:
			tex_mat.set_shader_parameter("albedo_tex", (Kit.pixelate(msm, 256) as StandardMaterial3D).albedo_texture)
		var rv := RangeV3.new()
		placed = rv.build(g, root, y0, avg, tex_mat, mat, mat, _pine_mesh())
		root.set_meta("v3", true)
		root.set_meta("range_v3", rv)
		root.set_meta("meshy", true)
		root.set_meta("placed", placed)
		return root
	if use_meshy:
		placed = _meshy_ring(root, y0, tex_mat, mat)
	for key in (SECTORS if not use_meshy else []):
		var mesh: Mesh = Kit.merged_mesh(DIR + "MTN_sector_%s.glb" % key)
		if mesh == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Sector_" + String(key)
		mi.mesh = mesh
		mi.material_override = mat
		mi.layers = 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0.0, y0, 0.0)
		root.add_child(mi)
		placed += 1
	root.set_meta("placed", placed)
	var pine := _pine_mesh()
	root.add_child(_build_floor(g, avg, noise, near_mat, rng))
	root.add_child(_floor_forest(g, avg, noise, near_mat, rng, pine))
	if not use_meshy:
		root.add_child(_slope_forest(y0, near_mat, rng, pine))
	root.set_meta("meshy", use_meshy)
	return root

## Steers the haze from the sky: its colour is the horizon (so it follows sunrise, noon, sunset and night), cooler and softer with distance; a storm pulls the haze in.
static func apply_light(root: Node3D, horizon: Color, top: Color, storm: float) -> void:
	if root == null or not root.has_meta("material"):
		return
	storm = smoothstep(0.1, 0.65, storm)                       ## a real storm hides the range quickly
	var mats: Array = root.get_meta("materials") if root.has_meta("materials") else [root.get_meta("material")]
	var hz := horizon.lerp(Color(0.6, 0.72, 0.95) * horizon.get_luminance() * 1.4, 0.15 * (1.0 - storm))
	hz = hz.lerp(top.lerp(horizon, 0.5), storm * 0.9)           ## in a storm the far peaks take the colour of the sky behind them and vanish
	var fog_d := 0.001
	var fog_c := hz
	if root.has_meta("env"):
		var e: Environment = root.get_meta("env")
		fog_d = e.fog_density
		fog_c = e.fog_light_color
	for m: ShaderMaterial in mats:
		m.set_shader_parameter("fog_density", fog_d)
		m.set_shader_parameter("fog_color", fog_c)
		m.set_shader_parameter("fog_cap", lerpf(0.2 if m == mats[mats.size() - 1] else 0.3, 1.0, storm))         ## the peaks keep more contrast than the foothills and forest in front of them
		m.set_shader_parameter("haze_color", hz)
		m.set_shader_parameter("haze_near", lerpf(1100.0, 80.0, storm))
		m.set_shader_parameter("haze_far", lerpf(5200.0, 700.0, storm))
		m.set_shader_parameter("haze_max", lerpf(0.3, 1.0, storm))
