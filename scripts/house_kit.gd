class_name HouseKit
## Builds a log house from the Meshy house kit (assets/house_kit): textured log walls with the real corner posts, a panelled door, framed windows with shutters, a porch with its own snowy
## roof and a stone chimney. The house faces +z (the porch side) and is turned by `yaw`. The walls, the porch deck and the chimney are solid; the house is a closed shell (no interior).

const DIR := "res://assets/house_kit/HK_%s.glb"
const WALL_H := 2.6

static var _scenes := {}

## Places a kit model: scaled to `size` metres (each axis; pass 0 on an axis to keep the proportion of the first non-zero one), its horizontal centre at `pos`'s x and z, its lowest point at `pos`.y.
static func place(parent: Node, name: String, pos: Vector3, yaw: float, size: Vector3, crop_l: bool = false, crop_r: bool = false) -> Node3D:
	if not _scenes.has(name):
		_scenes[name] = load(DIR % name)
	var ps := _scenes[name] as PackedScene
	if ps == null:
		return null
	var model := ps.instantiate() as Node3D
	var lo := Vector3(1e9, 1e9, 1e9)
	var hi := Vector3(-1e9, -1e9, -1e9)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var bb: AABB = m.transform * m.mesh.get_aabb()
		var n: Node = m.get_parent()
		while n != null and n != model:
			bb = (n as Node3D).transform * bb
			n = n.get_parent()
		lo = lo.min(bb.position)
		hi = hi.max(bb.end)
	var ext := hi - lo
	if crop_l or crop_r:
		_crop_ends(model, lo, ext, crop_l, crop_r)
	var k := Vector3(size.x / ext.x if size.x > 0.0 else 0.0, size.y / ext.y if size.y > 0.0 else 0.0, size.z / ext.z if size.z > 0.0 else 0.0)
	var first := maxf(k.x, maxf(k.y, k.z))
	for a in 3:
		if k[a] <= 0.0:
			k[a] = first
	var holder := Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw
	parent.add_child(holder)
	model.scale = k
	var centre := (lo + hi) * 0.5
	model.position = Vector3(-centre.x * k.x, -lo.y * k.y, -centre.z * k.z)
	holder.add_child(model)
	Kit.pixelate_node(model, 256)
	if name.begins_with("barn"):
		Kit.grade_node(model, 0.62, 0.72)             ## the barn reds are the loudest colour in the kit; pull them into the muted palette
	else:
		Kit.grade_node(model, 0.8, 0.88)                  ## the painted reds and oranges sit in the game's muted palette
	return holder

## Cuts a real window hole through a placed wall panel. The hole runs from a0 to a1 along `axis` (0 = x, 2 = z) and y0 to y1 up, in `root`'s space.
static func cut_opening(holder: Node3D, root: Node3D, axis: int, a0: float, a1: float, y0: float, y1: float) -> void:
	if holder == null:
		return
	for node in holder.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY                 ## mesh -> root
		var up: Node = mi
		while up != root:
			xf = (up as Node3D).transform * xf
			up = up.get_parent()
		var out := ArrayMesh.new()
		for si in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(si)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var index := PackedInt32Array(range(v.size()))
			if a[Mesh.ARRAY_INDEX] != null:
				index = a[Mesh.ARRAY_INDEX]
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var count := 0
			for t in range(0, index.size(), 3):
				var rest: Array = []                   ## what of this triangle may still fall inside the hole
				for k in 3:
					var j := index[t + k]
					rest.append([v[j], nr[j], uv[j], xf * v[j]])
				for plane: Array in [[axis, a0, 1.0], [axis, a1, -1.0], [1, y0, 1.0], [1, y1, -1.0]]:
					var split := _split_poly(rest, plane[0], plane[1], plane[2])
					var keep: Array = split[0]
					for k in range(1, keep.size() - 1):
						for p: Array in [keep[0], keep[k], keep[k + 1]]:
							st.set_normal(p[1])
							st.set_uv(p[2])
							st.add_vertex(p[0])
							count += 1
					rest = split[1]
					if rest.size() < 3:
						break
			if count == 0:
				continue
			st.commit(out)
			var mat := mi.get_surface_override_material(si)
			out.surface_set_material(out.get_surface_count() - 1, mat if mat != null else mi.mesh.surface_get_material(si))
		for si in mi.mesh.get_surface_count():
			mi.set_surface_override_material(si, null)
		mi.mesh = out

## Splits a polygon at a plane: [the part below `at` (or above, when side is -1), the other part]. Points are [vertex, normal, uv, root position].
static func _split_poly(poly: Array, axis: int, at: float, side: float) -> Array:
	var keep: Array = []
	var other: Array = []
	for i in poly.size():
		var p: Array = poly[i]
		var q: Array = poly[(i + 1) % poly.size()]
		var dp := ((p[3] as Vector3)[axis] - at) * side
		var dq := ((q[3] as Vector3)[axis] - at) * side
		if dp <= 0.0:
			keep.append(p)
		else:
			other.append(p)
		if (dp < 0.0 and dq > 0.0) or (dp > 0.0 and dq < 0.0):
			var t := dp / (dp - dq)
			var m := [(p[0] as Vector3).lerp(q[0], t), (p[1] as Vector3).lerp(q[1], t), (p[2] as Vector2).lerp(q[2], t), (p[3] as Vector3).lerp(q[3], t)]
			keep.append(m)
			other.append(m)
	return [keep, other]

