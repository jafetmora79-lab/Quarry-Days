extends Node3D
class_name Villagers
## Life in Pinecrest: a handful of townsfolk who walk the loop road and wander the plaza by day, swinging their arms and legs as they go. They go indoors at dusk and when a storm
## sets in. Walk up to one and they stop, turn to you and say something; the more the diner owner trusts you, the more they remember about the old Harlan place. They are
## only company: they never block you (no collision) and nothing depends on them.

const OPEN_FROM := 7.0 * 60.0                  ## minutes from midnight they are about
const OPEN_UNTIL := 19.0 * 60.0
const TALK_DIST := 3.6
const TALK_GAP := 40.0                         ## seconds before the same person speaks again

const FOLK := [
	{"name": "Marge", "coat": Color(0.62, 0.2, 0.2), "hat": Color(0.85, 0.8, 0.6), "kind": "loop", "speed": 1.1,
	 "lines": ["Morning. Cold enough for you? It will get worse.", "The diner does the best eggs on the mountain. Don't tell the other diner. There isn't one.", "If the plough breaks down, we all stay home and drink tea."],
	 "trust": ["Old Harlan built that cabin of yours with his bare hands. I brought him pie once."]},
	{"name": "Ed", "coat": Color(0.24, 0.34, 0.5), "hat": Color(0.2, 0.2, 0.22), "kind": "loop", "speed": 0.95, "back": true,
	 "lines": ["Mind the road up past the third bend. It drifts in.", "Wood's good money this year. Mill takes only so much a day, though.", "You bought the Harlan land? Brave. Or stubborn."],
	 "trust": ["Harlan never said why he sold off the fields. Just locked a gate and walked away."]},
	{"name": "Pia", "coat": Color(0.3, 0.5, 0.36), "hat": Color(0.9, 0.9, 0.95), "kind": "plaza", "speed": 0.9,
	 "lines": ["Look at that sky. Clear days like this are gifts.", "My boy says he saw a bear up the ridge last week. I told him bears sleep in winter. He said this one doesn't.", "Keep a flare in your coat. Just a thought."],
	 "trust": ["They say there was a shelter somewhere on your land, from the cold war. The old folks go quiet when you ask."]},
	{"name": "Walt", "coat": Color(0.45, 0.36, 0.26), "hat": Color(0.55, 0.15, 0.12), "kind": "plaza", "speed": 0.8,
	 "lines": ["Walking keeps the knees going. Doctor's orders.", "That lake freezes solid by midwinter. Don't trust it before then.", "The radio says more snow. The radio is usually right."],
	 "trust": ["I was a boy when the Harlans were building up there. Heard digging at night. Never saw what."]},
	{"name": "Dee", "coat": Color(0.55, 0.4, 0.6), "hat": Color(0.95, 0.85, 0.3), "kind": "loop", "speed": 1.2,
	 "lines": ["Can't stop, late for the sawmill!", "Nice truck. Is it new? It is not new.", "Careful out past the end of the Harlan land. The woods down the road belong to the town."],
	 "trust": ["You are the first in years to stay through a whole winter up there. People notice."]},
	{"name": "Cal", "coat": Color(0.7, 0.55, 0.2), "hat": Color(0.2, 0.3, 0.2), "kind": "plaza", "speed": 1.0,
	 "lines": ["Hello, neighbour.", "The church bell rings when it likes. We stopped asking.", "If you hear wolves, get inside. They won't come into town."],
	 "trust": ["Ask Thomas at the diner about the Harlans. He won't tell it all at once, but he'll tell it."]},
]

class Folk:
	var root: Node3D
	var legs: Array[Node3D] = []
	var arms: Array[Node3D] = []
	var spec: Dictionary
	var s := 0.0                                ## distance along the loop (walkers)
	var dir := 1.0
	var target := Vector3.ZERO                  ## wander target (plaza)
	var pause := 0.0
	var phase := 0.0
	var talk_cd := 0.0
	var line := 0
	var speaking := 0.0
	var talked := 0

var game
var folk: Array = []
var loop_len := 0.0
var rng := RandomNumberGenerator.new()
var out := true                                  ## whether they are about right now

