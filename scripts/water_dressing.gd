extends RefCounted
class_name WaterDressing
## What dresses the water so it belongs in the snowy world (the shapes are in Waterways):
## - the stream across the highland, the tarn it comes out of, the tall cascade that feeds the tarn from the mountains, and the waterfall where
##   the stream drops into the river's pool, so the water can be followed from the lake to its source without ever just stopping;
## - the bridge on the south road: a snowed-on timber bridge on stone abutments and log piers, its deck the same packed snow as the road;
## - the lake and the tarn: reeds through the snow at the shore, snow drifts and cracks on the shelf ice, the ice's edge, a THIN ICE sign.

const BRIDGE := Vector2(30.0, 505.0)
const BRIDGE_LEN := 18.0
const BRIDGE_W := 5.6
const DECK_TOP := 0.42

static func build(g: Node3D, root: Node3D, water: Material) -> void:
	root.add_child(_stream_mesh(g, water))
	root.add_child(_disc(g, Waterways.STREAM[0], Waterways.TARN_R + 3.0, Waterways.TARN_LEVEL - 0.02, water, "Tarn"))
	root.add_child(_ice_ring(Waterways.STREAM[0], Waterways.TARN_R - 3.0, Waterways.TARN_R + 2.5, Waterways.TARN_LEVEL + 0.03, 23, "TarnIce"))
	var fall_mat := Waterways._water_mat(1.0)
	var p0 := Waterways.RIVER[0]
	var lip := Waterways.STREAM[Waterways.STREAM.size() - 1]
	_fall(g, root, fall_mat, lip.x + 1.5, p0.x + 1.0, p0.y, Waterways.LIP_LEVEL + 0.08, Waterways.POOL_LEVEL + 0.02, 4.0, 6.5, "Waterfall")
	_fall_dressing(g, root, Vector2(Waterways.CLIFF_X + 4.0, p0.y), Waterways.POOL_LEVEL, Waterways.LIP_LEVEL, 4.6)
	_spray(root, Vector3(p0.x + 3.0, Waterways.POOL_LEVEL + 0.4, p0.y), Vector3(3.0, 0.4, 4.0), 48, "FallSpray")
	var tarn := Waterways.STREAM[0]
	var top_x := 596.0
	_fall(g, root, fall_mat, top_x, tarn.x + Waterways.TARN_R - 2.0, tarn.y, g.ground_at(top_x, tarn.y) + 0.4, Waterways.TARN_LEVEL + 0.02, 2.4, 4.2, "Cascade")
	_spray(root, Vector3(tarn.x + Waterways.TARN_R - 1.0, Waterways.TARN_LEVEL + 0.4, tarn.y), Vector3(2.0, 0.3, 2.6), 28, "CascadeSpray")
	_rocks_along(g, root, tarn + Vector2(Waterways.TARN_R + 1.0, 0.0), 40.0, 3.4)
	_bridge(g, root)
	_shore(g, root, Waterways.LAKE, Waterways.LAKE_SHORE, Waterways.TOWN_LEVEL, 26, 11)
	_shore(g, root, tarn, Waterways.TARN_R, Waterways.TARN_LEVEL, 7, 3)
	_river_reeds(g, root)
	_thin_ice_sign(g, root)
	_stream_sounds(g, root)

# ------------------------------------------------------------------------------------------------------------------------ helpers

