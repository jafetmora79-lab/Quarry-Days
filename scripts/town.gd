extends RefCounted
class_name TownBuilder
## Pinecrest: a loop road around a plaza with a well, shops and homes in fenced snowy plots around it, a sawmill with a log yard, a garage with
## pumps, a chapel, a farm with a barn, silo and windmill, a frozen lake with a dock, and a creek with a bridge. Local coordinates are
## (u east, v south) from the town centre; the loop road itself is drawn by the game from the polylines it shares with this file.

const LOOP_HALF := Vector2(62.0, 36.0)
const SHOP_IDS := {"DINER": "diner", "SAWMILL": "sawmill", "TOOLS & SAWS": "tools", "CLOTHING": "clothing", "FURNITURE": "furniture"}

## The closed loop around the plaza, in local (u, v), with cut corners.
static func loop_points() -> Array[Vector2]:
	return [Vector2(-52, -36), Vector2(52, -36), Vector2(62, -26), Vector2(62, 26), Vector2(52, 36), Vector2(-52, 36), Vector2(-62, 26), Vector2(-62, -26), Vector2(-52, -36)]

static func _at(t: Vector2, u: float, v: float, h: Callable) -> Vector3:
	return Vector3(t.x + u, h.call(t.x + u, t.y + v), t.y + v)

## Facing yaw for a door that looks toward: 0 = +z (south), 1 = -z (north), 2 = +x (east), 3 = -x (west).
static func _yaw(d: int) -> float:
	match d:
		1:
			return PI
		2:
			return PI * 0.5
		3:
			return -PI * 0.5
	return 0.0

