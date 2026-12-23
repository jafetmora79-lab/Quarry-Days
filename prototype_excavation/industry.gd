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
const PIECE := 2.0              ## length of one kit module, port to port
const BELT_TOP := 0.265         ## height of the belt surface above a kit module's base
const CURVE_R := 2.0            ## centreline radius of the kit curves
const KIT := "res://assets/conveyor_kit/"
const MIN_LEN := 1.5
const MAX_LEN := 40.0
const MAX_SLOPE := 0.7          ## rise over run
const BELT_H := 0.45            ## default height of a free belt end above the ground
const SNAP := 2.2               ## the crosshair this close (plan view) to a port takes the belt end to it
const MODELS := {"receiver": "res://assets/equipment/EQP_QD_hopper.glb", "crusher": "res://assets/equipment/EQP_QD_crusher.glb"}
const SIZES := {"receiver": Vector3(1.6, 1.25, 1.6), "crusher": Vector3(1.9, 1.85, 2.0)}
const NAMES := ["Receiving hopper", "Rock crusher", "Conveyor", "Remove", "Left corner", "Right corner", "Left 45 corner", "Right 45 corner", "Splitter", "Merger", "Ramp up", "Ramp down"]
const KNEE := 20.0              ## degrees of the kit ramp
const KNEE_R := 3.0
const TRUNK := 0.6              ## the straight part of a splitter or merger
var merge_left := true
const SIDE_RISE := 0.32         ## a belt that feeds another from the side arrives this much higher, to clear its rail
const SIDE_DROP := 0.66         ## and its head stops this far from the other belt's middle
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
	var dst_kind := ""                ## "crusher", "cash", "belt", "side" (part-way along another belt) or ""
	var dst_machine: Machine
	var dst_belt: Belt
	var node: Node3D
	var multi: MultiMeshInstance3D
	var mats: Array = []
	var rr := 0
	var moving := false
	var scroll := 0.0
	var kind := "straight"            ## "straight", "run" (a smooth path that curves to meet what it joins), "left" / "right" (an arc of `deg`), or a knee: "kup" "kup2" "kdn" "kdn2"
	var fwd := Vector3.FORWARD        ## corner: the way it is entered
	var pts: Array = []               ## the path material follows
	var cum: Array = []
	var tray: MaterialStore           ## material tipped straight onto the belt, waiting for a gap at tray_d
	var tray_d := 0.5
	var deg := 90                     ## arcs: how far it turns (90 or 45)
	var hidden := false               ## carries material but is drawn by another belt of its group (Y modules)
	var vis := ""                      ## a kit module this belt draws in place of its own shape (Y modules)
	var vis_at := Vector3.ZERO
	var vis_dir := Vector3.FORWARD
	var joint_end := true
	var rev := false                  ## drawn with a kit module run backwards (downhill knees), so the picture scrolls the other way
	var group := 0
	var dst_belts: Array = []         ## everything this belt feeds; a splitter's trunk has two
	var turn := 0
	var uvk := 2.0                    ## belt texture tiles per metre travelled
	var d0 := Vector3.ZERO            ## "run": the way it has to leave and arrive (ZERO: free); level: arrives level
	var d1 := Vector3.ZERO
	var level := false
	var tans: Array = []              ## travel direction at each of pts
	var look := ""                    ## what its two ends were last drawn joined to
	var dst_d := 0.0                  ## dst_kind "side": where along dst_belt its load lands
	var side_srcs: Array = []         ## the belts that feed this one from the side
	var waiting := false              ## feeding a side: a parcel is ready and there is no gap yet
	var side_turn := true             ## feeding a side: the next gap is this belt's (it takes turns with what is already on the belt)
	var fall := 0.8                   ## how steeply parcels are seen to fall over the last `drop` metres
	var drop := 0.0                   ## the last metres are a fall from the belt's head into a machine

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
var _ghost3: MeshInstance3D        ## the belt being planned, in its real shape
var _ghost_key := []
var start_dir := Vector3.ZERO      ## the way a belt from start_point has to leave
var _ghost_mat: StandardMaterial3D
var _tmp := MaterialStore.new(1.0e9)
var _scroll_axis := 0              ## kit belts: texture u runs along the flow, so the picture moves by a falling offset
var _scroll_sign := -1.0
var _kit := {}
var _label_clock := 0.0
var _box := BoxMesh.new()
var _post_mat := StandardMaterial3D.new()
var _stone_mat := StandardMaterial3D.new()

func _ready() -> void:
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
	_ghost3 = MeshInstance3D.new()
	_ghost3.material_override = _ghost_mat
	_ghost3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost3.top_level = true
	add_child(_ghost3)
	_ghost.hide()
	_ghost2.hide()
	_ghost3.hide()

func _kit_piece(name: String) -> Node3D:
	if not _kit.has(name):
		_kit[name] = load(KIT + name + ".glb")
	return (_kit[name] as PackedScene).instantiate() as Node3D

## A kit module's local +X is the flow; this turns it to run along `dir` (pitch included) with its In port at `at` on the belt surface.
func _kit_xf(dir: Vector3, at: Vector3, stretch := 1.0) -> Transform3D:
	var b := Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.UP, PI / 2.0)
	return Transform3D(b * Basis.from_scale(Vector3(stretch, 1.0, 1.0)), at - b.y * BELT_TOP)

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

## The way material leaves a machine.
func out_dir(m: Machine) -> Vector3:
	return Basis(Vector3.UP, m.yaw) * Vector3(0, 0, -1)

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