## `enterable`: a real doorway you can walk through into a furnished room; false gives the closed shell with the kit's panelled door on the front.
static func build(parent: Node, pos: Vector3, yaw: float = 0.0, width: float = 7.0, depth: float = 6.0, enterable: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "KitHouse"
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var hx := width * 0.5
	var hz := depth * 0.5
	var wt := Color(0.46, 0.3, 0.17)
	var op_y0 := 0.95                                    ## window openings: 0.95 wide, from 0.95 m to 1.9 m up; the window piece fills each one
	var op_y1 := 1.9
	# stone plinth, then the log walls (solid), with the window openings cut through the logs
	Kit.plinth_ring(root, hx, hz)                      ## a fieldstone foundation under the logs (a ring: the room has its own floor)
	var wx := hx * 0.62                                  ## the front windows' distance from the middle
	Kit.log_wall(root, Vector3(0, 0.0, -hz), width, true, WALL_H, 0.0, true, wt, true, [[0.0, 0.95, op_y0, op_y1]])
	if enterable:
		var door_w := 1.3
		var seg := (width - door_w) * 0.5
		var segc := door_w * 0.5 + seg * 0.5
		Kit.log_wall(root, Vector3(-segc, 0.0, hz), seg, true, WALL_H, 0.0, true, wt, true, [[-wx + segc, 0.95, op_y0, op_y1]])
		Kit.log_wall(root, Vector3(segc, 0.0, hz), seg, true, WALL_H, 0.0, true, wt, true, [[wx - segc, 0.95, op_y0, op_y1]])
		Kit.log_wall(root, Vector3(0, 0.0, hz), door_w, true, WALL_H, 2.2, false, wt, true)
		var trim := Color(0.3, 0.2, 0.13)
		Kit.box(root, Vector3(-door_w * 0.5 - 0.05, 1.1, hz + 0.16), Vector3(0.12, 2.2, 0.14), trim, false)
		Kit.box(root, Vector3(door_w * 0.5 + 0.05, 1.1, hz + 0.16), Vector3(0.12, 2.2, 0.14), trim, false)
		Kit.box(root, Vector3(0, 2.26, hz + 0.16), Vector3(door_w + 0.3, 0.14, 0.14), trim, false)
	else:
		Kit.log_wall(root, Vector3(0, 0.0, hz), width, true, WALL_H, 0.0, true, wt, true, [[-wx, 0.95, op_y0, op_y1], [wx, 0.95, op_y0, op_y1]])
	Kit.log_wall(root, Vector3(-hx, 0.0, 0), depth, false, WALL_H, 0.16, true, wt, true, [[0.0, 0.95, op_y0, op_y1]])      ## the side walls' logs sit half a row higher, so at every corner the round ends of the two walls interlock and show on both faces
	Kit.log_wall(root, Vector3(hx, 0.0, 0), depth, false, WALL_H, 0.16, true, wt, true, [[0.0, 0.95, op_y0, op_y1]])
	# the roof: pitched slabs with shingles under pixel snow, ridge along x
	Kit.roof(root, WALL_H, width, depth, Color(0.28, 0.18, 0.11), Color(0.36, 0.27, 0.19), 24.0, true)
	var rise := tan(deg_to_rad(24.0)) * (hz + 0.5)
	Kit.box(root, Vector3(0, WALL_H + rise + 0.2, 0), Vector3(width + 1.0, 0.14, 0.2), Color(0.24, 0.18, 0.13), false)
	# front: the door in the middle, a window on each side, all standing proud of the logs
	if not enterable:
		place(root, "door", Vector3(0, 0.1, hz + 0.12), 0.0, Vector3(1.25, 2.2, 0.5))
	for wsg: float in [-1.0, 1.0]:
		place(root, "window", Vector3(wsg * wx, 0.85, hz + 0.15), 0.0, Vector3(1.9, 1.35, 0.3))
	for sx2: float in [-1.0, 1.0]:
		place(root, "window", Vector3(sx2 * (hx + 0.15), 0.85, 0.0), sx2 * PI * 0.5, Vector3(1.9, 1.35, 0.3))
	place(root, "window", Vector3(0, 0.85, -hz - 0.15), PI, Vector3(1.9, 1.35, 0.3))
	# a small attic window in each gable end
	for gs: float in [-1.0, 1.0]:
		place(root, "window", Vector3(gs * (hx + 0.03), WALL_H + 0.3, 0.0), gs * PI * 0.5, Vector3(1.3, 0.9, 0.2))
	# the porch in front of the door, with its deck and steps (the deck is walkable)
	var porch_w := minf(width - 1.0, 4.6)
	place(root, "porch", Vector3(0, 0.0, hz + 1.7), 0.0, Vector3(porch_w, 2.6, 3.3))
	var pb := Kit.box(root, Vector3(0, 0.15, hz + 1.7), Vector3(porch_w - 0.4, 0.3, 2.2), Color.WHITE, true, false)
	pb.name = "PorchDeck"
	if enterable:
		_furnish(root, hx, hz)
	# the chimney on the back slope, through the roof
	place(root, "chimney", Vector3(-hx + 0.9, 2.0, -hz + 0.7), 0.0, Vector3(0.95, 2.7, 0.95))
	var cb := Kit.box(root, Vector3(-hx + 0.9, 3.0, -hz + 0.7), Vector3(0.95, 2.0, 0.95), Color.WHITE, true, false)
	cb.name = "ChimneyCollider"
	return root

## The room: plank floor, a warm lamp, beams, a stove under the chimney, a bed and an armchair (the same furniture as the starting cabin).
static func _furnish(root: Node3D, hx: float, hz: float) -> void:
	var floor_body := Kit.box(root, Vector3(0, 0.05, 0), Vector3(hx * 2.0 - 0.3, 0.1, hz * 2.0 - 0.3), Color(0.58, 0.4, 0.24), true)
	var ftex := load("res://assets/textures/T_floor_pixel.png") as Texture2D        ## plank floor in the game's pixel style
	if ftex != null and floor_body.get_child_count() > 0:
		var fm := Kit.mat(Color(1, 1, 1), 1.0)
		fm.albedo_texture = ftex
		fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		fm.uv1_triplanar = true
		fm.uv1_world_triplanar = true
		fm.uv1_scale = Vector3(0.8, 0.8, 0.8)
		fm.metallic_specular = 0.0
		(floor_body.get_child(0) as MeshInstance3D).material_override = fm
	for bz: float in [-hz * 0.45, hz * 0.45]:
		Kit.box(root, Vector3(0, WALL_H - 0.12, bz), Vector3(hx * 2.0 - 0.3, 0.2, 0.22), Color(0.26, 0.18, 0.12), false)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.1, 0.3)
	lamp.light_color = Color(1.0, 0.72, 0.42)
	lamp.light_energy = 0.8
	lamp.omni_range = 7.0
	lamp.shadow_enabled = false
	root.add_child(lamp)
	if ResourceLoader.exists("res://assets/furniture/FURN_stove.glb"):
		Kit.model_on(root, "res://assets/furniture/FURN_stove.glb", Vector2(-hx + 1.1, -hz + 1.0), 0.1, 0.0, 1.45)
		Kit.model_on(root, "res://assets/furniture/FURN_bed.glb", Vector2(hx - 1.2, -hz + 1.6), 0.1, 0.0, 1.95)
		Kit.model_on(root, "res://assets/furniture/FURN_armchair.glb", Vector2(-0.4, -hz + 1.3), 0.1, 0.35, 1.25)


