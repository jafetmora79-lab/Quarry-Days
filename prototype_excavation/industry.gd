class_name Industry
extends Node3D
## Phase 5A: receiving hoppers, conveyors and a rock crusher. Material moves as numbers (m3 per material); the visible stones on a
## belt are a few pooled boxes per belt, one per parcel, never bodies. Belts only ever pull from what is behind them and push into
## what is in front, one parcel at a time, so a volume is always in exactly one place and nothing is made or lost (the crusher
## turns stone into RATIO times as much aggregate, which is the one deliberate change).

signal said(text: String)

# ---- tuning (all configurable at run time)
var belt_speed := 1.2           ## m/s
var throughput := 0.35          ## m3/s one belt can carry
var receiver_capacity := 12.0   ## m3
var crusher_input_capacity := 6.0
var crusher_output_capacity := 8.0
var reject_capacity := 2.0
var crush_rate := 0.30          ## m3 of stone per second
var crush_batch := 0.6          ## m3 taken in at a time
var crush_ratio := 0.95         ## m3 of aggregate per m3 of stone
var stone := [Geology.BEDROCK]  ## what the crusher takes; everything else goes to its reject bin

const SPACING := 0.6            ## m between parcels on a belt
const PIECE := 2.13             ## length of the belt model
const BELT_TOP := 0.32          ## height of its top surface above the model's base
const MIN_LEN := 1.5
const MAX_LEN := 40.0
const MAX_SLOPE := 0.7          ## rise over run
const BELT_H := 0.45            ## default height of a free belt end above the ground
const SNAP := 2.2               ## the crosshair this close (plan view) to a port takes the belt end to it
const MODELS := {"receiver": "res://assets/equipment/EQP_QD_hopper.glb", "crusher": "res://assets/equipment/EQP_QD_crusher.glb"}
const SIZES := {"receiver": Vector3(1.6, 1.25, 1.6), "crusher": Vector3(1.9, 1.85, 2.0)}
const NAMES := ["Receiving hopper", "Rock crusher", "Conveyor", "Remove", "Left corner", "Right corner"]
const TRAY_CAP := 0.5           ## m3 a belt takes at the point where material is tipped on, before it rides away

class Machine extends RefCounted:
	var id := 0
	var kind := ""
	var pos := Vector3.ZERO
	var yaw := 0.0
	var store: MaterialStore          ## the hopper's contents, or the crusher's input
	var out: MaterialStore            ## crusher: aggregate waiting to leave
	var rejects: MaterialStore        ## crusher: what it would not take
	var batch := 0.0                  ## crusher: stone being crushed right now (m3)
	var progress := 0.0
	var node: Node3D
	var label: Label3D
	var piles: Array = []
	var spin := 0.0
	var working := false

class Belt extends RefCounted:
	var id := 0
	var a := Vector3.ZERO             ## where material comes on (belt top)
	var b := Vector3.ZERO
	var length := 0.0
	var dir := Vector3.FORWARD
	var packets: Array = []           ## [distance along the belt, amounts]; the one nearest the end is first
	var src_machine: Machine
	var src_belts: Array = []
	var dst_kind := ""                ## "crusher", "cash", "belt" or ""
	var dst_machine: Machine
	var dst_belt: Belt
	var node: Node3D
	var multi: MultiMeshInstance3D
	var mats: Array = []
	var rr := 0
	var moving := false
	var scroll := 0.0
	var kind := "straight"            ## "straight", or "left" / "right": a 90-degree corner
	var fwd := Vector3.FORWARD        ## corner: the way it is entered
	var pts: Array = []               ## the path material follows
	var cum: Array = []
	var tray: MaterialStore           ## material tipped straight onto the belt, waiting for a gap at tray_d
	var tray_d := 0.5

var eco: Economy
var main: Node
var cash_in := Vector3.ZERO         ## where a belt delivers into the cash hopper
var machines: Array[Machine] = []
var belts: Array[Belt] = []
var next_id := 1
var pending: Dictionary = {}       ## a saved layout waiting for the ground to be there to stand on
var build_on := false
var tool := 2
var yaw := 0.0
var lift := 0.0
var start_point := Vector3.INF
var _start_machine: Machine
var _status := ""
var _valid := false
var _ghost: MeshInstance3D
var _ghost2: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _belt_scene: PackedScene
var _tmp := MaterialStore.new(1.0e9)
var _scroll_axis := 1
var _scroll_sign := 1.0
var _label_clock := 0.0
var _box := BoxMesh.new()
var _post_mat := StandardMaterial3D.new()
var _stone_mat := StandardMaterial3D.new()

func _ready() -> void:
	_belt_scene = load("res://assets/equipment/EQP_QD_belt.glb")
	_box.size = Vector3.ONE * 0.24
	_stone_mat.vertex_color_use_as_albedo = true
	_stone_mat.roughness = 1.0
	_post_mat.albedo_color = Color(0.32, 0.34, 0.36)
	_post_mat.metallic = 0.5
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost = MeshInstance3D.new()
	_ghost.material_override = _ghost_mat
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.top_level = true
	_ghost.mesh = BoxMesh.new()
	add_child(_ghost)
	_ghost2 = MeshInstance3D.new()
	_ghost2.material_override = _ghost_mat
	_ghost2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost2.top_level = true
	var s := SphereMesh.new()
	s.radius = 0.35
	s.height = 0.7
	_ghost2.mesh = s
	add_child(_ghost2)
	_ghost.hide()
	_ghost2.hide()
	_find_scroll()