func add_belt(a: Vector3, b: Vector3, group := 0, vis := "", vis_at := Vector3.ZERO, vis_dir := Vector3.FORWARD, joint_end := true) -> Belt:
	var bt := Belt.new()
	bt.id = next_id
	next_id += 1
	bt.a = a
	bt.b = b
	bt.group = group
	bt.vis = vis
	bt.vis_at = vis_at
	bt.vis_dir = vis_dir
	bt.joint_end = joint_end
	_set_path(bt)
	belts.append(bt)
	relink()
	return bt

## A belt that leaves along d0, arrives along d1 (ZERO: free) and curves smoothly in between.
func add_run(a: Vector3, b: Vector3, d0 := Vector3.ZERO, d1 := Vector3.ZERO, level := false) -> Belt:
	var bt := Belt.new()
	bt.id = next_id
	next_id += 1
	bt.kind = "run"
	bt.a = a
	bt.b = b
	bt.d0 = d0
	bt.d1 = d1
	bt.level = level
	_set_path(bt)
	belts.append(bt)
	relink()
	return bt

## The best way to bring a belt from `a` into what is at `b`: {ok, why, pts, tans, d1, level}. A crusher is entered from the back,
## between the cheeks of its feed guard, unless that would mean a long way round.
func plan_run(a: Vector3, d0: Vector3, b: Vector3, d1 := Vector3.ZERO, crusher: Machine = null, level := false) -> Dictionary:
	var pl := {}
	if crusher != null:
		pl = BeltShape.plan(a, b, d0, out_dir(crusher))
		if pl["ok"] and pl["len"] < Vector2(b.x - a.x, b.z - a.z).length() * 1.5 + 1.5 and absf(pl["slope"]) <= MAX_SLOPE:
			pl["d1"] = out_dir(crusher)
			pl["level"] = true
			return pl
		level = true
	pl = BeltShape.plan(a, b, d0, d1, level)
	pl["d1"] = d1
	pl["level"] = level
	return pl

## The best way from a start to what _end_point found: a machine, a belt's start, a belt's side, or just a place.
func plan_to(a: Vector3, d0: Vector3, s: Dictionary) -> Dictionary:
	if s.get("side") == null:
		return plan_run(a, d0, s["p"], s["d"], s["m"], s["cash"])
	# square to the belt it joins, from the side it comes from; from the other side if that is the only way
	var o: Belt = s["side"]
	var along := dir_at(o, s["side_d"])
	var sq := along.cross(Vector3.UP).normalized()
	if sq.dot((s["p"] as Vector3) - a) < 0.0:
		sq = -sq
	var pl := plan_run(a, d0, s["p"], sq, null, true)
	return pl if pl["ok"] else plan_run(a, d0, s["p"], -sq, null, true)

## Gives a plain belt new directions at its ends. What it carries stays on it.
func _reshape(bt: Belt, d0: Vector3, d1: Vector3, level: bool) -> bool:
	if bt.group != 0 or (bt.kind != "straight" and bt.kind != "run") or not BeltShape.plan(bt.a, bt.b, d0, d1, level)["ok"]:
		return false
	bt.kind = "run"
	bt.d0 = d0
	bt.d1 = d1
	bt.level = level
	_set_path(bt)
	bt.look = ""
	return true

func start_dir_of(bt: Belt) -> Vector3:
	return dir_at(bt, 0.0)

## Layouts saved before belts could curve: every plain belt that met its neighbour at an angle is given a proper bend.
func _heal() -> void:
	for bt in belts:
		if bt.kind != "straight" or bt.group != 0:
			continue
		var d0 := Vector3.ZERO
		var d1 := Vector3.ZERO
		if bt.src_machine != null:
			d0 = out_dir(bt.src_machine)
		elif not bt.src_belts.is_empty():
			d0 = end_dir(bt.src_belts[0])
		if bt.dst_kind == "belt" and not (bt.dst_belt.kind == "straight" and bt.dst_belt.group == 0):
			d1 = start_dir_of(bt.dst_belt)
		var pl := plan_run(bt.a, d0, bt.b, d1, bt.dst_machine, bt.dst_kind == "cash")
		if pl["ok"]:
			_reshape(bt, d0, pl["d1"], pl["level"])
	relink()

## An arc of the kit (90 or 45 degrees, 2 m radius): entered at `entry` going `fwd`, it turns right or left.
func add_corner(entry: Vector3, fwd: Vector3, right: bool, deg := 90, hidden := false, group := 0, joint := true) -> Belt:
	return add_special("right" if right else "left", entry, fwd, deg, hidden, group, joint)

func add_special(kind: String, entry: Vector3, fwd: Vector3, deg := 90, hidden := false, group := 0, joint := true) -> Belt:
	var bt := Belt.new()
	bt.joint_end = joint
	bt.id = next_id
	next_id += 1
	bt.kind = kind
	bt.deg = deg
	bt.hidden = hidden
	bt.group = group
	bt.rev = kind == "kdn" or kind == "kdn2"
	bt.fwd = Vector3(fwd.x, 0.0, fwd.z).normalized()
	bt.a = entry
	_set_path(bt)
	belts.append(bt)
	relink()
	return bt

## Splitter: a short trunk that feeds a left and a right 45-degree branch. One kit module, three belts that carry the material.
func add_split(entry: Vector3, fwd: Vector3) -> Array:
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var gid := next_id
	var tr := add_belt(entry, entry + f * TRUNK, gid, "y_split", entry, f, false)
	var l := add_corner(tr.b, f, false, 45, true, gid)
	var r := add_corner(tr.b, f, true, 45, true, gid)
	return [tr, l, r]

