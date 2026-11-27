extends Node3D
class_name Wildlife
## Life in the woods, using the Veil's animals: deer and rabbits that graze about, look up and bolt when you or the truck come near, small ravens perched on
## fence posts and the cabin roof, and now and then a deer standing in the road. Nothing here fights or needs feeding. A few animals exist around the player at a time
## (they come and go at the edge of sight), so the whole world is never simulated. All the models face +Z.

const SPECIES := {
	"deer": {"path": "res://assets/animals/ANI_deer.glb", "scale": 1.7, "lift": 0.476, "idle": "fawn_idle04", "walk": "deer_walk", "run": "fawn_run01", "flee": 24.0, "walk_speed": 1.2, "run_speed": 8.0},
	"rabbit": {"path": "res://assets/animals/ANI_rabbit.glb", "scale": 0.42, "lift": 0.433, "idle": "rabbit_ANIM_Rabbit_IdleAlertBreathe", "walk": "rabbit_ANIM_Rabbit_Walk", "run": "rabbit_ANIM_Rabbit_Gallop", "flee": 10.0, "walk_speed": 0.8, "run_speed": 5.5},
}
const RAVEN_PATH := "res://assets/animals/ANI_raven.glb"
const RAVEN_SCALE := 0.2                   ## the model is 1.7 m tall as made; a raven is about a third of a metre
const TARGETS := {"deer": 4, "rabbit": 6}
const RING_MIN := 45.0
const RING_MAX := 130.0
const DESPAWN := 190.0

class Beast:
	var kind := "deer"
	var root: Node3D
	var model: Node3D
	var ap: AnimationPlayer
	var state := "idle"                    ## idle, walk, flee, road
	var timer := 3.0
	var heading := Vector3(0, 0, 1)
	var anchor := Vector3.ZERO
	var anim := ""
	var body: StaticBody3D                 ## the deer in the road is solid for the truck
	var road := false
	var check_t := 0.0

class Raven:
	var node: Node3D
	var perch := Vector3.ZERO
	var state := "perched"
	var timer := 0.0
	var turn_t := 2.0
	var yaw := 0.0

var game
var beasts: Array = []
var ravens: Array = []
var spawn_t := 1.0
var road_travel := 0.0
var last_truck_pos := Vector3.INF
var rng := RandomNumberGenerator.new()
var _scenes := {}
var warned_road_deer := false

func setup(g) -> void:
	game = g
	rng.seed = 77
	name = "Wildlife"
	g.add_child(self)
	var cy: float = g.cabin_y
	var T: Vector2 = g.TOWN
	var perches: Array[Vector3] = [
		Vector3(-13.0, cy + 1.18, 12.0), Vector3(13.0, cy + 1.18, 12.0), Vector3(13.0, cy + 1.18, -12.0),    # yard fence posts
		Vector3(1.5, cy + 4.12, 0.2),                                                                         # the cabin's roof ridge
		Vector3(T.x - 3.8, 2.64, T.y - 42.0),                                                                 # the Pinecrest sign
		Vector3(T.x - 19.0, 1.18, T.y - 42.0),                                                                # the diner's fence
	]
	for p in perches:
		_add_raven(p)

func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]

