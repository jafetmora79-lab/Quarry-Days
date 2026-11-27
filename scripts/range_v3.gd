extends RefCounted
class_name RangeV3
## The mountain country, version 3: one continuous landscape instead of copies of a cluster set in rings.
##
## - Four different peaks (cut from the Meshy range, assets/mountains/MTN_peak_0..3.glb) are placed along a few irregular ridge lines (no circle): overlapping, varied in size,
##   turned and mildly stretched, with one dominant mountain behind the cabin (north) and a lower, open south where Pinecrest lies.
## - Under them lies an undulating foothill terrain (rolling hills, ridged spurs, uplift under every peak so their bases merge into the land) that continues the playable
##   terrain's own edge. It is coloured by height and slope: snowy forest floor low down, rock on the steep parts, snow high up and on the gentle slopes.
## - Decorative pines are placed from the real heights (the foothill terrain and the peaks' own surfaces, rasterised from their meshes): dense low down, small clusters higher up,
##   a few alpine trees, nothing above the tree line. MultiMeshes by tile, no collision, off the minimap.
## - Terrain, trees and peaks all share the same fog-like distance haze (shaders/mountain*.gdshader), steered from the sky.

const DIR := "res://assets/mountains/"
const PLAY := 600.0
const GRID_N := 160                           ## the coarse height grid over the whole range (for placing trees on the peaks): 160 x 160 cells
const GRID_HALF := 4800.0
const SHAPE_N := 40                           ## each peak shape rasterised to 40 x 40 for height lookups

var g
var y0 := 0.0
var avg := 0.0
var noise: FastNoiseLite                      ## the base floor noise (as before)
var relief: FastNoiseLite                     ## rolling foothills
var ridged: FastNoiseLite                     ## spurs and ridges
var shapes: Array = []                        ## {mesh, aabb, grid: PackedFloat32Array (heights, -1 outside), half: Vector2}
var peaks: Array = []                         ## {shape, pos: Vector2, scale: Vector3, yaw, base_y}
var peak_grid := PackedFloat32Array()         ## highest peak surface over each coarse cell (-1e9 where none)
var rng := RandomNumberGenerator.new()
var peak_count := 0

# ---- terrain ----------------------------------------------------------------------------------------------------------------------

func uplift(x: float, z: float) -> float:
	var up := 0.0
	for p: Dictionary in peaks:
		var pos: Vector2 = p["pos"]
		var rad: float = float(p["radius"])
		if absf(x - pos.x) > rad or absf(z - pos.y) > rad:
			continue
		var d := Vector2(x - pos.x, z - pos.y).length()
		if d < rad:
			var k := 1.0 - (d / rad) * (d / rad)
			up = maxf(up, float(p["bump"]) * k * sqrt(k))          ## the highest bump counts (overlapping ones do not pile up into a tower)
	return up

## Height of the foothill terrain at (x, z): the playable edge continuing outward (Mountains.floor_height), plus rolling hills, ridged spurs and the uplift under each peak.
func terrain_h(x: float, z: float) -> float:
	var base := Mountains.floor_height(g, x, z, avg, noise)
	var cx := clampf(x, -PLAY, PLAY)
	var cz := clampf(z, -PLAY, PLAY)
	var beyond := Vector2(x - cx, z - cz).length()
	var w := smoothstep(60.0, 1300.0, beyond)
	var south := smoothstep(150.0, 900.0, z) * (1.0 - smoothstep(900.0, 1800.0, absf(x)))      ## the open valley behind Pinecrest stays low
	var rel := (relief.get_noise_2d(x, z) * 0.5 + 0.5) * 46.0 + (1.0 - absf(ridged.get_noise_2d(x * 0.6, z * 0.6))) * 70.0 * smoothstep(500.0, 2200.0, beyond)
	return base + rel * w * (1.0 - 0.75 * south) + uplift(x, z) * w

## Slope from one-sided differences (h is the height already known at (x, z)): rise over run.
func slope_at(fn: Callable, x: float, z: float, h: float) -> float:
	var e := 30.0
	var dx: float = float(fn.call(x + e, z)) - h
	var dz: float = float(fn.call(x, z + e)) - h
	return Vector2(dx, dz).length() / e

# ---- the peaks ----------------------------------------------------------------------------------------------------------------------