static func build(parent: Node3D, t: Vector2, h: Callable, shops: Array, fps: Array) -> void:
	var root := Node3D.new()
	root.name = "Town"
	parent.add_child(root)
	var shop := func(u: float, v: float, size: Vector2, door: int, title: String, roof: Color, opts: Dictionary, plot: Vector2, _gate: int) -> void:
		var p := _at(t, u, v, h)
		var o := opts.duplicate()
		if SHOP_IDS.has(title):
			o["shop"] = SHOP_IDS[title]
			o["hours"] = Economy.new().hours_text(SHOP_IDS[title])
		Kit.building(root, p, size, _yaw(door), title, roof, o)
		var ext := Vector2(size.y, size.x) if (door == 2 or door == 3) else size
		fps.append(Rect2(p.x - ext.x * 0.5, p.z - ext.y * 0.5, ext.x, ext.y))
		if plot != Vector2.ZERO:
			## the yard gate always opens on the side the door faces (note 21: the gate codes were passed by hand and four yards had it on the wrong side).
			## door: 0 south, 1 north, 2 east, 3 west; fence_rect sides: 1 south, 2 north, 3 east, 4 west
			Kit.fence_rect(root, Vector3(p.x, p.y, p.z), plot, door + 1)
			fps.append(Rect2(p.x - plot.x * 0.5, p.z - plot.y * 0.5, plot.x, plot.y))
		if title != "":
			shops.append(title)
	# --- north row (doors face the loop road to the south)
	shop.call(-32, -52, Vector2(16, 10), 0, "DINER", Color(0.7, 0.25, 0.2), {"porch": true, "h": 3.4, "wall": "log", "open_sign": true}, Vector2(26, 20), 1)
	shop.call(30, -52, Vector2(18, 10), 0, "SAWMILL", Color(0.4, 0.34, 0.3), {"h": 3.6, "tint": Color(0.5, 0.36, 0.22), "wall": "barn", "door": 3.2, "chimney": false}, Vector2.ZERO, 0)
	# --- south row (doors face north)
	shop.call(-38, 52, Vector2(9, 7), 1, "CLOTHING", Color(0.5, 0.3, 0.45), {"awning": Color(0.78, 0.2, 0.2), "wall": "clap"}, Vector2(18, 16), 2)
	shop.call(2, 52, Vector2(10, 8), 1, "FURNITURE", Color(0.62, 0.45, 0.2), {"awning": Color(0.3, 0.55, 0.35), "wall": "log"}, Vector2(18, 16), 2)
	shop.call(42, 52, Vector2(7, 6), 1, "", Color(0.4, 0.45, 0.35), {"wall": "clap"}, Vector2(14, 14), 2)
	# --- west and east edges
	shop.call(-86, 0, Vector2(12, 10), 2, "TOOLS & SAWS", Color(0.3, 0.38, 0.5), {"pumps": true, "h": 3.4, "tint": Color(0.42, 0.34, 0.26), "wall": "clap"}, Vector2.ZERO, 0)
	shop.call(86, 0, Vector2(8, 10), 3, "", Color(0.35, 0.35, 0.4), {"chapel": true, "h": 3.4, "wall": "chapel", "door": 2.2, "chimney": false}, Vector2(20, 22), 3)
	# --- homes inside the loop, facing the plaza
	shop.call(-47, 0, Vector2(8, 8), 2, "", Color(0.45, 0.35, 0.3), {"wall": "log"}, Vector2(14, 16), 2)
	shop.call(47, 0, Vector2(8, 8), 3, "", Color(0.35, 0.4, 0.5), {"wall": "clap"}, Vector2(14, 16), 3)
	# --- a lakeside cabin
	shop.call(-100, -30, Vector2(8, 7), 2, "", Color(0.4, 0.45, 0.35), {"wall": "log"}, Vector2(14, 14), 2)
	# --- the farm in the north east
	var barn := _at(t, 106, -66, h)
	Kit.building(root, barn, Vector2(14, 10), 0.0, "", Color(0.45, 0.18, 0.14), {"h": 4.6, "tint": Color(0.5, 0.2, 0.15), "chimney": false, "wall": "barn", "door": 3.6})
	_prop(root, "silo", _at(t, 120, -66, h), 0.0, Vector3(0, 9.0, 0), Vector3(3.2, 9.0, 3.2))
	var mill := _prop(root, "windmill", _at(t, 92, -76, h), 0.0, Vector3(6.0, 10.0, 3.9), Vector3(3.6, 5.0, 3.0))
	if mill != null:
		HouseKit.spin_blades(mill)
	Kit.fence_rect(root, _at(t, 108, -62, h), Vector2(52, 36), 1, 5.0)
	for i in 4:
		Kit.crate(root, _at(t, 96 + i * 1.1, -50, h), 0.9, 0.2 * i)
	# ground that vegetation and other scatter must keep off
	for r in [Vector4(108, -62, 52, 36), Vector4(55, -52, 26, 28), Vector4(-128, -66, 68, 68), Vector4(-74, 0, 14, 14), Vector4(0, 0, 38, 24), Vector4(-6, -42, 9, 4), Vector4(-14, -43, 7, 7), Vector4(0, 80, 14, 14)]:
		var cp := _at(t, r.x, r.y, h)
		fps.append(Rect2(cp.x - r.z * 0.5, cp.z - r.w * 0.5, r.z, r.w))
	# --- plaza: paving, well, lamps, benches
	var plaza := _at(t, 0, 0, h)
	# the square: a low stone kerb round trodden snow, the same packed snow as the roads (note 31: it was a flat plain white sheet)
	var kerb := Kit.box(root, plaza + Vector3(0, 0.06, 0), Vector3(36, 0.12, 22), Color(0.58, 0.58, 0.6), false)
	var paved := Kit.box(root, plaza + Vector3(0, 0.14, 0), Vector3(34.4, 0.05, 20.4), Color(0.88, 0.9, 0.95), false)
	var road_m := Kit._tex_mat("res://assets/textures/T_road_pixel.png", Color(0.95, 0.93, 0.92), 0.12)
	road_m.uv1_world_triplanar = true
	var kerb_m := Kit._tex_mat("res://assets/textures/T_stone_pixel.png", Color(0.72, 0.7, 0.68), 0.3)
	kerb_m.uv1_world_triplanar = true
	for spec: Array in [[kerb, kerb_m], [paved, road_m]]:
		for mi in (spec[0] as Node).find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = spec[1]
	_prop(root, "well", plaza, 0.0, Vector3(2.5, 2.7, 2.0), Vector3(1.9, 1.0, 1.9))
	for sx in [-16.0, 16.0]:
		for sz in [-9.0, 9.0]:
			Kit.lamp_post(root, plaza + Vector3(sx, 0.1, sz), sx > 0.0 and sz < 0.0)
	Kit.model(root, "res://assets/veil/Street_Props/SP_Bench_Wood.glb", plaza + Vector3(-7, 0.1, 8.5), PI)
	Kit.model(root, "res://assets/veil/Street_Props/SP_Bench_Wood.glb", plaza + Vector3(7, 0.1, -8.5), 0.0)
	Kit.model(root, "res://assets/veil/Street_Props/SP_TrashBin_Public.glb", plaza + Vector3(12, 0.1, 8.5), 0.0)
	# --- the sawmill yard: stacked logs, a chopping block, barrels
	var sy := _at(t, 56, -52, h)
	_prop(root, "log_pile", sy + Vector3(0, 0, -3), PI * 0.5, Vector3(5.6, 2.2, 3.4), Vector3(5.2, 1.8, 3.0))
	_prop(root, "log_pile", sy + Vector3(0, 0, 3), PI * 0.5, Vector3(5.6, 2.0, 3.2), Vector3(5.2, 1.7, 2.8))
	_prop(root, "log_pile", _at(t, 30, -62, h), 0.0, Vector3(6.0, 2.2, 3.4), Vector3(5.6, 1.8, 3.0))
	Kit.fence_rect(root, _at(t, 55, -52, h), Vector2(26, 28), 1, 6.0)
	for i in 3:
		Kit.barrel(root, _at(t, 42 + i * 0.8, -45, h))
	parent.call("decor_piece", root, "tree:stump", _at(t, 62, -45, h), 0.5, 1.1)          ## the same stump a felled tree leaves
	# --- diner: parked pickup, log pile, a bin, barrels
	Kit.pickup(root, _at(t, -14, -43, h), PI * 0.5, Color(0.55, 0.2, 0.15))
	_prop(root, "log_pile", _at(t, -47, -52, h), PI * 0.5, Vector3(2.8, 1.3, 2.4), Vector3(2.6, 1.1, 2.2))
	Kit.barrel(root, _at(t, -22, -45, h))
	Kit.model(root, "res://assets/veil/Street_Props/SP_TrashBin_Public.glb", _at(t, -40, -45, h), 0.3)
	# --- garage: another truck by the pumps
	Kit.pickup(root, _at(t, -72, 6, h), 0.0, Color(0.2, 0.3, 0.45))
	Kit.car(root, "sedan", _at(t, -62, 26, h), PI * 0.5, Color(0.5, 0.16, 0.18))
	Kit.car(root, "wagon", _at(t, 22, 26, h), -PI * 0.5, Color(0.3, 0.4, 0.5))
	Kit.barrel(root, _at(t, -93, 7, h), Color(0.2, 0.2, 0.24))
	Kit.barrel(root, _at(t, -93, -7, h), Color(0.5, 0.15, 0.12))
	_scatter_houses(root, parent, t, h, fps)
	# --- street trash and old things
	Kit.trash_bag(root, _at(t, -54, 44, h))
	Kit.trash_bag(root, _at(t, -53, 44.8, h))
	Kit.bicycle(root, _at(t, 20, 44, h), 0.6)
	_prop(root, "barrel_crate", _at(t, 12, 44, h), 0.3, Vector3(1.5, 1.3, 1.3), Vector3(1.4, 1.0, 1.2))
	Kit.barrel(root, _at(t, 34, 44, h))
		# --- lamp posts along the loop and at the entry
	for p in [Vector2(-40, -31), Vector2(40, -31), Vector2(-40, 31), Vector2(40, 31)]:
		Kit.lamp_post(root, _at(t, p.x, p.y, h), false)
	# --- sign at the entry road (comes in from the north)
	var sp := _at(t, -6, -42, h)
	Kit.box(root, sp + Vector3(-2.2, 1.3, 0), Vector3(0.2, 2.6, 0.2), Color(0.35, 0.24, 0.15), false)
	Kit.box(root, sp + Vector3(2.2, 1.3, 0), Vector3(0.2, 2.6, 0.2), Color(0.35, 0.24, 0.15), false)
	Kit.box(root, sp + Vector3(0, 2.1, 0), Vector3(5.0, 1.0, 0.15), Color(0.3, 0.2, 0.12), false)
	var lbl := Node3D.new()
	lbl.position = sp + Vector3(0, 2.1, -0.12)
	lbl.rotation.y = PI
	root.add_child(lbl)
	Kit.sign_text(lbl, "PINECREST", Vector3.ZERO, 80)
	# --- frozen lake with a dock, a rowboat and rocks
	## the water and shelf ice are Waterways now: the lake is a real basin, 3 m deep in the middle (note 26)
	for i in 18:
		var a := TAU * i / 18.0
		var rp := _at(t, -128 + cos(a) * 31.0, -66 + sin(a) * 31.0, h)
		Kit.model(root, "res://assets/world/WLD_QD_field_stone.glb", rp, a * 3.0, 1.5 + 0.8 * float(i % 3))
	var dock := _at(t, -100, -66, h)
	Kit.box(root, dock + Vector3(-5, 0.35, 0), Vector3(11, 0.15, 2.2), Color.WHITE, true, false)
	_prop(root, "dock", dock + Vector3(-5.2, 0.0, 0.0), 0.0, Vector3(11.5, 1.5, 3.2))
	# invisible rails round the dock, so nobody jumps off it into the lake
	for side: float in [-1.0, 1.0]:
		Kit.box(root, dock + Vector3(-5.0, 1.4, side * 1.25), Vector3(11.0, 2.4, 0.15), Color.WHITE, true, false)
	Kit.box(root, dock + Vector3(-10.6, 1.4, 0.0), Vector3(0.15, 2.4, 2.7), Color.WHITE, true, false)
	var boat := Kit.box(root, _at(t, -97, -79, h) + Vector3(0, 0.3, 0), Vector3(3.4, 0.5, 1.3), Color(0.5, 0.33, 0.2), false)      ## pulled up on the shore for the winter
	boat.rotation.y = 0.4
	Kit.snow_pile(root, _at(t, -97, -79, h) + Vector3(0, 0.4, 0), 1.0, 0.25)
	# (the bridge on the south road over the river is built with the river: WaterDressing._bridge)
	_kit_props(root, t, h, fps)
	# --- piles of snow against walls and street corners
	for p in [Vector2(-30, -45), Vector2(-44, 44), Vector2(8, 44), Vector2(46, 45), Vector2(-52, 4), Vector2(52, -4), Vector2(26, -45), Vector2(60, -45)]:
		Kit.snow_pile(root, _at(t, p.x, p.y, h), 1.4, 0.7)