## A shop front from the kit (batch 4 and the shop wall): a storefront-window wall and a door wall side by side, the shop door, a striped awning over the window, a hanging sign, steps and a
## brick chimney, with plain log walls round the other three sides and a snowy roof. Faces +z. 8 m wide and 6 m deep.
static func build_shop(parent: Node, pos: Vector3, yaw: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "KitShop"
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var width := 8.0
	var depth := 6.0
	var hx := width * 0.5
	var hz := depth * 0.5
	var wt := Color(0.46, 0.3, 0.17)
	Kit.plinth_ring(root, hx, hz)
	Kit.log_wall(root, Vector3(0, 0.0, -hz), width, true, WALL_H, 0.0, true, wt, true)
	Kit.log_wall(root, Vector3(-hx, 0.0, 0), depth, false, WALL_H, 0.16, true, wt, true)
	Kit.log_wall(root, Vector3(hx, 0.0, 0), depth, false, WALL_H, 0.16, true, wt, true)
	# the front: two kit wall pieces side by side (collision is one box behind them)
	place(root, "wall_shop", Vector3(-2.0, 0.0, hz), 0.0, Vector3(4.0, 2.5, 0.4))
	place(root, "wall_door", Vector3(2.0, 0.0, hz), 0.0, Vector3(4.0, 2.5, 0.4))
	Kit.box(root, Vector3(-2.0, 1.25, hz), Vector3(4.0, 2.5, 0.3), Color.WHITE, true, false)
	Kit.box(root, Vector3(2.0 - 1.6, 1.25, hz), Vector3(0.8, 2.5, 0.3), Color.WHITE, true, false)
	Kit.box(root, Vector3(2.0 + 1.6, 1.25, hz), Vector3(0.8, 2.5, 0.3), Color.WHITE, true, false)
	place(root, "door_shop", Vector3(2.04, 0.1, hz + 0.1), 0.0, Vector3(0.95, 2.1, 0.25))
	# the shop window's glass: a pale blue pane
	var glass := MeshInstance3D.new()
	var gq := QuadMesh.new()
	gq.size = Vector2(2.3, 1.15)
	glass.mesh = gq
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.62, 0.74, 0.82, 0.45)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.roughness = 0.2
	glass.material_override = gm
	glass.position = Vector3(-2.0, 1.2, hz + 0.02)
	root.add_child(glass)
	place(root, "awning", Vector3(-2.0, 2.0, hz + 0.75), 0.0, Vector3(3.8, 1.0, 1.6))
	place(root, "sign_board", Vector3(3.85, 2.05, hz + 0.65), PI * 0.5, Vector3(1.3, 0.85, 0.2))
	place(root, "steps", Vector3(2.04, 0.0, hz + 1.0), 0.0, Vector3(1.8, 0.5, 1.4))
	place(root, "chimney_brick", Vector3(-hx + 0.8, 2.0, -hz + 0.9), 0.0, Vector3(0.75, 3.4, 0.75))
	Kit.roof(root, WALL_H, width, depth, Color(0.28, 0.18, 0.11), Color(0.36, 0.27, 0.19), 24.0, true)
	Kit.box(root, Vector3(0, 0.05, 0), Vector3(width - 0.3, 0.1, depth - 0.3), Color(0.58, 0.4, 0.24), true)
	return root

## The core kit (set A) built into one house, every visible piece a Meshy model: door wall and storefront-window wall in front, chinked log walls round the other sides, roof sections,
## the kit door, steps, lantern, fence, finished plank floor, furnace and workbench inside. 8 m x 6 m, faces +z.
static func build_a_cabin(parent: Node, pos: Vector3, yaw: float = 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "KitCabinA"
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var width := 8.0
	var depth := 6.0
	var hx := width * 0.5
	var hz := depth * 0.5
	Kit.plinth_ring(root, hx, hz)
	# floor: four finished plank slabs
	for fx: float in [-2.0, 2.0]:
		for fz: float in [-1.5, 1.5]:
			place(root, "floor_finished", Vector3(fx, 0.0, fz), 0.0, Vector3(4.05, 0.2, 3.05))
	Kit.box(root, Vector3(0, 0.05, 0), Vector3(width - 0.3, 0.1, depth - 0.3), Color(0.5, 0.35, 0.2), true, false)
	# walls: front = door wall + storefront window wall; back and sides = chinked log walls
	place(root, "wall_door", Vector3(-2.0, 0.0, hz), 0.0, Vector3(4.0, 2.5, 0.4))
	place(root, "wall_shop", Vector3(2.0, 0.0, hz), 0.0, Vector3(4.0, 2.5, 0.4))
	place(root, "wall_chinked", Vector3(-2.0, 0.0, -hz), PI, Vector3(4.0, 2.5, 0.4))
	place(root, "wall_chinked", Vector3(2.0, 0.0, -hz), PI, Vector3(4.0, 2.5, 0.4))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.5, 1.5]:
			place(root, "wall_chinked", Vector3(sx * hx, 0.0, sz), sx * PI * 0.5, Vector3(3.0, 2.5, 0.4))
	# collision: solid boxes behind the front pieces and the other walls
	Kit.box(root, Vector3(0, 1.25, -hz), Vector3(width, 2.5, 0.35), Color.WHITE, true, false)
	Kit.box(root, Vector3(-hx, 1.25, 0), Vector3(0.35, 2.5, depth), Color.WHITE, true, false)
	Kit.box(root, Vector3(hx, 1.25, 0), Vector3(0.35, 2.5, depth), Color.WHITE, true, false)
	Kit.box(root, Vector3(2.0, 1.25, hz), Vector3(4.0, 2.5, 0.3), Color.WHITE, true, false)
	Kit.box(root, Vector3(-3.6, 1.25, hz), Vector3(0.8, 2.5, 0.3), Color.WHITE, true, false)
	Kit.box(root, Vector3(-0.4, 1.25, hz), Vector3(0.8, 2.5, 0.3), Color.WHITE, true, false)
	place(root, "door", Vector3(-1.96, 0.1, hz + 0.08), 0.0, Vector3(0.95, 2.1, 0.25))
	var glass := MeshInstance3D.new()
	var gq := QuadMesh.new()
	gq.size = Vector2(2.3, 1.15)
	glass.mesh = gq
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(1.0, 0.8, 0.5, 0.5)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.roughness = 0.4
	glass.material_override = gm
	glass.position = Vector3(2.0, 1.25, hz + 0.02)
	root.add_child(glass)
	# roof: two kit roof sections along the ridge
	for rx: float in [-2.0, 2.0]:
		place(root, "roof_section", Vector3(rx, WALL_H - 0.45, 0.0), PI * 0.5, Vector3(6.9, 2.6, 4.0))
	# the gable ends: plank-clad triangles closing the roof
	for gs: float in [-1.0, 1.0]:
		var ge := Kit.gable(root, WALL_H - 0.05, 0.0, hz + 0.1, 2.05, Color(0.8, 0.7, 0.58))
		ge.position = Vector3(gs * (hx + 0.02), WALL_H - 0.05, 0.0)
		ge.rotation.y = gs * PI * 0.5
		var gmat := Kit._tex_mat("res://assets/textures/T_log_weathered_pixel.png", Color(0.9, 0.8, 0.7), 0.7)
		gmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		ge.material_override = gmat
	# exterior bits
	place(root, "steps", Vector3(-1.96, 0.0, hz + 0.95), 0.0, Vector3(1.9, 0.6, 1.5))
	place(root, "lantern", Vector3(-0.75, 1.9, hz + 0.25), 0.0, Vector3(0.45, 0.5, 0.5))
	place(root, "fence", Vector3(-3.4, 0.0, hz + 2.2), 0.0, Vector3(2.4, 1.1, 0.25))
	place(root, "fence", Vector3(-1.0, 0.0, hz + 2.2), 0.0, Vector3(2.4, 1.1, 0.25))
	place(root, "string_lights", Vector3(2.0, 2.35, hz + 0.3), 0.0, Vector3(3.6, 0.7, 0.4))
	# inside: the furnace and the workbench
	place(root, "furnace", Vector3(-3.0, 0.1, -2.1), 0.0, Vector3(1.5, 1.6, 1.0))
	place(root, "workbench", Vector3(2.9, 0.1, -2.2), PI, Vector3(1.8, 1.0, 0.8))
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.1, 0.3)
	lamp.light_color = Color(1.0, 0.72, 0.42)
	lamp.light_energy = 0.8
	lamp.omni_range = 7.0
	lamp.shadow_enabled = false
	root.add_child(lamp)
	return root