## Which way the belt picture has to move, read from the model's own texture coordinates.
func _find_scroll() -> void:
	var piece := _belt_scene.instantiate()
	for mi: MeshInstance3D in piece.find_children("Body_Belt*", "MeshInstance3D", true, false):
		var arr := (mi.mesh as ArrayMesh).surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		if v.is_empty() or uv.is_empty():
			continue
		var lo := 0
		var hi := 0
		for i in v.size():
			if v[i].z < v[lo].z:
				lo = i
			if v[i].z > v[hi].z:
				hi = i
		var d := uv[hi] - uv[lo]
		_scroll_axis = 0 if absf(d.x) > absf(d.y) else 1
		_scroll_sign = signf(d.x if _scroll_axis == 0 else d.y)
		if _scroll_sign == 0.0:
			_scroll_sign = 1.0
		break
	piece.free()

# ------------------------------------------------------------------ the world

var _mats := {}

## The models name every part "<Part>_<Material>"; the paints come from the project's shared materials, as in the original game.
func _material_for(name: String) -> Material:
	if _mats.has(name):
		return _mats[name]
	var m: Material = null
	match name:
		"Lamp":
			var l := StandardMaterial3D.new()
			l.albedo_color = Color(1.0, 0.86, 0.55)
			l.emission_enabled = true
			l.emission = Color(1.0, 0.86, 0.55)
			m = l
		"Bright":
			m = load("res://assets/materials/M_QD_MetalBrushed.tres")
		"Rubber":
			var r := StandardMaterial3D.new()
			r.albedo_color = Color(0.1, 0.1, 0.11)
			r.roughness = 0.9
			m = r
		_:
			var path := "res://assets/materials/M_QD_%s.tres" % name
			if ResourceLoader.exists(path):
				m = load(path)
	_mats[name] = m
	return m

func _dress(root: Node) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var mat := _material_for(String(mi.name).get_slice("_", String(mi.name).get_slice_count("_") - 1))
		if mat != null:
			mi.material_override = mat

func ground_y(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 60.0, z), Vector3(x, -40.0, z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"].y if hit else NAN

func receivers() -> Array:
	return machines.filter(func(m: Machine) -> bool: return m.kind == "receiver")

func belt_by_id(i: int) -> Belt:
	for bt in belts:
		if bt.id == i:
			return bt
	return null

func machine_by_id(i: int) -> Machine:
	for m in machines:
		if m.id == i:
			return m
	return null

func _xf(m: Machine) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, m.yaw), m.pos)

## Where a belt takes material from this machine.
func out_port(m: Machine) -> Vector3:
	return _xf(m) * (Vector3(0, 0.62, -1.25) if m.kind == "receiver" else Vector3(0, 0.55, -1.4))

## Where a belt puts material into this machine (the crusher's open top).
func in_port(m: Machine) -> Vector3:
	return _xf(m) * Vector3(0, 1.95, 0.0)

func _build_machine(m: Machine) -> void:
	var node := (load(MODELS[m.kind]) as PackedScene).instantiate() as Node3D
	node.position = m.pos
	node.rotation.y = m.yaw
	_dress(node)
	add_child(node)
	m.node = node
	var body := StaticBody3D.new()
	body.collision_layer = 8
	body.collision_mask = 0
	var sh := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = SIZES[m.kind]
	sh.shape = box
	sh.position = Vector3(0, box.size.y * 0.5, 0)
	body.add_child(sh)
	node.add_child(body)
	m.label = Label3D.new()
	m.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	m.label.font_size = 36
	m.label.pixel_size = 0.0045
	m.label.outline_size = 8
	m.label.position = Vector3(0, SIZES[m.kind].y + 0.55, 0)
	m.label.no_depth_test = true
	node.add_child(m.label)
	if m.kind == "receiver":
		var p := Pile.new(0.62, 0.3)
		p.position = Vector3(0, 1.0, 0)
		node.add_child(p)
		m.piles = [[p, m.store]]
	else:
		var pin := Pile.new(0.5, 0.2)
		pin.position = Vector3(0, 1.72, 0)
		node.add_child(pin)
		var pout := Pile.new(0.5, 0.25)
		pout.position = Vector3(0, 0.0, -1.72)
		node.add_child(pout)
		m.piles = [[pin, m.store], [pout, m.out]]
	_refresh_piles(m)
	_label(m)

func _refresh_piles(m: Machine) -> void:
	for pr: Array in m.piles:
		var p := pr[0] as Pile
		var s := pr[1] as MaterialStore
		p.show_mix(s)
		p.scale = Vector3.ONE * (0.5 + 0.6 * s.fraction())

func _label(m: Machine) -> void:
	if m.label == null:
		return
	if m.kind == "receiver":
		m.label.text = "Receiving hopper\n%.1f / %.0f m3" % [m.store.total(), m.store.capacity]
		m.label.modulate = Color(1.0, 0.7, 0.3) if m.store.space() < 0.01 else Color.WHITE
		return
	var state := "idle"
	var col := Color.WHITE
	if m.working:
		state = "crushing"
		col = Color(0.5, 1.0, 0.5)
	elif m.out.space() < crush_batch * crush_ratio and m.store.total() > 0.0:
		state = "OUTPUT FULL"
		col = Color(1.0, 0.6, 0.2)
	if m.rejects.space() < 0.01:
		state = "REJECT BIN FULL"
		col = Color(1.0, 0.4, 0.3)
	m.label.text = "Rock crusher: %s\nstone %.1f / %.0f   aggregate %.1f / %.0f\nrejects %.1f / %.0f" % [state, m.store.total(), m.store.capacity, m.out.total(), m.out.capacity, m.rejects.total(), m.rejects.capacity]
	m.label.modulate = col