## Homes round the town, made in Blender: the farmhouse, the cottage and the A-frame in turn, each turned to face the nearest road, on open ground clear of the shops, the plaza
## and the roads (found by looking over a grid of spots).
static func _scatter_houses(root: Node3D, game: Node3D, t: Vector2, h: Callable, fps: Array) -> void:
	var kinds := ["farmhouse", "cottage", "aframe", "cottage", "farmhouse", "aframe", "cottage", "farmhouse"]
	var sidings := [Color(0.82, 0.74, 0.58), Color(0.62, 0.28, 0.24), Color(0.5, 0.58, 0.66), Color(0.58, 0.66, 0.52), Color(0.8, 0.64, 0.3), Color(0.86, 0.84, 0.8), Color(0.45, 0.5, 0.58), Color(0.7, 0.45, 0.3)]
	var placed: Array[Vector2] = []
	var half: Vector2 = game.TOWN_HALF
	for v in range(-int(half.y) + 12, int(half.y) - 11, 20):
		for u in range(-int(half.x) + 12, int(half.x) - 11, 24):
			if placed.size() >= kinds.size():
				return
			var p: Vector3 = _at(t, float(u), float(v), h)
			var p2 := Vector2(p.x, p.z)
			var ok := true
			for fp: Rect2 in fps:
				if fp.grow(9.0).has_point(p2):
					ok = false
					break
			if not ok or Rect2(t.x - 20.0, t.y - 13.0, 40.0, 26.0).grow(10.0).has_point(p2):
				continue
			var rd: float = game.road_distance(p2)
			if rd < 11.0 or rd > 45.0:
				continue
			var near := false
			for q in placed:
				if q.distance_to(p2) < 28.0:
					near = true
					break
			if near:
				continue
			var nearest: Vector2 = game.road_nearest(p2)
			var dir := nearest - p2
			var yaw := atan2(-dir.x, -dir.y)
			var i := placed.size()
			if Kit.house(root, String(kinds[i]), p, yaw, sidings[i]) != null:
				placed.append(p2)
				root.set_meta("houses", placed.duplicate())
				fps.append(Rect2(p.x - 7.0, p.z - 7.0, 14.0, 14.0))