## A run of kit wall pieces tiled along one side (at most ~4.5 m each), outside face turned out by `yaw`; `pos` is the middle of the run at floor level.
static func wall_run(parent: Node, piece: String, pos: Vector3, along_x: bool, length: float, y0: float, height: float, yaw: float, keep: int = 3) -> void:
	if length < 0.2 or height < 0.1:
		return
	if y0 <= 0.0:                                         ## the bottom row sinks a little into the floor, so no light shows under a wall
		y0 = -0.12
		height += 0.12
	var n := maxi(1, int(ceil(length / 4.5)))
	var seg := length / float(n)
	for i in n:
		var off := -length * 0.5 + seg * (float(i) + 0.5)
		var p := pos + (Vector3(off, y0, 0) if along_x else Vector3(0, y0, off))
		# the log ends show only at the outer ends of a run (a building corner); every joint inside it is cropped
		var crop_run_l := not (i == 0 and (keep & 1) != 0)
		var crop_run_r := not (i == n - 1 and (keep & 2) != 0)
		var flip := Vector3(1, 0, 0).rotated(Vector3.UP, yaw).dot(Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)) < 0.0
		var logs := piece in ["wall_plain", "wall_chinked", "wall_shop", "wall_door"]
		place(parent, piece, p, yaw, Vector3(seg + 0.02, height, 0.4), logs and (crop_run_r if flip else crop_run_l), logs and (crop_run_l if flip else crop_run_r))

## The four walls of a walk-in building built from kit pieces: front (with a doorway `door_w` wide and a lintel over it), back and sides. `style`: "log" (chinked logs), "clap" (clapboard with windows)
## or "barn" (red board and batten). A shop or awning front gets the storefront-window wall. Invisible boxes give the walls their collision.
static func walls(parent: Node, size: Vector2, h: float, door_w: float, style: String, shopfront: bool) -> void:
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var side_piece := "wall_chinked"
	var back_piece := "wall_plain"
	var front_piece := "wall_plain"
	match style:
		"clap", "chapel":
			side_piece = "cl_wall_window"
			back_piece = "cl_wall"
			front_piece = "cl_wall"
		"barn":
			side_piece = "barn_wall"
			back_piece = "barn_wall"
			front_piece = "barn_wall"
	var seg := (size.x - door_w) * 0.5
	var glazed := style != "barn"
	if style == "clap" or style == "chapel":
		side_piece = "cl_wall"
	var side_wins: Array = []
	if glazed and size.y >= 7.0:
		side_wins = [-size.y * 0.27, size.y * 0.27]
	elif glazed and size.y >= 5.0:
		side_wins = [size.y * 0.3]
	var side_win: Dictionary = {}
	if style == "chapel":
		side_wins = [-2.6, 0.0, 2.6]
		side_win = {"piece": "chapel_window", "w": 1.1, "y0": 0.6, "y1": 2.7, "size": Vector3(1.3, 2.3, 0.5), "py": 0.5}
	var front_wins: Array = []
	if glazed and seg >= 2.4:
		front_wins = [-seg * 0.25, seg * 0.25] if seg >= 5.5 else [0.0]
	wall_run(parent, back_piece, Vector3(0, 0, -hz), true, size.x + 0.4, 0.0, h, PI)
	wall_open(parent, side_piece, Vector3(-hx, 0, 0), false, size.y, h, -PI * 0.5, side_wins, side_win, 3)
	wall_open(parent, side_piece, Vector3(hx, 0, 0), false, size.y, h, PI * 0.5, side_wins, side_win, 3)
	wall_open(parent, front_piece, Vector3(-(door_w * 0.5 + seg * 0.5 + 0.1), 0, hz), true, seg + 0.2, h, 0.0, front_wins, {}, 1)
	wall_open(parent, front_piece, Vector3(door_w * 0.5 + seg * 0.5 + 0.1, 0, hz), true, seg + 0.2, h, 0.0, front_wins, {}, 2)
	var lintel := 3.5 if style == "barn" else 2.2                     ## a barn's doorway is tall enough for the hay wagon
	if style == "chapel":
		lintel = 2.7                                              ## the chapel's tall double doors (its door frame is 2.7 m)
	wall_run(parent, front_piece, Vector3(0, 0, hz), true, door_w, lintel, h - lintel, 0.0, 0)    ## above the door: the same wall as round it (note 33: the chapel had a strip of log wall there)
	if style == "barn":                                     ## the two big sliding doors, pushed open and parked against the front wall either side of the doorway
		for ds: float in [-1.0, 1.0]:
			place(parent, "barn_wall", Vector3(ds * (door_w * 0.5 + 0.95), 0.0, hz + 0.3), 0.0, Vector3(1.9, 3.45, 0.2))
			Kit.box(parent, Vector3(ds * (door_w * 0.5 + 0.95), 3.58, hz + 0.45), Vector3(2.0, 0.1, 0.1), Color(0.18, 0.16, 0.16), false)     ## the track they slide on
	# the inside of the walls, with frames round the doorway and the windows
	var ow: float = side_win.get("w", 1.0)
	var oy0: float = side_win.get("y0", 0.95)
	var oy1: float = side_win.get("y1", 1.9)
	var side_ops: Array = []
	for w: float in side_wins:
		side_ops.append([w, ow, oy0, oy1])
	var front_ops: Array = [[0.0, door_w, 0.0, lintel]]
	for sgn: float in [-1.0, 1.0]:
		for w: float in front_wins:
			front_ops.append([sgn * (door_w * 0.5 + seg * 0.5 + 0.1) + w, 1.0, 0.95, 1.9])
	lining(parent as Node3D, [[Vector3(0, 0, -hz), true, size.x - 0.42, Vector3(0, 0, 1), []],
		[Vector3(-hx, 0, 0), false, size.y - 0.42, Vector3(1, 0, 0), side_ops],
		[Vector3(hx, 0, 0), false, size.y - 0.42, Vector3(-1, 0, 0), side_ops],
		[Vector3(0, 0, hz), true, size.x - 0.42, Vector3(0, 0, -1), front_ops]], h, "log" if style == "log" else "plank", Vector2(size.x - 0.4, size.y - 0.4))
	Kit.box(parent, Vector3(0, h * 0.5, -hz), Vector3(size.x, h, 0.35), Color.WHITE, true, false)
	Kit.box(parent, Vector3(-hx, h * 0.5, 0), Vector3(0.35, h, size.y), Color.WHITE, true, false)
	Kit.box(parent, Vector3(hx, h * 0.5, 0), Vector3(0.35, h, size.y), Color.WHITE, true, false)
	Kit.box(parent, Vector3(-(door_w * 0.5 + seg * 0.5), h * 0.5, hz), Vector3(seg, h, 0.35), Color.WHITE, true, false)
	Kit.box(parent, Vector3(door_w * 0.5 + seg * 0.5, h * 0.5, hz), Vector3(seg, h, 0.35), Color.WHITE, true, false)
	Kit.box(parent, Vector3(0, lintel + (h - lintel) * 0.5, hz), Vector3(door_w, h - lintel, 0.35), Color.WHITE, true, false)