func add_machine(kind: String, pos: Vector3, yaw_: float, id := -1) -> Machine:
	var m := Machine.new()
	m.id = next_id if id < 0 else id
	next_id = maxi(next_id, m.id + 1)
	m.kind = kind
	m.pos = pos
	m.yaw = yaw_
	if kind == "receiver":
		m.store = MaterialStore.new(receiver_capacity)
	else:
		m.store = MaterialStore.new(crusher_input_capacity)
		m.out = MaterialStore.new(crusher_output_capacity)
		m.rejects = MaterialStore.new(reject_capacity)
	machines.append(m)
	_build_machine(m)
	relink()
	return m

func add_belt(a: Vector3, b: Vector3) -> Belt:
	var bt := Belt.new()
	bt.id = next_id
	next_id += 1
	bt.a = a
	bt.b = b
	_set_path(bt)
	belts.append(bt)
	_build_belt(bt)
	relink()
	return bt

## A 90-degree corner: entered at `entry` going `fwd`, it turns right or left and leaves one metre to the side.
func add_corner(entry: Vector3, fwd: Vector3, right: bool) -> Belt:
	var bt := Belt.new()
	bt.id = next_id
	next_id += 1
	bt.kind = "right" if right else "left"
	bt.fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	bt.a = entry
	bt.b = entry + bt.fwd + _side(bt)
	_set_path(bt)
	belts.append(bt)
	_build_belt(bt)
	relink()
	return bt

func _side(bt: Belt) -> Vector3:
	return bt.fwd.cross(Vector3.UP) * (1.0 if bt.kind == "right" else -1.0)

func _set_path(bt: Belt) -> void:
	if bt.tray == null:
		bt.tray = MaterialStore.new(TRAY_CAP)
	if bt.kind == "straight":
		bt.pts = [bt.a, bt.b]
	else:
		var mid := bt.a + bt.fwd
		var p0 := mid - bt.fwd * 0.3
		var p2 := mid + _side(bt) * 0.3
		bt.pts = [bt.a, p0]
		for t: float in [0.25, 0.5, 0.75]:
			bt.pts.append(p0.lerp(mid, t).lerp(mid.lerp(p2, t), t))
		bt.pts.append(p2)
		bt.pts.append(bt.b)
	bt.cum = [0.0]
	for i in range(1, bt.pts.size()):
		bt.cum.append(float(bt.cum[i - 1]) + ((bt.pts[i] as Vector3) - (bt.pts[i - 1] as Vector3)).length())
	bt.length = bt.cum.back()
	bt.dir = ((bt.pts[1] as Vector3) - (bt.pts[0] as Vector3)).normalized()

func _seg(bt: Belt, d: float) -> int:
	var i := 0
	while i < bt.pts.size() - 2 and d > float(bt.cum[i + 1]):
		i += 1
	return i

## Where a parcel d metres along the belt is (the belt's top surface), and which way it is going.
func pos_at(bt: Belt, d: float) -> Vector3:
	if bt.kind == "straight":
		return bt.a + bt.dir * d
	var i := _seg(bt, d)
	var l := float(bt.cum[i + 1]) - float(bt.cum[i])
	return (bt.pts[i] as Vector3).lerp(bt.pts[i + 1], clampf((d - float(bt.cum[i])) / maxf(l, 1e-6), 0.0, 1.0))

func dir_at(bt: Belt, d: float) -> Vector3:
	if bt.kind == "straight":
		return bt.dir
	var i := _seg(bt, d)
	return ((bt.pts[i + 1] as Vector3) - (bt.pts[i] as Vector3)).normalized()

func end_dir(bt: Belt) -> Vector3:
	return dir_at(bt, bt.length - 0.01)

## Works out what every belt is joined to, from where the ends are.
func relink() -> void:
	for bt in belts:
		bt.src_machine = null
		bt.src_belts.clear()
		bt.dst_kind = ""
		bt.dst_machine = null
		bt.dst_belt = null
	for bt in belts:
		for m in machines:
			if _near(out_port(m), bt.a):
				bt.src_machine = m
				break
		var done := false
		for m in machines:
			if m.kind == "crusher" and _near(in_port(m), bt.b):
				bt.dst_kind = "crusher"
				bt.dst_machine = m
				done = true
				break
		if not done and _near(cash_in, bt.b):
			bt.dst_kind = "cash"
			done = true
		if not done:
			for o in belts:
				if o != bt and _near(o.a, bt.b):
					bt.dst_kind = "belt"
					bt.dst_belt = o
					o.src_belts.append(bt)
					break

func _near(p: Vector3, q: Vector3) -> bool:
	return p.distance_to(q) < 0.7

# ------------------------------------------------------------------ building the visible belt

