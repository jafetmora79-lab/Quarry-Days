extends SceneTree
## Headless checks of the Timberline prototype: survival numbers, forest, chopping, logs, furnace, sleeping, jump, town, minimap.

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
	ok(g.tree_pos.size() > 3000, "a thick forest (%d trees)" % g.tree_pos.size())
	ok(g.active.size() > 3, "trees near the player have colliders (%d)" % g.active.size())
	ok(absf(g.player.global_position.y - g.cabin_y) < 3.0 and g.cabin_y > 30.0, "player starts at the cabin high on the mountain (%.1f)" % g.cabin_y)
	# town: four shops, a road that is flat and reaches it
	ok(g.shops.size() >= 5 and g.shops.has("DINER") and g.shops.has("SAWMILL") and g.shops.has("CLOTHING") and g.shops.has("FURNITURE") and g.shops.has("TOOLS & SAWS"), "the town has its shops (%s)" % str(g.shops))
	ok(absf(g.height_at(g.TOWN.x, g.TOWN.y)) < 0.5 and g.cabin_y - g.height_at(g.TOWN.x, g.TOWN.y) > 40.0, "the town sits in the valley far below the cabin")
	ok(g.road_distance(Vector2(0, 14)) < 1.0 and g.road_distance(g.TOWN + Vector2(0, -36)) < 1.0, "the road leaves the cabin and reaches the town loop")
	# no floating houses: the ground under every building, yard and the plaza is level
	var worst := 0.0
	for fp in g.footprints:
		var hs: Array[float] = []
		for q in [fp.position, fp.end, Vector2(fp.position.x, fp.end.y), Vector2(fp.end.x, fp.position.y), fp.get_center()]:
			hs.append(g.height_at(q.x, q.y))
		worst = maxf(worst, hs.max() - hs.min())
	ok(g.footprints.size() > 15 and worst < 0.25, "every building sits on level ground (%d footprints, worst %.2f m)" % [g.footprints.size(), worst])
	var yard_h := [g.height_at(-13.0, -12.0), g.height_at(13.0, -12.0), g.height_at(-13.0, 12.0), g.height_at(13.0, 12.0)]
	ok(absf(yard_h.max() - yard_h.min()) < 0.25, "the cabin yard is level")
	ok(g.tree_grid.size() > 50 and g.mm_list.size() > 20, "forest is tiled for culling (%d tiles)" % g.mm_list.size())
	# minimap
	ok(g.hud.map_tex != null and g.mm_vp.size.x >= 128, "minimap has a picture")
	var p0: Vector3 = g.mm_cam.global_position
	g.player.global_position += Vector3(10, 0, 0)
	g._update_minimap()
	ok(absf(g.mm_cam.global_position.x - (p0.x + 10.0)) < 0.01, "minimap follows the player")
	g.player.global_position = Vector3(0, g.cabin_y + 0.4, 9.0)
	g._update_minimap()
	# jump
	for i in 30:
		await physics_frame
	ok(g.player.is_on_floor(), "player stands on the ground")
	ok(g.player.do_jump(), "can jump from the ground")
	var peak := 0.0
	var y0: float = g.player.global_position.y
	for i in 40:
		await physics_frame
		peak = maxf(peak, g.player.global_position.y - y0)
	ok(peak > 0.5 and peak < 1.6, "jump height is sensible (%.2f m)" % peak)
	ok(not g.player.do_jump() or g.player.is_on_floor(), "no double jump in the air")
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
	# chopping a tall tree: several hits fell it, it falls, leaves logs
	var idx: int = -1
	for k in g.active.keys():
		if g.tree_kind[k] == 0 and g.tree_scale[k] > 1.0:
			idx = k
			break
	if idx < 0:
		idx = g.active.keys()[0]
	var tree: ChoppableTree = g.active[idx]
	s.stamina = 100.0
	g.player.global_position = tree.global_position + Vector3(2, 1, 0)
	var r := ""
	var hits := 0
	while r != "felled" and hits < 12:
		s.stamina = 100.0
		r = g.apply_swing(tree)
		hits += 1
	ok(r == "felled" and hits >= 2 and hits <= 7, "a tree takes a few hits (%d)" % hits)
	ok(g.tree_alive[idx] == 0, "felled tree is gone from the forest")
	await create_timer(4.2).timeout
	var logs := get_nodes_in_group("log")
	ok(logs.size() >= 1, "felled tree leaves logs (%d)" % logs.size())
	# carry, split on the block, and feed the furnace with firewood
	s.fuel = 0.0
	ok(g.LOG_CAP == 3, "a man carries three logs")
	ok(g.apply_interact(logs[0]) == "picked", "pick up a log")
	ok(g.apply_interact(g.furnace) == "empty", "the furnace does not take whole logs")
	ok(g.apply_swing(g.block) == "empty", "nothing on the block yet")
	ok(g.apply_interact(g.block) == "placed" and g.block_loaded and g.logs_carried == 0, "set the log on the chopping block")
	s.stamina = 100.0
	ok(g.apply_swing(g.block) == "split" and g.firewood == 2 and not g.block_loaded, "one swing splits it into two pieces of firewood")
	ok(g.apply_interact(g.furnace) == "fed" and is_equal_approx(s.fuel, 30.0) and g.firewood == 1, "a piece of firewood is half an hour of fuel (%.1f)" % s.fuel)
	ok(g.apply_interact(g.furnace) == "fed" and is_equal_approx(s.fuel, 60.0), "two pieces make the hour a log used to give")
	ok(g.apply_interact(g.furnace) == "empty", "no firewood, nothing to add")
	g.firewood = 7
	g.block_loaded = true
	s.stamina = 100.0
	ok(g.apply_swing(g.block) == "full", "arms full of firewood")
	g.block_loaded = false
	g.firewood = 0
	g.logs_carried = 3
	ok(logs.size() < 2 or g.apply_interact(logs[1]) == "full", "hands full at the carry limit of three")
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
	var other: ChoppableTree = null
	for k in g.active.keys():
		other = g.active[k]
		break
	ok(other != null and g.apply_swing(other) == "tired", "too tired to swing")
	# soft boundary keeps the player in
	g.player.global_position = Vector3(300, 5, 0)
	g._physics_process(0.016)
	ok(absf(g.player.global_position.x) <= g.LIMIT + 0.01, "the map edge turns you back")
	# collapse brings you back safe
	s.warmth = 0.0
	g._physics_process(0.016)
	ok(s.warmth > 0.0, "collapse wakes you warmed up")
	s.minutes = 12.0 * 60.0
	ok(s.daylight() > 0.9 and not s.is_night(), "noon is bright")
	s.minutes = 2.0 * 60.0
	ok(s.is_night() and s.daylight() == 0.0, "02:00 is night")
	print("RESULT: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)
