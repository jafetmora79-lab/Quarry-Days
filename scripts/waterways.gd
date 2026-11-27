extends RefCounted
class_name Waterways
## The river, the lake and the south tunnel (notes 23-26). This file owns their shapes, which the terrain is carved with in Game.height_at,
## and builds what sits on top: the water, the waterfall, the ice, the rocks, the mist, their sounds, and the tunnel portal.
##
## The water can be followed from the lake all the way to where it comes from: the river runs from the lake south past Pinecrest, under the bridge
## on the south road, east through a forest valley to the pool under a waterfall. Above the falls a stream winds east across a wooded highland
## (walkable from the north and the west; only the cliff by the falls is sheer) up to a mountain tarn, which a tall cascade feeds from the
## mountains at the world's edge. The river is 1.9 m deep with sloping banks, the stream 0.8 m; nobody swims in either.

## The river's centre line, from the pool under the waterfall down to its mouth in the lake (world x, z).
const RIVER: Array[Vector2] = [Vector2(390, 500), Vector2(330, 495), Vector2(262, 507), Vector2(212, 505), Vector2(150, 505), Vector2(30, 505),
	Vector2(-90, 505), Vector2(-112, 490), Vector2(-118, 458), Vector2(-110, 420), Vector2(-101, 393), Vector2(-99, 378)]
const POOL_LEVEL := 2.0          ## water surface in the pool under the falls
const TOWN_LEVEL := -0.6         ## water surface from the east edge of town (RIVER[3]) down to the lake; the town's ground is at 0
const BED_DEPTH := 1.9
const BED_HALF := 3.0            ## flat bed this far either side of the centre line
const BANK_HALF := 7.5           ## the bank top; the waterline falls about 5.9 m out
const VALLEY_HALF := 17.0        ## the valley floor around the river is levelled to just above the water this far out
const WATERLINE := 5.9
const LAKE := Vector2(-98, 359)
const LAKE_SHORE := 26.0         ## the lake's waterline radius
## The highland above the falls: a ridge that rises east from a cliff at CLIFF_X into the mountains at the world edge.
const CLIFF_X := 397.0
const RIDGE_Z := 500.0
## The stream on the highland, from the tarn down to the lip of the falls (flow order).
const STREAM: Array[Vector2] = [Vector2(548, 500), Vector2(524, 492), Vector2(497, 503), Vector2(469, 496), Vector2(441, 503), Vector2(419, 498), Vector2(407, 500)]
const LIP_LEVEL := 28.0          ## the stream's surface where it goes over the falls
const TARN_LEVEL := 41.0         ## the tarn's surface
const TARN_R := 8.0              ## the tarn's waterline radius
const STREAM_DEPTH := 0.8
const STREAM_WATERLINE := 2.5

## The south tunnel (note 24): the road runs into the hillside through a portal and bends left inside, out of sight. An invisible wall stops
## the player at the portal.
const PORTAL_Z := 547.0
const TUNNEL_X := 30.0
const TUNNEL_FLOOR := 1.0
const TUNNEL_HALF := 4.4         ## inside half width
const TUNNEL_H := 6.0            ## inside height
const BEND_Z := 557.5            ## the bend runs east (left as you drive in) between BEND_Z and BACK_Z
const BACK_Z := 571.0
const BEND_END_X := 66.0

static var _cum := PackedFloat32Array()
static var _scum := PackedFloat32Array()

static func _stream_lengths() -> PackedFloat32Array:
	if _scum.is_empty():
		var acc := 0.0
		_scum.append(0.0)
		for i in STREAM.size() - 1:
			acc += STREAM[i].distance_to(STREAM[i + 1])
			_scum.append(acc)
	return _scum

## (distance from the stream's centre line, distance downstream from the tarn)
static func stream_probe(p: Vector2) -> Vector2:
	var cum := _stream_lengths()
	var best := Vector2(INF, 0.0)
	for i in STREAM.size() - 1:
		var a := STREAM[i]
		var ab := STREAM[i + 1] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best.x:
			best = Vector2(d, cum[i] + t * ab.length())
	return best

static func stream_length() -> float:
	var cum := _stream_lengths()
	return cum[cum.size() - 1]

static func stream_level(s: float) -> float:
	return lerpf(TARN_LEVEL, LIP_LEVEL, clampf(s / stream_length(), 0.0, 1.0))