func _build_belt(bt: Belt) -> void:
	var root := Node3D.new()
	add_child(root)
	bt.node = root
	if bt.kind == "straight":
		var n := maxi(1, roundi(bt.length / PIECE))
		var sc := bt.length / (n * PIECE)
		var basis := Basis.looking_at(bt.dir, Vector3.UP)
		var up := basis.y
		for i in n:
			var piece := _belt_scene.instantiate() as Node3D
			piece.transform = Transform3D(basis * Basis.from_scale(Vector3(1.0, 1.0, sc)), bt.a + bt.dir * ((i + 0.5) * PIECE * sc) - up * BELT_TOP)
			_dress(piece)
			root.add_child(piece)
			_own_belt_surface(bt, piece)
	else:
		var piece := (load("res://assets/equipment/EQP_QD_belt_%s.glb" % bt.kind) as PackedScene).instantiate() as Node3D
		piece.transform = Transform3D(Basis.looking_at(bt.fwd, Vector3.UP), bt.a + bt.fwd - Vector3.UP * BELT_TOP)
		_dress(piece)
		root.add_child(piece)
		_own_belt_surface(bt, piece)
	# trestles under the belt wherever it is clear of the ground
	var t := 0.8
	while t < bt.length - 0.3:
		var p := pos_at(bt, t)
		var tb := Basis.looking_at(dir_at(bt, t), Vector3.UP)
		var gy := ground_y(p.x, p.z)
		var h := p.y - BELT_TOP - (gy if not is_nan(gy) else p.y)
		if h > 0.12:
			for side in [-0.45, 0.45]:
				var post := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.12, h, 0.12)
				post.mesh = bm
				post.material_override = _post_mat
				post.position = Vector3(p.x, gy + h * 0.5, p.z) + tb.x * side
				root.add_child(post)
			var bar := MeshInstance3D.new()
			var bm2 := BoxMesh.new()
			bm2.size = Vector3(1.05, 0.1, 0.1)
			bar.mesh = bm2
			bar.material_override = _post_mat
			bar.transform = Transform3D(tb, p - Vector3.UP * (BELT_TOP + 0.05))
			root.add_child(bar)
		t += 3.0
	_collide(bt, root)
	# the parcels: one pooled box each
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _box
	mm.instance_count = int(MAX_LEN / SPACING) + 6
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _stone_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	bt.multi = mmi

func _draw_parcels(bt: Belt) -> void:
	var mm := bt.multi.multimesh
	var n := mini(bt.packets.size(), mm.instance_count - 1)
	for i in n:
		var pk: Array = bt.packets[i]
		_parcel(mm, i, pos_at(bt, float(pk[0])), dir_at(bt, float(pk[0])), pk[1])
	if bt.tray.total() > 0.005:
		_parcel(mm, n, pos_at(bt, bt.tray_d), dir_at(bt, bt.tray_d), bt.tray.amounts)
		n += 1
	mm.visible_instance_count = n

func _parcel(mm: MultiMesh, i: int, at: Vector3, dir: Vector3, amounts: PackedFloat64Array) -> void:
	var vol := 0.0
	var best := 0
	for k in amounts.size():
		vol += amounts[k]
		if amounts[k] > amounts[best]:
			best = k
	var s := clampf(pow(maxf(vol, 0.001) / 0.18, 1.0 / 3.0), 0.35, 1.3)
	mm.set_instance_transform(i, Transform3D(Basis.looking_at(dir, Vector3.UP) * Basis.from_scale(Vector3(s, s * 0.7, s)), at + Vector3.UP * (0.1 * s)))
	mm.set_instance_color(i, Economy.MATERIAL_COLORS[best])

## Each belt gets its own copy of the moving surface, so it can scroll by itself.
func _own_belt_surface(bt: Belt, piece: Node3D) -> void:
	for mi: MeshInstance3D in piece.find_children("Body_Belt*", "MeshInstance3D", true, false):
		var m0 := mi.get_active_material(0)
		if m0 is StandardMaterial3D:
			var m1 := m0.duplicate() as StandardMaterial3D
			mi.material_override = m1
			bt.mats.append(m1)

## Cheap solid boxes along the belt, so nobody walks through it. No mesh collision.
func _collide(bt: Belt, root: Node3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 8
	body.collision_mask = 0
	root.add_child(body)
	var drop := Vector3.UP * (BELT_TOP - 0.17)
	if bt.kind == "straight":
		body.transform = Transform3D(Basis.looking_at(bt.dir, Vector3.UP), (bt.a + bt.b) * 0.5 - drop)
		var sh := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.05, 0.34, bt.length)
		sh.shape = box
		body.add_child(sh)
	else:
		body.transform = Transform3D(Basis.looking_at(bt.fwd, Vector3.UP), bt.a + bt.fwd - drop)
		var sgn := 1.0 if bt.kind == "right" else -1.0
		for spec: Array in [[Vector3(1.0, 0.34, 1.5), Vector3(0, 0, 0.25)], [Vector3(1.0, 0.34, 1.0), Vector3(sgn * 0.5, 0, 0)]]:
			var sh := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = spec[0]
			sh.shape = box
			sh.position = spec[1]
			body.add_child(sh)

# ------------------------------------------------------------------ the flow

func chunk() -> float:
	return throughput * SPACING / belt_speed

func step(delta: float) -> void:
	if not pending.is_empty():
		var d := pending
		pending = {}
		from_dict(d)
	for m in machines:
		if m.kind == "crusher":
			_crush(m, delta)
	for bt in belts:
		_run_belt(bt, delta)
	_label_clock -= delta
	if _label_clock <= 0.0:
		_label_clock = 0.25
		for m in machines:
			_label(m)
			_refresh_piles(m)
	if build_on:
		_preview()

## The crusher takes a batch of stone, works on it for a while, then the aggregate appears in its output; it will not start a
## batch it has nowhere to put.
func _crush(m: Machine, delta: float) -> void:
	if m.working:
		m.progress += delta * crush_rate / maxf(m.batch, 0.001)
		if m.progress >= 1.0:
			m.out.amounts[Economy.AGGREGATE] += m.batch * crush_ratio
			m.batch = 0.0
			m.progress = 0.0
			m.working = false
	if not m.working:
		var have := 0.0
		for k: int in stone:
			have += m.store.amounts[k]
		var take := minf(have, crush_batch)
		if take > 1e-6 and m.out.space() >= take * crush_ratio - 1e-9:
			var left := take
			for k: int in stone:
				var n := minf(left, m.store.amounts[k])
				m.store.amounts[k] -= n
				left -= n
			m.batch = take
			m.progress = 0.0
			m.working = true
	if m.working and m.node:
		m.spin += delta * 7.0
		var fl := m.node.find_child("Flywheel_L", true, false) as Node3D
		var fr := m.node.find_child("Flywheel_R", true, false) as Node3D
		var jaw := m.node.find_child("Jaw", true, false) as Node3D
		if fl:
			fl.rotation.x = m.spin
		if fr:
			fr.rotation.x = m.spin
		if jaw:
			jaw.rotation.x = sin(m.spin * 0.8) * 0.05

