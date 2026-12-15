class_name Planner
extends Node3D
## Surveying: excavation boundaries, platform levels and ramps, marked with stakes and drawn over the ground. Planning never
## touches the terrain. A platform or ramp is also a FLOOR: with assist on, no tool takes anything from below it.

enum { BOUNDARY, PLATFORM, RAMP }
const MODES := ["Boundary", "Platform", "Ramp"]
const STEP := 0.5             ## metres between preview samples
const LIMIT := 24.0           ## longest platform side or ramp (a boundary may cross the whole site)
const ON_GRADE := 0.15
const BELOW := 0.3            ## ground this far under a ramp means it would need filling (ramps are cut-only)

var plans: Array = []         ## {type, a: Vector3, b: Vector3, width: float}
var pending: Variant = null   ## the first stake, waiting for the second
var mode := PLATFORM
var assist := true
var road_width := 3.0         ## for future vehicles
var max_grade := 0.25
var tripod_at: Variant = null

var _draw := {}               ## plan index -> Node3D (lines and stakes)
var _status := {}             ## plan index -> check()
var _turn := 0
var _wait := 0.0
var _line_mat: StandardMaterial3D
var _stakes: Array = []
var _level_mesh: MeshInstance3D
var _pending_stake: Node3D
var tripod: Node3D
var sight: MeshInstance3D

func _ready() -> void:
	_line_mat = StandardMaterial3D.new()
	_line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_mat.vertex_color_use_as_albedo = true
	_line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line_mat.no_depth_test = true      # the planned surface is under the ground until it has been dug
	for n in ["stake_plain", "stake_orange", "stake_teal"]:
		_stakes.append(load("res://equipment/%s.glb" % n))
	tripod = (load("res://equipment/survey_level.glb") as PackedScene).instantiate()
	add_child(tripod)
	sight = _mesh()
	_level_mesh = _mesh()
	place_tripod(tripod_at if tripod_at != null else Vector3(-4.0, 0.0, Site.start().z - 1.5))

func _mesh() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = ImmediateMesh.new()
	m.material_override = _line_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m