## A kit roof over a walk-in building: roof sections tiled along the ridge (which runs along x), and a kit gable closing each end (`style` picks the gable: log, clapboard or barn).
static func roof(parent: Node, base_y: float, size: Vector2, style: String, front_gable: bool = false) -> void:
	if front_gable:
		var holder := Node3D.new()
		holder.rotation.y = PI * 0.5
		parent.add_child(holder)
		roof(holder, base_y, Vector2(size.y, size.x), style)
		return
	var span := size.y + 1.0
	var rise := span * 0.38
	var length := size.x + 0.8
	if style == "barn":
		var hs := span * 0.5
		var th := atan2(rise, hs)
		var slope := sqrt(hs * hs + rise * rise) + 0.1
		for s: float in [-1.0, 1.0]:
			var pv := Node3D.new()
			pv.position = Vector3(0, base_y - 0.4 + rise * 0.5, s * hs * 0.5)
			pv.rotation.x = s * th
			parent.add_child(pv)
			place(pv, "barn_roof", Vector3.ZERO, 0.0, Vector3(length, 0.4, slope))
		Kit.box(parent, Vector3(0, base_y - 0.4 + rise, 0.0), Vector3(length, 0.18, 0.5), Color(0.3, 0.2, 0.13), false)
		# the gable ends: red boards cut to sit exactly under the two roof panels (nothing pokes above them), with pale barge boards along the slopes
		var red := Kit._tex_mat("res://assets/textures/T_log_weathered_pixel.png", Color(0.66, 0.24, 0.2), 0.7)
		red.cull_mode = BaseMaterial3D.CULL_DISABLED
		var pale := Color(0.62, 0.56, 0.5)
		for gs2: float in [-1.0, 1.0]:
			var ex := gs2 * (size.x * 0.5 + 0.02)
			var ge := Kit.gable(parent, base_y - 0.4, 0.0, hs, rise, Color(0.66, 0.24, 0.2))
			ge.position = Vector3(ex, base_y - 0.4, 0.0)
			ge.rotation.y = gs2 * PI * 0.5
			ge.material_override = red
			for zs: float in [-1.0, 1.0]:
				var bb := Kit.box(parent, Vector3(ex + gs2 * 0.04, base_y - 0.45 + rise * 0.5, zs * hs * 0.5), Vector3(0.1, 0.16, slope), pale, false)
				bb.rotation.x = zs * th
			Kit.box(parent, Vector3(ex + gs2 * 0.04, base_y + 0.02, 0.0), Vector3(0.1, 0.16, size.y + 0.3), pale, false)
		return
	var n := maxi(1, int(ceil(length / 4.2)))
	var seg := length / float(n)
	for i in n:
		var x := -length * 0.5 + seg * (float(i) + 0.5)
		place(parent, "roof_section", Vector3(x, base_y - 0.4, 0.0), PI * 0.5, Vector3(span, rise, seg + 0.06))
	var gable_piece := "gable"
	match style:
		"clap":
			gable_piece = "cl_gable"
		"barn":
			gable_piece = "barn_gable"
		"chapel":
			gable_piece = "cl_gable"
	for gs: float in [-1.0, 1.0]:
		place(parent, gable_piece, Vector3(gs * (size.x * 0.5 + 0.02), base_y - 0.38, 0.0), gs * PI * 0.5, Vector3(span - 0.12, rise - 0.02, 0.4))

## A wall run with real window openings (1 m wide, 0.95 to 1.9 m up) at the given offsets along it; each opening holds a kit window with its shutters.
static func wall_open(parent: Node, piece: String, pos: Vector3, along_x: bool, length: float, h: float, yaw: float, wins: Array, win: Dictionary = {}, keep: int = 3) -> void:
	var dir := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var ow: float = win.get("w", 1.0)
	var y0: float = win.get("y0", 0.95)
	var y1: float = win.get("y1", 1.9)
	var wpiece: String = win.get("piece", "window")
	var wsize: Vector3 = win.get("size", Vector3(1.9, 1.35, 0.4))
	var py: float = win.get("py", 0.85)
	var sorted := wins.duplicate()
	sorted.sort()
	var cursor := -length * 0.5
	for w: float in sorted:
		var lo := w - ow * 0.5
		var hi := w + ow * 0.5
		wall_run(parent, piece, pos + dir * ((cursor + lo) * 0.5), along_x, lo - cursor, 0.0, h, yaw, (keep & 1) if cursor <= -length * 0.5 + 0.01 else 0)
		wall_run(parent, piece, pos + dir * w, along_x, ow, 0.0, y0, yaw, 0)
		wall_run(parent, piece, pos + dir * w, along_x, ow, y1, h - y1, yaw, 0)
		place(parent, wpiece, pos + dir * w + Vector3(0, py, 0), yaw, wsize)
		cursor = hi
	wall_run(parent, piece, pos + dir * ((cursor + length * 0.5) * 0.5), along_x, length * 0.5 - cursor, 0.0, h, yaw, (keep & 2) if not sorted.is_empty() else keep)