static func _mat(tex_path: String, tint: Color, scale: float, rough: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	m.metallic_specular = 0.15
	var tex := load(tex_path) as Texture2D
	if tex != null:
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(scale, scale, scale)
	return m

static func _snow_mat() -> StandardMaterial3D:
	return _mat("res://assets/textures/T_snow_pixel.png", Color(0.92, 0.93, 0.96), 0.09)

static func _part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi

static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

static func _cyl(r_top: float, r_bot: float, h: float, segs: int = 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return c

## A low mound of snow, squashed and stretched: drifts along the bridge's curbs, on the ice, at the bridge ends.
static func _drift(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, yaw: float = 0.0) -> void:
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 10
	sm.rings = 5
	_part(parent, sm, pos, mat, Vector3(0, yaw, 0), size)

static func _spray(root: Node3D, pos: Vector3, extents: Vector3, amount: int, name: String) -> void:
	var mist := CPUParticles3D.new()
	mist.name = name
	mist.amount = amount
	mist.lifetime = 2.8
	mist.position = pos
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = extents
	mist.direction = Vector3(-0.4, 1.0, 0.0)
	mist.spread = 40.0
	mist.initial_velocity_min = 0.8
	mist.initial_velocity_max = 2.2
	mist.gravity = Vector3(0, -0.25, 0)
	mist.scale_amount_min = 1.4
	mist.scale_amount_max = 3.2
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	var mm := StandardMaterial3D.new()
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mm.albedo_texture = Kit.new_soft_dot()
	mm.albedo_color = Color(0.92, 0.95, 1.0, 0.3)
	qm.material = mm
	mist.mesh = qm
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.0))
	ramp.add_point(0.2, Color(1, 1, 1, 1.0))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0.0))
	mist.color_ramp = ramp
	root.add_child(mist)

# ------------------------------------------------------------------------------------------------------------------------ the stream, the tarn, the falls