func setup(g) -> void:
	game = g
	name = "Villagers"
	rng.seed = 909
	g.add_child(self)
	var pts: Array[Vector2] = g.loop_world
	for i in pts.size() - 1:
		loop_len += pts[i].distance_to(pts[i + 1])
	for i in FOLK.size():
		var f := Folk.new()
		f.spec = FOLK[i]
		f.root = _make_figure(FOLK[i], f)
		add_child(f.root)
		f.s = loop_len * (float(i) / float(FOLK.size())) + rng.randf() * 20.0
		f.dir = -1.0 if FOLK[i].get("back", false) else 1.0
		f.phase = rng.randf() * TAU
		if String(FOLK[i]["kind"]) == "plaza":
			f.target = _plaza_spot()
			f.root.global_position = f.target
		else:
			f.root.global_position = _loop_pos(f.s)
		f.talk_cd = 0.0
		folk.append(f)

const PLAZA_THINGS: Array[Vector2] = [Vector2(-12.5, -6.5), Vector2(12.5, -6.5), Vector2(-12.5, 6.5), Vector2(12.5, 6.5), Vector2(-8.5, 3.5), Vector2(-2.0, -6.0),
	Vector2(9.0, -4.0), Vector2(9.0, 4.5), Vector2(-10.5, -2.5), Vector2(-7.0, 8.5), Vector2(7.0, -8.5)]

func _plaza_spot() -> Vector3:
	var t: Vector2 = game.TOWN
	for tries in 10:
		var u := rng.randf_range(-15.0, 15.0)
		var v := rng.randf_range(-8.0, 8.0)
		var clear := Vector2(u, v).length() > 4.5
		for o: Vector2 in PLAZA_THINGS:                ## the spruces, tables, chairs and benches on the square
			if Vector2(u, v).distance_to(o) < 2.4:
				clear = false
		if clear:
			return Vector3(t.x + u, game.ground_at(t.x + u, t.y + v), t.y + v)
	return Vector3(t.x + 10.0, game.ground_at(t.x + 10.0, t.y), t.y)

## The spot `s` metres round the loop, 3.4 m inside the road (a pavement of sorts).
func _loop_pos(s: float) -> Vector3:
	var pts: Array[Vector2] = game.loop_world
	var left := fposmod(s, loop_len)
	for i in pts.size() - 1:
		var seg := pts[i].distance_to(pts[i + 1])
		if left <= seg:
			var p: Vector2 = pts[i].lerp(pts[i + 1], left / maxf(seg, 0.01))
			var inward: Vector2 = (game.TOWN - p).normalized()
			p += inward * 3.4
			return Vector3(p.x, game.ground_at(p.x, p.y), p.y)
		left -= seg
	var q: Vector2 = pts[0]
	return Vector3(q.x, game.ground_at(q.x, q.y), q.y)