## Merger: `entry` is the middle of its two inputs; the trunk leaves ahead.
func add_merge(entry: Vector3, fwd: Vector3) -> Array:
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var left := Vector3.UP.cross(f)
	var gid := next_id
	var k := CURVE_R * (1.0 - cos(PI / 4.0))
	var tb := entry + f * (CURVE_R * sin(PI / 4.0))
	var l := add_corner(entry + left * k, f.rotated(Vector3.UP, -PI / 4.0), false, 45, true, gid, false)
	var r := add_corner(entry - left * k, f.rotated(Vector3.UP, PI / 4.0), true, 45, true, gid, false)
	var tr := add_belt(tb, tb + f * TRUNK, gid, "y_merge", entry, f, true)
	return [tr, l, r]

## A ramp: knee up, 2 m of slope, knee back to level (or the mirror of it going down).
func add_ramp(entry: Vector3, fwd: Vector3, up: bool) -> Array:
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	var gid := next_id
	var k1 := add_special("kup" if up else "kdn", entry, f, int(KNEE), false, gid)
	var d := f * cos(deg_to_rad(KNEE)) + Vector3.UP * sin(deg_to_rad(KNEE)) * (1.0 if up else -1.0)
	var mid := add_belt(k1.b, k1.b + d * PIECE, gid)
	var k2 := add_special("kup2" if up else "kdn2", mid.b, f, int(KNEE), false, gid)
	return [k1, mid, k2]

func _side(bt: Belt) -> Vector3:
	return bt.fwd.cross(Vector3.UP) * (1.0 if bt.kind == "right" else -1.0)

func _set_path(bt: Belt) -> void:
	if bt.tray == null:
		bt.tray = MaterialStore.new(TRAY_CAP)
	bt.tans = []
	if bt.kind == "run":
		var pl := BeltShape.plan(bt.a, bt.b, bt.d0, bt.d1, bt.level)
		if pl["ok"]:
			bt.pts = pl["pts"]
			bt.tans = pl["tans"]
		else:
			bt.kind = "straight"
	if bt.kind == "run":
		pass
	elif bt.kind == "straight":
		bt.pts = [bt.a, bt.b]
		bt.tans = [(bt.b - bt.a).normalized(), (bt.b - bt.a).normalized()]
	elif bt.kind == "left" or bt.kind == "right":
		bt.pts = [bt.a]
		var n := roundi(bt.deg / 7.5)
		for k in range(1, n + 1):
			var th := deg_to_rad(bt.deg * float(k) / n)
			bt.pts.append(bt.a + (bt.fwd * sin(th) + _side(bt) * (1.0 - cos(th))) * CURVE_R)
		bt.b = bt.pts.back()
	else:
		# a knee: a quarter-ish arc in the vertical plane
		var sl := deg_to_rad(KNEE)
		var f := bt.fwd
		var t0 := f
		var n0 := Vector3.UP
		match bt.kind:
			"kup2":
				t0 = f * cos(sl) + Vector3.UP * sin(sl)
				n0 = f * sin(sl) - Vector3.UP * cos(sl)
			"kdn":
				n0 = -Vector3.UP
			"kdn2":
				t0 = f * cos(sl) - Vector3.UP * sin(sl)
				n0 = f * sin(sl) + Vector3.UP * cos(sl)
		bt.pts = [bt.a]
		for k in range(1, 7):
			var th := sl * k / 6.0
			bt.pts.append(bt.a + (t0 * sin(th) + n0 * (1.0 - cos(th))) * KNEE_R)
		bt.b = bt.pts.back()
	bt.cum = [0.0]
	for i in range(1, bt.pts.size()):
		bt.cum.append(float(bt.cum[i - 1]) + ((bt.pts[i] as Vector3) - (bt.pts[i - 1] as Vector3)).length())
	bt.length = bt.cum.back()
	bt.dir = ((bt.pts[1] as Vector3) - (bt.pts[0] as Vector3)).normalized()

func _seg(bt: Belt, d: float) -> int:
	return clampi(bt.cum.bsearch(d) - 1, 0, bt.pts.size() - 2)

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
	if bt.kind == "run":
		var l := float(bt.cum[i + 1]) - float(bt.cum[i])
		return (bt.tans[i] as Vector3).lerp(bt.tans[i + 1], clampf((d - float(bt.cum[i])) / maxf(l, 1e-6), 0.0, 1.0)).normalized()
	return ((bt.pts[i + 1] as Vector3) - (bt.pts[i] as Vector3)).normalized()

func end_dir(bt: Belt) -> Vector3:
	return bt.tans.back() if bt.kind == "run" else dir_at(bt, bt.length - 0.01)

## Works out what every belt is joined to, from where the ends are.
func relink() -> void:
	for bt in belts:
		bt.src_machine = null
		bt.src_belts.clear()
		bt.dst_kind = ""
		bt.dst_machine = null
		bt.dst_belt = null
		bt.dst_belts.clear()
		bt.side_srcs.clear()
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
			# the nearest belt start(s): a splitter's two branches start at the same spot, a belt just beyond a short trunk is not joined too
			var best := 1.0e9
			for o in belts:
				if o != bt and _near(o.a, bt.b):
					best = minf(best, o.a.distance_to(bt.b))
			for o in belts:
				if o != bt and _near(o.a, bt.b) and o.a.distance_to(bt.b) <= best + 0.05:
					bt.dst_kind = "belt"
					if bt.dst_belt == null:
						bt.dst_belt = o
					bt.dst_belts.append(o)
					o.src_belts.append(bt)
			if bt.dst_kind == "":
				_link_side(bt)
	for bt in belts:
		var look := "%s>%s" % ["m%d" % bt.src_machine.id if bt.src_machine != null else ("j" if not bt.src_belts.is_empty() else "f"),
			"%s%d" % [bt.dst_kind, bt.dst_machine.id if bt.dst_machine != null else (bt.dst_belt.id if bt.dst_kind == "side" else 0)]]
		if bt.node == null or look != bt.look:
			bt.look = look
			_build_belt(bt)

