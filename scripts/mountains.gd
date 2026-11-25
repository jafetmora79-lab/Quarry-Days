extends RefCounted
class_name Mountains
## The mountain country round the valley, in three layers (all decorative: no collision, never drawn on the minimap):
##   middle distance: a valley floor that continues the playable terrain outward (square grid, coarser with distance) with thin decorative pine forest on its lower
##                    slopes, and low forested foothills made in Blender (MTN_foothill_a/b);
##   further out:     wide massifs and long ridges (MTN_massif_wide, MTN_ridge_long);
##   skyline:         tall horns, twin peaks and spires (MTN_peak_tall, MTN_peak_twin, MTN_spire, in their simplified "_far" versions).
## The Blender meshes carry albedo only (dark blue-grey rock, irregular off-white snow, dark forest below the tree line). Light comes from the world's sun and sky, and
## the distance haze from shaders/mountain.gdshader, which Mountains.apply_light() steers from the sky colour and the weather every time the sky updates.

const DIR := "res://assets/mountains/"
const HALF := {"peak_tall": 900.0, "massif_wide": 1000.0, "ridge_long": 1250.0, "peak_twin": 900.0, "spire": 700.0, "foothill_a": 620.0, "foothill_b": 560.0}
const PLAY := 600.0                          ## half the playable terrain (WORLD / 2)
const RING_END := 4300.0

## [type, bearing in degrees (0 = north = -Z, 90 = east), horizontal scale, height scale, yaw, preferred distance, simplified mesh?]
const LAYOUT := [
	["foothill_a", 0.0, 1.0, 1.7, 10.0, 1000.0, false], ["foothill_b", 28.0, 1.1, 1.9, 80.0, 1000.0, false], ["foothill_a", 62.0, 0.95, 1.6, 200.0, 1000.0, false],
	["foothill_b", 98.0, 1.0, 1.7, 140.0, 1000.0, false], ["foothill_a", 135.0, 1.1, 1.5, 20.0, 1000.0, false], ["foothill_b", 172.0, 1.15, 1.8, 260.0, 1000.0, false],
	["foothill_a", 205.0, 1.0, 1.6, 100.0, 1000.0, false], ["foothill_b", 238.0, 0.95, 1.5, 300.0, 1000.0, false], ["foothill_a", 272.0, 1.1, 1.8, 40.0, 1000.0, false],
	["foothill_b", 305.0, 1.05, 1.7, 160.0, 1000.0, false], ["foothill_a", 335.0, 1.0, 1.8, 230.0, 1000.0, false],
	["massif_wide", 8.0, 1.1, 1.5, 200.0, 1500.0, false], ["ridge_long", 52.0, 1.1, 1.5, 20.0, 1700.0, false], ["massif_wide", 96.0, 1.0, 1.55, -30.0, 1600.0, false],
	["ridge_long", 150.0, 1.2, 1.4, 70.0, 1800.0, false], ["massif_wide", 190.0, 1.15, 1.5, 110.0, 1700.0, false], ["ridge_long", 238.0, 1.1, 1.4, 140.0, 1700.0, false],
	["massif_wide", 282.0, 1.05, 1.6, 30.0, 1650.0, false], ["ridge_long", 325.0, 1.15, 1.5, 250.0, 1700.0, false],
	["peak_tall", 352.0, 1.4, 2.0, 0.0, 2300.0, true], ["spire", 22.0, 1.6, 2.3, 60.0, 2500.0, true], ["peak_twin", 66.0, 1.6, 2.0, 100.0, 2600.0, true],
	["peak_tall", 112.0, 1.4, 1.9, 200.0, 2500.0, true], ["spire", 160.0, 1.6, 2.1, 30.0, 2600.0, true], ["peak_tall", 205.0, 1.5, 1.9, 150.0, 2700.0, true],
	["peak_twin", 250.0, 1.6, 2.0, 40.0, 2600.0, true], ["spire", 292.0, 1.6, 2.3, 300.0, 2500.0, true], ["peak_twin", 330.0, 1.5, 2.1, 190.0, 2500.0, true],
]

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
	for v: Vector3 in [a, b, c]:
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
	var forest := _lin(Color(0.42, 0.55, 0.52))
	var forest_b := _lin(Color(0.48, 0.62, 0.58))
	var snow := _lin(Color(0.84, 0.88, 0.96))
	for j in n - 1:
		for i in n - 1:
			var x0 := axis[i]
			var x1 := axis[i + 1]
			var z0 := axis[j]
			var z1 := axis[j + 1]
			# cells deep inside the playable ground are covered by the real terrain
			if maxf(maxf(absf(x0), absf(x1)), maxf(absf(z0), absf(z1))) < PLAY - 100.0:
				continue
			var p00 := Vector3(x0, hs[j * n + i], z0)
			var p10 := Vector3(x1, hs[j * n + i + 1], z0)
			var p01 := Vector3(x0, hs[(j + 1) * n + i], z1)
			var p11 := Vector3(x1, hs[(j + 1) * n + i + 1], z1)
			for t: Array in [[p00, p10, p01], [p10, p11, p01]]:
				var mid: Vector3 = ((t[0] as Vector3) + (t[1] as Vector3) + (t[2] as Vector3)) / 3.0
				# dark pine forest up to the tree line, then snow; irregular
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

# ---- decorative far forest (a cheap cone pine, thinning with altitude) ---------------------------------------------------------