func _take(from: MaterialStore, limit: float, only := -1) -> PackedFloat64Array:
	_tmp.clear()
	if only >= 0:
		var n := minf(minf(from.amounts[only], limit), 1.0e8)
		from.amounts[only] -= n
		_tmp._fit(only + 1)
		_tmp.amounts[only] = n
	else:
		from.move_to(_tmp, limit)
	_tmp._fit(6)
	return _tmp.amounts.duplicate()

func _offer_crusher(m: Machine, amounts: PackedFloat64Array) -> PackedFloat64Array:
	# stone to the input, the rest to the reject bin: each only as far as there is room, the remainder stays on the belt
	for k in amounts.size():
		if amounts[k] <= 0.0:
			continue
		var into: MaterialStore = m.store if stone.has(k) else m.rejects
		var n := minf(amounts[k], into.space())
		if n > 0.0:
			into._fit(k + 1)
			into.amounts[k] += n
			amounts[k] -= n
	return amounts

func _run_belt(bt: Belt, delta: float) -> void:
	var moved := false
	var limit := bt.length
	for pk: Array in bt.packets:
		var np := minf(float(pk[0]) + belt_speed * delta, limit)
		if np > float(pk[0]) + 1e-7:
			moved = true
		pk[0] = np
		limit = np - SPACING
	# in at the end
	if not bt.packets.is_empty() and float((bt.packets[0] as Array)[0]) >= bt.length - 1e-4:
		var pk: Array = bt.packets[0]
		var amounts: PackedFloat64Array = pk[1]
		match bt.dst_kind:
			"crusher":
				amounts = _offer_crusher(bt.dst_machine, amounts)
			"cash":
				var have := 0.0
				for v in amounts:
					have += v
				var n := minf(have, eco.hopper.space())
				if n > 0.0:
					_tmp.clear()
					_tmp._fit(amounts.size())
					for k in amounts.size():
						var part := amounts[k] * (n / have)
						_tmp.amounts[k] = part
						amounts[k] -= part
					eco.hopper.add(_tmp.amounts)
		pk[1] = amounts
		var left := 0.0
		for v in amounts:
			left += v
		if left < 1e-9:
			bt.packets.pop_front()
			moved = true
	# material tipped straight onto the belt joins it where it was tipped, as soon as there is a gap
	if _feed_tray(bt):
		moved = true
	# in at the start
	var room := bt.packets.is_empty() or float((bt.packets.back() as Array)[0]) >= SPACING
	if room:
		var got := _pull(bt)
		if got.size() > 0:
			bt.packets.push_back([0.0, got])
			moved = true
	bt.moving = moved
	if not bt.packets.is_empty() or bt.multi.multimesh.visible_instance_count > 0 or bt.tray.total() > 1e-6:
		_draw_parcels(bt)
	if moved and not bt.mats.is_empty():
		bt.scroll = fposmod(bt.scroll + belt_speed * delta * 0.5, 1000.0)
		for m1: StandardMaterial3D in bt.mats:
			if _scroll_axis == 0:
				m1.uv1_offset.x = bt.scroll * _scroll_sign
			else:
				m1.uv1_offset.y = bt.scroll * _scroll_sign

## ---- direct loading: tipping material onto a belt anywhere along it