static func stream_point(s: float) -> Vector2:
	var cum := _stream_lengths()
	for i in STREAM.size() - 1:
		if s <= cum[i + 1]:
			return STREAM[i].lerp(STREAM[i + 1], (s - cum[i]) / maxf(cum[i + 1] - cum[i], 0.0001))
	return STREAM[STREAM.size() - 1]

## The highland's height above the land under it: a sheer cliff only by the falls, gentle slopes from the west and the north elsewhere.
static func ridge(x: float, z: float) -> float:
	var dz := z - RIDGE_Z
	var w := lerpf(9.0, 60.0, smoothstep(12.0, 40.0, absf(dz)))
	var front := smoothstep(CLIFF_X, CLIFF_X + w, x)
	var side := 1.0 - smoothstep(35.0, 120.0, -dz) if dz < 0.0 else 1.0 - smoothstep(35.0, 80.0, dz)
	return lerpf(28.0, 40.0, smoothstep(405.0, 550.0, x)) * front * side

static func _lengths() -> PackedFloat32Array:
	if _cum.is_empty():
		var acc := 0.0
		_cum.append(0.0)
		for i in RIVER.size() - 1:
			acc += RIVER[i].distance_to(RIVER[i + 1])
			_cum.append(acc)
	return _cum

## (distance from the river's centre line, distance downstream from the pool)
static func river_probe(p: Vector2) -> Vector2:
	var cum := _lengths()
	var best := Vector2(INF, 0.0)
	for i in RIVER.size() - 1:
		var a := RIVER[i]
		var ab := RIVER[i + 1] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best.x:
			best = Vector2(d, cum[i] + t * ab.length())
	return best

static func river_level(s: float) -> float:
	return lerpf(POOL_LEVEL, TOWN_LEVEL, smoothstep(0.0, _lengths()[3], s))

static func river_length() -> float:
	var cum := _lengths()
	return cum[cum.size() - 1]

## The tunnel's cut into the hill: < 0 inside the straight part or the bend, distance in metres outside.
static func _tunnel_sd(p: Vector2) -> float:
	var a := _rect_sd(p, Vector2(TUNNEL_X - 8.0, PORTAL_Z), Vector2(TUNNEL_X + 8.0, BACK_Z + 3.0))
	var b := _rect_sd(p, Vector2(TUNNEL_X - 8.0, BEND_Z - 3.5), Vector2(BEND_END_X + 4.0, BACK_Z + 3.0))
	return minf(a, b)

static func _rect_sd(p: Vector2, lo: Vector2, hi: Vector2) -> float:
	var q := Vector2(maxf(lo.x - p.x, p.x - hi.x), maxf(lo.y - p.y, p.y - hi.y))
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0)

## Reshapes the terrain height h at (x, z): the waterfall hill, the river valley and bed, the lake basin, and (unless cut is false) the tunnel cut.
static func shape(x: float, z: float, h: float, cut: bool = true) -> float:
	var p := Vector2(x, z)
	if x > CLIFF_X - 2.0 and absf(z - RIDGE_Z) < 125.0:
		h += ridge(x, z)
	# the stream: a shallow channel in a levelled strip across the highland, and the tarn it comes out of
	var sp := stream_probe(p)
	if sp.x < 10.0:
		var slv := stream_level(sp.y)
		h = lerpf(h, slv + 0.5, 1.0 - smoothstep(4.5, 10.0, sp.x))
		if sp.x < 3.6:
			h = minf(h, lerpf(slv - STREAM_DEPTH, slv + 0.5, smoothstep(1.2, 3.6, sp.x)))
	var rt := p.distance_to(STREAM[0])
	if rt < TARN_R + 6.0:
		h = minf(h, lerpf(TARN_LEVEL - 1.6, TARN_LEVEL + 0.5, smoothstep(3.0, TARN_R + 3.0, rt)))
	var pr := river_probe(p)
	if pr.x < VALLEY_HALF:
		var lv := river_level(pr.y)
		var bank := lv + 0.8
		h = lerpf(h, bank, 1.0 - smoothstep(9.0, VALLEY_HALF, pr.x))
		if pr.x < BANK_HALF:
			h = minf(h, lerpf(lv - BED_DEPTH, bank, smoothstep(BED_HALF, BANK_HALF, pr.x)))
	var r := p.distance_to(LAKE)
	if r < 33.0:
		h = minf(h, lerpf(TOWN_LEVEL - 2.6, TOWN_LEVEL + 0.8, smoothstep(15.0, 31.0, r)))
	if cut:
		var sd := _tunnel_sd(p)
		if sd < 4.0:
			h = minf(h, lerpf(TUNNEL_FLOOR, h, smoothstep(0.0, 4.0, sd)))
	return h

