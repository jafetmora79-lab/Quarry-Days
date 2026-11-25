extends Node3D
class_name Predators
## The mountain's danger events: a wolf pack and a bear. They are meant to be tense but forgiving: each one is announced first (howls, tracks, a huff in the trees), they keep
## their distance, and they never hurt you. A wolf pack circles at the edge of sight and loses interest, or backs off when you walk at it. A bear walks up, rears
## onto its hind legs and roars to scare you off, then drops and ambles away if you give it room (or run if you press it). Neither follows you into the yard or town,
## and nothing happens while you are in the truck. One event at a time, minutes apart, never in the first two days.

const PACK := [
	{"path": "res://assets/animals/wolf_standing.glb", "scale": 1.6, "lift": 0.356, "idle": "wolf_alert", "walk": "wolf_walk_fight_forward", "run": "wolf_run_fight_forward", "offset": 0.0},
	{"path": "res://assets/animals/wolf_standing.glb", "scale": 1.5, "lift": 0.356, "idle": "wolf_alert", "walk": "wolf_walk_fight_forward", "run": "wolf_run_fight_forward", "offset": 2.1},
	{"path": "res://assets/animals/wolf_pup.glb", "scale": 1.05, "lift": 0.339, "idle": "wolf_idle1", "walk": "wolf_walk_fight_forward", "run": "wolf_run_fight_forward", "offset": 4.2},
]
const BEAR_SCALE := 2.1
const FIRST_DAY := 2
const GAP_MIN := 300.0                       ## real seconds between events (a game day is 24 real minutes)
const GAP_MAX := 600.0
const WARN_TIME := 18.0
const WOLF_RING := 26.0
const SPAWN_DIST := 75.0
const GONE_DIST := 130.0

class Critter:
	var root: Node3D
	var model: Node3D
	var ap: AnimationPlayer
	var anim := ""
	var lift := 0.0
	var speed_walk := 1.6
	var speed_run := 7.0
	var angle := 0.0                          ## where on the circle a wolf prowls
	var kind := "wolf"

var game
var wolves: Array = []
var bear: Critter = null
var event := ""                              ## "", "wolves", "bear"
var phase := "none"                          ## warn, active, leave
var timer := 0.0
var next_t := 0.0
var phase_t := 0.0
var dir := Vector3(1, 0, 0)                  ## the direction they come from
var bear_t := 0.0
var bear_state := ""
var call_t := 0.0                            ## seconds to the next howl (wolves) or heavy breath (bear) from out of sight
var rng := RandomNumberGenerator.new()
var _scenes := {}
var bear_template: Node3D = null

func setup(g) -> void:
	game = g
	rng.seed = 4242
	name = "Predators"
	g.add_child(self)
	next_t = rng.randf_range(GAP_MIN, GAP_MAX)

func day() -> int:
	return int(floor(float(game.s.minutes) / 1440.0))

func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]

func _find_ap(n: Node) -> AnimationPlayer:
	return BearRig._find_ap(n)

func active() -> bool:
	return event != ""

## Safe places: nothing comes into the yard or the town, and nothing happens while you drive.
func _player_safe() -> bool:
	var pp: Vector3 = game.player.global_position
	var p2 := Vector2(pp.x, pp.z)
	return game.driving or game.in_town(p2, 25.0) or game.in_yard(p2)

func _play(c: Critter, name_: String, loop: bool = true, speed: float = 1.0) -> void:
	if c.ap == null or c.anim == name_:
		return
	c.anim = name_
	var an := c.ap.get_animation(name_)
	if an != null and loop and an.loop_mode == Animation.LOOP_NONE:
		an.loop_mode = Animation.LOOP_LINEAR
	c.ap.play(name_, 0.3)
	c.ap.speed_scale = speed

func _place(c: Critter, p: Vector3, face: Vector3) -> void:
	var gy: float = game.ground_at(p.x, p.z)
	c.root.global_position = Vector3(p.x, gy, p.z)
	if face.length() > 0.01:
		c.root.rotation.y = atan2(face.x, face.z)       ## the models face +Z

func _make_wolf(spec: Dictionary) -> Critter:
	var c := Critter.new()
	c.kind = "wolf"
	c.root = Node3D.new()
	add_child(c.root)
	c.model = _scene(String(spec["path"])).instantiate() as Node3D
	c.model.scale = Vector3.ONE * float(spec["scale"])
	c.model.position.y = float(spec["lift"]) * float(spec["scale"])
	c.root.add_child(c.model)
	c.ap = _find_ap(c.model)
	c.lift = float(spec["lift"])
	c.angle = float(spec["offset"])
	c.set_meta("spec", spec)
	return c