## The stream's surface, from the tarn's edge to the lip of the falls: 9 m wide (the banks cover the edges), churning white for the last metres before the drop.
static func _stream_mesh(g: Node3D, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var total := Waterways.stream_length()
	var rows: Array = []
	var s := Waterways.TARN_R - 1.0
	while s <= total + 0.01:
		var c := Waterways.stream_point(s)
		var tg := (Waterways.stream_point(minf(s + 1.0, total)) - Waterways.stream_point(maxf(s - 1.0, 0.0))).normalized()
		var nr := Vector2(-tg.y, tg.x)
		var lv := Waterways.stream_level(s)
		var row: Array = []
		for k in 7:
			var o := (float(k) / 6.0 - 0.5) * 9.0
			var q := c + nr * o
			var gy: float = g.ground_at(q.x, q.y)
			var col := Color(clampf((lv - gy) / 0.9, 0.0, 1.0), 1.0, smoothstep(total - 7.0, total, s))
			row.append([Vector3(q.x, lv, q.y), col, Vector2(float(k) / 6.0, s / 4.0)])
		rows.append(row)
		s = minf(s + 1.5, total) if s < total else total + 1.0
	for i in rows.size() - 1:
		for k in 6:
			var quad := [rows[i][k], rows[i][k + 1], rows[i + 1][k], rows[i + 1][k + 1]]
			for idx: int in [0, 2, 1, 1, 2, 3]:
				var v: Array = quad[idx]
				st.set_normal(Vector3.UP)
				st.set_color(v[1])
				st.set_uv(v[2])
				st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.name = "Stream"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## A round sheet of still water (the tarn), its depth taken from the ground under it.
static func _disc(g: Node3D, c: Vector2, r_max: float, y: float, mat: Material, name: String) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	var rings := [0.0, r_max * 0.35, r_max * 0.65, r_max * 0.85, r_max]
	var vert := func(r: float, a: float) -> Array:
		var q: Vector2 = c + Vector2(cos(a), sin(a)) * r
		var gy: float = g.ground_at(q.x, q.y)
		return [Vector3(q.x, y, q.y), Color(clampf((y - gy) / 1.4, 0.0, 1.0), 0.0, 0.0), q / 20.0]
	for ri in rings.size() - 1:
		for k in segs:
			var a0 := TAU * k / segs
			var a1 := TAU * (k + 1) / segs
			var quad := [vert.call(rings[ri], a0), vert.call(rings[ri], a1), vert.call(rings[ri + 1], a0), vert.call(rings[ri + 1], a1)]
			for idx: int in [0, 2, 1, 1, 2, 3]:
				var v: Array = quad[idx]
				st.set_normal(Vector3.UP)
				st.set_color(v[1])
				st.set_uv(v[2])
				st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Shelf ice round a pond: broken into floes with leads of open water, a pale edge where it meets the water, and the same pixel snow texture on top.
static func _ice_ring(c: Vector2, r_in: float, r_out: float, y: float, seed: int, name: String) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nz := FastNoiseLite.new()
	nz.seed = seed
	nz.frequency = 1.6
	var segs := 64
	var ice_in := Color(0.66, 0.78, 0.86)
	var ice_out := Color(0.84, 0.89, 0.93)
	var edge := Color(0.55, 0.7, 0.8)
	for k in segs:
		var a0 := TAU * k / segs
		var a1 := TAU * (k + 1) / segs
		var n0 := nz.get_noise_1d(float(k))
		var n1 := nz.get_noise_1d(float((k + 1) % segs))
		if (n0 + n1) * 0.5 < -0.3:
			continue                                         ## a lead of open water out to the shore
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var ri0 := r_in + (r_out - r_in) * 0.45 * (n0 * 0.5 + 0.5)
		var ri1 := r_in + (r_out - r_in) * 0.45 * (n1 * 0.5 + 0.5)
		var pts := [c + d0 * ri0, c + d1 * ri1, c + d0 * r_out, c + d1 * r_out]
		var cols := [ice_in, ice_in, ice_out, ice_out]
		for idx: int in [0, 2, 1, 1, 2, 3]:
			var q: Vector2 = pts[idx]
			st.set_normal(Vector3.UP)
			st.set_color(cols[idx])
			st.add_vertex(Vector3(q.x, y, q.y))
		# the ice's thickness, seen from the open water
		var e := [Vector3(pts[0].x, y, pts[0].y), Vector3(pts[1].x, y, pts[1].y), Vector3(pts[0].x, y - 0.14, pts[0].y), Vector3(pts[1].x, y - 0.14, pts[1].y)]
		var en := Vector3(-d0.x, 0.3, -d0.y).normalized()
		for idx: int in [0, 1, 2, 1, 3, 2]:
			st.set_normal(en)
			st.set_color(edge)
			st.add_vertex(e[idx])
	var m := _mat("res://assets/textures/T_snow_pixel.png", Color.WHITE, 0.05, 0.35)
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## A falling sheet of water from x_top down to x_bottom along z0, hugging the ground 0.7 m out, never rising as it falls. It bows outward in the
## middle and widens toward the foot. A thinner veil in front, a little out from the main sheet, gives it body.
static func _fall(g: Node3D, root: Node3D, mat: Material, x_top: float, x_bottom: float, z0: float, top_y: float, bottom_y: float, w_top: float, w_bottom: float, name: String) -> void:
	for layer in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rows: Array = []
		var x := x_top
		var y_prev := top_y
		var along := 0.0
		var prev := Vector3.INF
		var out := 0.7 + 0.45 * layer
		var width_k := 1.0 - 0.38 * layer
		while x >= x_bottom:
			var y := clampf(g.ground_at(x, z0) + out, bottom_y, y_prev)
			y_prev = y
			var c := Vector3(x - 0.3 * layer, y, z0)
			if prev != Vector3.INF:
				along += c.distance_to(prev)
			prev = c
			var f := clampf((x_top - x) / maxf(x_top - x_bottom, 1.0), 0.0, 1.0)
			var w := lerpf(w_top, w_bottom, f) * width_k
			var row: Array = []
			for k in 7:
				var u := float(k) / 6.0
				var o := (u - 0.5) * w
				var bow := (1.0 - pow(2.0 * u - 1.0, 2.0)) * 0.55 * smoothstep(0.05, 0.3, f)       ## the middle of the sheet bulges out
				row.append([c + Vector3(-bow, 0, o), Vector2(u * (1.0 + 0.3 * layer), along / (4.0 - layer))])
			rows.append(row)
			x -= 0.6
		for i in rows.size() - 1:
			for k in 6:
				var quad := [rows[i][k], rows[i][k + 1], rows[i + 1][k], rows[i + 1][k + 1]]
				for idx: int in [0, 2, 1, 1, 2, 3]:
					var v: Array = quad[idx]
					st.set_normal(Vector3(-0.7, 0.7, 0.0).normalized())
					st.set_color(Color(0.6, 1.0, 0.7))
					st.set_uv(v[1])
					st.add_vertex(v[0])
		var mi := MeshInstance3D.new()
		mi.name = name + ("" if layer == 0 else "Veil")
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

## Frames the falls: boulders stacked up both sides of the drop, curtains of icicles where the spray has frozen on the rock, and snow on the ledges.
static func _fall_dressing(g: Node3D, root: Node3D, face: Vector2, bottom_y: float, top_y: float, half_w: float) -> void:
	var stone := "res://assets/world/WLD_QD_field_stone.glb"
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color(0.74, 0.86, 0.95)
	ice.roughness = 0.25
	ice.metallic_specular = 0.6
	var snow := _snow_mat()
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for side: float in [-1.0, 1.0]:
		# boulders up the sides of the drop, from the pool to the lip
		for k in 7:
			var t := float(k) / 6.0
			var x := lerpf(face.x - 7.0, face.x + 5.0, t)
			var z := face.y + side * (half_w + 1.2 + rng.randf_range(-0.4, 0.8))
			var y: float = g.ground_at(x, z)
			Kit.model(root, stone, Vector3(x, y - 0.4, z), rng.randf() * TAU, rng.randf_range(2.2, 3.6))
		# icicle curtains on the cliff beside the falls
		for k in 14:
			var x := face.x + rng.randf_range(-2.0, 2.5)
			var z := face.y + side * (half_w + rng.randf_range(0.2, 2.5))
			var y := clampf(g.ground_at(x, z), bottom_y + 2.0, top_y - 1.0)
			var ln := rng.randf_range(1.2, 4.0)
			_part(root, _cyl(0.0, rng.randf_range(0.12, 0.3), ln, 6), Vector3(x - 0.6, y - ln * 0.5 + 0.3, z), ice, Vector3(PI, 0, 0))
	# boulders round the pool's rim
	for spec in [[-7.0, 2.8], [7.5, 3.0], [-9.0, 2.2], [9.0, 2.0], [-6.0, 1.8], [6.0, 1.6]]:
		var a: float = spec[0]
		var pz := face.y + a
		var px := face.x - 12.0 + absf(a) * 0.4
		Kit.model(root, stone, Vector3(px, g.ground_at(px, pz) - 0.35, pz), a * 1.3, spec[1])

static func _rocks_along(g: Node3D, root: Node3D, from: Vector2, length: float, half_w: float) -> void:
	var stone := "res://assets/world/WLD_QD_field_stone.glb"
	var rng := RandomNumberGenerator.new()
	rng.seed = 548
	var k := 0.0
	while k < length:
		for side: float in [-1.0, 1.0]:
			var x := from.x + k
			var z := from.y + side * (half_w + rng.randf_range(0.5, 1.5))
			Kit.model(root, stone, Vector3(x, g.ground_at(x, z) - 0.4, z), rng.randf() * TAU, rng.randf_range(1.8, 3.0))
		k += rng.randf_range(4.0, 7.0)

# ------------------------------------------------------------------------------------------------------------------------ the bridge

## A timber bridge on the south road: a deck of packed snow like the road, log curbs with drifts along them, railings with snow on every rail and post,
## stone abutments in the banks, log pile piers with ice collars in the river, icicles under the deck edges, snowbanks and lamps at the ends.
static func _bridge(g: Node3D, root: Node3D) -> void:
	var b := Node3D.new()
	b.name = "Bridge"
	b.position = Vector3(BRIDGE.x, 0.0, BRIDGE.y)
	root.add_child(b)
	var wood := _mat("res://assets/textures/T_log_weathered_pixel.png", Color(0.82, 0.74, 0.66), 0.35)
	var dark_wood := _mat("res://assets/textures/T_log_weathered_pixel.png", Color(0.55, 0.48, 0.42), 0.35)
	var stone := Waterways._stone_mat(Color(0.74, 0.72, 0.7))
	var road := _mat("res://assets/textures/T_road_pixel.png", Color(0.95, 0.93, 0.92), 0.12)
	var snow := _snow_mat()
	var ice := StandardMaterial3D.new()
	ice.albedo_color = Color(0.76, 0.87, 0.95)
	ice.roughness = 0.25
	ice.metallic_specular = 0.6
	var hl := BRIDGE_LEN * 0.5
	var hw := BRIDGE_W * 0.5
	var lv := Waterways.TOWN_LEVEL
	# the walkable deck (collision), the timber deck seen from the sides and below, and its top of packed snow
	var deck := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(BRIDGE_W, 0.3, BRIDGE_LEN + 1.0)
	cs.shape = bs
	deck.add_child(cs)
	deck.position = Vector3(0, DECK_TOP - 0.15, 0)
	b.add_child(deck)
	_part(b, _box(Vector3(BRIDGE_W, 0.3, BRIDGE_LEN)), Vector3(0, DECK_TOP - 0.17, 0), wood)
	for side: float in [-1.0, 1.0]:                          ## the railings stop you: no jumping off the bridge into the river
		var rail := StaticBody3D.new()
		var rcs := CollisionShape3D.new()
		var rbs := BoxShape3D.new()
		rbs.size = Vector3(0.3, 2.4, BRIDGE_LEN + 1.0)
		rcs.shape = rbs
		rail.add_child(rcs)
		rail.position = Vector3(side * (BRIDGE_W * 0.5 - 0.2), DECK_TOP + 1.2, 0)
		b.add_child(rail)
	_part(b, _box(Vector3(BRIDGE_W - 0.7, 0.03, BRIDGE_LEN + 1.2)), Vector3(0, DECK_TOP, 0), road)
	for k in 3:                                                ## stringers under the deck
		_part(b, _box(Vector3(0.35, 0.45, BRIDGE_LEN)), Vector3((k - 1) * 2.0, DECK_TOP - 0.55, 0), dark_wood)
	# log curbs and railings
	for side: float in [-1.0, 1.0]:
		var x := side * (hw - 0.2)
		_part(b, _cyl(0.2, 0.2, BRIDGE_LEN, 8), Vector3(x, DECK_TOP + 0.16, 0), dark_wood, Vector3(PI * 0.5, 0, 0))
		_drift(b, Vector3(x - side * 0.45, DECK_TOP + 0.08, 0), Vector3(1.1, 0.35, BRIDGE_LEN - 1.0), snow)          ## snow blown against the curb
		var n := 9
		for k in n:
			var z := -hl + 0.4 + k * (BRIDGE_LEN - 0.8) / (n - 1)
			_part(b, _box(Vector3(0.22, 1.15, 0.22)), Vector3(x, DECK_TOP + 0.6, z), wood)
			_part(b, _box(Vector3(0.28, 0.1, 0.28)), Vector3(x, DECK_TOP + 1.22, z), snow)
			if k < n - 1:
				var z2 := z + (BRIDGE_LEN - 0.8) / (n - 1) * 0.5
				var brace := _part(b, _box(Vector3(0.08, 0.1, 2.4)), Vector3(x + side * 0.02, DECK_TOP + 0.62, z2), dark_wood)
				brace.rotation.x = 0.42 if k % 2 == 0 else -0.42
		_part(b, _box(Vector3(0.2, 0.16, BRIDGE_LEN)), Vector3(x, DECK_TOP + 1.08, 0), wood)
		_part(b, _box(Vector3(0.26, 0.09, BRIDGE_LEN)), Vector3(x, DECK_TOP + 1.2, 0), snow)
		_part(b, _box(Vector3(0.14, 0.12, BRIDGE_LEN)), Vector3(x, DECK_TOP + 0.62, 0), wood)
		# icicles along the deck's edge
		var rng := RandomNumberGenerator.new()
		rng.seed = 77 + int(side)
		var z := -hl + 2.0
		while z < hl - 2.0:
			var ln := rng.randf_range(0.25, 0.9)
			_part(b, _cyl(0.0, rng.randf_range(0.04, 0.09), ln, 5), Vector3(side * (hw + 0.02), DECK_TOP - 0.32 - ln * 0.5, z), ice, Vector3(PI, 0, 0))
			z += rng.randf_range(0.35, 0.9)
	# stone abutments set into both banks
	for end: float in [-1.0, 1.0]:
		var zc := end * (hl - 2.2)
		_part(b, _box(Vector3(BRIDGE_W + 1.4, 3.4, 4.6)), Vector3(0, DECK_TOP - 1.95, zc), stone)
		for side: float in [-1.0, 1.0]:
			var wing := _part(b, _box(Vector3(0.9, 2.6, 4.0)), Vector3(side * (hw + 1.0), DECK_TOP - 1.2, zc + end * 1.2), stone)
			wing.rotation.y = side * end * 0.5
			_drift(b, Vector3(side * (hw + 1.4), DECK_TOP + 0.25, zc + end * 2.4), Vector3(2.6, 0.9, 3.0), snow, side * 0.4)       ## snowbank at each corner
	# log pile piers in the river, with collars of ice at the waterline
	for zp: float in [-3.2, 3.2]:
		for k in 3:
			var xp := (k - 1) * 2.0
			var bed: float = g.ground_at(BRIDGE.x + xp, BRIDGE.y + zp)
			var h := DECK_TOP - 0.75 - bed
			_part(b, _cyl(0.2, 0.22, h, 8), Vector3(xp, bed + h * 0.5, zp), dark_wood)
			_part(b, _cyl(0.38, 0.42, 0.12, 10), Vector3(xp, lv + 0.02, zp), ice)
		_part(b, _box(Vector3(BRIDGE_W - 0.4, 0.3, 0.42)), Vector3(0, DECK_TOP - 0.92, zp), dark_wood)
	# lamps at the north end
	for side: float in [-1.0, 1.0]:
		Kit.lamp_post(b, Vector3(side * (hw + 0.6), 0.2, -hl - 1.0), false)

# ------------------------------------------------------------------------------------------------------------------------ the lakes

## Dresses a pond's shore and ice: reeds poking through the snow in clumps at the waterline, drifts of snow and dark cracks out on the shelf ice.
static func _shore(g: Node3D, root: Node3D, c: Vector2, shore_r: float, level: float, clumps: int, drifts: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(c.x * 7.0 + c.y)
	var stalks: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	for k in clumps:
		var a := rng.randf() * TAU
		var r := shore_r + rng.randf_range(-0.8, 1.2)
		var q := c + Vector2(cos(a), sin(a)) * r
		_reed_clump(g, q, level, rng, stalks, heads)
	_reed_mm(root, stalks, heads, "Reeds_%d" % int(c.x))
	var snow := _snow_mat()
	var crack := StandardMaterial3D.new()
	crack.albedo_color = Color(0.32, 0.42, 0.5)
	crack.roughness = 0.5
	for k in drifts:
		var a := rng.randf() * TAU
		var r := shore_r * rng.randf_range(0.82, 1.02)
		var q := c + Vector2(cos(a), sin(a)) * r
		_drift(root, Vector3(q.x, level + 0.04, q.y), Vector3(rng.randf_range(1.5, 4.0), 0.12, rng.randf_range(1.0, 2.6)), snow, a)
	for k in drifts * 2:
		var a := rng.randf() * TAU
		var r := shore_r * rng.randf_range(0.8, 1.0)
		var q := c + Vector2(cos(a), sin(a)) * r
		_part(root, _box(Vector3(0.05, 0.01, rng.randf_range(1.5, 4.5))), Vector3(q.x, level + 0.045, q.y), crack, Vector3(0, a + rng.randf_range(-0.8, 0.8), 0))

static func _reed_clump(g: Node3D, q: Vector2, level: float, rng: RandomNumberGenerator, stalks: Array[Transform3D], heads: Array[Transform3D]) -> void:
	for i in rng.randi_range(5, 9):
		var o := q + Vector2(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.7, 0.7))
		var gy := maxf(g.ground_at(o.x, o.y), level)
		var h := rng.randf_range(0.8, 1.5)
		var lean := Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.0, 0.22))
		var base := Vector3(o.x, gy - 0.1, o.y)
		stalks.append(Transform3D(lean.scaled(Vector3(1, h, 1)), base + lean * Vector3(0, h * 0.5, 0)))
		if rng.randf() < 0.6:
			heads.append(Transform3D(lean, base + lean * Vector3(0, h * 0.85, 0)))

