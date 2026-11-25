extends RefCounted
class_name Mountains
## The big snow-capped range standing round the valley, far outside the playable world: faceted low-poly peaks (a rocky blue-violet below, snow above the snow line and on
## the gentler slopes), the tallest to the north. One mesh, no collision, never fogged (the fog would swallow it at this distance) and casting no shadows.

const EXTENT := 2700.0
const CELL := 54.0
const INNER := 600.0                         ## the playable terrain covers everything inside this

## [angle in degrees (0 = north, -Z; 90 = east), distance, height, radius]
const PEAKS := [
	[-8.0, 1350.0, 820.0, 760.0], [24.0, 1500.0, 620.0, 700.0], [58.0, 1300.0, 520.0, 640.0], [95.0, 1450.0, 700.0, 720.0],
	[135.0, 1400.0, 520.0, 650.0], [175.0, 1500.0, 640.0, 720.0], [215.0, 1350.0, 560.0, 660.0], [255.0, 1450.0, 700.0, 720.0],
	[292.0, 1300.0, 540.0, 640.0], [330.0, 1500.0, 660.0, 720.0], [350.0, 1750.0, 900.0, 800.0], [40.0, 1900.0, 760.0, 800.0],
]

static func _height(x: float, z: float, ridge: FastNoiseLite, fine: FastNoiseLite) -> float:
	var h := 0.0
	for p: Array in PEAKS:
		var a := deg_to_rad(float(p[0]))
		var cx := sin(a) * float(p[1]) * 0.72
		var cz := -cos(a) * float(p[1]) * 0.72
		var d := Vector2(x - cx, z - cz).length()
		var rp := float(p[3])
		if d >= rp:
			continue
		var t := 1.0 - d / rp
		var shape := pow(t, 1.35)
		var rough := 1.0 + 0.45 * ridge.get_noise_2d(x * 0.9, z * 0.9) + 0.18 * fine.get_noise_2d(x, z)
		h = maxf(h, float(p[2]) * 1.45 * shape * rough)
	# a low ridge joining everything so there is never a bare gap in the horizon
	h = maxf(h, 70.0 + 80.0 * ridge.get_noise_2d(x * 0.4 + 50.0, z * 0.4) + 25.0 * fine.get_noise_2d(x, z))
	return h

static func build() -> MeshInstance3D:
	var ridge := FastNoiseLite.new()
	ridge.seed = 31
	ridge.frequency = 0.0016
	ridge.fractal_octaves = 3
	var fine := FastNoiseLite.new()
	fine.seed = 7
	fine.frequency = 0.01
	var n := int(EXTENT * 2.0 / CELL)
	var heights := PackedFloat32Array()
	heights.resize((n + 1) * (n + 1))
	for j in n + 1:
		for i in n + 1:
			var x := -EXTENT + i * CELL
			var z := -EXTENT + j * CELL
			var r := Vector2(x, z).length()
			var h := _height(x, z, ridge, fine)
			# melt into the world's edge: nothing rises inside the playable terrain
			h *= smoothstep(INNER - 40.0, INNER + 260.0, r)
			heights[j * (n + 1) + i] = h
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in n:
		for i in n:
			var x0 := -EXTENT + i * CELL
			var z0 := -EXTENT + j * CELL
			var cx := x0 + CELL * 0.5
			var cz := z0 + CELL * 0.5
			var rc := Vector2(cx, cz).length()
			if rc < INNER - 30.0 or rc > EXTENT - 120.0:
				continue
			var h00 := heights[j * (n + 1) + i]
			var h10 := heights[j * (n + 1) + i + 1]
			var h01 := heights[(j + 1) * (n + 1) + i]
			var h11 := heights[(j + 1) * (n + 1) + i + 1]
			if maxf(maxf(h00, h10), maxf(h01, h11)) < 1.0:
				continue
			var p00 := Vector3(x0, h00, z0)
			var p10 := Vector3(x0 + CELL, h10, z0)
			var p01 := Vector3(x0, h01, z0 + CELL)
			var p11 := Vector3(x0 + CELL, h11, z0 + CELL)
			var flip := ((i + j) % 2 == 0)
			var tris: Array = []
			if flip:
				tris = [[p00, p01, p10], [p10, p01, p11]]
			else:
				tris = [[p00, p01, p11], [p00, p11, p10]]
			for t: Array in tris:
				_tri(st, t[0], t[1], t[2], rng, ridge)
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "Mountains"
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED         ## the light is baked into the colours (sunlit faces warm and white, the rest cool), so the range stays crisp
	m.disable_fog = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Follows the time of day and the weather: bright in the day, dim at dusk, dark at night, greyer in a storm.
static func apply_light(mi: MeshInstance3D, daylight: float, storm: float) -> void:
	var k := clampf(daylight * 2.0, 0.0, 1.0)
	var c := Color(0.1, 0.12, 0.22).lerp(Color(1, 1, 1), k)
	c = c.lerp(Color(0.62, 0.64, 0.68) * (0.35 + 0.65 * k), storm * 0.8)
	(mi.material_override as StandardMaterial3D).albedo_color = c

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, rng: RandomNumberGenerator, ridge: FastNoiseLite) -> void:
	var nrm := (b - a).cross(c - a).normalized()
	if nrm.y < 0.0:
		nrm = -nrm
		var t := b
		b = c
		c = t
	var mid := (a + b + c) / 3.0
	var h := mid.y
	var r := Vector2(mid.x, mid.z).length()
	var snowline := 340.0 + 100.0 * ridge.get_noise_2d(mid.x * 1.3 + 9.0, mid.z * 1.3)
	var rock := Color(0.5, 0.48, 0.47).lerp(Color(0.6, 0.55, 0.52), rng.randf() * 0.6)
	var forest := Color(0.27, 0.34, 0.33)
	var col := rock.lerp(forest, 1.0 - smoothstep(120.0, 340.0, h))
	var snow_t := smoothstep(snowline - 40.0, snowline + 40.0, h + 120.0 * nrm.y - 60.0)
	snow_t = maxf(snow_t, smoothstep(0.82, 0.92, nrm.y) * smoothstep(230.0, 340.0, h))   ## gentler slopes hold snow lower down
	col = col.lerp(Color(0.93, 0.95, 1.0), snow_t)
	var lit := clampf(nrm.dot(Vector3(0.49, 0.53, 0.70).normalized()), 0.0, 1.0)
	col = col * Color(0.36, 0.42, 0.66).lerp(Color(0.8, 0.76, 0.7), smoothstep(0.1, 0.75, lit))
	col = col.lerp(Color(0.72, 0.78, 0.92), smoothstep(1100.0, 2400.0, r) * 0.22)         ## distance haze
	st.set_normal(nrm)
	st.set_color(col)
	st.add_vertex(a)
	st.set_normal(nrm)
	st.set_color(col)
	st.add_vertex(b)
	st.set_normal(nrm)
	st.set_color(col)
	st.add_vertex(c)