static func _pine_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var green := _lin(Color(0.26, 0.4, 0.38))
	var green_b := _lin(Color(0.32, 0.47, 0.42))
	var snow := _lin(Color(0.8, 0.86, 0.95))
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
			var col := green if k % 2 == 0 else green_b
			col = col.lerp(snow, 0.35 + 0.1 * tier)
			_tri(st, b0, b1, apex, col)
	return st.commit()

static func _build_forest(g, avg: float, noise: FastNoiseLite, mat: Material, rng: RandomNumberGenerator, keep_clear: Array) -> Node3D:
	var root := Node3D.new()
	root.name = "FarForest"
	var mesh := _pine_mesh()
	var buckets := {}
	var spacing := 30.0
	var lim := 1700.0
	var x := -lim
	while x < lim:
		var z := -lim
		while z < lim:
			var px := x + rng.randf_range(-12.0, 12.0)
			var pz := z + rng.randf_range(-12.0, 12.0)
			z += spacing
			var cheb := maxf(absf(px), absf(pz))
			if cheb < PLAY + 4.0:
				continue
			var blocked := false
			for c: Vector3 in keep_clear:                    ## foothills stand here; trees would only be buried in them
				if Vector2(px - c.x, pz - c.z).length() < c.y:
					blocked = true
					break
			if blocked:
				continue
			var y := floor_height(g, px, pz, avg, noise)
			var p := (1.0 - smoothstep(95.0, 165.0, y)) * (0.5 + 0.25 * (noise.get_noise_2d(px * 1.7, pz * 1.7) + 1.0))
			p *= 1.0 - smoothstep(1200.0, 1700.0, cheb)      ## thinning out with distance
			if rng.randf() > p:
				continue
			var key := Vector2i(int(floor(px / 400.0)), int(floor(pz / 400.0)))
			if not buckets.has(key):
				buckets[key] = []
			(buckets[key] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.9, 1.9)), Vector3(px, y - 0.3, pz)))
		x += spacing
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
		mmi.visibility_range_end = 1900.0
		mmi.visibility_range_end_margin = 100.0
		root.add_child(mmi)
	return root

# ---- everything ---------------------------------------------------------------------------------------------------------------

## Builds the whole range; `g` is the game (it needs ground_at). Returns a Node3D holding the floor, the far forest and the mountain meshes.
static func build(g) -> Node3D:
	var root := Node3D.new()
	root.name = "Mountains"
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/mountain.gdshader")
	root.set_meta("material", mat)
	var noise := FastNoiseLite.new()
	noise.seed = 19
	noise.frequency = 0.0028
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	# the average height of the playable terrain's edge: where the far floor settles
	var avg := 0.0
	for k in 64:
		var a := TAU * k / 64.0
		avg += g.ground_at(sin(a) * 560.0, -cos(a) * 560.0)
	avg /= 64.0
	var cache := {}
	var clear: Array = []
	var placed := 0
	for spec: Array in LAYOUT:
		var kind := String(spec[0])
		var far := bool(spec[6])
		var path := DIR + "MTN_" + kind + ("_far" if far else "") + ".glb"
		if not cache.has(path):
			cache[path] = Kit.merged_mesh(path)
		var mesh: Mesh = cache[path]
		if mesh == null:
			continue
		var sxz := float(spec[2])
		var a := deg_to_rad(float(spec[1]))
		var dir := Vector2(sin(a), -cos(a))
		var m := maxf(absf(dir.x), absf(dir.y))
		var req := PLAY + 1.0 * float(HALF[kind]) * sxz          ## the footprint must lie outside the playable ground
		var dist := maxf(float(spec[5]), req / m)
		var pos := dir * dist
		var base := floor_height(g, pos.x, pos.y, avg, noise) - 22.0
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.layers = 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(spec[4]))).scaled(Vector3(sxz, float(spec[3]), sxz)), Vector3(pos.x, base, pos.y))
		root.add_child(mi)
		placed += 1
		if kind.begins_with("foothill"):
			clear.append(Vector3(pos.x, float(HALF[kind]) * sxz * 0.55, pos.y))
	root.set_meta("placed", placed)
	root.add_child(_build_floor(g, avg, noise, mat, rng))
	root.add_child(_build_forest(g, avg, noise, mat, rng, clear))
	return root

## Steers the haze from the sky: its colour is the horizon (so it follows sunrise, noon, sunset and night), a little lighter and bluer; a storm pulls the haze in close.
static func apply_light(root: Node3D, horizon: Color, top: Color, storm: float) -> void:
	if root == null or not root.has_meta("material"):
		return
	storm = smoothstep(0.1, 0.65, storm)                       ## a real storm hides the range quickly
	var mat: ShaderMaterial = root.get_meta("material")
	var hz := horizon.lerp(Color(0.66, 0.76, 0.98) * horizon.get_luminance() * 1.6, 0.3 * (1.0 - storm))
	hz = hz.lerp(top.lerp(horizon, 0.5), storm * 0.9)                  ## in a storm the far peaks take the colour of the sky behind them and vanish
	mat.set_shader_parameter("haze_color", hz)
	mat.set_shader_parameter("fill", clampf(horizon.get_luminance() * 0.5, 0.035, 0.3))
	mat.set_shader_parameter("haze_near", lerpf(450.0, 80.0, storm))
	mat.set_shader_parameter("haze_far", lerpf(3200.0, 700.0, storm))
	mat.set_shader_parameter("haze_max", lerpf(0.82, 1.0, storm))