func _find_ap(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_ap(c)
		if r != null:
			return r
	return null

# ---- ravens ---------------------------------------------------------------------------------------------------------------

func _add_raven(p: Vector3) -> void:
	var r := Raven.new()
	r.node = Node3D.new()
	add_child(r.node)
	var m := _scene(RAVEN_PATH).instantiate() as Node3D
	m.scale = Vector3.ONE * RAVEN_SCALE
	r.node.add_child(m)
	r.perch = p
	r.node.global_position = p
	r.yaw = rng.randf() * TAU
	r.node.rotation.y = r.yaw
	ravens.append(r)

func _tick_raven(r: Raven, delta: float) -> void:
	var pl: Vector3 = game.player.global_position
	var d := Vector2(r.perch.x - pl.x, r.perch.z - pl.z).length()
	if r.state == "perched":
		r.turn_t -= delta
		if r.turn_t <= 0.0:
			r.turn_t = rng.randf_range(2.0, 7.0)
			r.yaw += rng.randf_range(-1.2, 1.2)
		r.node.rotation.y = lerp_angle(r.node.rotation.y, r.yaw, 1.0 - exp(-3.0 * delta))
		r.node.position.y = r.perch.y + 0.012 * sin(Time.get_ticks_msec() * 0.004 + r.perch.x)
		if d < 5.5 and r.node.visible:
			r.state = "flying"
			r.timer = 1.8
			var away := Vector3(r.perch.x - pl.x, 0.0, r.perch.z - pl.z)
			away = away.normalized() if away.length() > 0.01 else Vector3(1, 0, 0)
			r.yaw = atan2(away.x, away.z)
			var tw := create_tween()
			tw.set_parallel(true)
			tw.tween_property(r.node, "position", r.perch + away * 30.0 + Vector3(0, 9.0, 0), 1.8).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tw.tween_property(r.node, "rotation:y", r.yaw, 0.3)
	elif r.state == "flying":
		r.timer -= delta
		if r.timer <= 0.0:
			r.node.visible = false
			r.state = "gone"
			r.timer = rng.randf_range(45.0, 110.0)
	elif r.state == "gone":
		r.timer -= delta
		if r.timer <= 0.0 and d > 14.0:
			r.node.position = r.perch
			r.node.visible = true
			r.state = "perched"

# ---- deer and rabbits ----------------------------------------------------------------------------------------------------

func count(kind: String) -> int:
	var n := 0
	for b in beasts:
		if b.kind == kind:
			n += 1
	return n

## Fills the woods around the player straight away (tests, and the first moments of the game).
func force_fill() -> void:
	for kind in TARGETS:
		var guard := 0
		while count(kind) < int(TARGETS[kind]) and guard < 40:
			guard += 1
			_spawn_near(kind)

func _ok(p: Vector2) -> bool:
	if absf(p.x) > game.LIMIT - 30.0 or absf(p.y) > game.LIMIT - 30.0:
		return false
	if game.in_town(p, 12.0) or game.in_yard(p):
		return false
	if game.road_distance(p) < 9.0:
		return false
	return not game.tree_near(p, 1.2)

func _spawn_near(kind: String) -> bool:
	var pp: Vector3 = game.player.global_position
	for tries in 30:
		var a := rng.randf() * TAU
		var d := rng.randf_range(RING_MIN, RING_MAX)
		var p := Vector2(pp.x + cos(a) * d, pp.z + sin(a) * d)
		if _ok(p):
			_spawn(kind, p)
			return true
	return false

func _spawn(kind: String, p: Vector2) -> Beast:
	var spec: Dictionary = SPECIES[kind]
	var b := Beast.new()
	b.kind = kind
	b.root = Node3D.new()
	add_child(b.root)
	b.model = _scene(String(spec["path"])).instantiate() as Node3D
	b.model.scale = Vector3.ONE * float(spec["scale"])
	b.model.position.y = float(spec["lift"]) * float(spec["scale"])
	b.root.add_child(b.model)
	b.ap = _find_ap(b.model)
	if b.ap != null:
		for key in ["idle", "walk", "run"]:
			var an := b.ap.get_animation(String(spec[key]))
			if an != null:
				an.loop_mode = Animation.LOOP_LINEAR
	b.root.global_position = Vector3(p.x, game.ground_at(p.x, p.y), p.y)
	b.anchor = b.root.global_position
	b.timer = rng.randf_range(2.0, 8.0)
	_face(b, Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)))
	_play(b, "idle")
	beasts.append(b)
	return b

func _play(b: Beast, which: String) -> void:
	if b.ap == null:
		return
	var spec: Dictionary = SPECIES[b.kind]
	var name_ := String(spec[which])
	if b.anim == name_:
		return
	b.anim = name_
	b.ap.play(name_, 0.25)
	b.ap.speed_scale = 1.0

func _face(b: Beast, h: Vector3) -> void:
	if h.length() < 0.01:
		return
	b.heading = Vector3(h.x, 0.0, h.z).normalized()

func _remove(b: Beast) -> void:
	beasts.erase(b)
	b.root.queue_free()

## Moves along the heading, stepping around trees and keeping out of the town; returns false when the way is blocked.
func _move(b: Beast, dist: float) -> bool:
	var p := b.root.global_position
	var q := p + b.heading * dist
	var q2 := Vector2(q.x, q.z)
	if absf(q.x) > game.LIMIT - 20.0 or absf(q.z) > game.LIMIT - 20.0 or game.in_town(q2, 3.0) or game.tree_near(q2, 0.9) or Waterways.water_distance(q2) < 1.0 or (b.state != "flee" and game.road_distance(q2) < 5.0):
		var turn := rng.randf_range(0.9, 1.6) * (1.0 if rng.randf() < 0.5 else -1.0)
		b.heading = b.heading.rotated(Vector3.UP, turn)
		return false
	b.root.global_position = Vector3(q.x, game.ground_at(q.x, q.z), q.z)
	return true

func _flee(b: Beast, from: Vector3) -> void:
	var pos := b.root.global_position
	var away := Vector3(pos.x - from.x, 0.0, pos.z - from.z)
	b.heading = (away.normalized() if away.length() > 0.01 else Vector3(1, 0, 0)).rotated(Vector3.UP, rng.randf_range(-0.4, 0.4))
	b.state = "flee"
	b.timer = 3.5 if b.kind == "deer" else 2.5
	if b.body != null:
		b.body.queue_free()
		b.body = null
		b.road = false
	_play(b, "run")

func _threats() -> Array:
	var out: Array = []
	out.append(game.player.global_position)
	if absf(game.truck.v) > 1.5 and not game.driving:
		out.append(game.truck.global_position)
	elif game.driving:
		out.append(game.truck.global_position)
	return out

