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
const FLARE_TIME := 50.0                     ## seconds a flare burns
const FLARE_SCARE := 32.0                    ## an animal this close to a burning flare turns tail
const SPRAY_RANGE := 9.0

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
var flares: Array = []                       ## {"node": Node3D, "light": OmniLight3D, "pos": Vector3, "t": float}
var tracks: Node3D = null
var scared_count := 0                        ## how many times flares or spray have driven something off (read by the tests)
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
	return game.driving or game.in_town(p2, 25.0) or game.in_yard(p2) or (game.bunker != null and game.bunker.inside)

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
	if tracks != null:
		tracks.queue_free()
		tracks = null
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
	_make_tracks(kind == "bear")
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
		if absf(q.x) < game.LIMIT - 25.0 and absf(q.z) < game.LIMIT - 25.0 and not game.in_town(q2, 10.0) and not game.in_yard(q2) and not game.tree_near(q2, 1.5) and Waterways.water_distance(q2) > 4.0:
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
	if game.in_town(Vector2(q.x, q.z), 8.0) or game.in_yard(Vector2(q.x, q.z)) or Waterways.water_distance(Vector2(q.x, q.z)) < 1.0:
		return
	_place(c, q, h)

# ---- flares, spray, tracks -------------------------------------------------------------------------------------------------

func flare_count() -> int:
	return flares.size()

## Lights a flare at `at`: a red stick with a hot orange light, sparks and smoke. It burns for FLARE_TIME seconds.
func add_flare(at: Vector3) -> void:
	var n := Node3D.new()
	n.position = at
	add_child(n)
	var stick := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.025
	cm.bottom_radius = 0.025
	cm.height = 0.3
	stick.mesh = cm
	stick.position.y = 0.12
	stick.rotation_degrees.z = 70.0
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.75, 0.1, 0.08)
	stick.material_override = sm
	n.add_child(stick)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.45, 0.25)
	light.light_energy = 3.0
	light.omni_range = 16.0
	light.position.y = 0.5
	n.add_child(light)
	var sp := CPUParticles3D.new()
	sp.position.y = 0.3
	sp.amount = 28
	sp.lifetime = 0.9
	sp.direction = Vector3.UP
	sp.spread = 35.0
	sp.initial_velocity_min = 1.0
	sp.initial_velocity_max = 2.4
	sp.gravity = Vector3(0, 0.6, 0)
	var qm := SphereMesh.new()
	qm.radius = 0.035
	qm.height = 0.07
	qm.radial_segments = 4
	qm.rings = 2
	sp.mesh = qm
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(1.0, 0.6, 0.25)
	pm.emission_enabled = true
	pm.emission = Color(1.0, 0.5, 0.2)
	pm.emission_energy_multiplier = 3.0
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp.material_override = pm
	sp.emitting = true
	n.add_child(sp)
	flares.append({"node": n, "light": light, "pos": at, "t": 0.0})

func _tick_flares(delta: float) -> void:
	for i in range(flares.size() - 1, -1, -1):
		var f: Dictionary = flares[i]
		f["t"] = float(f["t"]) + delta
		var lt: float = f["t"]
		var light: OmniLight3D = f["light"]
		if lt > FLARE_TIME:
			(f["node"] as Node).queue_free()
			flares.remove_at(i)
			continue
		var fade := clampf((FLARE_TIME - lt) / 6.0, 0.0, 1.0)
		light.light_energy = (2.6 + 0.8 * sin(lt * 23.0) * sin(lt * 7.0)) * fade

func _near_flare(p: Vector3) -> bool:
	for f: Dictionary in flares:
		var fp: Vector3 = f["pos"]
		if Vector2(fp.x - p.x, fp.z - p.z).length() < FLARE_SCARE:
			return true
	return false

## Anything a flare reaches turns away and leaves; returns how many animals it drove off.
func _flare_scare() -> void:
	if flares.is_empty():
		return
	if event == "wolves" and phase == "active":
		for w: Critter in wolves:
			if _near_flare(w.root.global_position):
				phase = "leave"
				phase_t = 0.0
				scared_count += 1
				game.hud.say("The wolves shy away from the flare and melt into the trees.")
				return
	elif event == "bear" and bear != null and bear_state != "leave" and _near_flare(bear.root.global_position):
		bear_state = "leave"
		bear_t = 0.0
		scared_count += 1
		game.hud.say("The bear squints at the flare, huffs and lumbers off.")