## A belt whose end hangs just above the middle of another one feeds it there.
func _link_side(bt: Belt) -> void:
	for o in belts:
		if o == bt or not _takes_side(o):
			continue
		var d := _nearest_d(o, bt.b)
		var q := bt.b - pos_at(o, d)
		if Vector2(q.x, q.z).length() < 0.25 and q.y > 0.15 and q.y < 0.6 and d > 0.6 and d < o.length - 0.6:
			bt.dst_kind = "side"
			bt.dst_belt = o
			bt.dst_d = d
			o.side_srcs.append(bt)
			return

func _takes_side(o: Belt) -> bool:
	return o.group == 0 and not o.hidden and o.length >= 1.6

## The distance along a belt that is nearest to p, seen from above.
func _nearest_d(bt: Belt, p: Vector3) -> float:
	var best := 0.0
	var bd := INF
	for i in bt.pts.size() - 1:
		var a := Vector2(bt.pts[i].x, bt.pts[i].z)
		var ab := Vector2(bt.pts[i + 1].x, bt.pts[i + 1].z) - a
		var t := clampf((Vector2(p.x, p.z) - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var d := (a + ab * t).distance_to(Vector2(p.x, p.z))
		if d < bd:
			bd = d
			best = lerpf(bt.cum[i], bt.cum[i + 1], t)
	return best

func _near(p: Vector3, q: Vector3) -> bool:
	return p.distance_to(q) < 0.7

# ------------------------------------------------------------------ building the visible belt

func _build_belt(bt: Belt) -> void:
	if bt.node != null:
		bt.node.queue_free()
	bt.mats.clear()
	bt.drop = 0.0
	var root := Node3D.new()
	add_child(root)
	bt.node = root
	if bt.vis != "":
		var vp := _kit_piece(bt.vis)
		vp.transform = _kit_xf(bt.vis_dir, bt.vis_at)
		root.add_child(vp)
		_own_belt_surface(bt, vp)
	elif bt.hidden:
		pass
	elif bt.kind == "straight" or bt.kind == "run":
		_sweep_belt(bt, root)
	elif bt.kind == "left" or bt.kind == "right":
		var piece := _kit_piece("curve%d%s" % [bt.deg, "_r" if bt.kind == "right" else ""])
		piece.transform = _kit_xf(bt.fwd, bt.a)
		root.add_child(piece)
		_own_belt_surface(bt, piece)
	else:
		# knees: the kit modules carry their own slope, so they sit on a level frame; the downhill ones are the uphill ones run backwards
		var sl := deg_to_rad(KNEE)
		var f := bt.fwd
		var piece := _kit_piece("knee_concave" if bt.kind == "kup" or bt.kind == "kdn2" else "knee_convex")
		var at := bt.a
		var nrm := Vector3.UP
		var face := f
		match bt.kind:
			"kup2":
				nrm = Vector3.UP * cos(sl) - f * sin(sl)
			"kdn":
				at = bt.b
				nrm = Vector3.UP * cos(sl) + f * sin(sl)
				face = -f
			"kdn2":
				at = bt.b
				face = -f
		var kb := Basis.looking_at(face, Vector3.UP) * Basis(Vector3.UP, PI / 2.0)
		piece.transform = Transform3D(kb, at - nrm * BELT_TOP)
		root.add_child(piece)
		_own_belt_surface(bt, piece)
	if bt.src_machine != null:
		_outlet(bt, root)
	# a bracket covers the seam where two belts meet in line
	var plain := bt.kind == "straight" or bt.kind == "run"
	if bt.joint_end and (not plain or (bt.dst_kind == "belt" and end_dir(bt).dot(start_dir_of(bt.dst_belt)) > 0.98)):
		_joint(root, end_dir(bt), bt.b)
	# adjustable kit supports under the belt wherever it is clear of the ground
	var t := 1.0
	while t < bt.length - bt.drop - 0.3:
		var p := pos_at(bt, t)
		var gy := ground_y(p.x, p.z)
		var h := p.y - BELT_TOP - (gy if not is_nan(gy) else p.y)
		if h > 0.12:
			var sup := _kit_piece("adjustable_support")
			var d := dir_at(bt, t)
			d.y = 0.0
			sup.transform = _kit_xf(d.normalized(), Vector3(p.x, p.y, p.z))
			(sup.find_child("Post", true, false) as Node3D).position.y = -0.12
			(sup.find_child("Post", true, false) as Node3D).scale.y = h - 0.16
			(sup.find_child("Foot", true, false) as Node3D).position.y = -h
			root.add_child(sup)
		t += PIECE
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

var _paint: Array = []             ## the kit's own materials: frame, slot, roller steel, belt

func _paints() -> Array:
	if _paint.is_empty():
		_paint = [null, null, null, null]
		var k := _kit_piece("straight")
		for mi: MeshInstance3D in k.find_children("*", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i)
				var at := ["Steel_Yellow", "Slot_Charcoal", "Metal_Grey", "Rubber_Belt"].find(m.resource_name)
				if at >= 0:
					_paint[at] = m
		k.free()
	return _paint

func _show_shape(bt: Belt, root: Node3D, shape: BeltShape) -> void:
	var fr := MeshInstance3D.new()
	fr.mesh = shape.frame_mesh(_paints())
	root.add_child(fr)
	var bm := shape.belt_mesh()
	if bm != null:
		var mi := MeshInstance3D.new()
		mi.name = "Belt"
		mi.mesh = bm
		var m := (_paints()[3] as StandardMaterial3D).duplicate() as StandardMaterial3D
		mi.material_override = m
		root.add_child(mi)
		bt.mats.append(m)

## A plain belt in one piece: flush where it meets another belt, a drum where it ends free, and at a crusher or the Cash Hopper a
## head that stops at the rim with a chute down into the mouth.
func _sweep_belt(bt: Belt, root: Node3D) -> void:
	var shape := BeltShape.new(bt.pts, bt.tans)
	bt.uvk = maxf(1.0, roundf(bt.length / BeltShape.TILE)) / bt.length
	var into := bt.dst_kind == "crusher" or bt.dst_kind == "cash"
	bt.fall = 0.8
	if bt.dst_kind == "side" and bt.length > SIDE_DROP + 0.8:
		into = true
		bt.drop = SIDE_DROP
		bt.fall = SIDE_RISE / SIDE_DROP
		var ed := end_dir(bt)
		var flat := Vector3(ed.x, 0.0, ed.z).normalized()
		shape.chute(bt.b - flat * (SIDE_DROP + 0.05) - Vector3.UP * 0.11, bt.b - flat * 0.28 - Vector3.UP * 0.21, 0.35, 0.16)
	elif into:
		var ed := end_dir(bt)
		bt.drop = 0.55 if bt.dst_machine != null and ed.dot(out_dir(bt.dst_machine)) > 0.9 else 0.72
		if bt.length < bt.drop + 0.8:
			bt.drop = 0.0
		else:
			var head: Vector3 = shape.at(bt.length - bt.drop - 0.06)[0]
			var flat := Vector3(ed.x, 0.0, ed.z).normalized()
			shape.chute(head - Vector3.UP * 0.12, bt.b - flat * 0.12 - Vector3.UP * 0.5, 0.35, 0.2)
	shape.conveyor(0.0, bt.length - bt.drop, bt.uvk, bt.src_machine == null and bt.src_belts.is_empty(), into or bt.dst_belt == null)
	_show_shape(bt, root, shape)

## The stretch under a machine's outlet, so material drops onto the belt and not beside it.
func _outlet(bt: Belt, root: Node3D) -> void:
	var m := bt.src_machine
	var d := out_dir(m)
	var shape := BeltShape.new([bt.a, bt.a + d * 0.01], [d, d])
	if m.kind == "receiver":
		shape.conveyor(-1.2, 0.0, bt.uvk, true, false)
	else:
		shape.conveyor(-0.34, 0.0, bt.uvk, true, false)
		var xf := _xf(m)
		shape.chute(xf * Vector3(0, 0.9, -0.58), xf * Vector3(0, 0.6, -1.32), 0.33, 0.17)
	_show_shape(bt, root, shape)

## One reusable joint bracket where two modules meet.
func _joint(root: Node3D, dir: Vector3, at: Vector3) -> void:
	var j := _kit_piece("joint_bracket")
	j.transform = _kit_xf(dir, at)
	root.add_child(j)

func _draw_parcels(bt: Belt) -> void:
	var mm := bt.multi.multimesh
	var n := mini(bt.packets.size(), mm.instance_count - 1)
	for i in n:
		var pk: Array = bt.packets[i]
		_parcel(mm, i, _shown(bt, float(pk[0])), dir_at(bt, float(pk[0])), pk[1])
	if bt.tray.total() > 0.005:
		_parcel(mm, n, pos_at(bt, bt.tray_d), dir_at(bt, bt.tray_d), bt.tray.amounts)
		n += 1
	mm.visible_instance_count = n

## Where a parcel is seen: on the belt, or on its way down the chute at the end.
func _shown(bt: Belt, d: float) -> Vector3:
	return pos_at(bt, d) - Vector3.UP * maxf(0.0, d - (bt.length - bt.drop)) * bt.fall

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
	for mi: MeshInstance3D in piece.find_children("Belt*", "MeshInstance3D", true, false):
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
		box.size = Vector3(1.0, 0.34, bt.length)
		sh.shape = box
		body.add_child(sh)
	else:
		for k in range(1, bt.pts.size()):
			var p0: Vector3 = bt.pts[k - 1]
			var p1: Vector3 = bt.pts[k]
			var sh := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(1.0, 0.34, p0.distance_to(p1) + 0.05)
			sh.shape = box
			sh.transform = Transform3D(Basis.looking_at((p1 - p0).normalized(), Vector3.UP), (p0 + p1) * 0.5 - drop)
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
	_scroll_belts(delta)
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
		for sd: Belt in bt.side_srcs:
			# a belt waiting at the side has its turn: what is behind the joint holds back until it is on
			if sd.waiting and sd.side_turn and float(pk[0]) <= sd.dst_d - SPACING + 1e-6:
				np = minf(np, sd.dst_d - SPACING)
			elif float(pk[0]) < sd.dst_d and np >= sd.dst_d:
				sd.side_turn = true
		if np > float(pk[0]) + 1e-7:
			moved = true
		pk[0] = np
		limit = np - SPACING
	# in at the end
	bt.waiting = false
	if not bt.packets.is_empty() and float((bt.packets[0] as Array)[0]) >= bt.length - 1e-4:
		var pk: Array = bt.packets[0]
		var amounts: PackedFloat64Array = pk[1]
		match bt.dst_kind:
			"crusher":
				amounts = _offer_crusher(bt.dst_machine, amounts)
			"side":
				var o := bt.dst_belt
				var at := _gap(o, bt.dst_d)
				bt.waiting = at < 0
				if at >= 0:
					o.packets.insert(at, [bt.dst_d, amounts])
					amounts = PackedFloat64Array()
					bt.side_turn = false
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
## The belt picture moves while the belt does; a Y module's one picture moves while any of its belts does.
func _scroll_belts(delta: float) -> void:
	for bt in belts:
		if bt.mats.is_empty():
			continue
		var mv := bt.moving
		if not mv and bt.group != 0:
			for o in belts:
				if o.group == bt.group and o.moving:
					mv = true
					break
		if not mv:
			continue
		bt.scroll = fposmod(bt.scroll + belt_speed * delta * bt.uvk, 1000.0)
		var sg := _scroll_sign * (-1.0 if bt.rev else 1.0)
		for m1: StandardMaterial3D in bt.mats:
			if _scroll_axis == 0:
				m1.uv1_offset.x = bt.scroll * sg
			else:
				m1.uv1_offset.y = bt.scroll * sg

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
	var idx := _gap(bt, d)
	if idx < 0:
		return false
	var got := _take(bt.tray, chunk())
	if got.size() == 0:
		return false
	bt.packets.insert(idx, [d, got])
	return true

## Where in the queue a parcel put on at distance d would go, or -1 if something is too close.
func _gap(bt: Belt, d: float) -> int:
	var idx := 0
	while idx < bt.packets.size() and float((bt.packets[idx] as Array)[0]) > d:
		idx += 1
	if idx > 0 and float((bt.packets[idx - 1] as Array)[0]) - d < SPACING - 1e-6:
		return -1
	if idx < bt.packets.size() and d - float((bt.packets[idx] as Array)[0]) < SPACING - 1e-6:
		return -1
	return idx

func _has_room(bt: Belt) -> bool:
	return bt.packets.is_empty() or float((bt.packets.back() as Array)[0]) >= SPACING

## A belt with two outputs (a splitter's trunk) hands parcels out in turn, and skips an output that has no room.
func _may_take(o: Belt, bt: Belt) -> bool:
	if o.dst_belts.size() <= 1:
		return true
	var want: Belt = o.dst_belts[o.turn % o.dst_belts.size()]
	return want == bt or not _has_room(want)

## Takes the next parcel from whatever feeds this belt, or an empty array.
func _pull(bt: Belt) -> PackedFloat64Array:
	var n := bt.src_belts.size() + (1 if bt.src_machine != null else 0)
	for i in n:
		var k := (bt.rr + i) % n
		var got := PackedFloat64Array()
		if k < bt.src_belts.size():
			var o: Belt = bt.src_belts[k]
			if not o.packets.is_empty() and float((o.packets[0] as Array)[0]) >= o.length - 1e-4 and _may_take(o, bt):
				got = (o.packets.pop_front() as Array)[1]
				if o.dst_belts.size() > 1:
					o.turn = (o.dst_belts.find(bt) + 1) % o.dst_belts.size()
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
		bs.append({"a": [bt.a.x, bt.a.y, bt.a.z], "b": [bt.b.x, bt.b.y, bt.b.z], "kind": bt.kind, "fwd": [bt.fwd.x, bt.fwd.y, bt.fwd.z], "deg": bt.deg, "hidden": bt.hidden, "group": bt.group, "vis": bt.vis,
			"vis_at": [bt.vis_at.x, bt.vis_at.y, bt.vis_at.z], "vis_dir": [bt.vis_dir.x, bt.vis_dir.y, bt.vis_dir.z], "joint": bt.joint_end,
			"d0": [bt.d0.x, bt.d0.y, bt.d0.z], "d1": [bt.d1.x, bt.d1.y, bt.d1.z], "level": bt.level,
			"tray": Array(bt.tray.amounts), "tray_d": bt.tray_d, "packets": pk})
	return {"machines": ms, "belts": bs, "next_id": next_id, "curves": true}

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
		var grp := int(bd.get("group", 0))
		if str(bd.get("kind", "straight")) == "run":
			var e0: Array = bd["d0"]
			var e1: Array = bd["d1"]
			bt = add_run(Vector3(a[0], a[1], a[2]), Vector3(b[0], b[1], b[2]), Vector3(e0[0], e0[1], e0[2]), Vector3(e1[0], e1[1], e1[2]), bool(bd["level"]))
		elif str(bd.get("kind", "straight")) != "straight":
			var f: Array = bd["fwd"]
			bt = add_special(str(bd["kind"]), Vector3(a[0], a[1], a[2]), Vector3(f[0], f[1], f[2]), int(bd.get("deg", 90)), bool(bd.get("hidden", false)), grp, bool(bd.get("joint", true)))
		else:
			var va: Array = bd.get("vis_at", [0, 0, 0])
			var vd: Array = bd.get("vis_dir", [0, 0, -1])
			bt = add_belt(Vector3(a[0], a[1], a[2]), Vector3(b[0], b[1], b[2]), grp, str(bd.get("vis", "")), Vector3(va[0], va[1], va[2]), Vector3(vd[0], vd[1], vd[2]), bool(bd.get("joint", true)))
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
	if not d.has("curves"):
		_heal()

# ------------------------------------------------------------------ building: the temporary interface

func hud_text() -> String:
	var t := "BUILD MODE   [I] leave\n[1] receiving hopper  [2] rock crusher  [3] conveyor  [4] remove  [5/6] corner L/R  [7/8] 45 corner L/R  [9] splitter  [0] merger  [-] ramp up  [+] ramp down      now: %s\n" % NAMES[tool]
	if tool == 2:
		t += "[LMB] set the start, then the end   [RMB] cancel   [wheel] raise or lower the end (%.2f m)   it curves by itself to join what it starts or ends at, also the side of a belt\n" % lift
	elif tool == 3:
		t += "[LMB] remove what you are pointing at (its load is sold)\n"
	elif tool >= 4:
		t += "[LMB] place   [R] turn (free pieces)   [wheel] raise or lower   at an outlet or a belt end it joins by itself" + ("   [T] merger input: %s\n" % ("left" if merge_left else "right") if tool == 9 else "\n")
	else:
		t += "[LMB] place   [R] turn\n"
	return t + _status

func toggle(on: bool) -> void:
	build_on = on
	start_point = Vector3.INF
	_ghost.visible = false
	_ghost2.visible = false
	_ghost3.visible = false

func handle_input(e: InputEvent) -> bool:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				tool = e.physical_keycode - KEY_1
				start_point = Vector3.INF
				return true
			KEY_0, KEY_MINUS, KEY_EQUAL:
				tool = 9 if e.physical_keycode == KEY_0 else (10 if e.physical_keycode == KEY_MINUS else 11)
				start_point = Vector3.INF
				return true
			KEY_T:
				merge_left = not merge_left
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
	_ghost3.visible = false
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
			var pl := plan_to(start_point, start_dir, s)
			var why := run_check(start_point, ep, pl)
			_valid = why == ""
			_status = "Pick the end: %s%s" % ["fits" if _valid else why, ", joins this belt from the side" if _valid and s.get("side") != null else ""]
			if pl["ok"]:
				_show_plan(pl["pts"], pl["tans"])
			else:
				var len := start_point.distance_to(ep)
				(_ghost.mesh as BoxMesh).size = Vector3(1.0, 0.12, maxf(len, 0.1))
				_ghost.global_transform = Transform3D(Basis.looking_at((ep - start_point).normalized() if len > 0.01 else Vector3.FORWARD, Vector3.UP), (start_point + ep) * 0.5)
				_ghost.visible = true
		_color(_valid)
	elif tool >= 4:
		var pl := _module_plan(p)
		var f: Vector3 = pl["fwd"]
		var e: Vector3 = pl["entry"]
		var mp: Array = pl["pts"]
		var why := _check_pts(mp)
		_valid = why == ""
		_status = "%s: %s%s" % [NAMES[tool], "fits" if _valid else why, " (joined on)" if pl["snapped"] else ""]
		if tool <= 7:
			var arc := BeltShape.arc(e, f, (90.0 if tool <= 5 else 45.0) * (1.0 if tool == 5 or tool == 7 else -1.0), CURVE_R)
			_show_plan(arc[0], arc[1])
		else:
			(_ghost.mesh as BoxMesh).size = Vector3(1.0, 0.12, 1.5)
			_ghost.global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), e + f * 0.75)
			_ghost.visible = true
		_ghost2.global_position = mp.back()
		_ghost2.visible = true
		_color(_valid)
	else:
		var tgt := _remove_target(p)
		_status = "Pointing at: %s" % tgt["name"] if tgt["name"] != "" else "Nothing here"
		_ghost.visible = false