## The chapel's own pieces: the bell tower on the roof, pointed windows on the sides and pews in two rows with an aisle between them.
static func chapel_extras(parent: Node, size: Vector2, h: float) -> void:
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var rise := (size.x + 1.0) * 0.38
	place(parent, "chapel_steeple", Vector3(0, h + rise - 0.9, hz - 1.6), 0.0, Vector3(0, 4.2, 0))
	for row in 4:
		var z := -hz + 2.9 + float(row) * 1.5
		for sx: float in [-1.0, 1.0]:
			place(parent, "pew", Vector3(sx * 1.9, 0.1, z), 0.0, Vector3(2.4, 1.0, 0.7))
			Kit.box(parent, Vector3(sx * 1.9, 0.5, z), Vector3(2.4, 1.0, 0.6), Color.WHITE, true, false)

	# the chancel at the far end (note 33): a raised wooden platform with a step, a pulpit on it facing the pews, a cross on the wall and two candles
	var wood := Color(0.44, 0.31, 0.2)
	var dark := Color(0.3, 0.21, 0.14)
	Kit.box(parent, Vector3(0, 0.2, -hz + 1.1), Vector3(size.x - 1.2, 0.4, 1.8), wood)
	Kit.box(parent, Vector3(0, 0.1, -hz + 2.15), Vector3(size.x - 2.2, 0.2, 0.4), wood)
	Kit.box(parent, Vector3(0, 0.41, -hz + 1.1), Vector3(size.x - 1.1, 0.03, 1.85), Color(0.55, 0.18, 0.16), false)        ## a red runner on it
	Kit.box(parent, Vector3(1.2, 0.95, -hz + 1.3), Vector3(0.7, 1.1, 0.5), dark)                                            ## the pulpit
	var top := Kit.box(parent, Vector3(1.2, 1.55, -hz + 1.42), Vector3(0.8, 0.06, 0.6), dark, false)
	top.rotation.x = 0.35
	Kit.box(parent, Vector3(0, 2.1, -hz + 0.28), Vector3(0.14, 1.3, 0.08), Color(0.6, 0.5, 0.32), false)                    ## the cross
	Kit.box(parent, Vector3(0, 2.35, -hz + 0.28), Vector3(0.7, 0.14, 0.08), Color(0.6, 0.5, 0.32), false)
	Kit.box(parent, Vector3(0, 0.85, -hz + 0.6), Vector3(1.8, 0.9, 0.6), Color(0.86, 0.84, 0.78))                          ## the altar under its cloth
	for cx: float in [-0.7, 0.7]:
		Kit.cyl(parent, Vector3(cx, 1.4, -hz + 0.6), 0.04, 0.2, Color(0.92, 0.9, 0.82))
		Kit.glow(parent, Vector3(cx, 1.54, -hz + 0.6), Vector2(0.05, 0.08))

## A chimney that makes sense: a brick stack built up against the end wall from the ground, rising past the ridge, with its base sunk into the plinth.
static func chimney(parent: Node, size: Vector2, h: float, side: float = -1.0) -> void:
	var rise := (size.y + 1.0) * 0.38
	var top := h + rise + 0.7
	place(parent, "chimney_brick", Vector3(side * (size.x * 0.5 + 0.55), -0.1, 0.0), 0.0, Vector3(1.1, top + 0.1, 1.1))
	Kit.box(parent, Vector3(side * (size.x * 0.5 + 0.55), 0.8, 0.0), Vector3(1.1, 1.6, 1.1), Color.WHITE, true, false)

## The floor, foundation and doorway of a walk-in building: kit floor slabs across the whole inside (the worn ones in a barn), a low stone foundation round the walls and under the front, a stone
## threshold, a timber doorway frame and the door itself swung open against the inside of the front wall (so you can walk straight in, with no hole left round the frame).
static func floor_and_door(parent: Node, size: Vector2, h: float, door_w: float, style: String, shopfront: bool) -> void:
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var fpiece := "floor_worn" if style == "barn" else "floor_finished"
	var nx := maxi(1, int(ceil(size.x / 4.0)))
	var nz := maxi(1, int(ceil(size.y / 4.0)))
	var sx := size.x / float(nx)
	var sz := size.y / float(nz)
	for ix in nx:
		for iz in nz:
			place(parent, fpiece, Vector3(-hx + sx * (float(ix) + 0.5), 0.0, -hz + sz * (float(iz) + 0.5)), 0.0, Vector3(sx + 0.04, 0.1, sz + 0.04))
	# the stone foundation, with the doorway left clear
	var stone := Color(0.4, 0.39, 0.38)
	var fseg := (size.x - door_w) * 0.5
	Kit.plinth(parent, Vector3(0, 0.15, -hz - 0.1), Vector3(size.x + 0.4, 0.3, 0.3))
	Kit.plinth(parent, Vector3(-hx - 0.1, 0.15, 0), Vector3(0.3, 0.3, size.y + 0.4))
	Kit.plinth(parent, Vector3(hx + 0.1, 0.15, 0), Vector3(0.3, 0.3, size.y + 0.4))
	Kit.plinth(parent, Vector3(-(door_w * 0.5 + fseg * 0.5 + 0.1), 0.15, hz + 0.1), Vector3(fseg + 0.2, 0.3, 0.3))
	Kit.plinth(parent, Vector3(door_w * 0.5 + fseg * 0.5 + 0.1, 0.15, hz + 0.1), Vector3(fseg + 0.2, 0.3, 0.3))
	Kit.box(parent, Vector3(0, 0.07, hz + 0.45), Vector3(door_w + 0.5, 0.14, 0.9), stone, false)
	# the doorway frame
	var trim := Color(0.32, 0.22, 0.14)
	var top := 2.2 if style != "barn" else 3.5
	if style == "chapel":
		top = 2.7
	for ds: float in [-1.0, 1.0]:
		Kit.box(parent, Vector3(ds * (door_w * 0.5 + 0.06), top * 0.5, hz), Vector3(0.14, top, 0.5), trim, false)
	Kit.box(parent, Vector3(0, top - 0.04, hz), Vector3(door_w + 0.34, 0.16, 0.5), trim, false)
	if style == "barn":
		return
	if style == "chapel":
		for ds2: float in [-1.0, 1.0]:
			place(parent, "chapel_door", Vector3(ds2 * (door_w * 0.5 - 0.04), 0.0, hz - 0.55), ds2 * PI * 0.5, Vector3(1.1, 2.6, 0.12))
		return
	var dp := "door_shop" if shopfront else "door"
	place(parent, dp, Vector3(-door_w * 0.5 + 0.1, 0.1, hz - 0.62), PI * 0.5, Vector3(1.05, 2.1, 0.12))