static func _reed_mm(root: Node3D, stalks: Array[Transform3D], heads: Array[Transform3D], name: String) -> void:
	var stalk_m := StandardMaterial3D.new()
	stalk_m.albedo_color = Color(0.62, 0.52, 0.34)
	stalk_m.roughness = 1.0
	var head_m := StandardMaterial3D.new()
	head_m.albedo_color = Color(0.34, 0.22, 0.13)
	head_m.roughness = 1.0
	for spec: Array in [[stalks, _cyl(0.012, 0.022, 1.0, 4), stalk_m], [heads, _cyl(0.05, 0.05, 0.22, 6), head_m]]:
		var list: Array[Transform3D] = spec[0]
		if list.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = spec[1]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = name
		mmi.multimesh = mm
		mmi.material_override = spec[2]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)

## Reeds in the slack water on the inside of the river's bends and along its banks in town.
static func _river_reeds(g: Node3D, root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 505
	var stalks: Array[Transform3D] = []
	var heads: Array[Transform3D] = []
	var s := 30.0
	while s < Waterways.river_length() - 30.0:
		var c := Waterways._point_at(s)
		var tg := (Waterways._point_at(s + 1.0) - Waterways._point_at(s - 1.0)).normalized()
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var q := c + Vector2(-tg.y, tg.x) * side * rng.randf_range(5.2, 6.4)
		if q.distance_to(BRIDGE) > 14.0:
			_reed_clump(g, q, Waterways.river_level(s), rng, stalks, heads)
		s += rng.randf_range(14.0, 30.0)
	_reed_mm(root, stalks, heads, "RiverReeds")

static func _thin_ice_sign(g: Node3D, root: Node3D) -> void:
	var at := Waterways.LAKE + Vector2(28.5, -9.0)
	var gy: float = g.ground_at(at.x, at.y)
	var wood := _mat("res://assets/textures/T_log_weathered_pixel.png", Color(0.8, 0.72, 0.62), 0.35)
	var board := Node3D.new()
	board.position = Vector3(at.x, gy, at.y)
	board.rotation.y = -PI * 0.5 + 0.3                          ## facing the path along the shore
	root.add_child(board)
	_part(board, _box(Vector3(0.14, 1.5, 0.14)), Vector3(0, 0.75, 0), wood)
	_part(board, _box(Vector3(1.5, 0.62, 0.08)), Vector3(0, 1.35, 0), wood)
	_part(board, _box(Vector3(1.55, 0.08, 0.14)), Vector3(0, 1.7, 0), _snow_mat())
	var lbl := Node3D.new()
	lbl.position = Vector3(0, 1.35, 0.05)
	board.add_child(lbl)
	Kit.sign_text(lbl, "THIN ICE", Vector3.ZERO, 40)

static func _stream_sounds(g: Node3D, root: Node3D) -> void:
	var river := load("res://assets/audio/river_loop.wav") as AudioStreamWAV
	var falls := load("res://assets/audio/waterfall_loop.wav") as AudioStreamWAV
	var looped := func(w: AudioStreamWAV) -> AudioStreamWAV:
		var d := w.duplicate() as AudioStreamWAV
		d.loop_mode = AudioStreamWAV.LOOP_FORWARD
		d.loop_begin = 0
		d.loop_end = d.data.size() / 2
		return d
	if river != null:
		var s := 12.0
		while s < Waterways.stream_length() - 6.0:
			var c := Waterways.stream_point(s)
			var p := AudioStreamPlayer3D.new()
			p.stream = looped.call(river)
			p.bus = "Ambient"
			p.unit_size = 4.0
			p.max_distance = 28.0
			p.volume_db = -10.0
			p.position = Vector3(c.x, Waterways.stream_level(s) + 0.5, c.y)
			p.autoplay = true
			root.add_child(p)
			s += 40.0
	if falls != null:
		var t := Waterways.STREAM[0]
		var p := AudioStreamPlayer3D.new()
		p.name = "CascadeSound"
		p.stream = looped.call(falls)
		p.bus = "Ambient"
		p.unit_size = 10.0
		p.max_distance = 80.0
		p.volume_db = -5.0
		p.position = Vector3(t.x + Waterways.TARN_R, Waterways.TARN_LEVEL + 4.0, t.y)
		p.autoplay = true
		root.add_child(p)