func _load_shapes() -> void:
	for i in 4:
		var mesh: Mesh = Kit.merged_mesh(DIR + "MTN_peak_%d.glb" % i)
		if mesh == null:
			continue
		mesh = _stand_on_base(mesh)                      ## Meshy models come centred on their middle: put the foot at y 0, centred in x and z
		var tex: Texture2D = null
		var sm := mesh.surface_get_material(0)
		if sm is StandardMaterial3D:
			tex = (sm as StandardMaterial3D).albedo_texture
		var bb := mesh.get_aabb()
		var grid := PackedFloat32Array()
		grid.resize(SHAPE_N * SHAPE_N)
		grid.fill(-1.0)
		var arr := mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = PackedInt32Array()
		if arr[Mesh.ARRAY_INDEX] != null:
			idx = arr[Mesh.ARRAY_INDEX]
		else:
			for k in vs.size():
				idx.append(k)
		var hx := maxf(absf(bb.position.x), absf(bb.end.x))
		var hz := maxf(absf(bb.position.z), absf(bb.end.z))
		var half := Vector2(hx, hz)
		for t in range(0, idx.size(), 3):
			var a := vs[idx[t]]
			var b := vs[idx[t + 1]]
			var c := vs[idx[t + 2]]
			var minx := minf(a.x, minf(b.x, c.x))
			var maxx := maxf(a.x, maxf(b.x, c.x))
			var minz := minf(a.z, minf(b.z, c.z))
			var maxz := maxf(a.z, maxf(b.z, c.z))
			var i0 := clampi(int(floor((minx / half.x * 0.5 + 0.5) * float(SHAPE_N))), 0, SHAPE_N - 1)
			var i1 := clampi(int(floor((maxx / half.x * 0.5 + 0.5) * float(SHAPE_N))), 0, SHAPE_N - 1)
			var j0 := clampi(int(floor((minz / half.y * 0.5 + 0.5) * float(SHAPE_N))), 0, SHAPE_N - 1)
			var j1 := clampi(int(floor((maxz / half.y * 0.5 + 0.5) * float(SHAPE_N))), 0, SHAPE_N - 1)
			var den := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
			if absf(den) < 1e-9:
				continue
			for cj in range(j0, j1 + 1):
				for ci in range(i0, i1 + 1):
					var px := ((float(ci) + 0.5) / float(SHAPE_N) * 2.0 - 1.0) * half.x
					var pz := ((float(cj) + 0.5) / float(SHAPE_N) * 2.0 - 1.0) * half.y
					var l1 := ((b.z - c.z) * (px - c.x) + (c.x - b.x) * (pz - c.z)) / den
					var l2 := ((c.z - a.z) * (px - c.x) + (a.x - c.x) * (pz - c.z)) / den
					var l3 := 1.0 - l1 - l2
					if l1 >= -0.01 and l2 >= -0.01 and l3 >= -0.01:
						var h := l1 * a.y + l2 * b.y + l3 * c.y
						if h > grid[cj * SHAPE_N + ci]:
							grid[cj * SHAPE_N + ci] = h
		shapes.append({"mesh": mesh, "aabb": bb, "grid": grid, "half": half, "tex": tex, "src_mat": sm})

## A copy of the mesh moved so its lowest point is at y 0 and its middle over x = z = 0.
func _stand_on_base(mesh: Mesh) -> Mesh:
	var bb := mesh.get_aabb()
	var shift := Vector3(-bb.get_center().x, -bb.position.y, -bb.get_center().z)
	if shift.length() < 0.001:
		return mesh
	var out := ArrayMesh.new()
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for k in vs.size():
			vs[k] += shift
		arr[Mesh.ARRAY_VERTEX] = vs
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(si, mesh.surface_get_material(si))
	return out

## Height of the peak surface above its base at model-space (mx, mz), or -1 outside the peak.
func _shape_h(s: Dictionary, mx: float, mz: float) -> float:
	var half: Vector2 = s["half"]
	var u := mx / half.x * 0.5 + 0.5
	var v := mz / half.y * 0.5 + 0.5
	if u < 0.0 or u >= 1.0 or v < 0.0 or v >= 1.0:
		return -1.0
	var grid: PackedFloat32Array = s["grid"]
	return grid[int(v * float(SHAPE_N)) * SHAPE_N + int(u * float(SHAPE_N))]