func _make_bear() -> Critter:
	var model := BearRig.build()
	if model == null:
		return null
	var c := Critter.new()
	c.kind = "bear"
	c.root = Node3D.new()
	add_child(c.root)
	c.model = model
	c.model.scale = Vector3.ONE * BEAR_SCALE
	c.model.position.y = BearRig.FOOT_LIFT * BEAR_SCALE
	c.root.add_child(model)
	c.ap = _find_ap(model)
	c.speed_walk = 1.3
	c.speed_run = 6.5
	return c

func _remove_all() -> void:
	for w in wolves:
		(w as Critter).root.queue_free()
	wolves.clear()
	if bear != null:
		bear.root.queue_free()
		bear = null

## Starts an event at once ("wolves" or "bear"); the warning comes first and the animals show up WARN_TIME seconds later.
func start_event(kind: String, from_dir: Vector3 = Vector3.ZERO) -> void:
	_remove_all()
	event = kind
	phase = "warn"
	phase_t = 0.0
	dir = from_dir if from_dir.length() > 0.1 else Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
	dir = Vector3(dir.x, 0.0, dir.z).normalized()
	var compass := _compass(dir)
	call_t = 2.0
	if kind == "wolves":
		game.hud.say("Wolves are howling somewhere to the %s. Stay close to the cabin or the truck, they keep their distance." % compass)
	else:
		game.hud.say("Something heavy is moving through the trees to the %s. Big prints in the snow. Give a bear room." % compass)

## The sounds that give them away: a pack howling from the direction it comes from, and the bear's heavy breathing among the trees.
func _calls(delta: float) -> void:
	if game.audio == null:
		return
	call_t -= delta
	if call_t > 0.0:
		return
	var pp: Vector3 = game.player.global_position
	var at := pp + dir.rotated(Vector3.UP, rng.randf_range(-0.35, 0.35)) * rng.randf_range(150.0, 280.0)
	if event == "wolves" and phase != "leave":
		game.audio.howl(at)
		call_t = rng.randf_range(7.0, 13.0)
	elif event == "bear" and phase == "warn":
		game.audio.huff(pp + dir * rng.randf_range(70.0, 130.0))
		call_t = rng.randf_range(5.0, 8.0)
	else:
		call_t = 6.0

func _compass(d: Vector3) -> String:
	var a := rad_to_deg(atan2(d.x, -d.z))          ## 0 = north (-Z), 90 = east
	var names := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
	return names[int(round(fposmod(a, 360.0) / 45.0)) % 8]

func _spawn_pos(extra: float = 0.0) -> Vector3:
	var pp: Vector3 = game.player.global_position
	for tries in 12:
		var q := pp + dir.rotated(Vector3.UP, rng.randf_range(-0.5, 0.5)) * (SPAWN_DIST + extra)
		var q2 := Vector2(q.x, q.z)
		if absf(q.x) < game.LIMIT - 25.0 and absf(q.z) < game.LIMIT - 25.0 and not game.in_town(q2, 10.0) and not game.in_yard(q2) and not game.tree_near(q2, 1.5):
			return q
	return pp + dir * SPAWN_DIST

func _begin_active() -> void:
	phase = "active"
	phase_t = 0.0
	if event == "wolves":
		for i in PACK.size():
			var c := _make_wolf(PACK[i])
			var p := _spawn_pos(float(i) * 4.0)
			c.angle = atan2(p.x - game.player.global_position.x, p.z - game.player.global_position.z) + float(PACK[i]["offset"]) * 0.15
			_place(c, p, -dir)
			_play(c, String(PACK[i]["walk"]))
			wolves.append(c)
		game.hud.say("Eyes in the trees. Three wolves, watching you. Walk at them and they will back off.")
	else:
		bear = _make_bear()
		if bear == null:
			_end()
			return
		var p := _spawn_pos()
		_place(bear, p, -dir)
		bear_state = "approach"
		bear_t = 0.0
		_play(bear, "walk")

func _end() -> void:
	_remove_all()
	event = ""
	phase = "none"
	next_t = rng.randf_range(GAP_MIN, GAP_MAX)

func _dist(c: Critter) -> float:
	var pp: Vector3 = game.player.global_position
	var p := c.root.global_position
	return Vector2(p.x - pp.x, p.z - pp.z).length()

func _toward(c: Critter, target: Vector3) -> Vector3:
	var p := c.root.global_position
	return Vector3(target.x - p.x, 0.0, target.z - p.z).normalized()

func _step_to(c: Critter, h: Vector3, dist: float) -> void:
	var p := c.root.global_position
	var q := p + h * dist
	if game.tree_near(Vector2(q.x, q.z), 0.9):
		h = h.rotated(Vector3.UP, 0.8)
		q = p + h * dist
	if game.in_town(Vector2(q.x, q.z), 8.0) or game.in_yard(Vector2(q.x, q.z)):
		return
	_place(c, q, h)

# ---- wolves -----------------------------------------------------------------------------------------------------------------