## The planned belt as a see-through ribbon in its real shape.
func _show_plan(pts: Array, tans: Array) -> void:
	_ghost3.visible = true
	_ghost3.global_transform = Transform3D.IDENTITY
	if _ghost_key == pts:
		return
	_ghost_key = pts
	var shape := BeltShape.new(pts, tans)
	shape.sweep(BeltShape.FRAME, BeltShape.rect(-0.5, 0.5, -0.12, 0.1), 0.0, shape.length())
	_ghost3.mesh = shape.frame_mesh([_ghost_mat, null, null])

func _color(ok: bool) -> void:
	_ghost_mat.albedo_color = Color(0.2, 0.9, 0.3, 0.45) if ok else Color(0.95, 0.2, 0.2, 0.5)

## The endpoint for a belt: a port if the crosshair is near one, else the ground plus the chosen height.
func _end_point(p: Vector3, as_start: bool) -> Dictionary:
	# d: the way a belt has to leave from there (a start) or arrive (an end); m: the crusher it feeds; cash: it feeds the Cash Hopper
	var best := {"p": p + Vector3(0, BELT_H + lift, 0), "snapped": false, "d": Vector3.ZERO, "m": null, "cash": false}
	var bd := SNAP
	var cands: Array = []
	if as_start:
		for m in machines:
			cands.append({"p": out_port(m), "d": out_dir(m)})
		for bt in belts:
			cands.append({"p": bt.b, "d": end_dir(bt)})
	else:
		for m in machines:
			if m.kind == "crusher":
				cands.append({"p": in_port(m), "m": m})
		cands.append({"p": cash_in, "cash": true})
		for bt in belts:
			cands.append({"p": bt.a, "d": start_dir_of(bt)})
	for c: Dictionary in cands:
		var q: Vector3 = c["p"]
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d < bd:
			bd = d
			best = {"p": q, "snapped": true, "d": c.get("d", Vector3.ZERO), "m": c.get("m"), "cash": c.has("cash")}
	if not as_start and (best["m"] == null and not best["cash"] or bd > 1.0):
		var sd := _side_point(p)
		if not sd.is_empty():
			return sd
	return best

