class_name StaticBatcher
## Cuts the number of draw calls: the town and the cabin are built from thousands of little boxes, each its own mesh and material (about 10,000 draw calls in the town). This
## bakes every plain, opaque, untextured, non-glowing mesh under a node into a few vertex-coloured meshes (one per 40 m cell, material kind and shadow setting), so the
## frame is limited by the picture and not by the number of objects. Colliders, lights, labels, glowing windows and anything textured or see-through are left as they are.

static func merge(root: Node3D, cell: float = 40.0) -> Dictionary:
	var groups := {}
	var removed: Array[MeshInstance3D] = []
	var inv := root.global_transform.affine_inverse()
	_collect(root, root, inv, cell, groups, removed)
	var made := 0
	for key: String in groups:
		var g: Dictionary = groups[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g["v"]
		arrays[Mesh.ARRAY_NORMAL] = g["n"]
		arrays[Mesh.ARRAY_COLOR] = g["c"]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.name = "Batch"
		mi.material_override = _material(float(g["rough"]), bool(g["srgb"]), bool(g["two"]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(g["shadow"]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		made += 1
	for m in removed:
		m.get_parent().remove_child(m)
		m.queue_free()
	return {"merged": removed.size(), "batches": made}

static var _mats := {}

static func _material(rough: float, srgb: bool, two_sided: bool) -> StandardMaterial3D:
	var k := "%.2f_%s_%s" % [rough, srgb, two_sided]
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = srgb
		m.roughness = rough
		m.cull_mode = BaseMaterial3D.CULL_DISABLED if two_sided else BaseMaterial3D.CULL_BACK
		_mats[k] = m
	return _mats[k]

static func _collect(n: Node, root: Node3D, inv: Transform3D, cell: float, groups: Dictionary, removed: Array[MeshInstance3D]) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			if _try_add(c as MeshInstance3D, inv, cell, groups):
				removed.append(c as MeshInstance3D)
		_collect(c, root, inv, cell, groups, removed)

static func _try_add(mi: MeshInstance3D, inv: Transform3D, cell: float, groups: Dictionary) -> bool:
	if mi.mesh == null or not mi.visible or mi.layers != 1 or mi.skeleton != NodePath("") and mi.skin != null:
		return false
	if mi.visibility_range_end > 0.0 or mi.visibility_range_begin > 0.0:
		return false
	var up: Node = mi
	while up != null:
		if up.has_meta("no_batch"):
			return false
		up = up.get_parent()
	if mi.mesh.get_surface_count() != 1:
		return false
	var mat: Material = mi.material_override if mi.material_override != null else mi.mesh.surface_get_material(0)
	if not (mat is StandardMaterial3D):
		return false
	var sm := mat as StandardMaterial3D
	if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or sm.emission_enabled or sm.albedo_texture != null or sm.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL or sm.normal_enabled:
		return false
	var arr := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	if verts.is_empty():
		return false
	var idx: PackedInt32Array = PackedInt32Array()
	if arr[Mesh.ARRAY_INDEX] != null:
		idx = arr[Mesh.ARRAY_INDEX]
	var norms: PackedVector3Array = PackedVector3Array()
	if arr[Mesh.ARRAY_NORMAL] != null:
		norms = arr[Mesh.ARRAY_NORMAL]
	var cols: PackedColorArray = PackedColorArray()
	var use_vc := sm.vertex_color_use_as_albedo and arr[Mesh.ARRAY_COLOR] != null
	if use_vc:
		cols = arr[Mesh.ARRAY_COLOR]
	var xf := inv * mi.global_transform
	var nb := xf.basis.inverse().transposed()
	var centre := xf.origin
	var two := sm.cull_mode == BaseMaterial3D.CULL_DISABLED
	var key := "%d_%d_%.2f_%s_%s_%s" % [floori(centre.x / cell), floori(centre.z / cell), snappedf(sm.roughness, 0.1), str(sm.vertex_color_is_srgb if use_vc else true), str(mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF), str(two)]
	if not groups.has(key):
		groups[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "rough": snappedf(sm.roughness, 0.1), "srgb": (sm.vertex_color_is_srgb if use_vc else true), "shadow": mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "two": two}
	var g: Dictionary = groups[key]
	var gv: PackedVector3Array = g["v"]
	var gn: PackedVector3Array = g["n"]
	var gc: PackedColorArray = g["c"]
	var order: PackedInt32Array = idx
	if order.is_empty():
		order = PackedInt32Array()
		for i in verts.size():
			order.append(i)
	for i in order:
		gv.append(xf * verts[i])
		gn.append((nb * norms[i]).normalized() if i < norms.size() else Vector3.UP)
		var col: Color = sm.albedo_color
		if use_vc and i < cols.size():
			col = Color(cols[i].r * sm.albedo_color.r, cols[i].g * sm.albedo_color.g, cols[i].b * sm.albedo_color.b, 1.0)
			var hi := maxf(col.r, maxf(col.g, col.b))
			if hi > 0.8 and hi - minf(col.r, minf(col.g, col.b)) < 0.14:
				var wp := xf * verts[i]
				var qcell := (wp * 1.6).floor()
				var hsh := fposmod(sin(qcell.dot(Vector3(12.9898, 78.233, 37.719))) * 43758.5453, 1.0)         ## blocky patches of slightly different tone: pixel-like facets, not one flat white
				var k := 0.6 * (0.86 + 0.24 * hsh)
				col = Color(col.r * k, col.g * k * 1.01, col.b * k * 1.04, 1.0)      ## painted-in snow on imported models (logs, props) is paper white: bring it down to the ground snow's level
		else:
			col.a = 1.0
		gc.append(col)
	g["v"] = gv
	g["n"] = gn
	g["c"] = gc
	return true