## The water surface at p, or NAN where there is no water (the river out to its bank tops, the lake out past its shore).
static func water_level(p: Vector2) -> float:
	if p.distance_to(LAKE) < LAKE_SHORE + 3.0:
		return TOWN_LEVEL
	if p.distance_to(STREAM[0]) < TARN_R + 2.0:
		return TARN_LEVEL
	var pr := river_probe(p)
	if pr.x < BANK_HALF:
		return river_level(pr.y)
	var sp := stream_probe(p)
	if sp.x < 3.6:
		return stream_level(sp.y)
	return NAN

## How far p is from open water (negative in the water). Used to keep trees, plants, animals and houses out of it.
static func water_distance(p: Vector2) -> float:
	var d := minf(river_probe(p).x - WATERLINE, p.distance_to(LAKE) - LAKE_SHORE)
	d = minf(d, minf(stream_probe(p).x - STREAM_WATERLINE, p.distance_to(STREAM[0]) - TARN_R))
	d = minf(d, _rect_sd(p, Vector2(RIVER[0].x - 4.0, RIDGE_Z - 9.0), Vector2(CLIFF_X + 12.0, RIDGE_Z + 9.0)))           ## the cliff face of the falls
	return minf(d, _rect_sd(p, Vector2(STREAM[0].x + 2.0, RIDGE_Z - 8.0), Vector2(600.0, RIDGE_Z + 8.0)))              ## and the cascade above the tarn

## Does the cell x0..x1, z0..z1 of the far landscape (Foothills, ValleyFloor) cover the tunnel? Those coarse meshes slope up between points 60 m
## apart near the world edge; once the tunnel was cut, the slope showed through inside the tunnel and in front of the portal as a dark flat surface. Cells over
## the tunnel are left out (the real terrain and the hill redrawn over the roof cover that ground).
static func far_cell_over_tunnel(x0: float, x1: float, z0: float, z1: float) -> bool:
	var lo := Vector2(TUNNEL_X - 14.0, PORTAL_Z - 8.0)
	var hi := Vector2(BEND_END_X + 10.0, BACK_Z + 10.0)
	return minf(x0, x1) < hi.x and maxf(x0, x1) > lo.x and minf(z0, z1) < hi.y and maxf(z0, z1) > lo.y

## Is p over the tunnel, its portal or the ground cut for it? (No trees or plants there: they would stand inside the tunnel.)
static func near_tunnel(p: Vector2, margin: float = 4.0) -> bool:
	return _tunnel_sd(p) < margin or (absf(p.x - TUNNEL_X) < 22.0 and p.y > PORTAL_Z - 6.0 and p.y < PORTAL_Z + 4.0)

## Is p in front of the tunnel portal, where the player is turned back?
static func at_portal(p: Vector2) -> bool:
	return absf(p.x - TUNNEL_X) < TUNNEL_HALF + 2.0 and p.y > PORTAL_Z - 5.0 and p.y < PORTAL_Z + 2.0

## Axis-aligned rectangles over the water, for the town's footprint list (houses, yards, plants and snowbanks keep out of them).
static func footprints() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var cum := _lengths()
	for i in RIVER.size() - 1:
		var a := RIVER[i]
		var b := RIVER[i + 1]
		var n := maxi(1, int(a.distance_to(b) / 6.0))
		for k in n + 1:
			var c := a.lerp(b, float(k) / float(n))
			out.append(Rect2(c - Vector2(8.0, 8.0), Vector2(16.0, 16.0)))
	out.append(Rect2(LAKE - Vector2(LAKE_SHORE + 3.0, LAKE_SHORE + 3.0), Vector2(2.0, 2.0) * (LAKE_SHORE + 3.0)))
	return out

# ---------------------------------------------------------------------------------------------------------------------------- the meshes

