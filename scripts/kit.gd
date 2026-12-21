extends RefCounted
class_name Kit
## Building blocks for the world: log walls, pitched snowy roofs, fences, walk-in buildings with signs, and the small props that make a place
## look lived in (barrels, crates, log stacks, a well, a windmill, an old pickup, a bike half buried in snow). Everything is plain meshes.

const LOG_R := 0.17

## One shared material for every halo, so a single number fades them all in at dusk.
static var halo_material: StandardMaterial3D

static func _halo_mat() -> StandardMaterial3D:
	if halo_material == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_texture = tex
		m.albedo_color = Color(1.0, 0.72, 0.4, 0.0)
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.disable_receive_shadows = true
		halo_material = m
	return halo_material

## 0 in daylight, up to 1 in the dark: how strongly lit windows and lamps glow.
static func set_halo(strength: float) -> void:
	var m := _halo_mat()
	m.albedo_color = Color(1.0, 0.72, 0.4, clampf(strength, 0.0, 1.0) * 0.38)

## A soft round dot (white fading to clear), for puffs of breath.
static func new_soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	return tex

static func halo(parent: Node, pos: Vector3, size: float) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	mi.mesh = qm
	mi.material_override = _halo_mat()
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 2
	parent.add_child(mi)

## The plain snow grey every snow pile, ledge and cap was drawn in. It now always means the ground's own pixel snow (notes 31, 32).
const SNOW_C := Color(0.6, 0.62, 0.66)
static var _snow_shared: StandardMaterial3D = null

## The ground's pixel snow, in world space so its pixels line up with the snow round it. One shared material.
static func snow_mat() -> StandardMaterial3D:
	if _snow_shared == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.62, 0.63, 0.66)
		m.roughness = 1.0
		m.metallic_specular = 0.0
		var tex := load("res://assets/textures/T_snow_pixel.png") as Texture2D
		if tex != null:
			m.albedo_texture = tex
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			m.uv1_triplanar = true
			m.uv1_world_triplanar = true
			m.uv1_scale = Vector3(0.09, 0.09, 0.09)
		_snow_shared = m
	return _snow_shared

static func mat(c: Color, rough: float = 0.9) -> StandardMaterial3D:
	if c.is_equal_approx(SNOW_C):
		return snow_mat()
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

static func box(parent: Node, pos: Vector3, size: Vector3, col: Color, solid: bool = true, shown: bool = true) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.position = pos
	if shown:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat(col)
		b.add_child(mi)
	if solid:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		b.add_child(cs)
	parent.add_child(b)
	return b

static func cyl(parent: Node, pos: Vector3, radius: float, height: float, col: Color, rot_deg: Vector3 = Vector3.ZERO, top_r: float = -1.0, segs: int = 10) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius
	cm.top_radius = radius if top_r < 0.0 else top_r
	cm.height = height
	cm.radial_segments = segs
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat(col)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

static func model(parent: Node, path: String, pos: Vector3, yaw: float = 0.0, scale: float = 1.0) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var n := ps.instantiate() as Node3D
	n.position = pos
	n.rotation.y = yaw
	n.scale = Vector3(scale, scale, scale)
	parent.add_child(n)
	if path.contains("/furniture/") or path.contains("/tools/"):
		pixelate_node(n, 256)                         ## the same crisp low-resolution look as everything else
	if path.contains("/world/WLD_QD_"):
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh != null:
				for si in mi.mesh.get_surface_count():
					mi.set_surface_override_material(si, tint_named(mi.mesh.surface_get_material(si)))
	return n

## The WLD_QD_* models (stump, log, fern, grass, field stone) came without textures or vertex colours: every part was plain white. Their parts are named, so each name
## gets its colour here.
const PART_COLOURS := {
	"Bark": Color(0.36, 0.24, 0.15), "Fur": Color(0.58, 0.42, 0.26), "FurLight": Color(0.74, 0.58, 0.38), "Moss": Color(0.34, 0.42, 0.21),
	"Fern": Color(0.24, 0.4, 0.18), "Grass": Color(0.66, 0.58, 0.34), "Leaf": Color(0.38, 0.45, 0.22),
	"FieldStoneA": Color(0.5, 0.5, 0.52), "FieldStoneB": Color(0.42, 0.42, 0.45), "FieldStoneC": Color(0.58, 0.57, 0.55), "FieldStoneMoss": Color(0.37, 0.43, 0.28),
}
static var _tint_cache := {}

static func tint_named(mat: Material) -> Material:
	if not (mat is StandardMaterial3D) or not PART_COLOURS.has(mat.resource_name):
		return mat
	var sm := mat as StandardMaterial3D
	if sm.albedo_texture != null:
		return mat
	if not _tint_cache.has(mat.resource_name):
		var t := sm.duplicate() as StandardMaterial3D
		t.albedo_color = PART_COLOURS[mat.resource_name]
		t.vertex_color_use_as_albedo = false
		t.roughness = 1.0
		t.metallic_specular = 0.0
		_tint_cache[mat.resource_name] = t
	return _tint_cache[mat.resource_name]

## The game's texture standard: crisp, low-resolution pixels. Returns a matte copy of `mat` whose albedo texture is reduced to `size` x `size` (Lanczos, so the colours are right)
## and sampled without smoothing (nearest, with mipmaps so distant surfaces do not shimmer). No gloss, no metal, no specular: everything is matte.
static var _pix_cache := {}

static func pixelate(mat: Material, size: int = 128) -> Material:
	if not (mat is StandardMaterial3D):
		return mat
	var key := "%d_%d" % [mat.get_instance_id(), size]
	if _pix_cache.has(key):
		return _pix_cache[key]
	var m := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
	var tex := m.albedo_texture
	if tex != null:
		var img := tex.get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			if img.get_width() > size:
				img.resize(size, size, Image.INTERPOLATE_LANCZOS)
			img.generate_mipmaps()
			m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.roughness = 1.0
	m.metallic = 0.0
	m.metallic_specular = 0.0
	m.emission_enabled = false
	m.normal_enabled = false
	m.rim_enabled = false
	_pix_cache[key] = m
	return m

## Colour-grades one material's texture pixel by pixel (the material is copied, the original is untouched): every pixel's saturation and value are scaled by `sat` and `val`;
## pixels where green dominates (foliage) are additionally scaled by `green_sat` / `green_val` and pulled toward `green_hue` (0..1, ~0.35 is a forest green); almost-white pixels (snow)
## are scaled by `snow_val`. This corrects a painted texture's own palette (lime highlights, plastic reds) without darkening the whole screen.
static func grade(mat: Material, sat: float = 1.0, val: float = 1.0, green_sat: float = 1.0, green_val: float = 1.0, green_hue: float = -1.0, snow_val: float = 1.0) -> Material:
	if not (mat is StandardMaterial3D):
		return mat
	var m := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
	var tex := m.albedo_texture
	if tex == null:
		return m
	var img := tex.get_image()
	if img == null:
		return m
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.01:
				continue
			var h := c.h
			var s := c.s
			var v := c.v
			if c.g > c.r * 1.04 and c.g > c.b * 1.04 and s > 0.18:
				s *= sat * green_sat
				v *= val * green_val
				if green_hue >= 0.0:
					h = lerpf(h, green_hue, 0.6)
			elif s < 0.16 and v > 0.6:
				v *= val * snow_val
			else:
				s *= sat
				v *= val
			img.set_pixel(x, y, Color.from_hsv(h, clampf(s, 0.0, 1.0), clampf(v, 0.0, 1.0), c.a))
	img.generate_mipmaps()
	m.albedo_texture = ImageTexture.create_from_image(img)
	return m