## Where each ridge runs (x, z control points, metres from the cabin), and how it is populated. North is -z, behind the cabin. The south is lower and left open behind Pinecrest.
func _ridges() -> Array:
	return [
		# the north range: the wall of mountains behind the cabin, with a dominant summit
		{"pts": [Vector2(-2900, -1500), Vector2(-2300, -1950), Vector2(-1500, -2150), Vector2(-700, -2300), Vector2(100, -2350), Vector2(900, -2250), Vector2(1700, -2050), Vector2(2400, -1700), Vector2(3000, -1200)], "step": 520.0, "w": Vector2(1100.0, 1750.0), "stretch": 1.4, "kind": "north"},
		# a second, higher line behind it
		{"pts": [Vector2(-2600, -2900), Vector2(-1500, -3250), Vector2(-300, -3450), Vector2(900, -3350), Vector2(2200, -3000), Vector2(3100, -2300)], "step": 700.0, "w": Vector2(1250.0, 1800.0), "stretch": 1.2, "kind": "far"},
		# the east range: a long, jagged spine running north to south
		{"pts": [Vector2(3000, -1000), Vector2(3150, -300), Vector2(3050, 500), Vector2(3250, 1300), Vector2(3000, 2100), Vector2(2500, 2800)], "step": 520.0, "w": Vector2(1100.0, 1800.0), "stretch": 1.45, "kind": "east"},
		{"pts": [Vector2(4100, -1500), Vector2(4200, -300), Vector2(4000, 900), Vector2(3900, 2000)], "step": 780.0, "w": Vector2(1300.0, 1900.0), "stretch": 1.2, "kind": "far"},
		# the west massif: rounder and lower
		{"pts": [Vector2(-3000, -1100), Vector2(-3200, -200), Vector2(-3050, 700), Vector2(-3300, 1500), Vector2(-2900, 2300)], "step": 560.0, "w": Vector2(1200.0, 1900.0), "stretch": 1.2, "kind": "west"},
		{"pts": [Vector2(-4100, -900), Vector2(-4150, 400), Vector2(-3950, 1700)], "step": 800.0, "w": Vector2(1300.0, 1900.0), "stretch": 1.2, "kind": "far"},
		# the south: low, broken hills either side of the pass behind Pinecrest
		{"pts": [Vector2(-2300, 3100), Vector2(-1500, 3250), Vector2(-800, 3300)], "step": 620.0, "w": Vector2(1015.0, 1595.0), "stretch": 0.95, "kind": "south"},
		{"pts": [Vector2(900, 3300), Vector2(1700, 3250), Vector2(2400, 3050)], "step": 620.0, "w": Vector2(1015.0, 1595.0), "stretch": 0.95, "kind": "south"},
	]

func _layout() -> void:
	rng.seed = 3131
	var shape_count := shapes.size()
	if shape_count == 0:
		return
	for ridge: Dictionary in _ridges():
		var pts: Array = ridge["pts"]
		var step: float = ridge["step"]
		var wrange: Vector2 = ridge["w"]
		var stretch: float = ridge["stretch"]
		var kind: String = ridge["kind"]
		var carry := 0.0
		for i in range(pts.size() - 1):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var seg := a.distance_to(b)
			var d := carry
			while d < seg:
				var along := a.lerp(b, d / seg)
				var nrm := (b - a).normalized().orthogonal()
				var pos := along + nrm * rng.randf_range(-170.0, 170.0)
				var sh := rng.randi() % shape_count
				var crest := 0.55 + 0.45 * (ridged.get_noise_2d(pos.x * 0.0009, pos.y * 0.0009) * 0.5 + 0.5)        ## the ridge rises and falls
				var width := lerpf(wrange.x, wrange.y, crest) * rng.randf_range(0.85, 1.15)
				_add_peak(sh, pos, width, stretch * rng.randf_range(0.92, 1.12), rng.randf() * TAU)
				d += step * rng.randf_range(0.75, 1.15)
			carry = d - seg
	# the dominant mountain behind the cabin, with two shoulders that tie it into the north range
	var king := 1 % shape_count
	_add_peak(king, Vector2(-120.0, -2150.0), 2500.0, 1.2, 0.35, true)
	_add_peak((king + 2) % shape_count, Vector2(-1350.0, -1950.0), 2300.0, 1.35, 2.1)
	_add_peak((king + 3) % shape_count, Vector2(1200.0, -1950.0), 2400.0, 1.35, 4.0)
	# the whole thing must stay off the playable ground and the pass behind Pinecrest
	var keep: Array = []
	for p: Dictionary in peaks:
		var pos: Vector2 = p["pos"]
		var rad: float = float(p["radius"]) / 0.95                       ## the peak's width
		if maxf(absf(pos.x), absf(pos.y)) - rad * 0.5 < PLAY + 100.0:
			continue
		if pos.y > 2200.0 and absf(pos.x) < 700.0:
			continue
		keep.append(p)
	peaks = keep