static func _water_mat(fall: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/water.gdshader") as Shader
	m.set_shader_parameter("fall", fall)
	return m

static func _stone_mat(tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = 1.0
	m.metallic_specular = 0.2
	var tex := load("res://assets/textures/T_stone_pixel.png") as Texture2D
	if tex != null:
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(0.22, 0.22, 0.22)
	return m

## Puts a material on the mesh of a Kit.box.
static func _skin(b: Node, m: Material) -> void:
	for mi in b.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = m

static func build(g: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "Waterways"
	g.add_child(root)
	var water := _water_mat(0.0)
	root.add_child(_river_mesh(g, water))
	root.add_child(_lake_mesh(g, water))
	root.add_child(WaterDressing._ice_ring(LAKE, 19.0, 29.5, TOWN_LEVEL + 0.03, 61, "LakeIce"))
	_sounds(g, root)
	WaterDressing.build(g, root, water)             ## the stream, the tarn, both falls, the bridge, the lake's shore and ice
	return root

## The river's surface: a ribbon 16 m wide (the banks cover its edges), sampled every 2 m, 9 vertices across. The vertex colour carries the depth
## (from the ground under it), the flow, and the churn below the falls.
static func _river_mesh(g: Node3D, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var total := river_length()
	var rows: Array = []
	var s := 0.0
	while s <= total:
		var c := _point_at(s)
		if c.distance_to(LAKE) < LAKE_SHORE - 1.5:
			break                                                ## the lake's own surface takes over
		var tg := (_point_at(minf(s + 1.0, total)) - _point_at(maxf(s - 1.0, 0.0))).normalized()
		var nr := Vector2(-tg.y, tg.x)
		var lv := river_level(s)
		var row: Array = []
		for k in 9:
			var o := (float(k) / 8.0 - 0.5) * 16.0
			var q := c + nr * o
			var gy: float = g.ground_at(q.x, q.y)
			var col := Color(clampf((lv - gy) / 1.6, 0.0, 1.0), 1.0, clampf(1.0 - s / 14.0, 0.0, 1.0))
			row.append([Vector3(q.x, lv, q.y), col, Vector2(float(k) / 8.0, s / 4.0)])
		rows.append(row)
		s += 2.0
	for i in rows.size() - 1:
		for k in 8:
			var quad := [rows[i][k], rows[i][k + 1], rows[i + 1][k], rows[i + 1][k + 1]]
			for idx: int in [0, 2, 1, 1, 2, 3]:
				var v: Array = quad[idx]
				st.set_normal(Vector3.UP)
				st.set_color(v[1])
				st.set_uv(v[2])
				st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.name = "River"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _point_at(s: float) -> Vector2:
	var cum := _lengths()
	for i in RIVER.size() - 1:
		if s <= cum[i + 1]:
			var t := (s - cum[i]) / maxf(cum[i + 1] - cum[i], 0.0001)
			return RIVER[i].lerp(RIVER[i + 1], t)
	return RIVER[RIVER.size() - 1]

## The lake: a still disc 2 cm under the river's surface where they meet, rings every 3 m.
static func _lake_mesh(g: Node3D, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 48
	var ring_r := [0.0, 4.0, 8.0, 12.0, 16.0, 19.0, 22.0, 24.5, 27.0, 30.0]
	var y := TOWN_LEVEL - 0.02
	var vert := func(r: float, a: float) -> Array:
		var q := LAKE + Vector2(cos(a), sin(a)) * r
		var gy: float = g.ground_at(q.x, q.y)
		return [Vector3(q.x, y, q.y), Color(clampf((y - gy) / 1.6, 0.0, 1.0), 0.0, 0.0), Vector2(q.x, q.y) / 30.0]
	for ri in ring_r.size() - 1:
		for k in segs:
			var a0 := TAU * k / segs
			var a1 := TAU * (k + 1) / segs
			var quad := [vert.call(ring_r[ri], a0), vert.call(ring_r[ri], a1), vert.call(ring_r[ri + 1], a0), vert.call(ring_r[ri + 1], a1)]
			for idx: int in [0, 2, 1, 1, 2, 3]:             ## clockwise seen from above (Godot's front face), or the surface is lit from below
				var v: Array = quad[idx]
				st.set_normal(Vector3.UP)
				st.set_color(v[1])
				st.set_uv(v[2])
				st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.name = "Lake"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _sounds(g: Node3D, root: Node3D) -> void:
	var river := load("res://assets/audio/river_loop.wav") as AudioStreamWAV
	var falls := load("res://assets/audio/waterfall_loop.wav") as AudioStreamWAV
	var looped := func(w: AudioStreamWAV) -> AudioStreamWAV:
		var d := w.duplicate() as AudioStreamWAV
		d.loop_mode = AudioStreamWAV.LOOP_FORWARD
		d.loop_begin = 0
		d.loop_end = d.data.size() / 2
		return d
	if falls != null:
		var p := AudioStreamPlayer3D.new()
		p.name = "FallSound"
		p.stream = looped.call(falls)
		p.bus = "Ambient"
		p.unit_size = 14.0
		p.max_distance = 110.0
		p.volume_db = -2.0
		p.position = Vector3(RIVER[0].x + 4.0, POOL_LEVEL + 3.0, RIVER[0].y)
		p.autoplay = true
		root.add_child(p)
	if river != null:
		var s := 26.0
		while s < river_length() - 10.0:
			var c := _point_at(s)
			var p := AudioStreamPlayer3D.new()
			p.stream = looped.call(river)
			p.bus = "Ambient"
			p.unit_size = 5.0
			p.max_distance = 34.0
			p.volume_db = -8.0
			p.position = Vector3(c.x, river_level(s) + 0.5, c.y)
			p.autoplay = true
			root.add_child(p)
			s += 55.0

# ---------------------------------------------------------------------------------------------------------------------------- the tunnel

## The portal in the hillside at the end of the south road, the tunnel inside it bending left, the hill re-drawn over its roof, lamps inside,
## and an invisible wall across the mouth (Game turns the player back with a line of text there).
static func build_tunnel(g: Node3D, terrain_mat: Material) -> Node3D:
	var root := Node3D.new()
	root.name = "SouthTunnel"
	g.add_child(root)
	var fl := TUNNEL_FLOOR
	var concrete := Color(0.5, 0.5, 0.52)
	var dark := Color(0.24, 0.24, 0.26)
	var x0 := TUNNEL_X - TUNNEL_HALF
	var x1 := TUNNEL_X + TUNNEL_HALF
	var top := fl + TUNNEL_H
	# the portal: a stone face 32 m wide and 11 m tall with a mouth framed in darker dressed stone, stone wing walls holding back the hillside
	# either side, a keystone, and snow lying on every ledge
	var stone_m := _stone_mat(Color(0.78, 0.76, 0.74))
	var frame_m := _stone_mat(Color(0.52, 0.5, 0.5))
	var snow_c := Kit.SNOW_C                                ## pixel snow (Kit.mat turns this colour into the ground's snow)
	var fz := PORTAL_Z + 0.9
	_skin(Kit.box(root, Vector3((TUNNEL_X - 16.0 + x0) * 0.5, fl + 5.0, fz), Vector3(x0 - (TUNNEL_X - 16.0), 11.0, 1.8), concrete), stone_m)
	_skin(Kit.box(root, Vector3((x1 + TUNNEL_X + 16.0) * 0.5, fl + 5.0, fz), Vector3(TUNNEL_X + 16.0 - x1, 11.0, 1.8), concrete), stone_m)
	_skin(Kit.box(root, Vector3(TUNNEL_X, (top + fl + 10.5) * 0.5, fz), Vector3(x1 - x0, fl + 10.5 - top, 1.8), concrete), stone_m)
	_skin(Kit.box(root, Vector3(TUNNEL_X, top + 0.5, PORTAL_Z - 0.2), Vector3(x1 - x0 + 2.4, 1.0, 0.6), dark, false), frame_m)
	_skin(Kit.box(root, Vector3(x0 - 0.6, fl + TUNNEL_H * 0.5, PORTAL_Z - 0.2), Vector3(1.2, TUNNEL_H, 0.6), dark, false), frame_m)
	_skin(Kit.box(root, Vector3(x1 + 0.6, fl + TUNNEL_H * 0.5, PORTAL_Z - 0.2), Vector3(1.2, TUNNEL_H, 0.6), dark, false), frame_m)
	_skin(Kit.box(root, Vector3(TUNNEL_X, top + 0.75, PORTAL_Z - 0.35), Vector3(1.1, 1.5, 0.6), dark, false), frame_m)            ## keystone
	_skin(Kit.box(root, Vector3(TUNNEL_X, fl + 10.25, PORTAL_Z - 0.25), Vector3(33.0, 0.5, 0.9), dark, false), frame_m)             ## cornice
	Kit.box(root, Vector3(TUNNEL_X, fl + 10.62, fz - 0.2), Vector3(33.0, 0.28, 2.6), snow_c, false)
	Kit.box(root, Vector3(TUNNEL_X, top + 1.08, PORTAL_Z - 0.3), Vector3(x1 - x0 + 2.4, 0.16, 0.8), snow_c, false)
	for side: float in [-1.0, 1.0]:
		var wing := Kit.box(root, Vector3(TUNNEL_X + side * 19.5, fl + 3.0, PORTAL_Z - 1.6), Vector3(8.0, 7.0, 1.4), concrete)
		wing.rotation.y = side * 0.55
		_skin(wing, stone_m)
		var cap := Kit.box(root, Vector3(TUNNEL_X + side * 19.5, fl + 6.6, PORTAL_Z - 1.6), Vector3(8.2, 0.25, 1.8), snow_c, false)
		cap.rotation.y = side * 0.55
	var lbl := Node3D.new()
	lbl.position = Vector3(TUNNEL_X, top + 2.6, PORTAL_Z - 0.08)
	lbl.rotation.y = PI
	root.add_child(lbl)
	Kit.sign_text(lbl, "HARLAN PASS", Vector3.ZERO, 64)
	# inside: walls, the roof slab and the back wall where the road bends away east
	var wall_mat_col := Color(0.34, 0.34, 0.36)
	var inner_m := _stone_mat(Color(0.62, 0.6, 0.58))
	_skin(Kit.box(root, Vector3(x0 - 0.3, fl + TUNNEL_H * 0.5, (PORTAL_Z + BACK_Z) * 0.5), Vector3(0.6, TUNNEL_H, BACK_Z - PORTAL_Z), wall_mat_col), inner_m)
	_skin(Kit.box(root, Vector3(x1 + 0.3, fl + TUNNEL_H * 0.5, (PORTAL_Z + BEND_Z) * 0.5), Vector3(0.6, TUNNEL_H, BEND_Z - PORTAL_Z), wall_mat_col), inner_m)
	_skin(Kit.box(root, Vector3((x1 + BEND_END_X) * 0.5, fl + TUNNEL_H * 0.5, BEND_Z - 0.3), Vector3(BEND_END_X - x1, TUNNEL_H, 0.6), wall_mat_col), inner_m)
	_skin(Kit.box(root, Vector3((x0 + BEND_END_X) * 0.5, fl + TUNNEL_H * 0.5, BACK_Z + 0.3), Vector3(BEND_END_X - x0 + 0.6, TUNNEL_H, 0.6), wall_mat_col), inner_m)
	Kit.box(root, Vector3((x0 + BEND_END_X) * 0.5, top + 0.4, (PORTAL_Z + BACK_Z) * 0.5 + 0.3), Vector3(BEND_END_X - x0 + 1.2, 0.8, BACK_Z - PORTAL_Z + 1.2), dark)
	Kit.box(root, Vector3((x0 + BEND_END_X) * 0.5, fl - 0.02, (PORTAL_Z + BACK_Z) * 0.5), Vector3(BEND_END_X - x0, 0.1, BACK_Z - PORTAL_Z), Color(0.2, 0.2, 0.22), false)
	# a centre line that bends with the road, and a chevron sign on the back wall pointing left (east)
	for k in 8:
		Kit.box(root, Vector3(TUNNEL_X, fl + 0.05, PORTAL_Z + 1.5 + k * 2.2), Vector3(0.18, 0.02, 1.1), Color(0.85, 0.7, 0.2), false)
	for k in 9:
		Kit.box(root, Vector3(TUNNEL_X + 3.0 + k * 3.4, fl + 0.05, (BEND_Z + BACK_Z) * 0.5), Vector3(1.6, 0.02, 0.18), Color(0.85, 0.7, 0.2), false)
	for k in 3:
		var ch := Kit.box(root, Vector3(TUNNEL_X - 1.4 + k * 1.4, fl + 2.6, BACK_Z - 0.05), Vector3(0.5, 0.9, 0.06), Color(0.95, 0.75, 0.15), false)
		ch.rotation.z = 0.5
	# lamps along the roof: warm glowing boxes, and two real lights so the bend shows from the portal
	var lamp_m := StandardMaterial3D.new()
	lamp_m.albedo_color = Color(1.0, 0.8, 0.5)
	lamp_m.emission_enabled = true
	lamp_m.emission = Color(1.0, 0.72, 0.4)
	lamp_m.emission_energy_multiplier = 2.2
	var lamp_spots: Array[Vector3] = []
	for k in 4:
		lamp_spots.append(Vector3(x0 + 0.5, top - 0.6, PORTAL_Z + 2.5 + k * 5.0))
	for k in 5:
		lamp_spots.append(Vector3(x1 + 3.0 + k * 6.0, top - 0.6, BACK_Z - 0.5))
	for lp in lamp_spots:
		var lm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.5, 0.18, 0.5)
		lm.mesh = bm
		lm.material_override = lamp_m
		lm.position = lp
		root.add_child(lm)
	for lp in [Vector3(TUNNEL_X, top - 1.2, PORTAL_Z + 8.0), Vector3(TUNNEL_X + 1.0, top - 1.5, BACK_Z - 3.0), Vector3(TUNNEL_X + 14.0, top - 1.5, (BEND_Z + BACK_Z) * 0.5)]:
		var ol := OmniLight3D.new()
		ol.position = lp
		ol.light_color = Color(1.0, 0.78, 0.5)
		ol.light_energy = 2.4
		ol.omni_range = 12.0
		ol.shadow_enabled = false
		root.add_child(ol)
	# the hill over the roof: the hillside as it was before the cut, re-drawn over the trench (never lower than the roof slab)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := Vector2(16.0, 548.0)                     ## on the terrain's 4 m grid, so outside the cut the lid lies exactly on the terrain's own triangles
	var hi := Vector2(BEND_END_X + 8.0, BACK_Z + 7.0)
	var step := 2.0
	var nx := int((hi.x - lo.x) / step) + 1
	var nz := int((hi.y - lo.y) / step) + 1
	var hs := PackedFloat32Array()
	for j in nz:
		for i in nx:
			var px := lo.x + i * step
			var pz := lo.y + j * step
			var sd := _tunnel_sd(Vector2(px, pz))
			var hy: float = g.ground_at(px, pz) if sd >= 4.0 else g.call("height_at_uncut", px, pz)
			if sd < 1.5:
				hy = maxf(hy, top + 0.85)
			hs.append(hy + 0.04)
	for j in nz - 1:
		for i in nx - 1:
			var a := Vector3(lo.x + i * step, hs[j * nx + i], lo.y + j * step)
			var b := Vector3(lo.x + (i + 1) * step, hs[j * nx + i + 1], lo.y + j * step)
			var c := Vector3(lo.x + i * step, hs[(j + 1) * nx + i], lo.y + (j + 1) * step)
			var d := Vector3(lo.x + (i + 1) * step, hs[(j + 1) * nx + i + 1], lo.y + (j + 1) * step)
			for tri: Array in [[a, b, c], [b, d, c]]:
				var n := ((tri[2] as Vector3) - (tri[0] as Vector3)).cross((tri[1] as Vector3) - (tri[0] as Vector3)).normalized()
				if n.y < 0.0:
					n = -n
				for v: Vector3 in tri:
					st.set_normal(n)
					st.set_color(Color(0.36, 0.34, 0.33).lerp(Color(0.58, 0.59, 0.62), smoothstep(0.58, 0.82, n.y)))
					st.add_vertex(v)
	var lid := MeshInstance3D.new()
	lid.name = "TunnelHill"
	lid.mesh = st.commit()
	lid.material_override = terrain_mat
	root.add_child(lid)
	var lid_body := StaticBody3D.new()
	var lcs := CollisionShape3D.new()
	lcs.shape = lid.mesh.create_trimesh_shape()
	lid_body.add_child(lcs)
	root.add_child(lid_body)
	# the invisible wall across the mouth
	var wall := StaticBody3D.new()
	wall.name = "TunnelBarrier"
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(x1 - x0, TUNNEL_H, 0.6)
	cs.shape = bs
	wall.add_child(cs)
	wall.position = Vector3(TUNNEL_X, fl + TUNNEL_H * 0.5, PORTAL_Z - 0.4)
	root.add_child(wall)
	return root