## `grade` for every textured surface of every mesh under `node` (after `pixelate_node`).
static func grade_node(node: Node, sat: float, val: float) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for si in m.mesh.get_surface_count():
			var sm: Material = m.get_surface_override_material(si)
			if sm == null:
				sm = m.mesh.surface_get_material(si)
			if sm is StandardMaterial3D:
				m.set_surface_override_material(si, grade(sm, sat, val))

## `pixelate` for every surface of every mesh under `node`.
static func pixelate_node(node: Node, size: int = 128) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for si in m.mesh.get_surface_count():
			var sm := m.mesh.surface_get_material(si)
			if sm != null:
				m.set_surface_override_material(si, pixelate(sm, size))
		if m.material_override != null:
			m.material_override = pixelate(m.material_override, size)

## A calmer copy of a pixel texture: each pixel pulled toward the average (keep = how much contrast stays), then brightened by `lift`.
static var _soft: Dictionary = {}
static func soften(tex: Texture2D, keep: float, lift: float) -> Texture2D:
	var key := "%d %.2f %.2f" % [tex.get_rid().get_id(), keep, lift]
	if _soft.has(key):
		return _soft[key]
	var img := tex.get_image()
	if img == null:                                ## headless: no pixel data to work on
		return tex
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	var one := img.duplicate() as Image
	one.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
	var avg := one.get_pixel(0, 0)
	for y in img.get_height():
		for x in img.get_width():
			var p := avg.lerp(img.get_pixel(x, y), keep)
			img.set_pixel(x, y, Color(minf(p.r * lift, 1.0), minf(p.g * lift, 1.0), minf(p.b * lift, 1.0), img.get_pixel(x, y).a))
	img.generate_mipmaps()
	_soft[key] = ImageTexture.create_from_image(img)
	return _soft[key]

## `soften` on every textured surface of one mesh.
static func soften_mesh(mi: MeshInstance3D, keep: float, lift: float) -> void:
	for si in mi.mesh.get_surface_count():
		var m := mi.get_surface_override_material(si)
		if m == null:
			m = mi.mesh.surface_get_material(si)
		if m is StandardMaterial3D and (m as StandardMaterial3D).albedo_texture != null:
			var copy := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
			copy.albedo_texture = soften(copy.albedo_texture, keep, lift)
			mi.set_surface_override_material(si, copy)

## Like `model`, but the model is lifted or sunk so that its lowest point is exactly at `ground_y` (Meshy models have their origin in the middle, so placing them at a height
## buries half of them). `pos` is x and z in the parent's space.
static func model_on(parent: Node3D, path: String, pos: Vector2, ground_y: float, yaw: float = 0.0, scale: float = 1.0) -> Node3D:
	var n := model(parent, path, Vector3(pos.x, 0.0, pos.y), yaw, scale)
	if n == null:
		return null
	var low := 1e9
	var inv := n.transform.affine_inverse() if false else Transform3D.IDENTITY
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var t := Transform3D.IDENTITY
		var up: Node = m
		while up != null and up != n:
			if up is Node3D:
				t = (up as Node3D).transform * t
			up = up.get_parent()
		var bb: AABB = t * m.get_aabb()
		low = minf(low, bb.position.y)
	if low < 1e8:
		n.position.y = ground_y - low * scale
	return n