## A spot part-way along a belt the crosshair is on (or whose foot it is at), for another belt to feed: an _end_point, or {}.
func _side_point(p: Vector3) -> Dictionary:
	var o: Belt = null
	var d := 0.0
	var cam: Camera3D = main.player.cam
	var hit := aim_belt(cam.global_position, -cam.global_basis.z, cam.global_position.distance_to(p) + 0.5)
	if not hit.is_empty():
		o = hit["belt"]
		d = hit["d"]
	else:
		var bd := 0.8
		for bt in belts:
			var n := _nearest_d(bt, p)
			var q := pos_at(bt, n) - p
			if Vector2(q.x, q.z).length() < bd:
				bd = Vector2(q.x, q.z).length()
				o = bt
				d = n
	# not the belt this one starts from, and near a belt's start the start itself is meant
	if o == null or not _takes_side(o) or d < 1.0 or o.b.distance_to(start_point) < 0.01:
		return {}
	d = minf(d, o.length - maxf(o.drop, 0.1) - 0.65)
	if d < 0.65:
		return {}
	return {"p": pos_at(o, d) + Vector3.UP * SIDE_RISE, "snapped": true, "d": Vector3.ZERO, "m": null, "cash": false, "side": o, "side_d": d}

## Where a corner would go: at an outlet or a belt end if the crosshair is near one (it takes that direction), else free.
func _corner_plan(p: Vector3) -> Dictionary:
	var bd := SNAP
	var entry := p + Vector3(0, BELT_H + lift, 0)
	var fwd: Vector3 = Basis(Vector3.UP, yaw) * Vector3(0, 0, -1)
	var snapped := false
	var from: Belt = null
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
			from = bt
	return {"entry": entry, "fwd": fwd, "snapped": snapped, "belt": from}

