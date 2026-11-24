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
	OS.set_environment("TIMBERLINE_FRESH", "1")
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
	ok(g.econ.log_cap() == 3, "a man carries three logs")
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
	# --- money, shops, breakfast
	g.logs_carried = 0
	g.firewood = 0
	var e: Economy = g.econ
	e.money = 25
	ok(e.log_price(0) == 8 and e.piece_price(0) == 5, "wood sells for modest money")
	ok(e.piece_price(0) * 2 > e.log_price(0), "splitting a log earns more than selling it whole")
	ok(e.log_price(300) <= int(round(8 * 1.5)), "winter prices plateau")
	g.logs_carried = 2
	g.firewood = 4
	var m0 := e.money
	ok(g.shop_action("sawmill", "sell_all").begins_with("Sold 6"), "sell everything at the sawmill")
	ok(e.money == m0 + 2 * 8 + 4 * 5 and g.logs_carried == 0 and g.firewood == 0, "money added (%d)" % e.money)
	# the mill only pays full price for so much a day
	e.sold_today = 0
	e.sold_day = s.day()
	var q := e.quota()
	var pay := e.mill_pay(q + 10, 10, s.day())
	ok(pay == q * 10 + int(round(10 * 10 * 0.3)), "past the daily quota the mill pays 30 percent (%d)" % pay)
	ok(e.mill_pay(5, 10, s.day() + 1) == 50, "a new day, a fresh quota")
	var tr0 := e.trust
	e.trust = 5
	ok(e.quota() > 10 and e.quota() <= 30, "the diner owner's trust raises the quota (%d)" % e.quota())
	e.trust = tr0
	e.sold_today = 0
	e.sold_day = -1
	# gear is a small side thing
	e.money = 300
	ok(g.shop_action("clothing", "parka").begins_with("You'll need"), "the parka needs the coat first")
	ok(g.shop_action("clothing", "coat").begins_with("Bought") and e.money == 80 and absf(s.cold_mult - 0.7) < 0.001, "buy the coat, the cold gets through less")
	ok(g.shop_action("clothing", "coat").begins_with("You already"), "cannot buy twice")
	ok(g.shop_action("tools", "felling_axe").begins_with("You can't afford"), "too poor for the axe")
	ok(g.shop_action("tools", "maul").begins_with("You'll need"), "the maul needs the workshop")
	e.money = 3000
	g.shop_action("tools", "felling_axe")
	g.shop_action("tools", "carrier")
	ok(e.axe_damage() == 35.0 and e.log_cap() == 6 and g.hud.log_cap == 6, "axe and carrier change the numbers")
	# the house is the real goal
	e.money = 200000
	ok(g.shop_action("furniture", "insul").begins_with("You'll need"), "insulation needs the sealed cabin first")
	var rate0 := s.fuel_rate
	g.shop_action("furniture", "seal")
	ok(absf(s.fuel_rate - 0.85) < 0.001 and s.fuel_rate < rate0, "sealing the cabin: the furnace burns less")
	g.shop_action("furniture", "insul")
	ok(absf(s.fuel_rate - 0.7) < 0.001, "insulation: less again")
	ok(g.shop_action("furniture", "lodge").begins_with("You'll need"), "the lodge needs the whole house first")
	g.shop_action("furniture", "windows")
	ok(absf(s.fuel_rate - 0.6) < 0.001 and s.warm_mult > 1.1 and g.placed.has("windows"), "windows: cheaper to heat, warmer room, visible")
	g.shop_action("furniture", "furnace2")
	ok(s.fuel_max == 960.0 and g.placed.has("furnace2"), "cast-iron furnace holds twice the wood")
	ok(g.hud.firewood_cap == 8, "firewood capacity before the porch")
	g.shop_action("furniture", "porch")
	ok(g.hud.firewood_cap == 12 and e.firewood_cap() == 12 and g.placed.has("porch"), "porch and woodshed: carry more firewood")
	ok(e.split_yield() == 2, "two pieces a log before the workshop")
	g.shop_action("furniture", "workshop")
	ok(e.split_yield() == 3 and g.placed.has("workshop"), "workshop: every log splits into three pieces")
	ok(g.shop_action("tools", "maul").begins_with("Bought") and e.split_cost() == 4.0, "now the maul can be bought")
	var cans0: int = g.cans
	g.shop_action("furniture", "cellar")
	ok(g.cans == cans0 + 6, "root cellar: more food to fall back on")
	g.shop_action("furniture", "bedroom")
	ok(s.sleep_buff == 300.0, "bedroom: you wake rested")
	ok(g.shop_action("furniture", "lodge").begins_with("Bought") and g.placed.has("lodge"), "finish the lodge")
	ok(e.money < 200000 - 20000, "the whole house costs a lot")
	g.shop_action("furniture", "clock")
	g.shop_action("furniture", "rug")
	ok(g.placed.has("clock") and g.placed.has("rug"), "bought furniture appears in the cabin")
	# the fuel really lasts longer in a sealed house
	s.fuel = 400.0
	s.fuel_rate = 1.0
	for i in 100:
		s.step(1.0, false)
	var burned_bare := 400.0 - s.fuel
	s.fuel = 400.0
	s.fuel_rate = 0.6
	for i in 100:
		s.step(1.0, false)
	ok(400.0 - s.fuel < burned_bare * 0.7, "a sealed house burns less wood (%.0f vs %.0f)" % [400.0 - s.fuel, burned_bare])
	s.fuel_rate = e.fuel_rate()
	# the coat really slows the cold
	s.buff = 0.0
	s.warmth = 100.0
	s.cold_mult = 1.0
	for i in 300:
		s.step(1.0, false)
	var plain := s.warmth
	s.warmth = 100.0
	s.cold_mult = 0.7
	for i in 300:
		s.step(1.0, false)
	ok(s.warmth > plain + 5.0, "warmer with a coat (%.1f vs %.1f)" % [s.warmth, plain])
	s.cold_mult = e.cold_mult()
	# diner
	e.money = 30
	s.hunger = 10.0
	var msg: String = g.shop_action("diner", "breakfast")
	ok(s.hunger >= 79.0 and s.buff > 200.0 and e.money == 24 and e.trust >= 1, "breakfast: fed, warm, paid, trust grows")
	ok(msg.length() > 20, "the owner says something")
	e.money = 3
	s.hunger = 5.0
	g.shop_action("diner", "breakfast")
	ok(s.hunger > 30.0 and e.money == 3, "broke? the owner feeds you anyway")
	var tr1 := e.trust
	g.shop_action("diner", "breakfast")
	ok(e.trust == tr1, "trust grows once per day, not per plate")
	# your land: only the woods on the Harlan land can be cut
	var far := -1
	for i in g.tree_pos.size():
		if g.tree_pos[i].z > g.PROPERTY_Z + 30.0 and g.tree_pos[i].z < g.PROPERTY_Z + 120.0:
			far = i
			break
	ok(far >= 0, "there are woods beyond your land")
	g.player.global_position = Vector3(g.tree_pos[far].x, g.tree_pos[far].y + 1.0, g.tree_pos[far].z + 3.0)
	g._refresh_trees()
	ok(g.active.has(far), "its collider exists next to it")
	g.s.stamina = 100.0
	ok(g.apply_swing(g.active[far]) == "not_yours" and g.tree_alive[far] == 1, "the town's trees cannot be cut")
	ok(g.prompt_for(g.active[far]) == "Not your land", "the prompt says so")
	ok(g.on_own_land(Vector3(0, 0, 50)) and not g.on_own_land(Vector3(0, 0, 300)), "your land ends before the town")
	g.player.global_position = Vector3(0, g.cabin_y + 0.4, 9.0)
	g._refresh_trees()
	# logs trapped in the ground are lifted out
	var lg: RigidBody3D = g.spawn_log(Vector3(12.0, g.height_at(12.0, 14.0) - 2.5, 14.0))
	g.rescue_logs()
	ok(lg.global_position.y > g.height_at(12.0, 14.0) - 0.5, "a log buried in the snow is rescued")
	lg.queue_free()
	# the shop window
	g.open_shop("tools")
	await process_frame
	ok(g.shop_menu.visible and g.menu_open and g.player.locked, "the shop window opens and freezes the player")
	g.shop_menu.close_menu()
	await process_frame
	ok(not g.menu_open and not g.player.locked and not paused, "closing it gives control back")
	ok(g.shop_menu.list_box.get_child_count() >= 0, "the list exists")
	# hunger and food
	s.hunger = 20.0
	g.cans = 3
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
	# --- the map only fills in where you have been
	var fm := FogMap.new()
	ok(fm.explored_cells() == 0, "a new map: nothing seen")
	fm.reveal(300.0, -200.0, 40.0)
	ok(fm.explored_at(300.0, -200.0) and not fm.explored_at(-300.0, 200.0), "walking reveals only the ground nearby")
	var cells := fm.explored_cells()
	fm.reveal(330.0, -200.0, 40.0)
	ok(fm.explored_cells() > cells, "moving on reveals more")
	var fm2 := FogMap.new()
	fm2.from_base64(fm.to_base64())
	ok(fm2.explored_cells() == fm.explored_cells(), "the map survives being saved and loaded")
	ok(g.fog.explored_at(0.0, 0.0), "the cabin's surroundings are known from the start")
	ok(not g.fog.explored_at(g.TOWN.x, g.TOWN.y), "the town is not known until you get there")
	g.fog.reveal(g.TOWN.x, g.TOWN.y, 30.0)
	ok(g.fog.explored_at(g.TOWN.x, g.TOWN.y), "reaching the town puts it on the map")
	# --- saving and loading
	g.save_path = "user://test_save.json"
	g.s.minutes = 5000.0
	g.s.warmth = 61.0
	g.s.fuel = 123.0
	g.econ.money = 777
	g.econ.owned["coat"] = true
	g.cans = 1
	g.logs_carried = 2
	g.firewood = 5
	g.tree_alive[7] = 0
	ok(g.save_game() and FileAccess.file_exists("user://test_save.json"), "the game writes a save file")
	g.s.minutes = 10.0
	g.s.warmth = 1.0
	g.econ.money = 1
	g.econ.owned.clear()
	g.cans = 3
	g.firewood = 0
	g.logs_carried = 0
	g.tree_alive[7] = 1
	g.fog = FogMap.new()
	ok(g.load_game(), "the game reads it back")
	ok(g.s.minutes == 5000.0 and g.s.warmth == 61.0 and g.s.fuel == 123.0, "time, warmth and fuel come back")
	ok(g.econ.money == 777 and g.econ.has("coat") and absf(g.s.cold_mult - 0.7) < 0.001, "money and the coat come back, and the coat works")
	ok(g.cans == 1 and g.logs_carried == 2 and g.firewood == 5, "what you carry comes back")
	ok(g.tree_alive[7] == 0, "a tree you cut stays cut")
	ok(g.fog.explored_at(g.TOWN.x, g.TOWN.y), "the map you uncovered comes back")
	g.delete_save()
	ok(not FileAccess.file_exists("user://test_save.json"), "starting over deletes the save")
	g.save_path = "user://timberline_save.json"
	# --- the pause menu
	g.open_pause()
	await process_frame
	ok(g.pause_menu.visible and paused and g.player.locked and g.menu_open, "Esc opens the pause menu and freezes the game")
	g.pause_menu.close_menu()
	await process_frame
	ok(not paused and not g.player.locked and not g.menu_open, "resume gives control back")
	print("RESULT: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)