## Every part of a model file merged into one mesh, each part where it sits in the model, with its own materials. (Scatter MultiMeshes need one mesh; taking
## only the first part left bush flowers and moss patches floating on their own.)
static func merged_mesh(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var root := ps.instantiate()
	var out := ArrayMesh.new()
	_merge_into(root, Transform3D.IDENTITY, out)
	root.free()
	return out if out.get_surface_count() > 0 else null

static func _merge_into(n: Node, parent_xf: Transform3D, out: ArrayMesh) -> void:
	var xf := parent_xf
	if n is Node3D:
		xf = parent_xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var m := (n as MeshInstance3D).mesh
		for si in m.get_surface_count():
			var arr := m.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in verts.size():
				verts[i] = xf * verts[i]
			arr[Mesh.ARRAY_VERTEX] = verts
			if arr[Mesh.ARRAY_NORMAL] != null:
				var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				for i in norms.size():
					norms[i] = (xf.basis * norms[i]).normalized()
				arr[Mesh.ARRAY_NORMAL] = norms
			arr[Mesh.ARRAY_TANGENT] = null
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_material(out.get_surface_count() - 1, tint_named(m.surface_get_material(si)))
	for c in n.get_children():
		_merge_into(c, xf, out)

## The first mesh found in a model file (to scatter many copies with a MultiMesh).
static func first_mesh(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var n := ps.instantiate()
	var out: Mesh = null
	for m in n.find_children("*", "MeshInstance3D", true, false):
		out = (m as MeshInstance3D).mesh
		break
	n.free()
	return out

# ---- walls and roofs -------------------------------------------------------------------------------------------

## Horizontal logs stacked into a wall. `along_x` walls run along x, else along z. Collision is one box.
static func log_wall(parent: Node, centre: Vector3, length: float, along_x: bool, height: float, from_y: float = 0.0, solid: bool = true, tint: Color = Color(0.46, 0.3, 0.17), textured: bool = false, openings: Array = []) -> void:
	var rows := int(ceil((height - from_y) / (LOG_R * 1.9)))
	if textured:
		_textured_log_wall(parent, centre, length, along_x, height, from_y, rows, openings)
		rows = 0
	for i in rows:
		var y := from_y + LOG_R + i * LOG_R * 1.9
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = LOG_R
		cm.bottom_radius = LOG_R
		cm.height = length + 0.25
		cm.radial_segments = 8
		cm.rings = 1
		mi.mesh = cm
		var shade := 0.88 + 0.12 * float(i % 3) / 2.0
		mi.material_override = mat(tint * shade)
		mi.position = Vector3(centre.x, y, centre.z)
		if along_x:
			mi.rotation_degrees.z = 90.0
		else:
			mi.rotation_degrees.x = 90.0
		parent.add_child(mi)
	if solid:
		var size := Vector3(length, height - from_y, 0.34) if along_x else Vector3(0.34, height - from_y, length)
		box(parent, Vector3(centre.x, from_y + (height - from_y) * 0.5, centre.z), size, Color.WHITE, true, false)

static var _log_tex_mat: StandardMaterial3D = null

## Weathered grey-brown log bark in the game's pixel style, tinted per log through vertex colours (one shared material).
static func weathered_log_mat() -> StandardMaterial3D:
	if _log_tex_mat == null:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 1.0
		m.metallic_specular = 0.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		var tex := load("res://assets/textures/T_log_weathered_pixel.png") as Texture2D
		if tex != null:
			m.albedo_texture = tex
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		else:
			m.albedo_color = Color(0.4, 0.3, 0.22)
		_log_tex_mat = m
	return _log_tex_mat

static var _wall_tex_mat: StandardMaterial3D = null

## The log-wall atlas (tools/make_wall_texture.py, painted from the concept wall): four log bodies side by side and, in the fifth column, the round log end.
static func wall_log_mat() -> StandardMaterial3D:
	if _wall_tex_mat == null:
		var tex := load("res://assets/textures/T_log_wall_pixel.png") as Texture2D
		if tex == null:
			return weathered_log_mat()
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 1.0
		m.metallic_specular = 0.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		_wall_tex_mat = m
	return _wall_tex_mat

## All the logs of one wall in ONE textured mesh (one draw call): each log an 8-sided cylinder with its own tone and its own painted body from the atlas (grain along it, shading round it),
## round painted ends. `openings` cut windows out of the wall: each is [centre along the wall (0 = middle), width, bottom y, top y]; logs that cross an opening are split around it.
static func _textured_log_wall(parent: Node, centre: Vector3, length: float, along_x: bool, height: float, from_y: float, rows: int, openings: Array = []) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rr := RandomNumberGenerator.new()
	rr.seed = int(absf(centre.x * 37.0 + centre.z * 91.0)) + rows
	var half := (length + 0.25) * 0.5
	var sides := 8
	var a_out := (PI * 0.5 if centre.z >= 0.0 else PI * 1.5) if along_x else (0.0 if centre.x >= 0.0 else PI)             ## the angle round a log that faces away from the house
	var ysgn := -1.0 if along_x else 1.0                 ## which way a log's own axis points once it is laid along the wall
	var basis := Basis(Vector3(0, 0, 1), PI * 0.5) if along_x else Basis(Vector3(1, 0, 0), PI * 0.5)
	for i in rows:
		var y := from_y + LOG_R + i * LOG_R * 1.9
		var segs: Array = [[-half, half]]
		for op: Array in openings:
			if y + LOG_R > float(op[2]) and y - LOG_R < float(op[3]):
				var lo := float(op[0]) - float(op[1]) * 0.5
				var hi := float(op[0]) + float(op[1]) * 0.5
				var nxt: Array = []
				for sg: Array in segs:
					if hi <= float(sg[0]) or lo >= float(sg[1]):
						nxt.append(sg)
					else:
						if lo > float(sg[0]) + 0.05:
							nxt.append([float(sg[0]), lo])
						if hi < float(sg[1]) - 0.05:
							nxt.append([hi, float(sg[1])])
				segs = nxt
		var shade := rr.randf_range(0.9, 1.0)
		var tone := Color(shade, shade * rr.randf_range(0.97, 1.0), shade * rr.randf_range(0.94, 1.0))
		var variant := (i + int(absf(centre.x * 3.0 + centre.z * 7.0))) % 4
		var voff := rr.randf()
		var xf := Transform3D(basis, Vector3(centre.x, y, centre.z))
		for sg: Array in segs:
			var s0 := float(sg[0])
			var s1 := float(sg[1])
			if s1 - s0 < 0.1:
				continue
			var y0 := ysgn * s0
			var y1 := ysgn * s1
			var v0 := (s0 + half) / 3.0 + voff
			var v1 := (s1 + half) / 3.0 + voff
			for k in sides:
				var a0 := TAU * float(k) / sides
				var a1 := TAU * float(k + 1) / sides
				var n0 := Vector3(cos(a0), 0, sin(a0))
				var n1 := Vector3(cos(a1), 0, sin(a1))
				var u0 := (float(variant) + 0.5 + 0.45 * sin(a0 - a_out)) / 5.0           ## the painted log is wrapped so its lit middle faces outward AND inward; the dark outlines fall where the logs meet
				var u1 := (float(variant) + 0.5 + 0.45 * sin(a1 - a_out)) / 5.0
				for e: Array in [[n0 * LOG_R + Vector3(0, y0, 0), n0, Vector2(u0, v0)], [n0 * LOG_R + Vector3(0, y1, 0), n0, Vector2(u0, v1)], [n1 * LOG_R + Vector3(0, y0, 0), n1, Vector2(u1, v0)], [n1 * LOG_R + Vector3(0, y0, 0), n1, Vector2(u1, v0)], [n0 * LOG_R + Vector3(0, y1, 0), n0, Vector2(u0, v1)], [n1 * LOG_R + Vector3(0, y1, 0), n1, Vector2(u1, v1)]]:
					st.set_color(tone)
					st.set_normal(xf.basis * (e[1] as Vector3))
					st.set_uv(e[2] as Vector2)
					st.add_vertex(xf * (e[0] as Vector3))
				for end: float in [-1.0, 1.0]:
					var cy: float = y0 if end < 0.0 else y1
					var cn := xf.basis * Vector3(0, ysgn * end, 0)
					for pt: Vector3 in [Vector3(0, cy, 0), n0 * LOG_R + Vector3(0, cy, 0), n1 * LOG_R + Vector3(0, cy, 0)]:
						st.set_color(tone)
						st.set_normal(cn)
						st.set_uv(Vector2((4.0 + 0.5 + pt.x / (2.0 * LOG_R)) / 5.0, (0.5 + pt.z / (2.0 * LOG_R)) * 0.125))
						st.add_vertex(xf * pt)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = wall_log_mat()
	parent.add_child(mi)

## Many boxes in ONE vertex-coloured mesh (one draw call, no collision). specs: [[centre Vector3, size Vector3, Color], ...]
static func box_batch(parent: Node, specs: Array, rough: float = 1.0) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sp: Array in specs:
		var c: Vector3 = sp[0]
		var h: Vector3 = (sp[1] as Vector3) * 0.5
		var col: Color = sp[2]
		for ax in 3:
			for sgn: float in [-1.0, 1.0]:
				var nrm := Vector3.ZERO
				nrm[ax] = sgn
				var eu := Vector3.ZERO
				eu[(ax + 1) % 3] = 1.0
				var ev := Vector3.ZERO
				ev[(ax + 2) % 3] = 1.0
				var ctr := c + nrm * h[ax]
				var hu: float = h[(ax + 1) % 3]
				var hv: float = h[(ax + 2) % 3]
				var pts := [ctr - eu * hu - ev * hv, ctr + eu * hu - ev * hv, ctr + eu * hu + ev * hv, ctr - eu * hu + ev * hv]
				for k: int in [0, 1, 2, 0, 2, 3]:
					st.set_color(col)
					st.set_normal(nrm)
					st.add_vertex(pts[k])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := mat(Color.WHITE, rough)
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	parent.add_child(mi)
	return mi

## A fieldstone foundation block (pixel stone texture, world-space).
static func plinth(parent: Node, pos: Vector3, size: Vector3) -> void:
	var b := box(parent, pos, size, Color(0.5, 0.48, 0.45), false)
	var m := _tex_mat("res://assets/textures/T_stone_pixel.png", Color(1, 1, 1), 1.1)
	m.uv1_world_triplanar = true
	if b.get_child_count() > 0:
		(b.get_child(0) as MeshInstance3D).material_override = m

## The foundation ring under a house whose wall centrelines are at +-hx and +-hz.
static func plinth_ring(parent: Node, hx: float, hz: float) -> void:
	plinth(parent, Vector3(0, 0.15, hz + 0.1), Vector3(hx * 2.0 + 0.4, 0.3, 0.3))
	plinth(parent, Vector3(0, 0.15, -hz - 0.1), Vector3(hx * 2.0 + 0.4, 0.3, 0.3))
	plinth(parent, Vector3(-hx - 0.1, 0.15, 0), Vector3(0.3, 0.3, hz * 2.0 + 0.4))
	plinth(parent, Vector3(hx + 0.1, 0.15, 0), Vector3(0.3, 0.3, hz * 2.0 + 0.4))

## Weathered planks across a window opening (the cabin's bare stage): three boards, each a little crooked, with gaps the light shows through. Centre = the opening's middle on the wall's outer face.
static func window_boards(parent: Node, pos: Vector3, yaw: float) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	var rr := RandomNumberGenerator.new()
	rr.seed = int(absf(pos.x * 17.0 + pos.z * 29.0)) + 5
	for k in 3:
		var b := box(n, Vector3(rr.randf_range(-0.03, 0.03), (k - 1) * 0.31, 0.0), Vector3(1.08, 0.18, 0.05), Color(0.32, 0.25, 0.19) * rr.randf_range(0.85, 1.1), false)
		b.rotation_degrees.z = rr.randf_range(-3.5, 3.5)
	parent.add_child(n)
	return n

static func gable(parent: Node, y: float, z: float, hw: float, rise: float, col: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3(0, 0, 1))
	for v: Vector3 in [Vector3(-hw, 0, 0), Vector3(hw, 0, 0), Vector3(0, rise, 0)]:
		st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := mat(col)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.position = Vector3(0, y, z)
	parent.add_child(mi)
	return mi

## A pitched roof with its ridge along x: two slabs with snow on top, and gable walls at both ends.
static func roof(parent: Node, base_y: float, width_x: float, depth_z: float, wood: Color, wall_col: Color, deg: float = 24.0, textured: bool = false) -> void:
	var th := deg_to_rad(deg)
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
		wood_mi.material_override = mat(wood) if not textured else _tex_mat("res://assets/textures/T_shingle_pixel.png", Color(1.0, 0.97, 0.94), 0.9)
		slab.add_child(wood_mi)
		var snow_mi := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(width_x + 0.8, 0.22, length - 0.1)
		snow_mi.mesh = sm
		snow_mi.position.y = 0.17
		snow_mi.material_override = mat(Color(0.6, 0.62, 0.66), 0.8) if not textured else _tex_mat("res://assets/textures/T_snow_pixel.png", Color(0.7, 0.71, 0.74), 0.09)
		slab.add_child(snow_mi)
	# the triangular ends close the roof above the end walls (the ridge runs along x, so they stand at the x ends, facing outward)
	for sgn2: float in [-1.0, 1.0]:
		var ge := gable(parent, base_y - 0.02, 0.0, depth_z * 0.5 + 0.25, rise * 0.95, wall_col)
		ge.position = Vector3(sgn2 * (width_x * 0.5 - 0.02), base_y - 0.02, 0.0)
		ge.rotation.y = sgn2 * PI * 0.5
		if textured:
			# a plank-clad gable (vertical boards, the same warm wood as the logs), framed by barge boards along both slopes and a tie beam across the foot
			var gm := _tex_mat("res://assets/textures/T_log_weathered_pixel.png", Color(0.9, 0.8, 0.7), 0.7)
			gm.cull_mode = BaseMaterial3D.CULL_DISABLED
			ge.material_override = gm
			var hw2 := depth_z * 0.5 + 0.25
			var rise2 := rise * 0.95
			var slope_len := sqrt(hw2 * hw2 + rise2 * rise2)
			var ang := atan2(rise2, hw2)
			var trim_col := Color(0.3, 0.2, 0.13)
			for zs: float in [-1.0, 1.0]:
				var bm := box(parent, Vector3(sgn2 * (width_x * 0.5 + 0.03), base_y - 0.02 + rise2 * 0.5 + 0.04, zs * hw2 * 0.5), Vector3(0.14, 0.16, slope_len + 0.2), trim_col, false)
				bm.rotation.x = zs * ang
			box(parent, Vector3(sgn2 * (width_x * 0.5 + 0.03), base_y + 0.1, 0.0), Vector3(0.14, 0.2, hw2 * 2.0), trim_col, false)

## A matte pixel-textured material mapped in object space (triplanar), `scale` tiles per metre.
static func _tex_mat(path: String, col: Color, scale: float) -> StandardMaterial3D:
	var m := mat(col, 1.0)
	m.metallic_specular = 0.0
	var tex := load(path) as Texture2D
	if tex != null:
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(scale, scale, scale)
	return m

static func glow(parent: Node, pos: Vector3, size: Vector2) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, size.y, 0.06)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.15, 0.08)
	m.emission_enabled = true
	m.emission = Color(1.0, 0.64, 0.3)
	m.emission_energy_multiplier = 0.9                  ## a restrained amber, not a lamp
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	halo(parent, pos + Vector3(0, 0, 0.14), maxf(size.x, size.y) * 2.2)