## Where the peak's flat foot sits: below the lowest foothill ground round its rim (so the foot is buried all the way round and nothing floats), a little deeper again for safety.
func _peak_base(p: Dictionary) -> float:
	var pos: Vector2 = p["pos"]
	var rad: float = float(p["radius"]) / 0.95 * 0.62
	var lo := terrain_h(pos.x, pos.y)
	for k in 12:
		var a := TAU * float(k) / 12.0
		lo = minf(lo, terrain_h(pos.x + cos(a) * rad, pos.y + sin(a) * rad))
	return lo - float(p["height"]) * 0.06

func _add_peak(sh: int, pos: Vector2, width: float, stretch: float, yaw: float, king: bool = false) -> void:
	var s: Dictionary = shapes[sh]
	var half: Vector2 = s["half"]
	var sc := width / (2.0 * maxf(half.x, half.y))                    ## the model's widest extent becomes `width`
	var bb: AABB = s["aabb"]
	var h := bb.end.y * sc * stretch
	peaks.append({"shape": sh, "pos": pos, "scale": Vector3(sc, sc * stretch, sc), "yaw": yaw, "radius": width * 0.95, "bump": h * 0.45, "height": h, "king": king})

# ---- placing the peaks, the coarse height grid ----------------------------------------------------------------------------------

func _peak_surface_height(p: Dictionary, x: float, z: float) -> float:
	var pos: Vector2 = p["pos"]
	var rel := Vector2(x - pos.x, z - pos.y).rotated(-float(p["yaw"]))              ## into the model's frame (the node is turned by -yaw)
	var sc: Vector3 = p["scale"]
	var s: Dictionary = shapes[int(p["shape"])]
	var h := _shape_h(s, rel.x / sc.x, rel.y / sc.z)
	if h < 0.0:
		return -1e9
	return float(p["base_y"]) + h * sc.y