func _tick_wolves(delta: float) -> void:
	var pp: Vector3 = game.player.global_position
	var leaving := phase == "leave"
	var mind := 1e9
	for w: Critter in wolves:
		mind = minf(mind, _dist(w))
	for w: Critter in wolves:
		var d := _dist(w)
		var spec: Dictionary = w.get_meta("spec")
		if leaving or _player_safe():
			var away := (w.root.global_position - pp)
			away.y = 0.0
			_step_to(w, away.normalized(), w.speed_run * delta)
			_play(w, String(spec["run"]))
		elif d < 14.0:
			var away2 := (w.root.global_position - pp)
			away2.y = 0.0
			_step_to(w, away2.normalized(), 5.5 * delta)       ## walk at them and they give ground
			_play(w, String(spec["run"]))
		elif d > WOLF_RING + 6.0:
			_step_to(w, _toward(w, pp), 3.2 * delta)
			_play(w, String(spec["walk"]), true, 1.3)
		elif d < WOLF_RING - 4.0:
			var away3 := (w.root.global_position - pp)
			away3.y = 0.0
			_step_to(w, away3.normalized(), 1.4 * delta)
			_play(w, String(spec["walk"]), true, 0.8)
		else:
			# circling, slowly, always facing the player
			w.angle += delta * 0.07
			var tgt := pp + Vector3(sin(w.angle), 0.0, cos(w.angle)) * WOLF_RING
			var h := Vector3(tgt.x - w.root.global_position.x, 0.0, tgt.z - w.root.global_position.z)
			if h.length() > 0.6:
				_step_to(w, h.normalized(), 1.7 * delta)
				_play(w, String(spec["walk"]), true, 0.9)
			else:
				_play(w, String(spec["idle"]))
				_place(w, w.root.global_position, _toward(w, pp))
	if leaving:
		var far := true
		for w: Critter in wolves:
			if _dist(w) < GONE_DIST * 0.8:
				far = false
		if far or phase_t > 40.0:
			_end()
	elif phase_t > 75.0 or _player_safe() and phase_t > 6.0:
		phase = "leave"
		phase_t = 0.0
		if not _player_safe():
			game.hud.say("The wolves lose interest and slip back into the trees.")

# ---- the bear ---------------------------------------------------------------------------------------------------------------

func _tick_bear(delta: float) -> void:
	var b := bear
	var pp: Vector3 = game.player.global_position
	var d := _dist(b)
	bear_t += delta
	if _player_safe() and bear_state != "leave":
		bear_state = "leave"
		bear_t = 0.0
	match bear_state:
		"approach":
			_step_to(b, _toward(b, pp), b.speed_walk * delta)
			_play(b, "walk")
			if d < 20.0:
				bear_state = "rear"
				bear_t = 0.0
				b.anim = ""
				_place(b, b.root.global_position, _toward(b, pp))
				_play(b, "rear", false)
				if game.audio != null:
					game.audio.roar(b.root.global_position + Vector3(0, 1.6, 0))
				game.hud.say("The bear rears up on its hind legs and roars. It is bluffing. Back away slowly, do not run.")
			elif bear_t > 120.0:
				bear_state = "leave"
		"rear":
			_place(b, b.root.global_position, _toward(b, pp))
			if bear_t > 4.1:
				if d < 11.0:
					bear_state = "huff"
					bear_t = 0.0
				else:
					bear_state = "leave"
					bear_t = 0.0
					game.hud.say("The bear drops to all fours and turns away.")
		"huff":
			## you stepped closer: it stands its ground, then backs off (never charges)
			_play(b, "idle")
			if bear_t < 0.05 and game.audio != null:
				game.audio.huff(b.root.global_position + Vector3(0, 1.2, 0))
			if bear_t > 2.5:
				if d < 11.0:
					bear_state = "rear"
					bear_t = 0.0
					b.anim = ""
					_play(b, "rear", false)
				else:
					bear_state = "leave"
					bear_t = 0.0
		"leave":
			var away := b.root.global_position - pp
			away.y = 0.0
			var run := d < 16.0 or _player_safe()
			_step_to(b, away.normalized(), (b.speed_run if run else b.speed_walk) * delta)
			_play(b, "run" if run else "walk")
			if d > GONE_DIST * 0.9 or bear_t > 60.0:
				_end()

# ---- the loop ---------------------------------------------------------------------------------------------------------------

func step(delta: float) -> void:
	if game == null or game.player == null:
		return
	if event == "":
		if day() < FIRST_DAY or game.driving:
			return
		next_t -= delta
		if next_t <= 0.0 and not _player_safe():
			start_event("wolves" if rng.randf() < 0.6 else "bear")
		return
	phase_t += delta
	_calls(delta)
	if phase == "warn":
		if phase_t >= WARN_TIME:
			_begin_active()
		return
	if event == "wolves":
		_tick_wolves(delta)
	elif bear != null:
		_tick_bear(delta)
	else:
		_end()

func _process(delta: float) -> void:
	step(minf(delta, 0.1))