## Drops the triangles of a log wall tile's left and/or right edge column (the round log ends), so two tiles butted together, or a tile beside a window, show no row of "stumps" at the joint.
## `lo`/`ext`: the model's box in its own space. Only the outermost ~7 % of the width on the cropped side goes.
static func _crop_ends(model: Node3D, lo: Vector3, ext: Vector3, crop_l: bool, crop_r: bool) -> void:
	var frac := 0.075
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var xf := m.transform
		var n: Node = m.get_parent()
		while n != null and n != model:
			xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var nm := ArrayMesh.new()
		for s in m.mesh.get_surface_count():
			var arrays := m.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if idx.is_empty():
				nm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				nm.surface_set_material(nm.get_surface_count() - 1, m.mesh.surface_get_material(s))
				continue
			var keep := PackedInt32Array()
			var tri := 0
			while tri < idx.size():
				var cx := ((xf * verts[idx[tri]]).x + (xf * verts[idx[tri + 1]]).x + (xf * verts[idx[tri + 2]]).x) / 3.0
				var u := (cx - lo.x) / ext.x
				if not ((crop_l and u < frac) or (crop_r and u > 1.0 - frac)):
					keep.append(idx[tri])
					keep.append(idx[tri + 1])
					keep.append(idx[tri + 2])
				tri += 3
			arrays[Mesh.ARRAY_INDEX] = keep
			nm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			nm.surface_set_material(nm.get_surface_count() - 1, m.mesh.surface_get_material(s))
		m.mesh = nm

## The inside of a kit-built building's walls (the kit panels are modelled from outside only: from inside you saw through them to the shutters and
## the backs of the logs, gaps between the log rows, and jagged cut log ends round the doors and windows). One mesh per building:
## a backing plate just inside every wall, half-round logs on it for log buildings (plank seams for the others), cut round the openings with
## sawn ends, and a wooden frame through the wall's thickness round every door and window that hides the kit's cut edges.
## `specs`: one per wall, [centre on the wall line (local), along_x, length, inward direction (Vector3), openings]; an opening is
## [centre along the wall, width, bottom y, top y] (bottom 0 = a doorway).
static func lining(parent: Node3D, specs: Array, h: float, style: String, ceiling: Vector2 = Vector2.ZERO) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var logs := style == "log"
	var rr := RandomNumberGenerator.new()
	rr.seed = int(h * 100.0) + specs.size()
	var plate_c := Color(0.4, 0.36, 0.33) if logs else Color(0.7, 0.64, 0.56)
	var plank_c := Color(0.68, 0.63, 0.57)
	var trim_c := Color(0.55, 0.45, 0.36)
	var end_c := Color(0.86, 0.76, 0.62)
	var inset := 0.21
	var rad := 0.15
	for sp: Array in specs:
		var c: Vector3 = sp[0]
		var dir := Vector3(1, 0, 0) if bool(sp[1]) else Vector3(0, 0, 1)
		var length: float = sp[2]
		var inw: Vector3 = sp[3]
		var ops: Array = sp[4]
		var pt := func(u: float, v: float, w: float) -> Vector3:
			return c + dir * u + Vector3.UP * v + inw * w
		var half := length * 0.5
		# the backing plate, in columns between the openings' edges
		var cuts: Array[float] = [-half, half]
		for op: Array in ops:
			cuts.append(clampf(float(op[0]) - float(op[1]) * 0.5, -half, half))
			cuts.append(clampf(float(op[0]) + float(op[1]) * 0.5, -half, half))
		cuts.sort()
		for i in cuts.size() - 1:
			var u0 := cuts[i]
			var u1 := cuts[i + 1]
			if u1 - u0 < 0.01:
				continue
			var um := (u0 + u1) * 0.5
			var spans: Array = [[0.0, h]]
			for op: Array in ops:
				if absf(um - float(op[0])) < float(op[1]) * 0.5:
					var nxt: Array = []
					for s: Array in spans:
						if float(op[2]) > float(s[0]):
							nxt.append([float(s[0]), minf(float(op[2]), float(s[1]))])
						if float(op[3]) < float(s[1]):
							nxt.append([maxf(float(op[3]), float(s[0])), float(s[1])])
					spans = nxt
			for s: Array in spans:
				if float(s[1]) - float(s[0]) > 0.01:
					_quad(st, pt.call(u0, s[0], inset), pt.call(u1, s[0], inset), pt.call(u1, s[1], inset), pt.call(u0, s[1], inset), inw, plate_c if logs else plank_c)
		# half-round logs (log buildings) or plank seams (the others)
		var rows := int(floor(h / (rad * 2.0)))
		for ri in rows:
			var y := rad + ri * rad * 2.0
			var segs: Array = [[-half, half]]
			for op: Array in ops:
				if y + rad * 0.6 > float(op[2]) and y - rad * 0.6 < float(op[3]):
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
			var tone := 0.82 + rr.randf() * 0.22
			for sg: Array in segs:
				var u0 := float(sg[0])
				var u1 := float(sg[1])
				if logs:
					var col := Color(0.58, 0.5, 0.43) * tone
					for k in 4:
						var a0 := -PI * 0.5 + PI * k / 4.0
						var a1 := -PI * 0.5 + PI * (k + 1) / 4.0
						var nm := (inw * cos((a0 + a1) * 0.5) + Vector3.UP * sin((a0 + a1) * 0.5)).normalized()
						_quad(st, pt.call(u0, y + rad * sin(a0), inset + rad * cos(a0)), pt.call(u1, y + rad * sin(a0), inset + rad * cos(a0)),
							pt.call(u1, y + rad * sin(a1), inset + rad * cos(a1)), pt.call(u0, y + rad * sin(a1), inset + rad * cos(a1)), nm, col)
					for e: float in [u0, u1]:                     ## the sawn end of the log, where it stops at an opening or a corner
						var en := dir * (-1.0 if e == u0 else 1.0)
						for k in 4:
							var a0 := -PI * 0.5 + PI * k / 4.0
							var a1 := -PI * 0.5 + PI * (k + 1) / 4.0
							_tri(st, pt.call(e, y, inset), pt.call(e, y + rad * sin(a0), inset + rad * cos(a0)), pt.call(e, y + rad * sin(a1), inset + rad * cos(a1)), en, end_c * tone)
				else:
					_quad(st, pt.call(u0, y - rad + 0.01, inset + 0.012), pt.call(u1, y - rad + 0.01, inset + 0.012), pt.call(u1, y - rad + 0.035, inset + 0.012), pt.call(u0, y - rad + 0.035, inset + 0.012), inw, plank_c * 0.62)
		# a frame through the wall round every opening: jambs, a head, and a sill under windows
		for op: Array in ops:
			var oc := float(op[0])
			var ow := float(op[1])
			var y0 := float(op[2])
			var y1 := float(op[3])
			var w_out := -0.26
			var w_in := inset + (rad * 2.0 if logs else 0.05) + 0.02
			_board(st, pt, oc - ow * 0.5 - 0.1, oc - ow * 0.5, y0, y1 + 0.1, w_out, w_in, dir, inw, trim_c)
			_board(st, pt, oc + ow * 0.5, oc + ow * 0.5 + 0.1, y0, y1 + 0.1, w_out, w_in, dir, inw, trim_c)
			_board_h(st, pt, oc - ow * 0.5 - 0.1, oc + ow * 0.5 + 0.1, y1, y1 + 0.12, w_out, w_in, inw, trim_c)
			if y0 > 0.05:
				_board_h(st, pt, oc - ow * 0.5 - 0.14, oc + ow * 0.5 + 0.14, y0 - 0.08, y0, w_out, w_in + 0.06, inw, trim_c)
	# a plank ceiling at the top of the walls (town buildings): hides the underside of the kit roof, the icicles modelled along its eaves and the
	# daylight where the roof meets the walls; boards with a dark seam every 0.3 m and two beams across
	if ceiling != Vector2.ZERO:
		var cy := h - 0.02
		var hx := ceiling.x * 0.5
		var hz := ceiling.y * 0.5
		_quad(st, Vector3(-hx, cy, -hz), Vector3(hx, cy, -hz), Vector3(hx, cy, hz), Vector3(-hx, cy, hz), Vector3.DOWN, plank_c * 0.92)
		var z := -hz + 0.3
		while z < hz - 0.1:
			_quad(st, Vector3(-hx, cy - 0.005, z - 0.012), Vector3(hx, cy - 0.005, z - 0.012), Vector3(hx, cy - 0.005, z + 0.012), Vector3(-hx, cy - 0.005, z + 0.012), Vector3.DOWN, plank_c * 0.55)
			z += 0.3
		for bx: float in [-hx * 0.45, hx * 0.45]:
			var bpt := func(u: float, v: float, w: float) -> Vector3:
				return Vector3(bx, cy, 0.0) + Vector3(0, 0, 1) * u + Vector3.UP * v + Vector3(1, 0, 0) * w
			_board_h(st, bpt, -hz, hz, -0.2, 0.0, -0.1, 0.1, Vector3(1, 0, 0), trim_c * 0.85)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.metallic_specular = 0.0
	var tex := load("res://assets/textures/T_log_weathered_pixel.png") as Texture2D
	if tex != null:
		m.albedo_texture = tex
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.55, 0.55, 0.55)
	var mi := MeshInstance3D.new()
	mi.name = "WallLining"
	mi.mesh = st.commit()
	mi.material_override = m
	parent.add_child(mi)
	return mi