func _rasterise_peaks() -> void:
	peak_grid.resize(GRID_N * GRID_N)
	peak_grid.fill(-1e9)
	var cell := GRID_HALF * 2.0 / float(GRID_N)
	for p: Dictionary in peaks:
		var pos: Vector2 = p["pos"]
		var r: float = float(p["radius"]) * 1.1
		var i0 := clampi(int(floor((pos.x - r + GRID_HALF) / cell)), 0, GRID_N - 1)
		var i1 := clampi(int(floor((pos.x + r + GRID_HALF) / cell)), 0, GRID_N - 1)
		var j0 := clampi(int(floor((pos.y - r + GRID_HALF) / cell)), 0, GRID_N - 1)
		var j1 := clampi(int(floor((pos.y + r + GRID_HALF) / cell)), 0, GRID_N - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var x := -GRID_HALF + (float(i) + 0.5) * cell
				var z := -GRID_HALF + (float(j) + 0.5) * cell
				var h := _peak_surface_height(p, x, z)
				if h > peak_grid[j * GRID_N + i]:
					peak_grid[j * GRID_N + i] = h

## The highest surface at (x, z): the foothill terrain, or a peak's own surface where one stands.
func top_h(x: float, z: float) -> float:
	var t := terrain_h(x, z)
	var cell := GRID_HALF * 2.0 / float(GRID_N)
	var i := int(floor((x + GRID_HALF) / cell))
	var j := int(floor((z + GRID_HALF) / cell))
	if i >= 0 and i < GRID_N and j >= 0 and j < GRID_N:
		return maxf(t, peak_grid[j * GRID_N + i])
	return t

# ---- the meshes ---------------------------------------------------------------------------------------------------------------------

func _axis() -> Array[float]:
	var pos: Array[float] = [0.0]
	var x := 0.0
	var step := 60.0
	while x < 4800.0:
		x += step
		pos.append(x)
		if x > 520.0:
			step *= 1.12
	var full: Array[float] = []
	for k in range(pos.size() - 1, 0, -1):
		full.append(-pos[k])
	for p in pos:
		full.append(p)
	return full

func _lin(c: Color) -> Color:
	return Mountains._lin(c)

## Foothills coloured by height and slope (all in the same muted palette as the trees and the peaks): a snowy forest floor low down, rock on the steep parts, snow above.
func _terrain_colour(h: float, slope: float, mid: Vector3) -> Color:
	var rel := h - y0
	var forest := _lin(Color(0.72, 0.76, 0.8))           ## snowy low ground: pale cool grey like the playable snow (notes 27, 28: the old teal-green showed as odd green patches on the horizon)
	var forest_b := _lin(Color(0.66, 0.7, 0.75))
	var rock := _lin(Color(0.36, 0.39, 0.44))
	var rock_b := _lin(Color(0.46, 0.48, 0.52))
	var snow := _lin(Color(0.78, 0.8, 0.84))
	var n := noise.get_noise_2d(mid.x * 2.3, mid.z * 2.3) * 0.5 + 0.5
	var col := forest.lerp(forest_b, n)
	var line := 210.0 + 60.0 * (noise.get_noise_2d(mid.x * 0.7, mid.z * 0.7))
	col = col.lerp(snow, smoothstep(line - 40.0, line + 120.0, rel))
	var rocky := smoothstep(0.3, 0.7, slope)
	col = col.lerp(rock.lerp(rock_b, n), rocky * (0.35 + 0.65 * smoothstep(60.0, 220.0, rel)))
	col = col.lerp(snow, smoothstep(0.55, 0.25, slope) * smoothstep(180.0, 320.0, rel) * 0.6)         ## snow collects on the gentle high ground
	return col * rng.randf_range(0.95, 1.05)

func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	Mountains._tri(st, a, b, c, col)

func build_terrain(mat: Material) -> MeshInstance3D:
	var axis := _axis()
	var n := axis.size()
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	for j in n:
		for i in n:
			var x := axis[i]
			var z := axis[j]
			if maxf(absf(x), absf(z)) < PLAY:
				hs[j * n + i] = g.ground_at(x, z) - 4.0          ## under the real terrain, never seen
			else:
				hs[j * n + i] = terrain_h(x, z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n - 1:
		for i in n - 1:
			var x0 := axis[i]
			var x1 := axis[i + 1]
			var z0 := axis[j]
			var z1 := axis[j + 1]
			if maxf(maxf(absf(x0), absf(x1)), maxf(absf(z0), absf(z1))) < PLAY - 100.0:
				continue
			if Waterways.far_cell_over_tunnel(x0, x1, z0, z1):
				continue
			var p00 := Vector3(x0, hs[j * n + i], z0)
			var p10 := Vector3(x1, hs[j * n + i + 1], z0)
			var p01 := Vector3(x0, hs[(j + 1) * n + i], z1)
			var p11 := Vector3(x1, hs[(j + 1) * n + i + 1], z1)
			for t: Array in [[p00, p10, p01], [p10, p11, p01]]:
				var a: Vector3 = t[0]
				var b: Vector3 = t[1]
				var c: Vector3 = t[2]
				var mid := (a + b + c) / 3.0
				var nn := (b - a).cross(c - a).normalized()
				var slope := sqrt(maxf(0.0, 1.0 - nn.y * nn.y)) / maxf(absf(nn.y), 0.05)
				_tri(st, a, b, c, _terrain_colour(mid.y, slope, mid))
	var mi := MeshInstance3D.new()
	mi.name = "Foothills"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.layers = 2
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func build_peaks(root: Node3D, tex_mat: Material) -> int:
	# each peak model (made from its own concept image in Meshy) has its own painted texture: one copy of the haze material per shape,
	# listed with the others so the sky keeps them all in step
	var per_shape: Array = []
	var mats: Array = root.get_meta("materials", [])
	for s: Dictionary in shapes:
		var m: Material = tex_mat
		if s.get("tex") != null and tex_mat is ShaderMaterial:
			var sm2 := (tex_mat as ShaderMaterial).duplicate() as ShaderMaterial
			var px := Kit.pixelate(s["src_mat"], 256) as StandardMaterial3D
			sm2.set_shader_parameter("albedo_tex", px.albedo_texture if px != null else s["tex"])
			mats.append(sm2)
			m = sm2
		per_shape.append(m)
	root.set_meta("materials", mats)
	for p: Dictionary in peaks:
		var pos: Vector2 = p["pos"]
		var sc: Vector3 = p["scale"]
		var by := float(p["base_y"])
		if by == 0.0:
			by = _peak_base(p)
			p["base_y"] = by
		var mi := MeshInstance3D.new()
		mi.mesh = (shapes[int(p["shape"])] as Dictionary)["mesh"]
		mi.material_override = per_shape[int(p["shape"])]
		mi.layers = 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = sc
		mi.rotation.y = -float(p["yaw"])
		mi.position = Vector3(pos.x, by, pos.y)
		mi.set_meta("range", true)
		root.add_child(mi)
	return peaks.size()

# ---- the decorative forest ---------------------------------------------------------------------------------------------------------

func build_forest(mat: Material, mesh: Mesh) -> Node3D:
	var root := Node3D.new()
	root.name = "RangeForest"
	var buckets := {}
	var spacing := 38.0
	var lim := 2500.0
	var fn := Callable(self, "top_h")
	var x := -lim
	var count := 0
	while x < lim:
		var z := -lim
		while z < lim:
			var px := x + rng.randf_range(-14.0, 14.0)
			var pz := z + rng.randf_range(-14.0, 14.0)
			z += spacing
			var cheb := maxf(absf(px), absf(pz))
			if cheb < PLAY + 8.0:
				continue
			var h := top_h(px, pz)
			var rel := h - y0
			var slope := slope_at(fn, px, pz, h)
			if slope > 0.8:
				continue
			var line := 235.0 + 45.0 * noise.get_noise_2d(px * 0.8, pz * 0.8)
			if rel > line:
				continue
			var clump := noise.get_noise_2d(px * 2.6, pz * 2.6) * 0.5 + 0.5
			var p := 0.0
			if rel < 110.0:
				p = 0.5 + 0.3 * clump                                   ## dense at the bottom
			elif rel < 170.0:
				p = 0.28 * smoothstep(0.35, 0.7, clump) + 0.05           ## clusters
			else:
				p = 0.12 * smoothstep(0.55, 0.85, clump)                 ## a few alpine trees
			p *= 1.0 - smoothstep(1000.0, 2500.0, cheb)
			p *= 1.0 - smoothstep(0.55, 0.8, slope)
			if rng.randf() > p:
				continue
			var dist := Vector2(px, pz).length()
			var sc := clampf(1.3 + dist / 1100.0, 1.4, 3.4) * rng.randf_range(0.85, 1.25)
			var key := Vector2i(int(floor(px / 450.0)), int(floor(pz / 450.0)))
			if not buckets.has(key):
				buckets[key] = []
			(buckets[key] as Array).append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(px, h - 0.4, pz)))
			count += 1
		x += spacing
	Mountains._add_trees(root, mesh, mat, buckets, 2700.0)
	root.set_meta("count", count)
	return root