## Where the chosen kit module would go, and the spots that have to clear the ground.
func _module_plan(p: Vector3) -> Dictionary:
	var pl := _corner_plan(p)
	var e: Vector3 = pl["entry"]
	var f: Vector3 = pl["fwd"]
	var k := CURVE_R * (1.0 - cos(PI / 4.0))
	var r45 := CURVE_R * sin(PI / 4.0)
	if tool == 9 and pl["snapped"]:
		# the merger's input takes the end of the belt that is there
		f = f.rotated(Vector3.UP, PI / 4.0 if merge_left else -PI / 4.0)
		var lf := Vector3.UP.cross(f)
		e = e - lf * k if merge_left else e + lf * k
	var lt := Vector3.UP.cross(f)
	var pts: Array = [e]
	match tool:
		4, 5:
			pts = [e, e + f * CURVE_R, e + (f + f.cross(Vector3.UP) * (1.0 if tool == 5 else -1.0)) * CURVE_R]
		6, 7:
			pts = [e, e + f * r45 + f.cross(Vector3.UP) * (1.0 if tool == 7 else -1.0) * k]
		8:
			var tb := e + f * TRUNK
			pts = [e, tb, tb + f * r45 + lt * k, tb + f * r45 - lt * k]
		9:
			pts = [e - lt * k, e + lt * k, e + f * (r45 + TRUNK)]
		10, 11:
			var s := 1.0 if tool == 10 else -1.0
			pts = [e, e + f * 1.03 + Vector3.UP * 0.18 * s, e + f * 2.9 + Vector3.UP * 0.86 * s, e + f * 3.93 + Vector3.UP * 1.046 * s]
	pl["entry"] = e
	pl["fwd"] = f
	pl["pts"] = pts
	return pl