## Bear spray: a cloud straight ahead. Whatever is within SPRAY_RANGE and roughly in front of you bolts. Returns true when something was hit.
func spray(from: Vector3, fwd: Vector3) -> bool:
	var f := Vector3(fwd.x, 0.0, fwd.z).normalized()
	_spray_puff(from + f * 2.0 + Vector3(0, 1.3, 0), f)
	if game.audio != null:
		game.audio.dig()                          ## a hiss: the scrape sound pitched low
	var hit := false
	var targets: Array = []
	if event == "wolves":
		targets = wolves
	elif bear != null:
		targets = [bear]
	for c: Critter in targets:
		var to := c.root.global_position - from
		to.y = 0.0
		if to.length() < SPRAY_RANGE and to.length() > 0.1 and to.normalized().dot(f) > 0.8:
			hit = true
	if hit:
		scared_count += 1
		if event == "wolves":
			phase = "leave"
			phase_t = 0.0
		elif bear != null:
			bear_state = "leave"
			bear_t = 0.0
	return hit

func _spray_puff(at: Vector3, f: Vector3) -> void:
	var sp := CPUParticles3D.new()
	sp.position = at
	sp.one_shot = true
	sp.amount = 40
	sp.lifetime = 1.2
	sp.explosiveness = 0.9
	sp.direction = f
	sp.spread = 14.0
	sp.initial_velocity_min = 5.0
	sp.initial_velocity_max = 8.0
	sp.damping_min = 4.0
	sp.damping_max = 6.0
	sp.gravity = Vector3.ZERO
	var m := SphereMesh.new()
	m.radius = 0.18
	m.height = 0.36
	m.radial_segments = 6
	m.rings = 3
	sp.mesh = m
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(1.0, 0.55, 0.3, 0.45)
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sp.material_override = mt
	add_child(sp)
	sp.emitting = true
	get_tree().create_timer(2.5).timeout.connect(func() -> void:
		if is_instance_valid(sp):
			sp.queue_free())

## Prints in the snow that lead in from the direction the animal is coming from (wolf: small, four toes; bear: big, five toes).
func _make_tracks(big: bool) -> void:
	var pp: Vector3 = game.player.global_position
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 3
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	var xs: Array[Transform3D] = []
	var heading := -dir
	var side := Vector3(-heading.z, 0.0, heading.x)
	var step_len := 1.5 if big else 0.95
	var k := 0
	var d := 70.0
	while d > 12.0:
		var base := pp + dir * d + side * (0.25 if k % 2 == 0 else -0.25) * (2.0 if big else 1.0)
		var q2 := Vector2(base.x, base.z)
		if not game.in_town(q2, 6.0) and not game.in_yard(q2) and not game.tree_near(q2, 0.8) and Waterways.water_distance(q2) > 2.0:
			var gy: float = game.ground_at(base.x, base.z)
			var yaw := atan2(heading.x, heading.z)
			var b := Basis(Vector3.UP, yaw)
			var pad := (Vector3(0.34, 0.07, 0.42) if big else Vector3(0.17, 0.05, 0.2))
			xs.append(Transform3D(b * Basis.from_scale(pad), Vector3(base.x, gy + 0.005, base.z)))
			var toes := 5 if big else 4
			for t in toes:
				var a := (float(t) / float(toes - 1) - 0.5) * 1.5
				var off := b * Vector3(sin(a) * (0.3 if big else 0.15), 0.0, 0.2 * cos(a) + (0.3 if big else 0.15))
				var ts := (Vector3(0.12, 0.06, 0.15) if big else Vector3(0.06, 0.04, 0.08))
				xs.append(Transform3D(b * Basis.from_scale(ts), Vector3(base.x + off.x, game.ground_at(base.x + off.x, base.z + off.z) + 0.005, base.z + off.z)))
		d -= step_len
		k += 1
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(0.52, 0.58, 0.7)
	mt.roughness = 1.0
	mi.material_override = mt
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tracks = Node3D.new()
	tracks.add_child(mi)
	add_child(tracks)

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
	_tick_flares(delta)
	if event != "" and phase == "active":
		_flare_scare()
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