## Builds everything into `root`. Returns the number of peaks.
func build(game, root: Node3D, y_base: float, avg_edge: float, tex_mat: Material, terrain_mat: Material, tree_mat: Material, tree_mesh: Mesh) -> int:
	g = game
	y0 = y_base
	avg = avg_edge
	noise = FastNoiseLite.new()
	noise.seed = 19
	noise.frequency = 0.0028
	relief = FastNoiseLite.new()
	relief.seed = 77
	relief.frequency = 0.0011
	ridged = FastNoiseLite.new()
	ridged.seed = 311
	ridged.frequency = 0.0016
	var t0 := Time.get_ticks_msec()
	_load_shapes()
	var t1 := Time.get_ticks_msec()
	_layout()
	if peaks.is_empty():
		return 0
	# the bases first (terrain_h uses the uplift), then the heights of the peaks
	for p: Dictionary in peaks:
		p["base_y"] = _peak_base(p)
	_rasterise_peaks()
	var t2 := Time.get_ticks_msec()
	root.add_child(build_terrain(terrain_mat))
	var t3 := Time.get_ticks_msec()
	peak_count = build_peaks(root, tex_mat)
	root.add_child(build_forest(tree_mat, tree_mesh))
	var t4 := Time.get_ticks_msec()
	root.set_meta("timing", "shapes %d ms, layout+raster %d ms, terrain %d ms, peaks+forest %d ms" % [t1 - t0, t2 - t1, t3 - t2, t4 - t3])
	return peak_count