func _check_pts(pts: Array) -> String:
	for q: Vector3 in pts:
		var gy := ground_y(q.x, q.z)
		if is_nan(gy):
			return "no ground here"
		if gy > q.y - BELT_TOP - 0.1:
			return "the ground is in the way: raise it"
	return ""

func corner_check(entry: Vector3, fwd: Vector3, right: bool) -> String:
	var side := fwd.cross(Vector3.UP) * (1.0 if right else -1.0)
	for q: Vector3 in [entry, entry + fwd * CURVE_R, entry + (fwd + side) * CURVE_R]:
		var gy := ground_y(q.x, q.z)
		if is_nan(gy):
			return "no ground here"
		if gy > q.y - BELT_TOP - 0.1:
			return "the ground is in the way: raise it"
	return ""

## Why a planned belt cannot stand, or "".
func run_check(a: Vector3, b: Vector3, pl: Dictionary) -> String:
	if a.distance_to(b) < MIN_LEN:
		return "too short"
	if not pl["ok"]:
		return pl["why"]
	if absf(pl["slope"]) > MAX_SLOPE:
		return "too steep"
	var shape := BeltShape.new(pl["pts"], pl["tans"])
	if shape.length() > MAX_LEN:
		return "too long (%d m at most)" % int(MAX_LEN)
	var t := 1.0
	while t < shape.length() - 1.0:
		var p: Vector3 = shape.at(t)[0]
		var gy := ground_y(p.x, p.z)
		if not is_nan(gy) and gy > p.y - BELT_TOP - 0.1:
			return "the ground is in the way: raise the belt"
		t += 1.0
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
			var s := _end_point(p, true)
			start_point = s["p"]
			start_dir = s["d"]
		else:
			var s := _end_point(p, false)
			var ep: Vector3 = s["p"]
			var pl := plan_to(start_point, start_dir, s)
			var why := run_check(start_point, ep, pl)
			if why != "":
				said.emit("Can't place the belt: %s" % why)
				return
			var bt := add_run(start_point, ep, start_dir, pl["d1"], pl["level"])
			start_point = ep
			start_dir = end_dir(bt)
	elif tool >= 4:
		var pl := _module_plan(p)
		var why := _check_pts(pl["pts"])
		if why != "":
			said.emit("Can't place it: %s" % why)
			return
		var e: Vector3 = pl["entry"]
		var f: Vector3 = pl["fwd"]
		# the modules begin level: a belt that arrives on a slope is eased level first
		var from: Belt = pl["belt"]
		if from != null and absf(end_dir(from).y) > 0.02:
			var ed := end_dir(from)
			_reshape(from, from.d0, Vector3(ed.x, 0.0, ed.z).normalized(), true)
		match tool:
			4, 5:
				add_corner(e, f, tool == 5)
			6, 7:
				add_corner(e, f, tool == 7, 45)
			8:
				add_split(e, f)
			9:
				add_merge(e, f)
			10, 11:
				add_ramp(e, f, tool == 10)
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
		if bt.group != 0:
			for o in belts.duplicate():
				if o.group == bt.group:
					for pk: Array in o.packets:
						held.add(pk[1])
					held.add(o.tray.amounts)
					o.node.queue_free()
					belts.erase(o)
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