## The spot of belt the ray from `from` along `dir` passes through, nearest first: {belt, d, along}, or {}.
func aim_belt(from: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var best := {}
	var bd := INF
	for bt in belts:
		var d := 0.3
		while d < bt.length - 0.1:
			var q := pos_at(bt, d) - from
			var along := q.dot(dir)
			if along > 0.0 and along < reach and along < bd and (q - dir * along).length() < 0.6:
				bd = along
				best = {"belt": bt, "d": d, "along": along}
			d += 0.3
	return best

## The belt within `r` (plan view) under a point such as an excavator's bucket lip: {belt, d}, or {}.
func belt_under(p: Vector3, r: float) -> Dictionary:
	var best := {}
	var bd := r
	for bt in belts:
		var d := 0.3
		while d < bt.length - 0.1:
			var q := pos_at(bt, d)
			var h := Vector2(q.x - p.x, q.z - p.z).length()
			if h < bd:
				bd = h
				best = {"belt": bt, "d": d}
			d += 0.3
	return best

## The belt's loading tray at distance d, or null while it is still taking a load somewhere else along the belt.
func tray_for(bt: Belt, d: float) -> MaterialStore:
	if bt.tray.total() > 0.02 and absf(bt.tray_d - d) > 0.9:
		return null
	if bt.tray.total() <= 0.02:
		bt.tray_d = clampf(d, 0.3, bt.length - 0.3)
	return bt.tray

func belt_of_tray(s: MaterialStore) -> Belt:
	for bt in belts:
		if bt.tray == s:
			return bt
	return null

func tray_mouth(s: MaterialStore) -> Vector3:
	var bt := belt_of_tray(s)
	return pos_at(bt, bt.tray_d) + Vector3(0, 0.3, 0) if bt else Vector3.INF

## Moves tipped material onto the belt as parcels, wherever there is a gap at the tip point. Returns true if it did.
func _feed_tray(bt: Belt) -> bool:
	if bt.tray.total() < 1e-9:
		return false
	var d := bt.tray_d
	var idx := 0
	while idx < bt.packets.size() and float((bt.packets[idx] as Array)[0]) > d:
		idx += 1
	if idx > 0 and float((bt.packets[idx - 1] as Array)[0]) - d < SPACING:
		return false
	if idx < bt.packets.size() and d - float((bt.packets[idx] as Array)[0]) < SPACING:
		return false
	var got := _take(bt.tray, chunk())
	if got.size() == 0:
		return false
	bt.packets.insert(idx, [d, got])
	return true

## Takes the next parcel from whatever feeds this belt, or an empty array.
func _pull(bt: Belt) -> PackedFloat64Array:
	var n := bt.src_belts.size() + (1 if bt.src_machine != null else 0)
	for i in n:
		var k := (bt.rr + i) % n
		var got := PackedFloat64Array()
		if k < bt.src_belts.size():
			var o: Belt = bt.src_belts[k]
			if not o.packets.is_empty() and float((o.packets[0] as Array)[0]) >= o.length - 1e-4:
				got = (o.packets.pop_front() as Array)[1]
		else:
			var m := bt.src_machine
			var from: MaterialStore = m.store if m.kind == "receiver" else m.out
			if from.total() > 1e-9:
				got = _take(from, chunk())
		if got.size() > 0:
			bt.rr = k + 1
			return got
	return PackedFloat64Array()

# ------------------------------------------------------------------ everything counted (for the tests)

func inventory() -> float:
	var t := 0.0
	for m in machines:
		t += m.store.total() + m.batch
		if m.kind == "crusher":
			t += m.out.total() + m.rejects.total()
	for bt in belts:
		t += bt.tray.total()
		for pk: Array in bt.packets:
			for v in (pk[1] as PackedFloat64Array):
				t += v
	return t

# ------------------------------------------------------------------ saving

func to_dict() -> Dictionary:
	if not pending.is_empty():
		return pending
	var ms: Array = []
	for m in machines:
		ms.append({"id": m.id, "kind": m.kind, "pos": [m.pos.x, m.pos.y, m.pos.z], "yaw": m.yaw, "store": Array(m.store.amounts),
			"out": Array(m.out.amounts) if m.out else [], "rej": Array(m.rejects.amounts) if m.rejects else [], "batch": m.batch, "progress": m.progress})
	var bs: Array = []
	for bt in belts:
		var pk: Array = []
		for p: Array in bt.packets:
			pk.append([p[0], Array(p[1])])
		bs.append({"a": [bt.a.x, bt.a.y, bt.a.z], "b": [bt.b.x, bt.b.y, bt.b.z], "kind": bt.kind, "fwd": [bt.fwd.x, bt.fwd.y, bt.fwd.z],
			"tray": Array(bt.tray.amounts), "tray_d": bt.tray_d, "packets": pk})
	return {"machines": ms, "belts": bs, "next_id": next_id}

func clear_all() -> void:
	for m in machines:
		m.node.queue_free()
	for bt in belts:
		bt.node.queue_free()
	machines.clear()
	belts.clear()

func from_dict(d: Dictionary) -> void:
	clear_all()
	for md: Dictionary in d.get("machines", []):
		var p: Array = md["pos"]
		var m := add_machine(md["kind"], Vector3(p[0], p[1], p[2]), md["yaw"], int(md["id"]))
		m.store.amounts = PackedFloat64Array(md["store"])
		m.store._fit(6)
		if m.kind == "crusher":
			m.out.amounts = PackedFloat64Array(md["out"])
			m.rejects.amounts = PackedFloat64Array(md["rej"])
			m.out._fit(6)
			m.rejects._fit(6)
			m.batch = float(md["batch"])
			m.working = m.batch > 1e-9
			m.progress = float(md["progress"])
		_refresh_piles(m)
		_label(m)
	for bd: Dictionary in d.get("belts", []):
		var a: Array = bd["a"]
		var b: Array = bd["b"]
		var bt: Belt
		if str(bd.get("kind", "straight")) != "straight":
			var f: Array = bd["fwd"]
			bt = add_corner(Vector3(a[0], a[1], a[2]), Vector3(f[0], f[1], f[2]), bd["kind"] == "right")
		else:
			bt = add_belt(Vector3(a[0], a[1], a[2]), Vector3(b[0], b[1], b[2]))
		if bd.has("tray"):
			bt.tray.amounts = PackedFloat64Array(bd["tray"])
			bt.tray._fit(6)
			bt.tray_d = float(bd["tray_d"])
		for pk: Array in bd["packets"]:
			var am := PackedFloat64Array(pk[1])
			am.resize(6)
			bt.packets.append([float(pk[0]), am])
	next_id = maxi(next_id, int(d.get("next_id", next_id)))
	relink()

# ------------------------------------------------------------------ building: the temporary interface

func hud_text() -> String:
	var t := "BUILD MODE   [I] leave\n[1] receiving hopper  [2] rock crusher  [3] conveyor  [4] remove  [5] left corner  [6] right corner      now: %s\n" % NAMES[tool]
	if tool == 2:
		t += "[LMB] set the start, then the end   [RMB] cancel   [wheel] raise or lower the end (%.2f m)   a belt joins whatever it ends at\n" % lift
	elif tool == 3:
		t += "[LMB] remove what you are pointing at (its load is sold)\n"
	elif tool >= 4:
		t += "[LMB] place   [R] turn (free corners)   [wheel] raise or lower   at an outlet or a belt end it joins by itself\n"
	else:
		t += "[LMB] place   [R] turn\n"
	return t + _status

func toggle(on: bool) -> void:
	build_on = on
	start_point = Vector3.INF
	_ghost.visible = false
	_ghost2.visible = false

func handle_input(e: InputEvent) -> bool:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
				tool = e.physical_keycode - KEY_1
				start_point = Vector3.INF
				return true
			KEY_R:
				yaw = wrapf(yaw + PI * 0.25, -PI, PI)
				return true
		return false
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				lift = minf(lift + 0.25, 14.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				lift = maxf(lift - 0.25, -BELT_H + 0.1)
			MOUSE_BUTTON_LEFT:
				click()
			MOUSE_BUTTON_RIGHT:
				start_point = Vector3.INF
		return true
	return false

func _aim() -> Variant:
	return main.ground_aim(60.0)

func _preview() -> void:
	var at: Variant = _aim()
	_ghost.visible = false
	_ghost2.visible = false
	if at == null:
		_status = "Point at the ground"
		return
	var p: Vector3 = at
	if tool <= 1:
		var kind := "receiver" if tool == 0 else "crusher"
		var res := _check_machine(kind, p)
		_valid = res["ok"]
		_status = "" if _valid else str(res["why"])
		var size: Vector3 = SIZES[kind]
		(_ghost.mesh as BoxMesh).size = size
		_ghost.global_transform = Transform3D(Basis(Vector3.UP, yaw), res["pos"] + Vector3(0, size.y * 0.5, 0))
		_ghost.visible = true
		_color(_valid)
	elif tool == 2:
		var s := _end_point(p, start_point == Vector3.INF)
		var ep: Vector3 = s["p"]
		_ghost2.global_position = ep
		_ghost2.visible = true
		if start_point == Vector3.INF:
			_valid = true
			_status = "Pick the start" + (": at a hopper or crusher outlet" if s["snapped"] else "")
		else:
			var why := belt_check(start_point, ep)
			_valid = why == ""
			_status = "Pick the end: %s" % ("fits" if _valid else why)
			var len := start_point.distance_to(ep)
			(_ghost.mesh as BoxMesh).size = Vector3(1.0, 0.12, maxf(len, 0.1))
			_ghost.global_transform = Transform3D(Basis.looking_at((ep - start_point).normalized() if len > 0.01 else Vector3.FORWARD, Vector3.UP), (start_point + ep) * 0.5)
			_ghost.visible = true
		_color(_valid)
	elif tool >= 4:
		var pl := _corner_plan(p)
		var f: Vector3 = pl["fwd"]
		var e: Vector3 = pl["entry"]
		var why := corner_check(e, f, tool == 5)
		_valid = why == ""
		_status = "Corner: %s%s" % ["fits" if _valid else why, " (joined on)" if pl["snapped"] else ""]
		(_ghost.mesh as BoxMesh).size = Vector3(1.0, 0.12, 1.5)
		_ghost.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), e + f * 0.75)
		_ghost.visible = true
		_ghost2.global_position = e + f + f.cross(Vector3.UP) * (1.0 if tool == 5 else -1.0)
		_ghost2.visible = true
		_color(_valid)
	else:
		var tgt := _remove_target(p)
		_status = "Pointing at: %s" % tgt["name"] if tgt["name"] != "" else "Nothing here"
		_ghost.visible = false