## A Meshy kit piece with an optional invisible collision box (hit = its size) so it can be walked into but not through.
static func _prop(root: Node3D, name: String, pos: Vector3, yaw: float, size: Vector3, hit: Vector3 = Vector3.ZERO) -> Node3D:
	var placed := HouseKit.place(root, name, pos, yaw, size)
	if hit != Vector3.ZERO:
		var b := Kit.box(root, pos + Vector3(0, hit.y * 0.5, 0), hit, Color.WHITE, true, false)
		b.rotation.y = yaw
	return placed

## The kit's props, spread over the town and the farm: mailboxes and signposts at the roads, picnic tables, hay, wood piles, barrels and crates, the garage with its tyres and drums.
static func _kit_props(root: Node3D, t: Vector2, h: Callable, fps: Array) -> void:
	# the garage building by the old filling station
	_prop(root, "garage_wall", _at(t, -86, 20, h), PI * 0.5, Vector3(7.0, 4.4, 6.6), Vector3(7.0, 4.4, 6.6))
	fps.append(Rect2(t.x - 90.0, t.y + 14.0, 9.0, 12.0))
	_prop(root, "tyres_drums", _at(t, -90, 11, h), 0.4, Vector3(1.9, 1.0, 1.4), Vector3(1.5, 1.0, 1.2))
	_prop(root, "tyres_drums", _at(t, -80, 27, h), PI, Vector3(1.9, 1.0, 1.4), Vector3(1.5, 1.0, 1.2))
	# the sawmill yard
	_prop(root, "plank_stack", _at(t, 38, -44, h), 0.0, Vector3(3.4, 0.95, 1.2), Vector3(3.4, 0.95, 1.2))
	_prop(root, "plank_stack", _at(t, 66, -60, h), PI * 0.5, Vector3(3.4, 0.95, 1.2), Vector3(1.2, 0.95, 3.4))
	_prop(root, "barrel_crate", _at(t, 46, -45, h), 0.5, Vector3(1.5, 1.3, 1.3), Vector3(1.4, 1.0, 1.2))
	# signposts at the road corners, mailboxes at the homes
	for p in [Vector3(-58, 40, 0.0), Vector3(58, -40, PI)]:
		_prop(root, "signpost", _at(t, p.x, p.y, h), p.z, Vector3(0, 2.6, 0), Vector3(0.4, 2.0, 0.4))
	for p in [Vector3(-56, 8, 0.0), Vector3(56, -8, PI), Vector3(-96, -24, 0.0), Vector3(20, 42, 0.0), Vector3(-30, 44, PI)]:
		_prop(root, "mailbox", _at(t, p.x, p.y, h), p.z, Vector3(0.7, 1.3, 0.4))
	# picnic tables and wood piles
	for p in [Vector3(9, -4, 0.3), Vector3(-112, -56, 1.0), Vector3(-44, 16, 0.0)]:
		_prop(root, "picnic", _at(t, p.x, p.y, h), p.z, Vector3(2.4, 1.1, 1.8), Vector3(2.2, 0.9, 1.6))
	for p in [Vector3(-51, -9, 0.0), Vector3(-104, -24, 1.57), Vector3(53, 9, 3.14), Vector3(100, -72, 0.0)]:
		_prop(root, "woodpile", _at(t, p.x, p.y, h), p.z, Vector3(2.4, 1.5, 1.1), Vector3(2.2, 1.3, 1.0))
	# the farm: hay bales and an outhouse
	for p in [Vector3(98, -56, 0.2), Vector3(112, -50, 1.2), Vector3(125, -58, 0.0)]:
		_prop(root, "hay", _at(t, p.x, p.y, h), p.z, Vector3(2.0, 1.2, 1.4), Vector3(1.9, 1.1, 1.3))
	_prop(root, "outhouse", _at(t, 124, -48, h), PI, Vector3(0, 2.4, 0), Vector3(1.5, 2.3, 1.3))
	_prop(root, "outhouse", _at(t, -106, -36, h), 0.0, Vector3(0, 2.4, 0), Vector3(1.5, 2.3, 1.3))
	_prop(root, "barrel_crate", _at(t, -22, -46, h), 2.0, Vector3(1.5, 1.3, 1.3), Vector3(1.4, 1.0, 1.2))
	_prop(root, "barrel_crate", _at(t, 100, -47, h), 0.3, Vector3(1.5, 1.3, 1.3), Vector3(1.4, 1.0, 1.2))