static func sign_text(parent: Node, text: String, pos: Vector3, size: int = 72) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.012
	l.modulate = Color(0.98, 0.93, 0.8)
	l.outline_modulate = Color(0.12, 0.08, 0.05)
	l.outline_size = 14
	l.position = pos
	parent.add_child(l)

## A walk-in building built facing +z (the door side), then turned by `yaw`. opts: h, porch, awning (Color), chimney, steeple, pumps.
## Deep snow banked up against the back and side walls (the front, with its door, stays swept). Looks only: nothing to bump into.
static func snow_drifts(root: Node3D, size: Vector2) -> void:
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 12         ## few faces: the heaps stay low-poly
	ball.rings = 6
	var fresh := ShaderMaterial.new()  ## the same snow as the ground, so a heap is part of it and not a rock
	fresh.shader = load("res://shaders/snow_ground.gdshader")
	fresh.set_shader_parameter("tex", load("res://assets/textures/T_snow_pixel.png"))
	fresh.set_shader_parameter("tint", Vector3(0.98, 0.99, 1.02))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(root.position.x * 31.0 + root.position.z * 17.0))
	for wall: Array in [[Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz)], [Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz - 0.6)], [Vector3(hx, 0, -hz), Vector3(hx, 0, hz - 0.6)]]:
		var a: Vector3 = wall[0]
		var run: Vector3 = (wall[1] as Vector3) - a
		var n := maxi(2, int(run.length() / 1.3))
		for i in n + 1:
			var heap := MeshInstance3D.new()
			heap.mesh = ball
			heap.material_override = fresh
			heap.position = a + run * (float(i) / n)
			var along := rng.randf_range(1.1, 1.6)
			var thick := rng.randf_range(0.85, 1.2)
			heap.scale = Vector3(along, rng.randf_range(0.5, 0.9), thick) if absf(run.x) > absf(run.z) else Vector3(thick, rng.randf_range(0.5, 0.9), along)
			root.add_child(heap)