func _tick(b: Beast, delta: float, threats: Array) -> void:
	var pos := b.root.global_position
	var pl: Vector3 = game.player.global_position
	if Vector2(pos.x - pl.x, pos.z - pl.z).length() > DESPAWN:
		_remove(b)
		return
	var spec: Dictionary = SPECIES[b.kind]
	var near := 1e9
	var at := Vector3.ZERO
	for th: Vector3 in threats:
		var d := Vector2(pos.x - th.x, pos.z - th.z).length()
		if d < near:
			near = d
			at = th
	var limit := float(spec["flee"])
	if game.driving and absf(game.truck.v) > 4.0:
		limit *= 1.3
	if b.state in ["idle", "walk"] and near < limit:
		_flee(b, at)
	elif b.state == "road":
		b.timer -= delta
		var tr: Vector3 = game.truck.global_position
		var td := Vector2(pos.x - tr.x, pos.z - tr.z).length()
		if b.timer <= 0.0:
			var nearest: Vector2 = game.road_nearest(Vector2(pos.x, pos.z))
			var side := Vector3(pos.x - nearest.x, 0.0, pos.z - nearest.y)
			if side.length() < 0.2:
				side = Vector3(1, 0, 0)
			_flee(b, pos - side.normalized() * 2.0)
		return
	b.timer -= delta
	b.check_t -= delta
	match b.state:
		"idle":
			_play(b, "idle")
			if b.timer <= 0.0:
				if rng.randf() < 0.55:
					b.state = "walk"
					b.timer = rng.randf_range(3.0, 7.0)
					_face(b, Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)))
					_play(b, "walk")
				else:
					b.timer = rng.randf_range(3.0, 8.0)
		"walk":
			if Vector2(pos.x - b.anchor.x, pos.z - b.anchor.z).length() > 14.0:
				_face(b, Vector3(b.anchor.x - pos.x, 0, b.anchor.z - pos.z))
			_move(b, float(spec["walk_speed"]) * delta)
			if b.timer <= 0.0:
				b.state = "idle"
				b.timer = rng.randf_range(3.0, 8.0)
				_play(b, "idle")
		"flee":
			_move(b, float(spec["run_speed"]) * delta)
			if b.timer <= 0.0:
				b.anchor = b.root.global_position
				b.state = "walk"
				b.timer = 5.0
				_play(b, "walk")
	b.root.rotation.y = lerp_angle(b.root.rotation.y, atan2(b.heading.x, b.heading.z), 1.0 - exp(-8.0 * delta))

## Honk: animals close to the truck bolt, and a deer in the road moves on.
func honk(at: Vector3) -> void:
	for b in beasts:
		var p: Vector3 = b.root.global_position
		if Vector2(p.x - at.x, p.z - at.z).length() < 45.0 and b.state in ["idle", "walk", "road"]:
			_flee(b, at)

# ---- the deer in the road --------------------------------------------------------------------------------------------------

func has_road_deer() -> bool:
	for b in beasts:
		if b.road:
			return true
	return false

func spawn_road_deer(p: Vector2) -> Beast:
	var b := _spawn("deer", p)
	b.state = "road"
	b.road = true
	b.timer = rng.randf_range(12.0, 25.0)
	var nearest: Vector2 = game.road_nearest(p)
	var along := Vector3(1, 0, 0)
	var dir := (p - nearest)
	if dir.length() > 0.2:
		along = Vector3(-dir.y, 0, dir.x).normalized()
	_face(b, along)
	b.root.rotation.y = atan2(b.heading.x, b.heading.z)
	_play(b, "idle")
	b.body = StaticBody3D.new()
	b.body.collision_layer = 2                  ## the truck cannot pass; a person on foot walks round
	b.body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.7
	cap.height = 2.2
	cs.shape = cap
	cs.rotation_degrees.x = 90.0
	cs.position.y = 0.8
	b.body.add_child(cs)
	b.root.add_child(b.body)
	return b

func _road_event() -> void:
	if not game.driving:
		last_truck_pos = Vector3.INF
		return
	var tv: Vector3 = game.truck.global_position
	if last_truck_pos != Vector3.INF:
		road_travel += tv.distance_to(last_truck_pos)
	last_truck_pos = tv
	if road_travel > 260.0 and not has_road_deer():
		road_travel = 0.0
		if rng.randf() < 0.55:
			var fwd: Vector3 = -game.truck.global_transform.basis.z
			var p := Vector2(tv.x + fwd.x * 65.0, tv.z + fwd.z * 65.0)
			var q: Vector2 = game.road_nearest(p)
			if q.distance_to(p) <= 14.0 and not game.in_yard(q) and not game.in_town(q, 0.0):
				spawn_road_deer(q)
				game.hud.say("A deer is standing in the road ahead. Wait for it to move on, or honk (H).")

# ---- the loop --------------------------------------------------------------------------------------------------------------

func _balance() -> void:
	for kind in TARGETS:
		if count(kind) < int(TARGETS[kind]):
			_spawn_near(kind)

## One tick of everything (the game calls it every frame; tests call it with a fixed step).
func step(delta: float) -> void:
	var threats := _threats()
	for b in beasts.duplicate():
		_tick(b, delta, threats)
	for r in ravens:
		_tick_raven(r, delta)
	_road_event()
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = 3.0
		_balance()

func _process(delta: float) -> void:
	if game != null and game.player != null:
		step(minf(delta, 0.1))