## The top of the ground at (x, z), or NAN where nothing is loaded.
func ground_at(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 4.0, z), Vector3(x, Site.dig_floor() - 3.0, z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"].y if hit else NAN

# ---------------------------------------------------------------- shapes

## The planned height of `plan` at (x, z), or NAN outside it (boundaries have no height).
func height(plan: Dictionary, x: float, z: float) -> float:
	var a: Vector3 = plan["a"]
	var b: Vector3 = plan["b"]
	match int(plan["type"]):
		PLATFORM:
			if x < minf(a.x, b.x) or x > maxf(a.x, b.x) or z < minf(a.z, b.z) or z > maxf(a.z, b.z):
				return NAN
			return a.y
		RAMP:
			var flat := Vector2(b.x - a.x, b.z - a.z)
			var length := flat.length()
			if length < 0.5:
				return NAN
			var dir := flat / length
			var off := Vector2(x - a.x, z - a.z)
			var along := off.dot(dir)
			if along < -0.3 or along > length + 0.3 or absf(off.cross(dir)) > float(plan["width"]) * 0.5:
				return NAN
			return lerpf(a.y, b.y, clampf(along / length, 0.0, 1.0))
	return NAN

## The floor for digging at (x, z): the deepest planned surface there, or NAN.
func floor_at(x: float, z: float) -> float:
	var best := NAN
	for p: Dictionary in plans:
		if int(p["type"]) == RAMP and grade(p) > max_grade + 0.001:
			continue
		var h := height(p, x, z)
		if not is_nan(h) and (is_nan(best) or h < best):
			best = h
	return best

func grade(plan: Dictionary) -> float:
	var a: Vector3 = plan["a"]
	var b: Vector3 = plan["b"]
	return absf(b.y - a.y) / maxf(Vector2(b.x - a.x, b.z - a.z).length(), 0.01)

## Sample points over the plan's footprint: rows of Vector2.
func _grid(plan: Dictionary) -> Array:
	var a: Vector3 = plan["a"]
	var b: Vector3 = plan["b"]
	var origin := Vector2(minf(a.x, b.x), minf(a.z, b.z))
	var u := Vector2(absf(b.x - a.x), 0.0)
	var v := Vector2(0.0, absf(b.z - a.z))
	if int(plan["type"]) == RAMP:
		var flat := Vector2(b.x - a.x, b.z - a.z)
		var side := flat.normalized().orthogonal() * float(plan["width"]) * 0.48
		origin = Vector2(a.x, a.z) - side
		u = flat
		v = side * 2.0
	var nu := maxi(1, ceili(u.length() / STEP))
	var nv := maxi(1, ceili(v.length() / STEP))
	var rows: Array = []
	for j in nv + 1:
		var row := PackedVector2Array()
		for i in nu + 1:
			row.append(origin + u * (float(i) / nu) + v * (float(j) / nv))
		rows.append(row)
	return rows

## Where the plan stands: {valid, reason, cut (m3 left), done (share on grade), grade, length, rows}
func check(plan: Dictionary) -> Dictionary:
	var type := int(plan["type"])
	var res := {"valid": true, "reason": "", "cut": 0.0, "done": 0.0, "grade": grade(plan) if type == RAMP else 0.0,
		"length": Vector2(plan["b"].x - plan["a"].x, plan["b"].z - plan["a"].z).length(), "rows": []}
	var count := 0
	var good := 0
	var low := 0
	var high := 0.0
	var grid := _grid(plan)
	var total := grid.size()
	for row: PackedVector2Array in grid:
		var out: Array = []
		var j: int = res["rows"].size()
		for k in row.size():
			var q := row[k]
			# a boundary is only drawn round its edge, so only the edge is read
			var inner := type == BOUNDARY and j > 0 and j < total - 1 and k > 0 and k < row.size() - 1
			var g := NAN if inner else ground_at(q.x, q.y)
			var h: float = g if type == BOUNDARY else height(plan, q.x, q.y)
			if is_nan(h):
				h = plan["a"].y
			out.append([Vector3(q.x, h, q.y), g])
			if is_nan(g) or type == BOUNDARY:
				continue
			count += 1
			high += maxf(0.0, g - h)
			if absf(g - h) <= ON_GRADE:
				good += 1
			if g < h - BELOW:
				low += 1
		res["rows"].append(out)
	if count > 0:
		res["cut"] = high / count * _area(plan)
		res["done"] = float(good) / count
	if type == RAMP:
		if res["grade"] > max_grade + 0.001:
			res["valid"] = false
			res["reason"] = "too steep (limit %d%%)" % roundi(max_grade * 100.0)
		elif low > maxi(2, count / 25):
			res["valid"] = false
			res["reason"] = "needs filling: ramps are cut only"
	return res

func _area(plan: Dictionary) -> float:
	var a: Vector3 = plan["a"]
	var b: Vector3 = plan["b"]
	if int(plan["type"]) == RAMP:
		return Vector2(b.x - a.x, b.z - a.z).length() * float(plan["width"])
	return absf(b.x - a.x) * absf(b.z - a.z)

# ---------------------------------------------------------------- placing

## A stake driven at `at`. The second one makes a plan. Returns what to tell the player.
func place_stake(at: Vector3) -> String:
	at = at.snapped(Vector3(0.1, 0.1, 0.1))
	if pending == null:
		pending = at
		_pending_stake = _stake(mode, at)
		add_child(_pending_stake)
		return "%s: first stake at %.1f m. Click the other end." % [MODES[mode], at.y]
	var a: Vector3 = pending
	if Vector2(at.x - a.x, at.z - a.z).length() < 1.0:
		return "Too close to the first stake"
	var limit := 60.0 if mode == BOUNDARY else LIMIT
	if Vector2(at.x - a.x, at.z - a.z).length() > limit:
		return "Too far: at most %d m" % int(limit)
	plans.append({"type": mode, "a": a, "b": at, "width": road_width})
	cancel()
	refresh(plans.size() - 1)
	var s: Dictionary = _status[plans.size() - 1]
	if mode == RAMP:
		return "Ramp %.0f m, %d%%%s" % [s["length"], roundi(s["grade"] * 100.0), "" if s["valid"] else " - " + s["reason"]]
	return "%s marked" % MODES[mode]

func cancel() -> void:
	pending = null
	if _pending_stake:
		_pending_stake.queue_free()
		_pending_stake = null

## The plan the player is looking at (else the newest), or -1.
func focused(point: Variant) -> int:
	if point != null:
		for i in range(plans.size() - 1, -1, -1):
			var p: Dictionary = plans[i]
			var probe := p.duplicate()
			if int(p["type"]) == BOUNDARY:
				probe["type"] = PLATFORM
			if not is_nan(height(probe, point.x, point.z)):
				return i
	return plans.size() - 1

func remove(i: int) -> String:
	if pending != null:
		cancel()
		return "Stake pulled up"
	if i < 0:
		return "Nothing to remove"
	var kind: int = int(plans[i]["type"])
	plans.remove_at(i)
	_clear()
	return "%s plan removed" % MODES[kind]

## Raises or lowers a platform, or the far end of a ramp.
func adjust(i: int, dy: float) -> String:
	if i < 0 or int(plans[i]["type"]) == BOUNDARY:
		return ""
	var key := "a" if int(plans[i]["type"]) == PLATFORM else "b"
	var at: Vector3 = plans[i][key]
	at.y = clampf(snappedf(at.y + dy, 0.1), Site.dig_floor() + 0.5, 1.0)
	plans[i][key] = at
	refresh(i)
	return "%s now at %.2f m" % ["Platform" if key == "a" else "Ramp end", at.y]

func place_tripod(at: Vector3) -> void:
	tripod_at = at
	tripod.position = at

func status(i: int) -> Dictionary:
	if i >= 0 and i < plans.size() and not _status.has(i):
		refresh(i)
	return _status.get(i, {})

# ---------------------------------------------------------------- drawing

func _stake(kind: int, at: Vector3) -> Node3D:
	var s := (_stakes[kind] as PackedScene).instantiate() as Node3D
	s.position = at
	return s

func _clear() -> void:
	for n: Node in _draw.values():
		n.queue_free()
	_draw.clear()
	_status.clear()

## Redraws one plan against the ground as it is now.
func refresh(i: int) -> void:
	var plan: Dictionary = plans[i]
	var s := check(plan)
	_status[i] = s
	if not _draw.has(i):
		var holder := Node3D.new()
		add_child(holder)
		_draw[i] = holder
		var m := MeshInstance3D.new()
		m.mesh = ImmediateMesh.new()
		m.material_override = _line_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(m)
	var root: Node3D = _draw[i]
	for c in root.get_children().slice(1):
		c.queue_free()
	var im: ImmediateMesh = (root.get_child(0) as MeshInstance3D).mesh
	im.clear_surfaces()
	var rows: Array = s["rows"]
	var kind := int(plan["type"])
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for j in rows.size():
		for k in rows[j].size():
			var here: Array = rows[j][k]
			var edge_j: bool = j == 0 or j == rows.size() - 1
			var edge_k: bool = k == 0 or k == rows[j].size() - 1
			if k + 1 < rows[j].size() and (kind != BOUNDARY or edge_j):
				_segment(im, here, rows[j][k + 1], kind, s["valid"], edge_j)
			if j + 1 < rows.size() and (kind != BOUNDARY or edge_k):
				_segment(im, here, rows[j + 1][k], kind, s["valid"], edge_k)
	if kind == RAMP:      # the road centreline
		im.surface_set_color(Color.WHITE)
		im.surface_add_vertex(plan["a"] + Vector3.UP * 0.06)
		im.surface_set_color(Color.WHITE)
		im.surface_add_vertex(plan["b"] + Vector3.UP * 0.06)
	im.surface_end()
	# stakes at the corners, and along a ramp's edges every few metres
	var last: int = rows.size() - 1
	var width: int = rows[0].size() - 1
	var spots := [[0, 0], [0, width], [last, 0], [last, width]]
	if kind == RAMP:
		for k in range(6, width - 2, 6):
			spots.append([0, k])
			spots.append([last, k])
	for spot: Array in spots:
		var at: Vector3 = rows[spot[0]][spot[1]][0]
		var g: float = rows[spot[0]][spot[1]][1]
		if not is_nan(g):
			at.y = g
		root.add_child(_stake(kind, at))

func _segment(im: ImmediateMesh, a: Array, b: Array, kind: int, valid: bool, edge: bool) -> void:
	for end: Array in [a, b]:
		var at: Vector3 = end[0]
		var g: float = end[1]
		var c := Color(1.0, 0.95, 0.5)
		if kind != BOUNDARY:
			if not valid:
				c = Color(1.0, 0.15, 0.6)
			elif is_nan(g) or absf(g - at.y) <= ON_GRADE:
				c = Color(0.3, 1.0, 0.4)        # on grade
			elif g > at.y:
				c = Color(1.0, 0.55, 0.15)      # still to cut
			else:
				c = Color(0.35, 0.65, 1.0)      # already below
		c.a = 0.9 if edge else 0.35
		im.surface_set_color(c)
		im.surface_add_vertex(at + Vector3.UP * 0.05)

## The rake's guide: a thin outline at the height it works to.
func show_guide(corners: Array, colour: Color) -> void:
	var im: ImmediateMesh = _level_mesh.mesh
	im.clear_surfaces()
	if corners.is_empty():
		return
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in corners.size():
		for v: Vector3 in [corners[i], corners[(i + 1) % corners.size()]]:
			im.surface_set_color(colour)
			im.surface_add_vertex(v)
	im.surface_end()

## The level's head turns to what is being looked at, with a sight line to it.
func aim_tripod(at: Variant) -> void:
	var im: ImmediateMesh = sight.mesh
	im.clear_surfaces()
	if at == null:
		return
	var head := tripod.find_child("Head", true, false) as Node3D
	var to: Vector3 = at - tripod.global_position
	if head and Vector2(to.x, to.z).length() > 0.3:
		head.rotation.y = atan2(-to.x, -to.z)
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for v: Vector3 in [tripod.global_position + Vector3.UP * 1.18, at]:
		im.surface_set_color(Color(1.0, 0.3, 0.2, 0.7))
		im.surface_add_vertex(v)
	im.surface_end()

## One plan is re-read against the ground at a time, so digging shows up without a frame cost that grows with the plans.
func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0 and not plans.is_empty():
		_wait = 0.25
		_turn = (_turn + 1) % plans.size()
		refresh(_turn)

# ---------------------------------------------------------------- saving

## Road centrelines for future vehicles: a point every metre, with its elevation.
func roads() -> Array:
	var out: Array = []
	for i in plans.size():
		var p: Dictionary = plans[i]
		if int(p["type"]) != RAMP:
			continue
		var s := status(i)
		var a: Vector3 = p["a"]
		var b: Vector3 = p["b"]
		var n := maxi(1, ceili(float(s["length"])))
		var line: Array = []
		for k in n + 1:
			var at := a.lerp(b, float(k) / n)
			line.append([snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)])
		out.append({"centerline": line, "width": p["width"], "gradient": s["grade"], "length": s["length"],
			"valid": s["valid"], "built": snappedf(s["done"], 0.01)})
	return out

func to_dict() -> Dictionary:
	var list: Array = []
	for p: Dictionary in plans:
		list.append({"type": p["type"], "a": [p["a"].x, p["a"].y, p["a"].z], "b": [p["b"].x, p["b"].y, p["b"].z], "width": p["width"]})
	return {"plans": list, "width": road_width, "max_grade": max_grade, "assist": assist,
		"tripod": [tripod_at.x, tripod_at.y, tripod_at.z], "roads": roads()}

func from_dict(d: Dictionary) -> void:
	plans.clear()
	_clear()
	for p: Dictionary in d["plans"]:
		plans.append({"type": int(p["type"]), "a": Vector3(p["a"][0], p["a"][1], p["a"][2]),
			"b": Vector3(p["b"][0], p["b"][1], p["b"][2]), "width": float(p["width"])})
	road_width = d["width"]
	max_grade = d["max_grade"]
	assist = d["assist"]
	place_tripod(Vector3(d["tripod"][0], d["tripod"][1], d["tripod"][2]))