## A thin column of wood smoke from a chimney.
static func chimney_smoke(root: Node3D, at: Vector3) -> void:
	var puff := SphereMesh.new()
	puff.radius = 0.22
	puff.height = 0.44
	puff.radial_segments = 6
	puff.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.72, 0.73, 0.78, 0.32)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = m
	var p := CPUParticles3D.new()
	p.mesh = puff
	p.position = at
	p.amount = 14
	p.lifetime = 4.5
	p.preprocess = 4.5
	p.direction = Vector3(0.25, 1.0, 0.1)
	p.spread = 9.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 0.9
	p.gravity = Vector3(0.18, 0.1, 0.0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 2.0
	p.visibility_range_end = 150.0
	root.add_child(p)

static func building(parent: Node, pos: Vector3, size: Vector2, yaw: float, title: String, roof_col: Color, opts: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var h: float = opts.get("h", 3.0)
	var wall_tint: Color = opts.get("tint", Color(0.46, 0.3, 0.17))
	var kit_style: String = opts.get("wall", "")
	box(root, Vector3(0, 0.05, 0), Vector3(size.x + 0.4, 0.1, size.y + 0.4), Color(0.3, 0.2, 0.12), true, kit_style == "")
	if kit_style != "":
		var door_kit: float = opts.get("door", 1.3)
		HouseKit.floor_and_door(root, size, h, door_kit, kit_style, opts.has("shop") or opts.has("awning"))
		HouseKit.walls(root, size, h, door_kit, kit_style, opts.has("shop") or opts.has("awning"))
	else:
		log_wall(root, Vector3(0, 0, -hz), size.x, true, h, 0.0, true, wall_tint)
		log_wall(root, Vector3(-hx, 0, 0), size.y, false, h, 0.0, true, wall_tint)
		log_wall(root, Vector3(hx, 0, 0), size.y, false, h, 0.0, true, wall_tint)
		var door := 1.6
		var seg := (size.x - door) * 0.5
		log_wall(root, Vector3(-(door * 0.5 + seg * 0.5), 0, hz), seg, true, h, 0.0, true, wall_tint)
		log_wall(root, Vector3(door * 0.5 + seg * 0.5, 0, hz), seg, true, h, 0.0, true, wall_tint)
		log_wall(root, Vector3(0, 0, hz), door, true, h, 2.2, false, wall_tint)
	if kit_style != "":
		HouseKit.roof(root, h, size, kit_style, opts.get("chapel", false))
		snow_drifts(root, size)
		if opts.get("chimney", true):
			chimney_smoke(root, Vector3(-(hx + 0.55), h + (size.y + 1.0) * 0.38 + 0.75, 0.0))
	else:
		roof(root, h, size.x, size.y, roof_col.darkened(0.3), wall_tint)
	if kit_style == "":
		glow(root, Vector3(-hx * 0.55, 1.6, hz + 0.12), Vector2(1.0, 0.8))
		glow(root, Vector3(hx * 0.55, 1.6, hz + 0.12), Vector2(1.0, 0.8))
	if title != "":
		sign_text(root, title, Vector3(0, h + 1.35, hz + 0.3))
	if opts.has("hours"):
		sign_text(root, "OPEN " + String(opts["hours"]), Vector3(0, 2.55, hz + 0.2), 30)
	if opts.get("chimney", true) and kit_style != "":
		HouseKit.chimney(root, size, h)
	elif opts.get("chimney", true):
		box(root, Vector3(-hx * 0.6, h + 1.3, -hz * 0.3), Vector3(0.6, 2.4, 0.6), Color(0.5, 0.25, 0.2), false)
		for k in 4:
			box(root, Vector3(-hx * 0.6, h + 0.45 + k * 0.5, -hz * 0.3), Vector3(0.63, 0.035, 0.63), Color(0.66, 0.6, 0.54), false)
		box(root, Vector3(-hx * 0.6, h + 2.55, -hz * 0.3), Vector3(0.76, 0.1, 0.76), Color(0.36, 0.33, 0.32), false)
		box(root, Vector3(-hx * 0.6, h + 2.65, -hz * 0.3), Vector3(0.7, 0.1, 0.7), Color(0.6, 0.62, 0.66), false)
	if opts.get("porch", false):
		box(root, Vector3(0, 0.05, hz + 1.3), Vector3(size.x * 0.8, 0.1, 2.4), Color(0.4, 0.28, 0.18))
		box(root, Vector3(-size.x * 0.36, 1.4, hz + 2.3), Vector3(0.2, 2.6, 0.2), Color(0.35, 0.24, 0.15), false)
		box(root, Vector3(size.x * 0.36, 1.4, hz + 2.3), Vector3(0.2, 2.6, 0.2), Color(0.35, 0.24, 0.15), false)
		box(root, Vector3(0, 2.75, hz + 1.3), Vector3(size.x * 0.8 + 0.4, 0.15, 2.8), Color(0.3, 0.2, 0.12), false)
		box(root, Vector3(0, 2.92, hz + 1.3), Vector3(size.x * 0.8 + 0.4, 0.18, 2.8), Color(0.6, 0.62, 0.66), false)
	if opts.has("awning"):
		var ac: Color = opts["awning"]
		for i in 8:
			var c := ac if i % 2 == 0 else Color(0.95, 0.93, 0.88)
			var st := box(root, Vector3(-hx * 0.7 + (i + 0.5) * (size.x * 1.4 / 8.0) * 0.5, 2.55 - 0.04, hz + 0.75), Vector3(size.x * 1.4 / 8.0 * 0.5, 0.08, 1.5), c, false)
			st.rotation_degrees.x = 12.0
	if opts.get("chapel", false):
		HouseKit.chapel_extras(root, size, h)
	if opts.get("open_sign", false):
		HouseKit.place(root, "open_sign", Vector3(-(opts.get("door", 1.6) * 0.5 + 1.0), 2.45, hz + 0.25), 0.0, Vector3(1.2, 0.75, 0.15))
	if opts.get("steeple", false):
		box(root, Vector3(0, h + 2.4, -hz * 0.4), Vector3(1.6, 2.4, 1.6), Color(0.42, 0.3, 0.2), false)
		cyl(root, Vector3(0, h + 4.9, -hz * 0.4), 1.25, 2.6, Color(0.3, 0.3, 0.34), Vector3.ZERO, 0.0, 4)
	if opts.has("shop"):
		counter(root, size, String(opts["shop"]))
	if kit_style == "":
		_building_details(root, size, h, roof_col, opts)      ## the old log building's trim, icicles and drifts; the kit-built ones carry their own pieces
	else:
		var lx_kit: float = float(opts.get("door", 1.3)) * 0.5 + 0.35
		HouseKit.place(root, "lantern", Vector3(lx_kit, 1.75, hz + 0.42), 0.0, Vector3(0.4, 0.45, 0.4))
		glow(root, Vector3(lx_kit, 1.95, hz + 0.5), Vector2(0.1, 0.16))
	if opts.get("pumps", false):
		box(root, Vector3(0, 0.04, hz + 3.2), Vector3(size.x, 0.08, 5.5), Color(0.5, 0.5, 0.52), false)
		for sx in [-1.2, 1.2]:
			HouseKit.place(root, "gas_pump", Vector3(sx, 0.0, hz + 3.6), 0.0, Vector3(1.1, 2.5, 0.65))
			box(root, Vector3(sx, 0.75, hz + 3.6), Vector3(0.7, 1.5, 0.55), Color.WHITE, true, false)
	return root

static var _icicle_mesh: CylinderMesh
static var _icicle_mat: StandardMaterial3D

## Icicles hanging from a stretch of eave, as one MultiMesh (so a whole town of them costs next to nothing).
static func icicles(parent: Node, x0: float, x1: float, y: float, z: float, seed_v: int) -> void:
	if _icicle_mesh == null:
		_icicle_mesh = CylinderMesh.new()
		_icicle_mesh.bottom_radius = 0.012
		_icicle_mesh.top_radius = 0.05
		_icicle_mesh.height = 1.0
		_icicle_mesh.radial_segments = 5
		_icicle_mesh.rings = 1
		_icicle_mat = StandardMaterial3D.new()
		_icicle_mat.albedo_color = Color(0.78, 0.88, 1.0)
		_icicle_mat.roughness = 0.25
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var xs: Array[Transform3D] = []
	var x := x0
	while x < x1:
		var ln := r.randf_range(0.16, 0.6)
		xs.append(Transform3D(Basis.from_scale(Vector3(1, ln, 1)), Vector3(x, y - ln * 0.5, z)))
		x += r.randf_range(0.13, 0.27)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _icicle_mesh
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _icicle_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)

## What makes a building look lived in: framed windows with sills and shutters, trim and steps at the door, a lantern, icicles on the eaves and snow drifted against the walls.
static func _building_details(root: Node3D, size: Vector2, h: float, roof_col: Color, opts: Dictionary) -> void:
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var frame := Color(0.2, 0.13, 0.09)
	var shutter := roof_col.darkened(0.15).lerp(Color(0.25, 0.4, 0.35), 0.4)
	for wx in [-hx * 0.55, hx * 0.55]:
		var fz := hz + 0.15
		box(root, Vector3(wx, 1.6 + 0.43, fz), Vector3(1.16, 0.07, 0.08), frame, false)
		box(root, Vector3(wx, 1.6 - 0.43, fz), Vector3(1.16, 0.07, 0.08), frame, false)
		for sx in [-0.54, 0.54]:
			box(root, Vector3(wx + sx, 1.6, fz), Vector3(0.07, 0.86, 0.08), frame, false)
		box(root, Vector3(wx, 1.6, fz + 0.01), Vector3(0.035, 0.8, 0.06), frame, false)
		box(root, Vector3(wx, 1.6 - 0.49, fz + 0.04), Vector3(1.34, 0.06, 0.2), Color(0.3, 0.2, 0.12), false)
		box(root, Vector3(wx, 1.6 - 0.45, fz + 0.04), Vector3(1.3, 0.05, 0.18), Color(0.6, 0.62, 0.66), false)
		if not opts.has("awning"):
			for sx in [-0.78, 0.78]:
				box(root, Vector3(wx + sx, 1.6, fz + 0.01), Vector3(0.3, 0.9, 0.05), shutter, false)
	# the door: trim and two steps
	var frame_door := Color(0.22, 0.15, 0.1)
	box(root, Vector3(-0.88, 1.1, hz + 0.07), Vector3(0.1, 2.25, 0.1), frame_door, false)
	box(root, Vector3(0.88, 1.1, hz + 0.07), Vector3(0.1, 2.25, 0.1), frame_door, false)
	box(root, Vector3(0, 2.25, hz + 0.07), Vector3(1.86, 0.1, 0.1), frame_door, false)
	box(root, Vector3(0, 0.07, hz + 0.6), Vector3(2.0, 0.14, 0.7), Color(0.38, 0.26, 0.16), false)
	box(root, Vector3(0, 0.16, hz + 0.6), Vector3(1.9, 0.04, 0.6), Color(0.6, 0.62, 0.66), false)
	# a lantern beside the door
	var lx := 1.35
	box(root, Vector3(lx, 2.15, hz + 0.18), Vector3(0.05, 0.05, 0.36), Color(0.14, 0.12, 0.1), false)
	box(root, Vector3(lx, 1.95, hz + 0.34), Vector3(0.18, 0.28, 0.18), Color(0.14, 0.12, 0.1), false)
	glow(root, Vector3(lx, 1.95, hz + 0.34), Vector2(0.13, 0.22))
	# icicles on the front and back eaves (the roof's eave is half a metre past the wall)
	if not opts.has("awning"):
		icicles(root, -hx - 0.4, hx + 0.4, h - 0.04, hz + 0.49, int(hx * 100.0 + hz))
	icicles(root, -hx - 0.4, hx + 0.4, h - 0.04, -hz - 0.49, int(hx * 100.0 + hz) + 7)
	# snow drifted against the corners
	for c in [Vector3(-hx, 0, hz), Vector3(hx, 0, hz), Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz)]:
		snow_pile(root, c + Vector3(sign(c.x) * 0.5, 0, sign(c.z) * 0.5), 1.0, 0.55)