## Godot draws a triangle's front where its corners run clockwise; this emits the face so it looks toward `n`.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	var order := [a, b, c] if (b - a).cross(c - a).dot(n) < 0.0 else [a, c, b]
	for v: Vector3 in order:
		st.set_normal(n)
		st.set_color(col)
		st.add_vertex(v)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color) -> void:
	_tri(st, a, b, c, n, col)
	_tri(st, a, c, d, n, col)

## A vertical board of an opening's frame (u0..u1 along the wall, y0..y1, through the wall from w0 outside to w1 inside).
static func _board(st: SurfaceTool, pt: Callable, u0: float, u1: float, y0: float, y1: float, w0: float, w1: float, dir: Vector3, inw: Vector3, col: Color) -> void:
	_quad(st, pt.call(u0, y0, w1), pt.call(u1, y0, w1), pt.call(u1, y1, w1), pt.call(u0, y1, w1), inw, col * 1.05)
	_quad(st, pt.call(u0, y0, w0), pt.call(u1, y0, w0), pt.call(u1, y1, w0), pt.call(u0, y1, w0), -inw, col)
	_quad(st, pt.call(u0, y0, w0), pt.call(u0, y0, w1), pt.call(u0, y1, w1), pt.call(u0, y1, w0), -dir, col * 0.9)
	_quad(st, pt.call(u1, y0, w0), pt.call(u1, y0, w1), pt.call(u1, y1, w1), pt.call(u1, y1, w0), dir, col * 0.9)

## A horizontal board of the frame (the head or the sill): its top, bottom, inside and outside faces.
static func _board_h(st: SurfaceTool, pt: Callable, u0: float, u1: float, y0: float, y1: float, w0: float, w1: float, inw: Vector3, col: Color) -> void:
	_quad(st, pt.call(u0, y1, w0), pt.call(u1, y1, w0), pt.call(u1, y1, w1), pt.call(u0, y1, w1), Vector3.UP, col * 1.1)
	_quad(st, pt.call(u0, y0, w0), pt.call(u1, y0, w0), pt.call(u1, y0, w1), pt.call(u0, y0, w1), Vector3.DOWN, col * 0.85)
	_quad(st, pt.call(u0, y0, w1), pt.call(u1, y0, w1), pt.call(u1, y1, w1), pt.call(u0, y1, w1), inw, col)
	_quad(st, pt.call(u0, y0, w0), pt.call(u1, y0, w0), pt.call(u1, y1, w0), pt.call(u0, y1, w0), -inw, col)

## Makes a kit windmill's sails turn (note 34). The Meshy windmill is one mesh; its sails are the triangles in front of the tower (model z above
## `z_cut`, above `y_min`). They are moved into their own mesh on a pivot at their hub, which spins slowly; the rest stays as it was.
static func spin_blades(model: Node3D, z_cut: float = 0.15, y_min: float = -0.1, period: float = 9.0) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.mesh.get_surface_count() != 1:
			continue
		var arr := mi.mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if arr[Mesh.ARRAY_INDEX] == null:
			continue
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		var sails := PackedInt32Array()
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for t in idx.size() / 3:
			var ia := idx[t * 3]
			var ib := idx[t * 3 + 1]
			var ic := idx[t * 3 + 2]
			var front := true
			for v: Vector3 in [vs[ia], vs[ib], vs[ic]]:
				if v.z <= z_cut or v.y <= y_min:
					front = false
			if front:
				sails.append_array([ia, ib, ic])
				for v: Vector3 in [vs[ia], vs[ib], vs[ic]]:
					lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
					hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
			else:
				keep.append_array([ia, ib, ic])
		if sails.size() < 30:
			continue
		var mat: Material = mi.material_override if mi.material_override != null else mi.get_active_material(0)
		var a_keep := arr.duplicate()
		a_keep[Mesh.ARRAY_INDEX] = keep
		var m_keep := ArrayMesh.new()
		m_keep.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a_keep)
		mi.mesh = m_keep
		mi.set_surface_override_material(0, mat)
		var hub := Vector3((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, z_cut)
		var a_sail := arr.duplicate()
		var moved := vs.duplicate()
		for i in moved.size():
			moved[i] -= hub
		a_sail[Mesh.ARRAY_VERTEX] = moved
		a_sail[Mesh.ARRAY_INDEX] = sails
		var m_sail := ArrayMesh.new()
		m_sail.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a_sail)
		var pivot := Node3D.new()
		pivot.name = "Sails"
		pivot.position = hub
		pivot.set_meta("no_batch", true)
		mi.add_child(pivot)
		var smi := MeshInstance3D.new()
		smi.mesh = m_sail
		smi.material_override = mat
		smi.set_meta("no_batch", true)
		pivot.add_child(smi)
		mi.set_meta("no_batch", true)
		var tw := pivot.create_tween().set_loops()
		tw.tween_property(pivot, "rotation:z", -TAU, period).as_relative()