func _color(ok: bool) -> void:
	_ghost_mat.albedo_color = Color(0.2, 0.9, 0.3, 0.45) if ok else Color(0.95, 0.2, 0.2, 0.5)

## The endpoint for a belt: a port if the crosshair is near one, else the ground plus the chosen height.
func _end_point(p: Vector3, as_start: bool) -> Dictionary:
	var best := Vector3.INF
	var bd := SNAP
	var cands: Array = []
	if as_start:
		for m in machines:
			cands.append(out_port(m))
		for bt in belts:
			cands.append(bt.b)
	else:
		for m in machines:
			if m.kind == "crusher":
				cands.append(in_port(m))
		cands.append(cash_in)
		for bt in belts:
			cands.append(bt.a)
	for c: Vector3 in cands:
		var d := Vector2(c.x - p.x, c.z - p.z).length()
		if d < bd:
			bd = d
			best = c
	if best != Vector3.INF:
		return {"p": best, "snapped": true}
	return {"p": p + Vector3(0, BELT_H + lift, 0), "snapped": false}

## Where a corner would go: at an outlet or a belt end if the crosshair is near one (it takes that direction), else free.
func _corner_plan(p: Vector3) -> Dictionary:
	var bd := SNAP
	var entry := p + Vector3(0, BELT_H + lift, 0)
	var fwd: Vector3 = Basis(Vector3.UP, yaw) * Vector3(0, 0, -1)
	var snapped := false
	for m in machines:
		var c := out_port(m)
		var d := Vector2(c.x - p.x, c.z - p.z).length()
		if d < bd:
			bd = d
			entry = c
			fwd = _xf(m).basis * Vector3(0, 0, -1)
			snapped = true
	for bt in belts:
		var d := Vector2(bt.b.x - p.x, bt.b.z - p.z).length()
		if d < bd:
			bd = d
			entry = bt.b
			fwd = end_dir(bt)
			fwd.y = 0.0
			fwd = fwd.normalized()
			snapped = true
	return {"entry": entry, "fwd": fwd, "snapped": snapped}

func corner_check(entry: Vector3, fwd: Vector3, right: bool) -> String:
	var side := fwd.cross(Vector3.UP) * (1.0 if right else -1.0)
	for q: Vector3 in [entry, entry + fwd, entry + fwd + side]:
		var gy := ground_y(q.x, q.z)
		if is_nan(gy):
			return "no ground here"
		if gy > q.y - BELT_TOP - 0.1:
			return "the ground is in the way: raise it"
	return ""