## A shop counter with the person behind it. Talking to the counter (E) opens the shop's window.
static func counter(parent: Node, size: Vector2, shop_id: String) -> void:
	var hz := size.y * 0.5
	var w := minf(size.x * 0.6, 5.0)
	var c := box(parent, Vector3(0, 0.55, -hz + 2.2), Vector3(w, 1.1, 0.8), Color(0.38, 0.25, 0.15), true, false)
	HouseKit.place(parent, "diner_counter" if shop_id == "diner" else "counter", Vector3(0, 0.0, -hz + 2.35), 0.0, Vector3(w, 1.2, 1.5 if shop_id == "diner" else 1.0))
	c.add_to_group("counter")
	c.set_meta("shop", shop_id)
	var apron := {"diner": Color(0.85, 0.8, 0.7), "sawmill": Color(0.5, 0.35, 0.2), "tools": Color(0.25, 0.35, 0.5), "clothing": Color(0.6, 0.3, 0.45), "furniture": Color(0.4, 0.5, 0.35)}
	var body_col: Color = apron.get(shop_id, Color(0.5, 0.5, 0.5))
	var f := Node3D.new()
	f.position = Vector3(0, 0, -hz + 1.2)
	parent.add_child(f)
	box(f, Vector3(0, 0.55, 0), Vector3(0.5, 1.1, 0.3), Color(0.2, 0.2, 0.25), false)
	box(f, Vector3(0, 1.0, 0.06), Vector3(0.52, 0.7, 0.18), body_col, false)
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.19
	sm.height = 0.38
	sm.radial_segments = 10
	sm.rings = 5
	head.mesh = sm
	head.material_override = mat(Color(0.85, 0.65, 0.5))
	head.position = Vector3(0, 1.55, 0)
	f.add_child(head)
	box(f, Vector3(0, 1.72, 0), Vector3(0.42, 0.1, 0.42), body_col.darkened(0.3), false)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.3, -hz + 2.4)
	lamp.light_color = Color(1.0, 0.8, 0.55)
	lamp.light_energy = 1.6
	lamp.omni_range = 9.0
	parent.add_child(lamp)

# ---- fences and small props -------------------------------------------------------------------------------------

## One box (posts, rails) added to a textured wood mesh: the grain (the texture's y axis) always runs along the box's longest side, each box starts at its own place in the texture.
static func _wood_box(st: SurfaceTool, xf: Transform3D, size: Vector3, tone: Color, rr: RandomNumberGenerator) -> void:
	var h := size * 0.5
	var long_ax := 0
	if size.y >= size.x and size.y >= size.z:
		long_ax = 1
	elif size.z >= size.x:
		long_ax = 2
	var off := Vector2(rr.randf(), rr.randf())
	for ax in 3:
		for sgn: float in [-1.0, 1.0]:
			var nrm := Vector3.ZERO
			nrm[ax] = sgn
			var a1 := (ax + 1) % 3
			var a2 := (ax + 2) % 3
			var vax := long_ax if long_ax != ax else a2
			var uax := a1 if a1 != vax else a2
			var eu := Vector3.ZERO
			eu[uax] = 1.0
			var ev := Vector3.ZERO
			ev[vax] = 1.0
			var centre := nrm * h[ax]
			var pts: Array[Vector3] = []
			var uvs: Array[Vector2] = []
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				pts.append(centre + eu * q.x * h[uax] + ev * q.y * h[vax])
				uvs.append(Vector2((q.x * h[uax] + h[uax]) * 1.6, (q.y * h[vax] + h[vax]) * 1.0) + off)
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(tone)
				st.set_normal(xf.basis * nrm)
				st.set_uv(uvs[k])
				st.add_vertex(xf * pts[k])