func _part(parent: Node3D, pos: Vector3, size: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Kit.mat(col)
	mi.position = pos
	parent.add_child(mi)
	return mi

## A low-poly person: boots, trousers, a coat, a scarf, a face and a hat; limbs hang from pivots so they can swing.
func _make_figure(spec: Dictionary, f: Folk) -> Node3D:
	var r := Node3D.new()
	var coat: Color = spec["coat"]
	var trousers := Color(0.22, 0.24, 0.3)
	for sx in [-0.11, 0.11]:
		var leg := Node3D.new()
		leg.position = Vector3(sx, 0.86, 0.0)
		r.add_child(leg)
		_part(leg, Vector3(0, -0.34, 0), Vector3(0.17, 0.68, 0.19), trousers)
		_part(leg, Vector3(0, -0.76, 0.03), Vector3(0.19, 0.16, 0.27), Color(0.16, 0.12, 0.1))
		f.legs.append(leg)
	_part(r, Vector3(0, 1.2, 0), Vector3(0.5, 0.66, 0.28), coat)
	_part(r, Vector3(0, 1.48, 0.0), Vector3(0.3, 0.1, 0.3), coat.lightened(0.25))        ## scarf
	for sx in [-0.33, 0.33]:
		var arm := Node3D.new()
		arm.position = Vector3(sx, 1.46, 0.0)
		r.add_child(arm)
		_part(arm, Vector3(0, -0.3, 0), Vector3(0.14, 0.6, 0.15), coat.darkened(0.12))
		_part(arm, Vector3(0, -0.64, 0), Vector3(0.12, 0.12, 0.12), Color(0.85, 0.68, 0.56))
		f.arms.append(arm)
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.15
	sm.height = 0.3
	sm.radial_segments = 8
	sm.rings = 4
	head.mesh = sm
	head.material_override = Kit.mat(Color(0.86, 0.69, 0.58))
	head.position = Vector3(0, 1.68, 0)
	r.add_child(head)
	_part(r, Vector3(0, 1.8, 0), Vector3(0.34, 0.12, 0.34), spec["hat"])
	_part(r, Vector3(0, 1.87, 0), Vector3(0.22, 0.1, 0.22), (spec["hat"] as Color).lightened(0.2))
	_part(r, Vector3(0, 1.66, 0.13), Vector3(0.05, 0.05, 0.05), Color(0.8, 0.55, 0.48))   ## nose, so you can tell which way they face
	return r

func about_now() -> bool:
	var t := fposmod(float(game.s.minutes), 1440.0)
	return t >= OPEN_FROM and t < OPEN_UNTIL and float(game.storm) < 0.55

func _line_for(f: Folk) -> String:
	var lines: Array = (f.spec["lines"] as Array).duplicate()
	if game.econ.trust >= 3:
		lines.append_array(f.spec["trust"])
	f.line = (f.line + 1) % lines.size()
	return String(lines[f.line])

func step(delta: float) -> void:
	if game == null or game.player == null:
		return
	out = about_now()
	for f: Folk in folk:
		f.root.visible = out
	if not out:
		return
	var pp: Vector3 = game.player.global_position
	for f: Folk in folk:
		f.talk_cd = maxf(0.0, f.talk_cd - delta)
		var p := f.root.global_position
		var d := Vector2(p.x - pp.x, p.z - pp.z).length()
		var moving := false
		var heading := Vector3.ZERO
		if f.speaking > 0.0:
			f.speaking -= delta
			var to := pp - p
			to.y = 0.0
			if to.length() > 0.1:
				f.root.rotation.y = lerp_angle(f.root.rotation.y, atan2(to.x, to.z), clampf(delta * 6.0, 0.0, 1.0))
		elif d < TALK_DIST and f.talk_cd <= 0.0 and not game.driving and not game.menu_open:
			f.speaking = 4.5
			f.talk_cd = TALK_GAP
			f.talked += 1
			game.hud.say("%s: \"%s\"" % [f.spec["name"], _line_for(f)])
		elif f.pause > 0.0:
			f.pause -= delta
		elif String(f.spec["kind"]) == "loop":
			var np := _loop_pos(f.s + f.dir * float(f.spec["speed"]) * delta)
			heading = np - p
			heading.y = 0.0
			f.s += f.dir * float(f.spec["speed"]) * delta
			f.root.global_position = np
			moving = true
			if rng.randf() < delta * 0.02:
				f.pause = rng.randf_range(2.0, 6.0)             ## stops to look around
		else:
			var to2 := f.target - p
			to2.y = 0.0
			if to2.length() < 0.5:
				f.target = _plaza_spot()
				f.pause = rng.randf_range(3.0, 9.0)
			else:
				heading = to2.normalized()
				var np2 := p + heading * float(f.spec["speed"]) * delta
				np2.y = game.ground_at(np2.x, np2.z)
				f.root.global_position = np2
				moving = true
		if moving and heading.length() > 0.001:
			f.root.rotation.y = lerp_angle(f.root.rotation.y, atan2(heading.x, heading.z), clampf(delta * 8.0, 0.0, 1.0))
		# arms and legs swing while walking, ease back to rest when not
		var amp := 0.0
		if moving:
			f.phase += delta * float(f.spec["speed"]) * 5.5
			amp = 0.6
		for i in f.legs.size():
			var sgn := 1.0 if i == 0 else -1.0
			f.legs[i].rotation.x = lerpf(f.legs[i].rotation.x, sin(f.phase) * amp * sgn, clampf(delta * 12.0, 0.0, 1.0))
		for i in f.arms.size():
			var sgn2 := -1.0 if i == 0 else 1.0
			f.arms[i].rotation.x = lerpf(f.arms[i].rotation.x, sin(f.phase) * amp * 0.8 * sgn2, clampf(delta * 12.0, 0.0, 1.0))

func _process(delta: float) -> void:
	step(minf(delta, 0.1))
