extends SceneTree
## Headless checks of the Timberline prototype: survival numbers, chopping, logs, furnace, sleeping.

var fails := 0
var checks := 0

func ok(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		print("FAIL: ", msg)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var g: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	await process_frame
	await process_frame
	var s: Survival = g.s
	ok(g.trees.size() > 60, "forest has trees (%d)" % g.trees.size())
	ok(g.player.global_position.y < 3.0 and g.player.global_position.y > -1.0, "player starts on the plateau")
	# cold outside drains warmth, a lit furnace restores it
	s.warmth = 100.0
	var w0 := s.warmth
	for i in 600:
		s.step(1.0, false)
	ok(s.warmth < w0 - 20.0 and s.warmth > 0.0, "outside drains warmth gently (%.1f)" % s.warmth)
	s.fuel = 120.0
	for i in 30:
		s.step(1.0, true)
	ok(s.warmth > 50.0, "warm by a fire recovers (%.1f)" % s.warmth)
	# chopping a tree: 4 hits fell it, it leaves logs
	var tree: ChoppableTree = g.trees[0]
	s.stamina = 100.0
	g.player.global_position = tree.global_position + Vector3(2, 1, 0)
	var r := ""
	for i in 4:
		r = g.apply_swing(tree)
	ok(r == "felled", "four hits fell a tree (%s)" % r)
	for i in 80:
		await physics_frame
	await create_timer(1.2).timeout
	var logs := get_nodes_in_group("log")
	ok(logs.size() >= 2, "felled tree leaves logs (%d)" % logs.size())
	# carry and feed the furnace
	s.fuel = 0.0
	ok(g.apply_interact(logs[0]) == "picked", "pick up a log")
	ok(g.apply_interact(g.furnace) == "fed", "put the log into the furnace")
	ok(is_equal_approx(s.fuel, 60.0), "one log is an hour of fuel (%.1f)" % s.fuel)
	ok(g.apply_interact(g.furnace) == "empty", "no log, nothing to add")
	# carry limit
	g.logs_carried = 2
	ok(g.apply_interact(logs[1]) == "full", "hands full at the carry limit")
	g.logs_carried = 0
	# hunger and food
	s.hunger = 20.0
	g.apply_interact(g.food)
	ok(s.hunger > 45.0 and g.cans == 2, "canned food fills hunger (%.1f)" % s.hunger)
	# sleeping needs warmth and skips to morning
	s.warmth = 30.0
	ok(g.apply_interact(g.bed) == "cold", "too cold to sleep")
	s.warmth = 90.0
	s.minutes = 22.0 * 60.0
	var d0 := s.day()
	ok(g.apply_interact(g.bed) == "slept", "sleep")
	ok(s.day() == d0 + 1 and absf(s.time_of_day() - Survival.SUNRISE) < 1.0, "wake at sunrise the next day")
	# stamina limits chopping
	s.stamina = 3.0
	ok(g.apply_swing(g.trees[1]) == "tired", "too tired to swing")
	# collapse brings you back safe
	s.warmth = 0.0
	g._physics_process(0.016)
	ok(s.warmth > 0.0, "collapse wakes you warmed up")
	# clock helpers
	s.minutes = 12.0 * 60.0
	ok(s.daylight() > 0.9 and not s.is_night(), "noon is bright")
	s.minutes = 2.0 * 60.0
	ok(s.is_night() and s.daylight() == 0.0, "02:00 is night")
	print("RESULT: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)