func belt_check(a: Vector3, b: Vector3) -> String:
	var len := a.distance_to(b)
	if len < MIN_LEN:
		return "too short"
	if len > MAX_LEN:
		return "too long (%d m at most)" % int(MAX_LEN)
	var run := Vector2(b.x - a.x, b.z - a.z).length()
	if run < 0.4 or absf(b.y - a.y) / run > MAX_SLOPE:
		return "too steep"
	var t := 1.0
	while t < len - 1.0:
		var p := a.lerp(b, t / len)
		var gy := ground_y(p.x, p.z)
		if not is_nan(gy) and gy > p.y - BELT_TOP - 0.1:
			return "the ground is in the way: raise the belt"
		t += 1.0
	return ""

func _check_machine(kind: String, p: Vector3) -> Dictionary:
	var half: Vector3 = SIZES[kind] * 0.5
	var ys: Array = []
	for c in [Vector2(-half.x, -half.z), Vector2(half.x, -half.z), Vector2(-half.x, half.z), Vector2(half.x, half.z), Vector2.ZERO]:
		var w := Basis(Vector3.UP, yaw) * Vector3(c.x, 0, c.y)
		ys.append(ground_y(p.x + w.x, p.z + w.z))
	var lo := INF
	var hi := -INF
	var sum := 0.0
	for y: float in ys:
		if is_nan(y):
			return {"ok": false, "why": "no ground here", "pos": p}
		lo = minf(lo, y)
		hi = maxf(hi, y)
		sum += y
	var at := Vector3(p.x, sum / ys.size(), p.z)
	if hi - lo > 0.45:
		return {"ok": false, "why": "the ground is not level: dig and level it first", "pos": at}
	for m in machines:
		if Vector2(m.pos.x - p.x, m.pos.z - p.z).length() < 2.6:
			return {"ok": false, "why": "too close to another machine", "pos": at}
	if Vector2(cash_in.x - p.x, cash_in.z - p.z).length() < 3.0:
		return {"ok": false, "why": "too close to the Cash Hopper", "pos": at}
	return {"ok": true, "why": "", "pos": at}

func click() -> void:
	var at: Variant = _aim()
	if at == null:
		return
	var p: Vector3 = at
	if tool <= 1:
		var kind := "receiver" if tool == 0 else "crusher"
		var res := _check_machine(kind, p)
		if not res["ok"]:
			said.emit("Can't place it: %s" % res["why"])
			return
		add_machine(kind, res["pos"], yaw)
	elif tool == 2:
		if start_point == Vector3.INF:
			start_point = _end_point(p, true)["p"]
		else:
			var ep: Vector3 = _end_point(p, false)["p"]
			var why := belt_check(start_point, ep)
			if why != "":
				said.emit("Can't place the belt: %s" % why)
				return
			add_belt(start_point, ep)
			start_point = ep
	elif tool >= 4:
		var pl := _corner_plan(p)
		var why := corner_check(pl["entry"], pl["fwd"], tool == 5)
		if why != "":
			said.emit("Can't place the corner: %s" % why)
			return
		add_corner(pl["entry"], pl["fwd"], tool == 5)
	else:
		var tgt := _remove_target(p)
		if tgt["name"] != "":
			remove(tgt["obj"])
			said.emit("%s removed" % tgt["name"])

func _remove_target(p: Vector3) -> Dictionary:
	var best: Variant = null
	var name := ""
	var bd := 2.2
	for m in machines:
		var d := Vector2(m.pos.x - p.x, m.pos.z - p.z).length()
		if d < bd:
			bd = d
			best = m
			name = "Receiving hopper" if m.kind == "receiver" else "Rock crusher"
	for bt in belts:
		var d := INF
		for i in range(bt.pts.size() - 1):
			d = minf(d, _seg_dist(p, bt.pts[i], bt.pts[i + 1]))
		if d < minf(bd, 1.2):
			bd = d
			best = bt
			name = "Conveyor" if bt.kind == "straight" else "Conveyor corner"
	return {"obj": best, "name": name}

func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * t)

## Takes a machine or belt away; whatever it held is sold at the normal prices, so nothing just vanishes.
func remove(obj: Object) -> void:
	var held := MaterialStore.new(1.0e9)
	if obj is Machine:
		var m := obj as Machine
		held.add(m.store.amounts)
		if m.kind == "crusher":
			held.add(m.out.amounts)
			held.add(m.rejects.amounts)
			held.amounts[Geology.BEDROCK] += m.batch
		m.node.queue_free()
		machines.erase(m)
	elif obj is Belt:
		var bt := obj as Belt
		for pk: Array in bt.packets:
			held.add(pk[1])
		held.add(bt.tray.amounts)
		bt.node.queue_free()
		belts.erase(bt)
	for k in held.amounts.size():
		eco.money += held.amounts[k] * Economy.PRICES[k]
	eco.sold.add(held.amounts)
	relink()

## E at a crusher: its aggregate and rejects go to the Cash Hopper as far as there is room.
func flush(m: Machine) -> String:
	var n := m.out.move_to(eco.hopper)
	var r := m.rejects.move_to(eco.hopper)
	var moved := 0.0
	for v in n:
		moved += v
	for v in r:
		moved += v
	if moved <= 0.0:
		return "Nothing to empty" if m.out.total() + m.rejects.total() <= 0.0 else "The Cash Hopper is full"
	return "Emptied %.1f m3 into the Cash Hopper" % moved