static func fence_line(parent: Node, a: Vector3, b: Vector3, col: Color = Color(0.4, 0.28, 0.17), textured: bool = false) -> void:
	var d := b - a
	var len := d.length()
	if len < 0.5:
		return
	var n := maxi(1, int(round(len / 2.4)))
	var seg := len / float(n)
	var yaw := atan2(-d.z, d.x)                           ## the kit panel runs along its own x
	for i in n:
		var p := a + d * ((float(i) + 0.5) / float(n))
		HouseKit.place(parent, "fence", p, yaw, Vector3(seg + 0.1, 1.1, 0.3))
	var wall := box(parent, (a + b) * 0.5 + Vector3(0, 0.55, 0), Vector3(0.12, 1.1, len), Color.WHITE, true, false)
	wall.rotation.y = atan2(d.x, d.z)

## A fence around a rectangle on flat ground, with a gate gap on one side (0 none, 1 +z, 2 -z, 3 +x, 4 -x), `gate` metres wide.
static func fence_rect(parent: Node, centre: Vector3, size: Vector2, gate_side: int = 0, gate: float = 3.0, col: Color = Color(0.4, 0.28, 0.17), textured: bool = false) -> void:
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var c := centre
	var corners := [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz)]
	var sides := [2, 3, 1, 4]            ## north, east, south, west
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		if sides[i] == gate_side:
			var mid := (a + b) * 0.5
			var dir := (b - a).normalized()
			fence_line(parent, c + a, c + mid - dir * gate * 0.5, col, textured)
			fence_line(parent, c + mid + dir * gate * 0.5, c + b, col, textured)
		else:
			fence_line(parent, c + a, c + b, col, textured)

static func snow_pile(parent: Node, pos: Vector3, radius: float, height: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 10
	sm.rings = 5
	mi.mesh = sm
	mi.material_override = snow_mat()
	mi.position = pos + Vector3(0, height * 0.25, 0)
	mi.scale = Vector3(1.0, height / (radius * 2.0) * 1.6, 1.0)
	parent.add_child(mi)

static func barrel(parent: Node, pos: Vector3, col: Color = Color(0.42, 0.3, 0.2)) -> void:
	var b := StaticBody3D.new()
	b.position = pos
	cyl(b, Vector3(0, 0.45, 0), 0.32, 0.9, col, Vector3.ZERO, -1.0, 10)
	cyl(b, Vector3(0, 0.62, 0), 0.335, 0.06, Color(0.2, 0.2, 0.22))
	cyl(b, Vector3(0, 0.28, 0), 0.335, 0.06, Color(0.2, 0.2, 0.22))
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.32
	sh.height = 0.9
	cs.shape = sh
	cs.position.y = 0.45
	b.add_child(cs)
	parent.add_child(b)
	snow_pile(parent, pos + Vector3(0, 0.82, 0), 0.3, 0.12)

static func crate(parent: Node, pos: Vector3, size: float = 0.7, yaw: float = 0.0) -> void:
	var b := box(parent, pos + Vector3(0, size * 0.5, 0), Vector3(size, size, size), Color(0.52, 0.4, 0.24))
	b.rotation.y = yaw
	var top := box(parent, pos + Vector3(0, size + 0.03, 0), Vector3(size * 0.95, 0.06, size * 0.95), Color(0.6, 0.62, 0.66), false)
	top.rotation.y = yaw

## A stack of cut logs lying side by side in rows (a woodpile). Axis runs along `yaw`.
static func log_stack(parent: Node, pos: Vector3, yaw: float, length: float, rows: int, width: int) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	for r in rows:
		var n := width - r
		for k in n:
			var x := (k - (n - 1) * 0.5) * 0.36
			cyl(root, Vector3(x, 0.17 + r * 0.31, 0), 0.17, length, Color(0.42, 0.28, 0.16) * (0.9 + 0.1 * float((k + r) % 3)), Vector3(90, 0, 0), -1.0, 7)
	box(root, Vector3(0, rows * 0.31 + 0.13, 0), Vector3(width * 0.36, 0.1, length), Color(0.6, 0.62, 0.66), false)
	box(root, Vector3(0, rows * 0.15, 0), Vector3(width * 0.36, rows * 0.31, length), Color.WHITE, true, false)

static func trash_bag(parent: Node, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.56
	sm.radial_segments = 8
	sm.rings = 4
	mi.mesh = sm
	mi.material_override = mat(Color(0.08, 0.08, 0.1), 0.5)
	mi.position = pos + Vector3(0, 0.25, 0)
	parent.add_child(mi)
	snow_pile(parent, pos + Vector3(0, 0.42, 0), 0.24, 0.1)

## An old bicycle lying against something, with snow drifted over most of it.
static func bicycle(parent: Node, pos: Vector3, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos + Vector3(0, 0.28, 0)
	root.rotation.y = yaw
	root.rotation.x = deg_to_rad(68.0)       ## lying on its side, nearly flat
	parent.add_child(root)
	var rust := Color(0.45, 0.2, 0.12)
	for wx in [-0.55, 0.55]:
		var w := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.26
		tm.outer_radius = 0.3
		tm.rings = 14
		tm.ring_segments = 6
		w.mesh = tm
		w.material_override = mat(Color(0.12, 0.12, 0.13))
		w.position = Vector3(wx, 0, 0)
		w.rotation_degrees.x = 90.0
		root.add_child(w)
	var top := box(root, Vector3(0, 0.2, 0), Vector3(1.0, 0.045, 0.045), rust, false)
	top.rotation_degrees.z = -6.0
	var down := box(root, Vector3(0.05, 0.0, 0), Vector3(0.75, 0.045, 0.045), rust, false)
	down.rotation_degrees.z = 38.0
	box(root, Vector3(-0.5, 0.12, 0), Vector3(0.045, 0.5, 0.045), rust, false).rotation_degrees.z = 20.0
	box(root, Vector3(0.52, 0.2, 0), Vector3(0.045, 0.55, 0.045), rust, false).rotation_degrees.z = -12.0
	box(root, Vector3(0.5, 0.48, 0), Vector3(0.05, 0.05, 0.5), Color(0.1, 0.1, 0.1), false)
	box(root, Vector3(-0.55, 0.38, 0), Vector3(0.28, 0.06, 0.12), Color(0.1, 0.1, 0.1), false)
	snow_pile(parent, pos + Vector3(0.0, 0.0, 0.0), 0.8, 0.5)
	snow_pile(parent, pos + Vector3(0.45, 0.0, 0.1), 0.5, 0.35)

## A Blender-made vehicle ("pickup", "sedan" or "wagon") with its paint recoloured. `front_plus_z`: the models face -Z (the truck's forward); the parked cars use the
## older convention of facing +Z, so they are turned round. Null if the file is missing.
static func car_node(kind: String, paint: Color, front_plus_z: bool) -> Node3D:
	var path := "res://assets/vehicles/VEH_%s.glb" % kind
	if not ResourceLoader.exists(path):
		return null
	var n := (load(path) as PackedScene).instantiate() as Node3D
	if front_plus_z:
		n.rotation.y = PI
	var pm := StandardMaterial3D.new()
	pm.albedo_color = paint
	pm.roughness = 0.5
	pm.metallic_specular = 0.6
	pm.resource_name = "Paint"
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for si in m.mesh.get_surface_count():
			var sm := m.get_active_material(si)
			if sm != null and sm.resource_name == "Paint":
				m.set_surface_override_material(si, pm)
	return n

## Houses made in Blender ("farmhouse", "cottage", "aframe"): the siding recoloured, a solid box around them. Facing -Z at yaw 0 (the front door side).
const HOUSE_BOX := {"farmhouse": [Vector3(8.8, 7.0, 9.8), Vector3(0, 3.5, -1.25)], "cottage": [Vector3(6.6, 5.0, 6.6), Vector3(0, 2.5, -0.45)], "aframe": [Vector3(7.0, 7.0, 10.2), Vector3(0, 3.5, -1.5)]}

static func house(parent: Node, kind: String, pos: Vector3, yaw: float, siding: Color) -> Node3D:
	var path := "res://assets/houses/HOUSE_%s.glb" % kind
	if not ResourceLoader.exists(path):
		return null
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var mdl := (load(path) as PackedScene).instantiate() as Node3D
	root.add_child(mdl)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = siding
	sm.roughness = 0.85
	for mi in mdl.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for si in m.mesh.get_surface_count():
			var mm := m.get_active_material(si)
			if mm != null and mm.resource_name == "Siding":
				m.set_surface_override_material(si, sm)
	var spec: Array = HOUSE_BOX[kind]
	box(root, spec[1], spec[0], Color.WHITE, true, false)
	return root

## A parked car in the town: the model, a solid box so you cannot walk through it, and the "pickup" group the truck tests use.
static func car(parent: Node, kind: String, pos: Vector3, yaw: float, paint: Color) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var mdl := car_node(kind, paint, true)
	if mdl == null:
		return null
	root.add_child(mdl)
	var body := box(root, Vector3(0, 0.78, 0), Vector3(1.9, 1.3, 4.6), Color.WHITE, true, false)
	body.add_to_group("pickup")
	return root

static func pickup(parent: Node, pos: Vector3, yaw: float, col: Color) -> Node3D:
	var fancy := car(parent, "pickup", pos, yaw, col)
	if fancy != null:
		return fancy
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var body := box(root, Vector3(0, 0.85, 0), Vector3(1.9, 0.8, 4.6), col)
	box(root, Vector3(0, 1.55, 0.7), Vector3(1.8, 0.85, 1.7), col.lightened(0.05))
	box(root, Vector3(0, 1.57, 1.57), Vector3(1.6, 0.55, 0.05), Color(0.35, 0.45, 0.55), false)
	box(root, Vector3(0, 1.96, 0.7), Vector3(1.85, 0.1, 1.75), Color(0.6, 0.62, 0.66), false)
	box(root, Vector3(0, 1.3, -1.5), Vector3(1.7, 0.1, 1.9), Color(0.6, 0.62, 0.66), false)
	for sx in [-0.95, 0.95]:
		for sz in [-1.4, 1.5]:
			cyl(root, Vector3(sx, 0.4, sz), 0.4, 0.28, Color(0.08, 0.08, 0.09), Vector3(0, 0, 90))
	box(root, Vector3(0, 0.75, 2.33), Vector3(1.9, 0.3, 0.1), Color(0.3, 0.3, 0.33), false)
	body.add_to_group("pickup")
	return root

static func well(parent: Node, pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	for i in 10:
		var a := TAU * i / 10.0
		var s := box(root, Vector3(cos(a) * 1.0, 0.45, sin(a) * 1.0), Vector3(0.6, 0.9, 0.5), Color(0.45, 0.45, 0.47))
		s.rotation.y = -a
	cyl(root, Vector3(0, 0.6, 0), 0.85, 0.05, Color(0.04, 0.07, 0.12))
	for sx in [-1.0, 1.0]:
		box(root, Vector3(sx, 1.6, 0), Vector3(0.18, 1.8, 0.18), Color(0.35, 0.24, 0.15), false)
	var r1 := box(root, Vector3(-0.55, 2.7, 0), Vector3(1.6, 0.12, 1.5), Color(0.3, 0.2, 0.12), false)
	r1.rotation_degrees.z = 28.0
	var r2 := box(root, Vector3(0.55, 2.7, 0), Vector3(1.6, 0.12, 1.5), Color(0.3, 0.2, 0.12), false)
	r2.rotation_degrees.z = -28.0
	snow_pile(root, Vector3(-0.55, 2.82, 0), 0.7, 0.22)

static func lamp_post(parent: Node, pos: Vector3, with_light: bool = false) -> void:
	var m := model(parent, "res://assets/veil/Street_Props/SP_Lamp_Commercial.glb", pos, 0.0, 1.0)
	if m == null:
		box(parent, pos + Vector3(0, 2.0, 0), Vector3(0.14, 4.0, 0.14), Color(0.15, 0.15, 0.17), false)
	glow(parent, pos + Vector3(0, 3.9, 0), Vector2(0.4, 0.3))
	if with_light:
		var l := OmniLight3D.new()
		l.position = pos + Vector3(0, 3.6, 0)
		l.light_color = Color(1.0, 0.78, 0.5)
		l.light_energy = 1.1
		l.omni_range = 12.0
		parent.add_child(l)

static func silo(parent: Node, pos: Vector3) -> void:
	cyl(parent, pos + Vector3(0, 4.0, 0), 1.7, 8.0, Color(0.55, 0.22, 0.17), Vector3.ZERO, -1.0, 12)
	cyl(parent, pos + Vector3(0, 8.4, 0), 1.75, 1.0, Color(0.72, 0.74, 0.76), Vector3.ZERO, 0.0, 12)
	var c := StaticBody3D.new()
	c.position = pos + Vector3(0, 4.0, 0)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 1.7
	sh.height = 8.0
	cs.shape = sh
	c.add_child(cs)
	parent.add_child(c)

## A small farm windmill whose blades turn slowly.
static func windmill(parent: Node, pos: Vector3) -> void:
	cyl(parent, pos + Vector3(0, 4.5, 0), 0.25, 9.0, Color(0.4, 0.28, 0.18), Vector3.ZERO, 0.6, 6)
	cyl(parent, pos + Vector3(0, 4.5, 0), 1.2, 9.0, Color(0.38, 0.27, 0.17), Vector3.ZERO, 0.3, 4)
	var hub := Node3D.new()
	hub.position = pos + Vector3(0, 9.2, 0.7)
	parent.add_child(hub)
	for i in 6:
		var arm := Node3D.new()
		arm.rotation_degrees.z = i * 60.0
		hub.add_child(arm)
		box(arm, Vector3(0, 1.4, 0), Vector3(0.55, 2.4, 0.06), Color(0.8, 0.78, 0.7), false)
	var tw := hub.create_tween()
	tw.set_loops()
	tw.tween_property(hub, "rotation_degrees:z", 360.0, 14.0).from(0.0)
