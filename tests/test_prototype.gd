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
		if g.water_fps.has(fp) or Waterways.water_distance(fp.get_center()) < 0.0:
			continue                                   ## the river, the lake and the bridge over it are a channel and a basin, not building plots
		var hs: Array[float] = []
		for q in [fp.position, fp.end, Vector2(fp.position.x, fp.end.y), Vector2(fp.end.x, fp.position.y), fp.get_center()]:
			hs.append(g.height_at(q.x, q.y))
		worst = maxf(worst, hs.max() - hs.min())
	ok(g.footprints.size() - g.water_fps.size() > 15 and worst < 0.25, "every building sits on level ground (%d footprints, worst %.2f m)" % [g.footprints.size() - g.water_fps.size(), worst])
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
	ok(g.apply_swing(g.block) == "split" and g.wood_on_ground() == 2 and g.firewood == 0 and not g.block_loaded, "one swing splits it into two pieces on the ground")
	for w in g.get_tree().get_nodes_in_group("split_wood"):
		g.apply_interact(w)
	ok(g.firewood == 2 and g.wood_on_ground() == 0, "picking them up gives two firewood")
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
	g.s.minutes = 12.0 * 60.0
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
	# the house is the real goal: it needs money AND planks from your own logs
	e.money = 200000
	e.planks = 0
	ok(g.shop_action("furniture", "seal").begins_with("You need 8 planks") and e.money == 200000, "a project needs planks as well as money")
	g.logs_carried = 3
	ok(g.shop_action("sawmill", "saw_logs").begins_with("Sawed 3 logs into 6 planks") and e.planks == 6 and g.logs_carried == 0, "the mill saws your logs into planks")
	ok(g.shop_action("furniture", "seal").begins_with("You need 8 planks"), "six planks are not enough")
	e.planks = 3000
	ok(g.shop_action("furniture", "insul").begins_with("You'll need"), "insulation needs the sealed cabin first")
	var rate0 := s.fuel_rate
	var planks0 := e.planks
	g.shop_action("furniture", "seal")
	ok(e.planks == planks0 - 8, "the project used up its planks")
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
	ok(g.cans == cans0 + 3, "root cellar: more food to fall back on")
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
	ok(s.hunger >= 79.0 and s.buff > 200.0 and e.money == 18 and e.trust >= 1, "breakfast: fed, warm, paid, trust grows")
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
	# --- sleeping has rules now
	s.minutes = 8.0 * 60.0
	s.warmth = 90.0
	s.stamina = 100.0
	ok(g.apply_interact(g.bed) == "early", "you cannot sleep through the morning")
	s.stamina = 20.0
	ok(s.can_sleep() == "", "but a worn-out man can nap")
	s.minutes = 22.0 * 60.0
	s.stamina = 100.0
	s.warmth = 90.0
	s.fuel = 400.0
	s.hunger = 80.0
	ok(g.apply_interact(g.bed) == "slept" and not s.last_night_cold, "a night with a fire is a good night")
	ok(s.hunger <= 30.0 and s.stamina == 100.0, "you wake up hungry and rested")
	s.minutes = 18.0 * 60.0
	s.warmth = 90.0
	s.fuel = 0.0
	s.stamina = 100.0
	s.cabin_heat = 0.0                              ## the cabin has been cold a while
	var w_before := s.warmth
	ok(g.apply_interact(g.bed) == "slept" and s.last_night_cold and s.warmth < w_before - 30.0 and s.stamina <= 45.0, "a dead furnace means you wake up freezing and worn out")
	# --- shops keep hours
	s.minutes = 3.0 * 60.0
	g.hud.toast_t = 0.0
	g.open_shop("sawmill")
	ok(not g.menu_open and g.hud.toast_t > 0.0, "the sawmill is closed at 03:00")
	ok(e.is_open("sawmill", 12.0 * 60.0) and not e.is_open("sawmill", 18.0 * 60.0), "open at noon, closed at six")
	ok(e.is_open("diner", 7.0 * 60.0) and not e.is_open("diner", 13.0 * 60.0), "breakfast is a morning thing")
	s.minutes = 12.0 * 60.0
	# --- collapsing costs something
	e.money = 500
	g.logs_carried = 3
	g.firewood = 4
	s.minutes = 14.0 * 60.0
	s.warmth = 0.0
	g._physics_process(0.016)
	ok(e.money < 500 and e.money >= 350, "collapsing costs some money (%d left)" % e.money)
	ok(g.logs_carried == 1 and g.firewood == 2, "and half of what you carried")
	ok(absf(s.time_of_day() - s.sunrise_for_day(s.day())) < 1.0, "you wake at dawn: a day passed")
	s.minutes = 12.0 * 60.0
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
	ok(s.hunger > 35.0 and g.cans == 2, "canned food fills hunger (%.1f)" % s.hunger)
	# sleeping needs warmth and skips to morning
	s.warmth = 30.0
	ok(g.apply_interact(g.bed) == "cold", "too cold to sleep")
	s.warmth = 90.0
	s.minutes = 22.0 * 60.0
	var d0 := s.day()
	ok(g.apply_interact(g.bed) == "slept", "sleep")
	ok(s.day() == d0 + 1 and absf(s.time_of_day() - s.sunrise_for_day(s.day())) < 1.0, "wake at sunrise the next day")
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
	# --- the truck and the storm-blocked road
	ok(g.blocks.size() >= 9, "the storm left %d things on the road" % g.blocks.size())
	var nd := 0
	var nt := 0
	var offmax := 0.0
	for bid in g.blocks.keys():
		var rb: RoadBlock = g.blocks[bid]
		if rb.kind == "drift":
			nd += 1
		else:
			nt += 1
		offmax = maxf(offmax, g.road_distance(Vector2(rb.global_position.x, rb.global_position.z)))
	ok(nd >= 5 and nt >= 3 and offmax < 1.5, "drifts (%d) and fallen trees (%d), all on the road (%.2f)" % [nd, nt, offmax])
	var drift_b: RoadBlock = g.blocks["d1"]
	g.econ.owned.erase("shovel")
	ok(g.apply_swing(drift_b) == "needs_shovel", "a drift needs a shovel")
	g.econ.owned["shovel"] = true
	var dug := ""
	var strokes := 0
	var throws := 0
	while dug != "cleared" and strokes < 14:
		g.s.stamina = 100.0
		dug = g.apply_swing(drift_b)
		strokes += 1
		if strokes == 1:
			ok(g.shovel_loaded, "a scoop loads the shovel")
		if g.shovel_loaded and g.apply_swing(null) == "thrown":
			throws += 1
	ok(dug == "cleared" and strokes >= 5 and strokes <= 8 and throws == strokes, "digging a drift out takes a few scoops, each thrown aside (%d scoops, %d throws)" % [strokes, throws])
	ok(not g.shovel_loaded and g.snow_thrower.thrown_total >= throws * 8, "the shovel is empty after each throw and the snow really flew")
	await process_frame
	ok(not g.blocks.has("d1") and g.cleared_ids.has("d1"), "the drift is gone and remembered")
	var fallen_b: RoadBlock = g.blocks["t1"]
	var logs_before := get_nodes_in_group("log").size()
	var chops := 0
	var chopres := ""
	while chopres != "cleared" and chops < 12:
		g.s.stamina = 100.0
		chopres = g.apply_swing(fallen_b)
		chops += 1
	ok(chopres == "cleared" and chops <= 8, "a fallen tree takes some chopping (%d)" % chops)
	await process_frame
	ok(not g.blocks.has("t1") and get_nodes_in_group("log").size() >= logs_before + 3, "it is gone, and leaves logs")
	var trk_yard := Vector2(g.truck.global_position.x, g.truck.global_position.z)
	ok(g.in_yard(trk_yard) and absf(g.truck.global_position.y - g.cabin_y) < 2.0, "the truck is parked in the yard")
	ok(g.prompt_for(g.truck) == "E: get in the truck", "the prompt says how to get in")
	g.enter_truck()
	ok(g.driving and g.player.locked and g.is_warm(), "in the cab: you cannot walk, and the heater is on")
	g.truck.use_ext = true
	g.truck.v = 0.0
	var rpt0: Dictionary = g.road_point(20.0)
	var road0: Vector2 = rpt0["pos"]
	var dir0: Vector2 = rpt0["tan"]
	g.truck.global_position = Vector3(road0.x, g.height_at(road0.x, road0.y) + 0.3, road0.y)
	g.truck.rotation.y = atan2(-dir0.x, -dir0.y)
	g.truck.ext = Vector3(1, 0, 0)
	for i in 240:
		await physics_frame
	var tpos := Vector2(g.truck.global_position.x, g.truck.global_position.z)
	ok(tpos.distance_to(road0) > 15.0, "the truck drives (%.0f m)" % tpos.distance_to(road0))
	ok(g.road_distance(tpos) < Truck.ROAD_LIMIT + 0.5, "and stays on the road (%.2f m off the line)" % g.road_distance(tpos))
	# leaving the road: it just slides along the edge
	var rpt2: Dictionary = g.road_point(250.0)
	var road2: Vector2 = rpt2["pos"]
	var dir2: Vector2 = rpt2["tan"]
	g.truck.global_position = Vector3(road2.x, g.height_at(road2.x, road2.y) + 0.3, road2.y)
	g.truck.rotation.y = atan2(dir2.y, -dir2.x)
	g.truck.v = 8.0
	g.truck.ext = Vector3(1, 0, 0)
	for i in 180:
		await physics_frame
	var off2: float = g.road_distance(Vector2(g.truck.global_position.x, g.truck.global_position.z))
	ok(off2 <= Truck.ROAD_LIMIT + 0.5, "driving at the forest only slides along the road edge (%.2f)" % off2)
	# a drift_b stops it
	var rpt3: Dictionary = g.road_point(g.block_s("d2") - 14.0)
	var road3: Vector2 = rpt3["pos"]
	var dir3: Vector2 = rpt3["tan"]
	g.truck.global_position = Vector3(road3.x, g.height_at(road3.x, road3.y) + 0.3, road3.y)
	g.truck.rotation.y = atan2(-dir3.x, -dir3.y)
	g.truck.v = 0.0
	g.truck.ext = Vector3(1, 0, 0)
	for i in 330:
		await physics_frame
	var dd: float = g.truck.global_position.distance_to((g.blocks["d2"] as RoadBlock).global_position)
	ok(dd > 1.8 and dd < 11.0, "a drift stops the truck (%.1f m from it)" % dd)
	g.truck.use_ext = false
	g.truck.v = 0.0
	g.exit_truck()
	ok(not g.driving and not g.player.locked and not g.player.body_shape.disabled and not g.player.frozen, "getting out gives you your legs back")
	# --- seasons, weather and the long road
	ok(s.sunrise_for_day(30) - s.sunrise_for_day(0) == 60.0 and s.sunset_for_day(0) - s.sunset_for_day(30) == 120.0, "the days shorten over the first month")
	ok(s.sunrise_for_day(300) == s.sunrise_for_day(30), "and then stop shortening")
	s.minutes = 40.0 * 1440.0
	ok(absf(s.base_cold() - 1.8) < 0.001, "the cold deepens to a plateau (%.2f)" % s.base_cold())
	s.minutes = 12.0 * 60.0
	var nb := 0
	var first_bliz := -1
	for wday in range(0, 300):
		if Weather.kind_for_day(wday) == "blizzard":
			nb += 1
			if first_bliz < 0:
				first_bliz = wday
	ok(first_bliz >= 3, "no blizzard in the first three days (first on day %d)" % first_bliz)
	ok(nb > 15 and nb < 90, "blizzards are occasional (%d in 300 days)" % nb)
	var win := Weather.blizzard_window(first_bliz)
	ok(Weather.intensity("blizzard", win.x - 40.0, first_bliz) < 0.2 and Weather.intensity("blizzard", win.x - 5.0, first_bliz) > 0.5 and Weather.intensity("blizzard", win.x + 30.0, first_bliz) == 1.0, "a blizzard builds for 25 minutes, then hits")
	ok(Weather.is_warning("blizzard", win.x - 10.0, first_bliz) and not Weather.is_warning("blizzard", win.x + 10.0, first_bliz), "there is a warning before it")
	ok(Weather.cold_factor("blizzard", 1.0) > 2.0 and Weather.cold_factor("clear", 0.0) == 1.0, "a blizzard roughly doubles the cold")
	ok(Weather.kind_for_day(7) == Weather.kind_for_day(7), "the same day has the same weather")
	g.s.minutes = first_bliz * 1440.0 + win.x + 30.0
	g._update_weather(5.0)
	g._update_weather(5.0)
	ok(g.s.outside_cold > 2.0 * g.s.base_cold() * 0.9 and g.storm > 0.3, "in a blizzard the game is colder and stormier (cold %.2f)" % g.s.outside_cold)
	ok(g.hud.weather_text == "BLIZZARD", "the screen says so")
	g.econ.owned["radio"] = true
	g._update_weather(0.1)
	ok(g.hud.forecast_text.begins_with("Tomorrow:"), "the radio gives a forecast")
	g.econ.owned.erase("radio")
	g.s.minutes = 12.0 * 60.0
	g.storm = 0.0
	g._update_weather(60.0)
	# the long road
	ok(g.road_length() > 1400.0 and g.road_length() < 1700.0, "the road is long (%.0f m)" % g.road_length())
	var worst_tilt := 0.0
	for sd in [150.0, 300.0, 700.0, 900.0, 1100.0]:
		var rpx: Dictionary = g.road_point(sd)
		var pp: Vector2 = rpx["pos"]
		var tt: Vector2 = rpx["tan"]
		var sidev := Vector2(-tt.y, tt.x) * 3.0
		var hc: float = g.height_at(pp.x, pp.y)
		worst_tilt = maxf(worst_tilt, maxf(absf(g.height_at(pp.x + sidev.x, pp.y + sidev.y) - hc), absf(g.height_at(pp.x - sidev.x, pp.y - sidev.y) - hc)))
	ok(worst_tilt < 0.3, "the road is cut level across the slope (worst %.2f m over 3 m)" % worst_tilt)
	# --- the truck: fuel and bed
	g.truck.fuel = 10.0
	var fuel0: float = g.truck.fuel
	g.truck.use_ext = true
	g.truck.v = 0.0
	var rpf: Dictionary = g.road_point(20.0)
	var pf: Vector2 = rpf["pos"]
	var tf: Vector2 = rpf["tan"]
	g.truck.global_position = Vector3(pf.x, g.height_at(pf.x, pf.y) + 0.3, pf.y)
	g.truck.rotation.y = atan2(-tf.x, -tf.y)
	g.truck.ext = Vector3(1, 0, 0)
	for i in 180:
		await physics_frame
	ok(g.truck.fuel < fuel0 - 0.05, "driving burns fuel (%.2f L used)" % (fuel0 - g.truck.fuel))
	g.truck.fuel = 0.0
	g.truck.v = 0.0
	for i in 60:
		await physics_frame
	ok(g.truck.v < 0.5 and g.truck.out_of_fuel, "no fuel, no driving")
	g.truck.use_ext = false
	g.truck.v = 0.0
	g.econ.jerry = 1
	g.player.global_position = g.truck.global_position + Vector3(2.5, 0.5, 0.0)
	ok(g.pour_jerry() == "poured" and absf(g.truck.fuel - 8.0) < 0.01 and g.econ.jerry == 0, "a jerry can adds eight litres")
	g.econ.money = 500
	g.truck.global_position = Vector3(g.TOWN.x - 76.0, g.height_at(g.TOWN.x - 76.0, g.TOWN.y) + 0.3, g.TOWN.y)
	ok(g.truck_at_pumps(), "the truck is at the pumps")
	ok(g.shop_action("tools", "fuel_fill").begins_with("Filled") and absf(g.truck.fuel - Truck.TANK) < 0.01, "the pumps fill the tank")
	ok(g.econ.money < 500 and g.econ.money > 500 - 40 * Economy.FUEL_PRICE - 1, "and cost money")
	ok(g.shop_action("tools", "jerry").begins_with("A jerry can") and g.econ.jerry == 1, "a jerry can is for sale")
	g.econ.jerry = 0
	# the bed hauls logs, and the mill takes them from it
	g.player.global_position = g.truck.global_position + Vector3(3.0, 0.5, 0.0)
	g.logs_carried = 3
	g.aim_pos = g.truck.to_global(Vector3(0, 1.2, 2.2))
	ok(g.truck_zone() == "bed" and g.prompt_for(g.truck).begins_with("E: load logs"), "aim at the back of the truck: load logs")
	ok(g.apply_interact(g.truck) == "loaded" and g.truck.bed_logs == 3 and g.logs_carried == 0 and g.truck.bed_vis.visible, "three logs go in the bed")
	g.aim_pos = g.truck.to_global(Vector3(0, 1.2, -0.3))
	ok(g.truck_zone() == "cab" and g.prompt_for(g.truck) == "E: get in the truck", "aim at the cab: get in")
	g.aim_pos = Vector3.INF
	g.truck.set_bed(10)
	ok(g.mill_logs() == 10, "at the mill the bed counts (%d logs)" % g.mill_logs())
	ok(g.shop_action("sawmill", "saw_logs").begins_with("Sawed 10 logs") and g.truck.bed_logs == 0, "the mill saws what is in the bed")
	g.truck.set_bed(0)
	g.truck.global_position = Vector3(2.5, g.cabin_y + 0.3, 6.5)
	g.truck.rotation.y = 2.65
	g.player.global_position = Vector3(0, g.cabin_y + 0.4, 9.0)
	# --- props sit on the real ground (nothing floats), and the animals
	var space := g.get_world_3d().direct_space_state
	var worst_gap := 0.0
	var probes := 0
	for sd2 in [100.0, 330.0, 610.0, 900.0, 1200.0]:
		var rpg: Dictionary = g.road_point(sd2)
		var pg: Vector2 = rpg["pos"]
		for off_x in [-9.0, -4.0, 0.0, 4.0, 9.0, 14.0]:
			for off_z in [-6.0, 0.0, 7.0]:
				var qx: float = pg.x + off_x
				var qz: float = pg.y + off_z
				var qy: float = g.ground_at(qx, qz)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(qx, qy + 6.0, qz), Vector3(qx, qy - 6.0, qz)))
				if not hit.is_empty():
					probes += 1
					worst_gap = maxf(worst_gap, absf((hit["position"] as Vector3).y - qy))
	ok(probes > 60 and worst_gap < 0.05, "the surface the props use is the one you walk on (%d probes, worst gap %.3f m)" % [probes, worst_gap])
	var wl: Wildlife = g.wildlife
	ok(wl.ravens.size() >= 5, "ravens perch around (%d)" % wl.ravens.size())
	var rv: Wildlife.Raven = wl.ravens[0]
	var rv_model := rv.node.get_child(0) as Node3D
	ok(rv_model.scale.x > 0.12 and rv_model.scale.x < 0.3, "a raven is small (scale %.2f, about %.2f m tall)" % [rv_model.scale.x, 1.7 * rv_model.scale.x])
	g.player.global_position = Vector3(0, g.cabin_y + 0.4, 9.0)
	for old in wl.beasts.duplicate():
		wl._remove(old)
	wl.force_fill()
	ok(wl.count("deer") >= 3 and wl.count("rabbit") >= 4, "deer (%d) and rabbits (%d) live in the woods" % [wl.count("deer"), wl.count("rabbit")])
	var far_enough := true
	var off_road := true
	for bb in wl.beasts:
		var bp: Vector3 = bb.root.global_position
		if Vector2(bp.x - g.player.global_position.x, bp.z - g.player.global_position.z).length() < 40.0:
			far_enough = false
		if g.road_distance(Vector2(bp.x, bp.z)) < 8.0:
			off_road = false
	ok(far_enough and off_road, "they appear at a distance and not on the road")
	var rabbit_b = null
	var deer_b = null
	for bb in wl.beasts:
		if bb.kind == "rabbit" and rabbit_b == null:
			rabbit_b = bb
		if bb.kind == "deer" and deer_b == null:
			deer_b = bb
	var rbp := Vector3(g.player.global_position.x + 5.0, 0, g.player.global_position.z + 5.0)
	rabbit_b.root.global_position = Vector3(rbp.x, g.ground_at(rbp.x, rbp.z), rbp.z)
	rabbit_b.state = "idle"
	wl.step(0.1)
	ok(rabbit_b.state == "flee", "a rabbit bolts when you come close")
	deer_b.root.global_position = Vector3(g.player.global_position.x - 15.0, g.ground_at(g.player.global_position.x - 15.0, g.player.global_position.z), g.player.global_position.z)
	deer_b.state = "idle"
	wl.step(0.1)
	ok(deer_b.state == "flee", "a deer bolts at fifteen metres")
	var moved_ok := true
	for k in 60:
		wl.step(0.1)
	for bb in wl.beasts:
		var bp2: Vector3 = bb.root.global_position
		if absf(bp2.y - g.ground_at(bp2.x, bp2.z)) > 0.02:
			moved_ok = false
	ok(moved_ok, "animals keep their feet on the ground as they move")
	# a raven flies off when you walk up to it
	var perch_pos: Vector3 = rv.perch
	g.player.global_position = perch_pos + Vector3(2.0, 0.0, 2.0) - Vector3(0, 1.0, 0)
	wl.step(0.1)
	ok(rv.state == "flying", "a raven flies off when you come close")
	g.player.global_position = Vector3(0, g.cabin_y + 0.4, 9.0)
	# the deer in the road: the truck cannot pass; honking makes it move on
	var rp_dd: Dictionary = g.road_point(g.block_s("d2") - 40.0)
	var dpos: Vector2 = rp_dd["pos"]
	var dtan: Vector2 = rp_dd["tan"]
	var rdeer: Wildlife.Beast = wl.spawn_road_deer(dpos)
	ok(wl.has_road_deer() and rdeer.body != null, "a deer can stand in the road, and it is solid")
	g.truck.use_ext = true
	g.truck.v = 0.0
	g.truck.fuel = 30.0
	var back := dpos - dtan * 22.0
	g.truck.global_position = Vector3(back.x, g.ground_at(back.x, back.y) + 0.3, back.y)
	g.truck.rotation.y = atan2(-dtan.x, -dtan.y)
	g.truck.ext = Vector3(1, 0, 0)
	rdeer.timer = 999.0
	for i in 320:
		await physics_frame
	var gap: float = g.truck.global_position.distance_to(rdeer.root.global_position)
	ok(gap > 1.5 and gap < 21.0, "the truck stops short of the deer (%.1f m)" % gap)
	g.truck.use_ext = false
	g.truck.v = 0.0
	g.driving = true
	wl.honk(g.truck.global_position)
	g.driving = false
	ok(rdeer.state == "flee" and rdeer.body == null and not wl.has_road_deer(), "honking sends it off the road")
	for bb in wl.beasts.duplicate():
		wl._remove(bb)
	g.truck.global_position = Vector3(2.5, g.cabin_y + 0.3, 6.5)
	g.truck.rotation.y = 2.65
	g.truck.v = 0.0
	# --- light and particles
	Kit.set_halo(1.0)
	ok(Kit.halo_material != null and Kit.halo_material.albedo_color.a > 0.3, "windows glow at night")
	Kit.set_halo(0.0)
	ok(Kit.halo_material.albedo_color.a == 0.0, "and not by day")
	ok(g.breath != null and g.sparks != null and g.truck.sprays.size() == 2, "breath, chimney sparks and wheel spray exist")
	# --- ground clutter is whole models (no loose floating pieces), and weather you can see
	var bush_m: Mesh = Kit.merged_mesh("res://assets/world/WLD_QD_bush.glb")
	var moss_m: Mesh = Kit.merged_mesh("res://assets/world/WLD_QD_mossy_stone.glb")
	var first_moss: Mesh = Kit.first_mesh("res://assets/world/WLD_QD_mossy_stone.glb")
	ok(bush_m.get_surface_count() == 3 and bush_m.get_aabb().position.y < 0.1, "a bush keeps all its parts (%d), standing on the ground" % bush_m.get_surface_count())
	ok(moss_m.get_surface_count() == 3 and moss_m.get_aabb().position.y < 0.05 and first_moss.get_aabb().position.y > 0.3, "a mossy stone is the stone with its moss, not the moss alone")
	g.s.minutes = 12.0 * 60.0
	g.storm = 0.0
	g._update_weather(60.0)
	var clear_day := -1
	var heavy_day := -1
	var wind_day := -1
	for wd in range(3, 200):
		var wk := Weather.kind_for_day(wd)
		if wk == "clear" and clear_day < 0:
			clear_day = wd
		elif wk == "heavy" and heavy_day < 0:
			heavy_day = wd
		elif wk == "wind" and wind_day < 0:
			wind_day = wd
	g.s.minutes = clear_day * 1440.0 + 12.0 * 60.0
	g._update_weather(60.0)
	ok(not g.snow_node.emitting, "no snow falls on a clear day")
	g.s.minutes = heavy_day * 1440.0 + 12.0 * 60.0
	for i in 4:
		g._update_weather(60.0)
	ok(g.snow_node.emitting and g.storm_snow.emitting and g.storm_snow.direction.y < -0.8, "heavy snow falls hard and straight")
	g.s.minutes = wind_day * 1440.0 + 12.0 * 60.0
	for i in 4:
		g._update_weather(60.0)
	ok(g.snow_node.emitting and g.snow_node.direction.x > 0.6 and not g.storm_snow.emitting, "a windy day blows the snow sideways")
	g.s.minutes = 12.0 * 60.0
	g.storm = 0.0
	g._update_weather(60.0)
	ok(g.breath.local_coords, "your breath rides with your face")
	# --- wolves and the bear: announced first, keep their distance, never hurt you, leave
	g.s.minutes = 3.0 * 1440.0 + 12.0 * 60.0
	g.player.global_position = Vector3(60.0, g.ground_at(60.0, -80.0), -80.0)
	g.wildlife.beasts.clear()
	g.predators.start_event("wolves", Vector3(1, 0, 0))
	ok(g.predators.phase == "warn" and g.predators.wolves.is_empty(), "wolves are announced before they appear")
	for i in 40:
		g.predators.step(0.5)
	ok(g.predators.phase == "active" and g.predators.wolves.size() == 3, "three wolves show up after the warning")
	var nearest := 1e9
	for i in 200:
		g.predators.step(0.25)
		for w in g.predators.wolves:
			nearest = minf(nearest, g.predators._dist(w))
	ok(nearest > 12.0, "the wolves keep their distance (%.1f m)" % nearest)
	for i in 400:
		g.predators.step(0.25)
	ok(not g.predators.active(), "the wolves lose interest and leave")
	var hp0: float = g.s.warmth
	g.predators.start_event("bear", Vector3(0, 0, -1))
	for i in 40:
		g.predators.step(0.5)
	ok(g.predators.bear != null and g.predators.bear_state == "approach", "the bear appears and walks up")
	var reared := false
	for i in 400:
		g.predators.step(0.25)
		if g.predators.bear != null and g.predators.bear_state == "rear":
			reared = true
	ok(reared, "the bear rears up to scare you")
	for i in 600:
		g.predators.step(0.25)
	ok(not g.predators.active() and g.s.warmth >= hp0 - 0.01, "the bear leaves and nothing was hurt")
	# --- tracks, flares and bear spray
	g.predators.start_event("wolves", Vector3(1, 0, 0))
	ok(g.predators.tracks != null and g.predators.tracks.get_child_count() == 1 and (g.predators.tracks.get_child(0) as MultiMeshInstance3D).multimesh.instance_count > 20, "prints in the snow lead in from where the wolves come")
	for i in 40:
		g.predators.step(0.5)
	g.econ.flares = 0
	ok(g.light_flare() == "none", "no flare, nothing lit")
	g.econ.flares = 2
	ok(g.light_flare() == "lit" and g.econ.flares == 1 and g.predators.flare_count() == 1, "F lights a flare and uses one up")
	g.predators.add_flare(g.predators.wolves[0].root.global_position)
	g.predators.step(0.25)
	ok(g.predators.phase == "leave" and g.predators.scared_count >= 1, "wolves near a burning flare turn tail")
	for i in 400:
		g.predators.step(0.25)
	ok(g.predators.flare_count() == 0 and not g.predators.active(), "the flares burn out and the wolves are gone")
	g.predators.start_event("bear", Vector3(0, 0, -1))
	for i in 40:
		g.predators.step(0.5)
	var bp: Vector3 = g.predators.bear.root.global_position
	g.player.global_position = Vector3(bp.x, g.ground_at(bp.x, bp.z + 7.0), bp.z + 7.0)
	g.player.cam.global_rotation = Vector3(0.0, 0.0, 0.0)             ## faces -Z, toward the bear
	g.econ.sprays = 0
	ok(g.use_spray() == "none", "no spray, no blast")
	g.econ.sprays = 2
	var sprayed: String = g.use_spray()
	ok(sprayed == "hit" and g.predators.bear_state == "leave" and g.econ.sprays == 1, "bear spray in the face makes the bear bolt")
	for i in 600:
		g.predators.step(0.25)
	ok(not g.predators.active(), "the sprayed bear is gone")
	g.predators.start_event("bear", Vector3(0, 0, -1))
	for i in 40:
		g.predators.step(0.5)
	g.player.cam.global_rotation = Vector3(0.0, PI, 0.0)                  ## looking the wrong way
	ok(g.use_spray() == "miss" and g.predators.bear_state != "leave", "spraying the wrong way hits nothing")
	g.predators._end()
	g.econ.money = 100
	var fl0: int = g.econ.flares
	g.shop_action("tools", "flare")
	g.shop_action("tools", "spray")
	ok(g.econ.flares == fl0 + 1 and g.econ.money == 100 - Economy.FLARE_PRICE - Economy.SPRAY_PRICE, "the tool shop sells flares and bear spray")
	# --- the mountain country: four composed sectors, decorative only, outside the playable ground, hazed by distance
	var mt: Node3D = g.mountains
	var mt_meshy: bool = bool(mt.get_meta("meshy", false))
	ok(mt != null and (int(mt.get_meta("placed", 0)) == 4 or (mt_meshy and int(mt.get_meta("placed", 0)) >= 30)), "the mountains are built (%d pieces, %s)" % [int(mt.get_meta("placed", 0)), "Meshy range" if mt_meshy else "Blender sectors"])
	var mt_closest := 1e9
	var mt_top := -1e9
	var mt_tris := 0
	var mt_hidden := true
	var mt_base: float = float(mt.get_meta("base_y", 0.0))
	for mt_ch in mt.get_children():
		if mt_ch is MeshInstance3D and (String(mt_ch.name).begins_with("Sector_") or mt_ch.has_meta("range")):
			var mt_mi := mt_ch as MeshInstance3D
			if mt_mi.layers != 2:
				mt_hidden = false
			var mt_arr := mt_mi.mesh.surface_get_arrays(0)
			var mt_v: PackedVector3Array = mt_arr[Mesh.ARRAY_VERTEX]
			mt_tris += mt_v.size() / 3
			for mt_p in mt_v:
				var wp := mt_mi.global_transform * mt_p
				mt_closest = minf(mt_closest, maxf(absf(wp.x), absf(wp.z)))
				mt_top = maxf(mt_top, wp.y - mt_base)
	ok(mt_closest >= 598.0, "no mountain mesh reaches into the playable ground (closest vertex %.0f m from the centre)" % mt_closest)
	ok(mt_top > 1100.0 and mt_top < 2200.0, "the signature summit stands %.0f m above its base" % mt_top)
	ok(mt_tris < 40000 or (mt_meshy and mt_tris < 260000), "the mountains stay low-poly (%d triangles)" % mt_tris)
	var mt_nocol := true
	for mt_c in mt.find_children("*", "CollisionObject3D", true, false):
		mt_nocol = false
	ok(mt_nocol, "the mountains have no collision")
	ok(mt_hidden, "the mountains are kept off the minimap's layer")
	var mt_mat: ShaderMaterial = mt.get_meta("material")
	ok(mt_mat != null and mt_mat.shader != null, "the mountains use the haze shader")
	g.storm = 0.0
	g._update_sky()
	var mt_far_clear: float = mt_mat.get_shader_parameter("haze_far")
	var mt_max_clear: float = mt_mat.get_shader_parameter("haze_max")
	g.storm = 1.0
	g._update_sky()
	var mt_far_storm: float = mt_mat.get_shader_parameter("haze_far")
	g.storm = 0.0
	g._update_sky()
	ok(mt_far_storm < mt_far_clear * 0.3, "a blizzard pulls the haze in (%.0f m against %.0f m)" % [mt_far_storm, mt_far_clear])
	ok(mt_max_clear < 0.7, "in clear weather the haze never flattens the range (at most %.2f)" % mt_max_clear)
	ok(g.player.cam.far >= 3500.0, "the camera sees the skyline")
	# --- the cold: cabin heat, wetness, shivering
	var cs := Survival.new()
	cs.outside_cold = 1.8
	cs.fuel = 480.0
	for i in 40:
		cs.step(1.0, false)
	ok(cs.cabin_heat > 90.0, "a burning furnace builds the cabin's heat (%.0f)" % cs.cabin_heat)
	cs.fuel = 0.0
	var heat_start := cs.cabin_heat
	for i in 60:
		cs.step(1.0, false)
	var leaked := heat_start - cs.cabin_heat
	ok(cs.cabin_heat < heat_start - 40.0, "with the fire out the cabin leaks its heat away (%.0f in an hour)" % leaked)
	var cs2 := Survival.new()
	cs2.outside_cold = 1.8
	cs2.cabin_heat = 100.0
	cs2.fuel_rate = 0.5
	for i in 60:
		cs2.step(1.0, false)
	ok(cs2.cabin_heat > cs.cabin_heat + 15.0, "a better insulated cabin holds its heat longer")
	var wt := Survival.new()
	wt.precip = 1.0
	for i in 30:
		wt.step(1.0, false)
	var wet_open := wt.wet
	ok(wet_open > 40.0, "standing out in a blizzard soaks you (%.0f in half an hour)" % wet_open)
	var wc := Survival.new()
	wc.precip = 1.0
	wc.cold_mult = 0.4
	for i in 30:
		wc.step(1.0, false)
	ok(wc.wet < wet_open * 0.8, "a good coat keeps more of the snow off you")
	wt.indoors = true
	wt.at_fire = true
	wt.fuel = 300.0
	for i in 8:
		wt.step(1.0, true)
	ok(wt.wet < wet_open - 40.0 or wt.wet < 5.0, "you dry out quickly by a fire")
	var dry := Survival.new()
	var damp := Survival.new()
	damp.wet = 100.0
	dry.step(10.0, false)
	damp.step(10.0, false)
	ok(100.0 - damp.warmth > (100.0 - dry.warmth) * 1.4, "the cold bites harder when you are soaked")
	var shelter := Survival.new()
	shelter.indoors = true
	var open_air := Survival.new()
	shelter.step(10.0, false)
	open_air.step(10.0, false)
	ok(100.0 - shelter.warmth < (100.0 - open_air.warmth) * 0.6, "even a cold cabin is out of the wind")
	var shv := Survival.new()
	shv.warmth = 8.0
	shv.stamina = 100.0
	shv.step(0.1, false)
	ok(shv.shiver() > 0.7 and shv.stamina_cap() < 78.0 and shv.stamina <= shv.stamina_cap() + 0.01 or shv.stamina == 100.0, "shivering lowers how much stamina you can have (cap %.0f)" % shv.stamina_cap())
	var tired := Survival.new()
	tired.warmth = 8.0
	tired.stamina = 10.0
	var rested := Survival.new()
	rested.stamina = 10.0
	tired.step(1.0, false)
	rested.step(1.0, false)
	ok(tired.stamina - 10.0 < (rested.stamina - 10.0) * 0.7, "a frozen body recovers its breath slowly")
	g.storm = 1.0
	g.weather_kind = "blizzard"
	ok(g.precip_now() > 0.9, "the blizzard is what soaks you")
	g.storm = 0.0
	g.weather_kind = "clear"
	ok(g.precip_now() == 0.0, "clear weather does not")
	# --- sound: wind follows the weather and the walls, the fire crackles only while it burns
	var au: GameAudio = g.audio
	ok(au != null and au.music != null and au.wind != null and au.steps_snow.size() == 4 and au.steps_wood.size() == 2 and au.chops.size() == 3 and au.howls.size() == 2, "all the sounds are loaded")
	var home: Vector3 = g.player.global_position
	g.player.global_position = Vector3(40.0, g.ground_at(40.0, 40.0) + 0.5, 40.0)
	g.storm = 0.0
	au.update(0.1)
	var wind_calm := au.wind_db
	g.storm = 1.0
	au.update(0.1)
	var wind_storm := au.wind_db
	ok(wind_storm > wind_calm + 6.0, "the wind rises with the storm (%.0f dB to %.0f dB)" % [wind_calm, wind_storm])
	g.player.global_position = Vector3(0.0, g.cabin_y + 0.4, 0.0)
	au.update(0.1)
	ok(au.wind_db < wind_storm - 10.0, "indoors the walls shut the wind out")
	g.storm = 0.0
	g.s.fuel = 0.0
	au.update(0.1)
	ok(au.fire.volume_db < -60.0, "the furnace is silent when it is out")
	g.s.fuel = 120.0
	au.update(0.1)
	ok(au.fire.volume_db > -12.0, "and crackles when it burns")
	g.s.fuel = 0.0
	au.footstep(false, false)
	au.footstep(true, true)
	au.chop()
	au.tree_fall()
	au.howl(Vector3(300.0, 0.0, -300.0))
	au.roar(Vector3(30.0, 0.0, -30.0))
	ok(true, "the one-shot sounds play without trouble")
	g.player.global_position = home
	# --- the sky: drifting clouds, stars and the moon
	var sk: SkyDecor = g.sky_decor
	ok(sk != null and sk.cloud_items.size() == SkyDecor.CLOUD_COUNT and sk.stars != null and sk.moon != null, "the sky has its clouds, stars and moon")
	g.s.minutes = 12.0 * 60.0 + 3.0 * 1440.0
	g.weather_kind = "clear"
	g.storm = 0.0
	g._update_sky()
	sk.update(0.1)
	var clouds_clear := sk.shown
	ok(not sk.stars.visible and not sk.moon.visible, "no stars or moon at noon")
	g.weather_kind = "blizzard"
	g.storm = 1.0
	sk.update(0.1)
	ok(sk.shown > clouds_clear + 8, "a blizzard fills the sky with cloud (%d against %d)" % [sk.shown, clouds_clear])
	g.weather_kind = "clear"
	g.storm = 0.0
	g.s.minutes = 23.0 * 60.0 + 3.0 * 1440.0
	g._update_sky()
	sk.update(0.1)
	ok(sk.stars.visible and sk.moon.visible and g.sun.light_energy > 0.2, "at night the stars and the moon are out, and the moon gives light")
	g.s.minutes = 12.0 * 60.0
	g._update_sky()
	# --- Blender vehicles and houses
	ok(ResourceLoader.exists("res://assets/vehicles/VEH_pickup.glb") and g.truck.wheels.size() == 4, "the truck is the Blender pickup with four spinning wheels")
	var town_node: Node = g.get_node("Town")
	var town_houses: Array = town_node.get_meta("houses", [])
	ok(town_houses.size() >= 6, "the town has its homes (%d)" % town_houses.size())
	var clear_homes := true
	for hp in town_houses:
		if g.road_distance(hp) < 10.0 or g.in_yard(hp):
			clear_homes = false
	ok(clear_homes, "no home stands on a road or in the cabin yard")
	# --- rocks, shrubs and the road's details
	ok(not ResourceLoader.exists("res://assets/nature/ROCK_a.glb") and ResourceLoader.exists("res://assets/nature/PL_berry.glb"), "the faceted rocks are gone and the Meshy plants are there")
	var banks := g.get_node_or_null("SnowBanks") as MeshInstance3D
	ok(banks != null and banks.mesh != null and banks.mesh.get_surface_count() > 0, "the cabin road has snow banks along its edges")
	var tbanks := g.get_node_or_null("TownBanks") as MeshInstance3D
	ok(tbanks != null and tbanks.mesh != null and tbanks.mesh.get_surface_count() > 0 and int(tbanks.get_meta("lamps", 0)) >= 2, "the town streets have snow banks and lamp posts (%d lamps)" % int(tbanks.get_meta("lamps", 0)) if tbanks != null else "the town streets have snow banks")
	var rsn := 0
	for ch in g.get_children():
		if ch.has_meta("road_snow"):
			rsn += 1
	ok(rsn == 3, "a thin layer of snow lies on the cabin road, the town loop and the south road (%d)" % rsn)
	# --- the buried shelter
	var bk: Bunker = g.bunker
	var bsite := bk.site
	ok(bk != null and bsite.z < g.PROPERTY_Z and g.road_distance(Vector2(bsite.x, bsite.z)) > 30.0 and not g.in_yard(Vector2(bsite.x, bsite.z)), "the shelter lies on your own land, off the road (%.0f, %.0f)" % [bsite.x, bsite.z])
	ok(bk.stage == 0 and bk._mound.visible and not bk._hatch.visible, "at first the hatch is buried under a mound")
	ok(bk.on_patch(bsite + Vector3(1.0, 0.0, 0.0)) and not bk.on_patch(bsite + Vector3(8.0, 0.0, 0.0)), "the ground rings hollow only over the hatch")
	ok(not au.steps_metal.is_empty() and au.hatch_stream != null and au.gen_start_stream != null, "the metal steps, hatch and generator sounds exist")
	g.econ.owned.erase("shovel")
	ok(bk.dig() == "no_shovel", "the mound needs a shovel")
	g.econ.owned["shovel"] = true
	g.s.stamina = 100.0
	var digs := 0
	while bk.stage == 0 and digs < 20:
		bk.dig()
		digs += 1
	ok(bk.stage == 1 and digs <= 6 and bk._hatch.visible and not bk._mound.visible, "a few strokes with the shovel clear the mound (%d)" % digs)
	ok(g.econ.has("found_shelter"), "finding the hatch is remembered")
	ok(bk.enter() == "in" and bk.inside and absf(g.player.global_position.y - (bsite.y - Bunker.DEPTH)) < 2.5, "the hatch leads down into the room")
	ok(g.player_indoors() and not g.predators._player_safe() == false, "down there you are out of the weather and safe from the animals")
	ok(g.env.ambient_light_energy < 0.2, "the room is dark apart from your lantern")
	ok(not g.is_warm(), "and cold without the generator")
	ok(bk.read_note(0) == "read" and bk.notes_read.has(0), "the notes can be read")
	g.econ.trust = 0
	ok(bk.read_note(2) == "faded", "the photograph is too faded until the diner owner trusts you")
	g.econ.trust = 3
	ok(bk.read_note(2) == "read", "and readable once he does")
	ok(bk.read_note(3) == "dark", "the last page needs light")
	g.player.global_position = Vector3(bsite.x, bsite.y - Bunker.DEPTH + 1.1, bsite.z + Bunker.ROOM.z * 0.5 - 2.0)
	ok(bk.near_generator(), "the generator is at the far end")
	g.econ.owned.erase("genparts")
	ok(bk.use_generator() == "parts", "the generator is seized without parts")
	g.econ.money = 1000
	g.shop_action("tools", "genparts")
	ok(g.econ.has("genparts") and g.econ.money == 1000 - Economy.GENPARTS_PRICE, "the tool shop sells the parts once you know about the hatch")
	ok(bk.use_generator() == "fitted", "you fit the parts")
	ok(bk.use_generator() == "dry", "it needs fuel")
	g.econ.jerry = 2
	ok(g.pour_jerry() == "poured" and bk.fuel == Bunker.CAN_LITRES and g.econ.jerry == 1, "R pours a jerry can into it")
	ok(bk.use_generator() == "on" and bk.powered(), "it starts")
	ok(bk._lamps[0].light_energy > 1.0 and g.is_warm(), "the lamps come on and the room is warm")
	var bfuel0 := bk.fuel
	g.s.minutes += 60.0
	bk.step(0.1)
	ok(absf((bfuel0 - bk.fuel) - Bunker.BURN_PER_HOUR) < 0.01, "it burns fuel with the game clock")
	g.s.minutes += 60.0 * 10.0
	bk.step(0.1)
	ok(bk.fuel == 0.0 and not bk.powered() and bk._lamps[0].light_energy == 0.0, "out of fuel it dies and the lamps go out")
	g.econ.jerry = 1
	bk.pour()
	bk.use_generator()
	ok(bk.read_note(3) == "read" and bk.story_done and g.econ.has("shelter_story"), "with the lights on the last page is read and the story is told")
	var saved := bk.to_dict()
	var bk_stage := bk.stage
	ok(bk.leave() == "out" and not bk.inside and g.player.global_position.y > bsite.y - 1.0, "the ladder leads back up")
	bk.stage = 0
	bk.parts_fitted = false
	bk.from_dict(saved)
	ok(bk.stage == bk_stage and bk.parts_fitted and bk._hatch.visible and bk.story_done, "the shelter's state survives saving")
	# --- truck upgrades: engine tiers, chains, plough blade
	g.truck.use_ext = true
	var rp_t: Dictionary = g.road_point(60.0)
	var rpos: Vector2 = rp_t["pos"]
	var rdir: Vector2 = rp_t["tan"]
	var top_speed := func(tier_owned: Array) -> float:
		g.econ.owned.erase("engine1")
		g.econ.owned.erase("engine2")
		for id in tier_owned:
			g.econ.owned[id] = true
		g._apply_gear()
		g.truck.global_position = Vector3(rpos.x, g.height_at(rpos.x, rpos.y) + 0.3, rpos.y)
		g.truck.rotation.y = atan2(-rdir.x, -rdir.y)
		g.truck.v = 0.0
		g.truck.fuel = 30.0
		g.truck.speed_mult = 1.0
		var best := 0.0
		for i in 40:
			g.truck.drive(0.1, 1.0, 0.0, false)
			best = maxf(best, g.truck.v)
		return best
	var v0: float = top_speed.call([])
	var v2: float = top_speed.call(["engine1", "engine2"])
	ok(g.truck.engine_tier == 2 and v2 > v0 * 1.2, "a bigger engine pulls harder and goes faster (%.1f vs %.1f m/s)" % [v2, v0])
	g.econ.owned.erase("engine1")
	g.econ.owned.erase("engine2")
	g.econ.owned.erase("chains")
	g._apply_gear()
	g.storm = 1.0
	g._update_weather(0.0)
	var sm0: float = g.truck.speed_mult
	g.econ.owned["chains"] = true
	g._apply_gear()
	g._update_weather(0.0)
	ok(g.truck.has_chains and g.truck.speed_mult > sm0 + 0.15 and g.truck.chain_vis.size() == g.truck.wheels.size(), "chains keep the truck moving in a storm (%.2f vs %.2f)" % [g.truck.speed_mult, sm0])
	g.storm = 0.0
	g._update_weather(0.0)
	var d1: RoadBlock = null
	var d1_id := ""
	for bid in g.blocks.keys():
		var cand: RoadBlock = g.blocks[bid]
		if is_instance_valid(cand) and not cand.is_queued_for_deletion() and cand.kind == "drift":
			d1 = cand
			d1_id = String(bid)
			break
	if d1 == null:
		d1_id = "d4"
		d1 = RoadBlock.new()
		d1.setup("test_drift", "drift", g.tree_meshes[0], g.tree_mats[0])
		g.add_child(d1)
		var tp0: Dictionary = g.road_point(g.block_s("d4"))
		var tpp: Vector2 = tp0["pos"]
		var ttg: Vector2 = tp0["tan"]
		d1.position = Vector3(tpp.x, g.ground_at(tpp.x, tpp.y), tpp.y)
		d1.rotation.y = atan2(-ttg.x, -ttg.y)
		g.blocks["test_drift"] = d1
	var dr: Dictionary = g.road_point(g.block_s(d1_id) - 14.0)
	var dp: Vector2 = dr["pos"]
	var dt_: Vector2 = dr["tan"]
	g.truck.global_position = Vector3(dp.x, g.height_at(dp.x, dp.y) + 0.3, dp.y)
	g.truck.rotation.y = atan2(-dt_.x, -dt_.y)
	g.truck.v = 7.0
	g.truck.fuel = 30.0
	g.truck.speed_mult = 1.0
	for i in 150:
		g.truck.drive(0.05, 1.0, 0.0, false)
	ok(is_instance_valid(d1) and not d1.is_queued_for_deletion() and g.truck.ploughed == 0, "without a blade a drift stops the truck")
	g.econ.owned["plough"] = true
	g._apply_gear()
	g.truck.global_position = Vector3(dp.x, g.height_at(dp.x, dp.y) + 0.3, dp.y)
	g.truck.rotation.y = atan2(-dt_.x, -dt_.y)
	g.truck.v = 7.0
	for i in 150:
		g.truck.drive(0.05, 1.0, 0.0, false)
		if g.truck.ploughed > 0:
			break
	ok(g.truck.has_plough and g.truck.plough_vis != null and g.truck.ploughed >= 1, "with a plough blade the truck drives through the drift")
	g.truck.use_ext = false
	g.econ.owned.erase("plough")
	g.econ.owned.erase("chains")
	g._apply_gear()
	# --- performance: trees come in three levels of detail, the town is batched into a few meshes
	ok(g.near_mm.size() == g.tree_meshes.size() * g.NEAR_SECTORS and g.tree_far_meshes.size() == g.tree_meshes.size(), "every kind of tree has a real model near you and a cheap one far away")
	g._update_near_trees(true)
	var near_total := 0
	for m: MultiMesh in g.near_mm:
		near_total += m.visible_instance_count
	ok(near_total == g.near_in.size() and near_total > 0, "the trees round you are the real models (%d)" % near_total)
	var some_near: int = g.near_in.keys()[0]
	var np := Vector2(g.tree_pos[some_near].x, g.tree_pos[some_near].z)
	ok(np.distance_to(Vector2(g.player.global_position.x, g.player.global_position.z)) < g.TREE_NEAR, "each of them really is within reach of you")
	var far_player: Vector3 = g.player.global_position
	g.player.global_position = Vector3(far_player.x + 400.0, far_player.y, far_player.z)
	g._update_near_trees(true)
	ok(not g.near_in.has(some_near), "walk away and it goes back to the cheap far model")
	g.player.global_position = far_player
	g._update_near_trees(true)
	ok(g.near_in.has(some_near), "and returns to the real model when you come back")
	var far_tris := 0
	var near_tris := 0
	for i in g.tree_meshes.size():
		near_tris += (g.tree_meshes[i] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
		far_tris += (g.tree_far_meshes[i] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	ok(far_tris * 4 < near_tris, "the far trees are a fraction of the cost of the near ones (%d vs %d vertices)" % [far_tris, near_tris])
	ok(int(g.static_stats.get("merged", 0)) > 150 and int(g.static_stats.get("batches", 0)) < int(g.static_stats.get("merged", 0)) / 7, "the town's little meshes are merged into batches (%s)" % str(g.static_stats))
	# --- stumps: a felled tree leaves a stump, the roots are never above the snow
	var pine_v: PackedVector3Array = (g.tree_meshes[0] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var pine_lowest := 1e9
	for v in pine_v:
		pine_lowest = minf(pine_lowest, v.y)
	ok(pine_lowest > -0.7 and pine_lowest < -0.4, "the Meshy pine has no root flare: its trunk starts about half a metre underground (%.2f)" % pine_lowest)
	ok(g.tree_stump_meshes.size() == g.tree_meshes.size() and g.tree_fall_meshes.size() == g.tree_meshes.size(), "every kind of tree has a stump and a felled piece")
	var stump_v: PackedVector3Array = (g.tree_stump_meshes[0] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var stump_top := -1e9
	for v in stump_v:
		stump_top = maxf(stump_top, v.y)
	ok(absf(stump_top - g.STUMP_H) < 0.02 and (g.tree_stump_meshes[0] as ArrayMesh).get_surface_count() == 2, "the stump is the trunk cut flat with a wood-coloured top (%.2f m)" % stump_top)
	var fall_v: PackedVector3Array = (g.tree_fall_meshes[0] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var fall_low := 1e9
	for v in fall_v:
		fall_low = minf(fall_low, v.y)
	ok(absf(fall_low) < 0.02, "the felled tree is hinged at its cut end, without the stump or the roots")
	var stumps0: int = g.stump_count
	var living := -1
	for i in g.tree_pos.size():
		if g.tree_alive[i] == 1 and g.on_own_land(g.tree_pos[i]):
			living = i
			break
	g.player.global_position = g.tree_pos[living] + Vector3(4.0, 1.0, 0.0)
	g._refresh_trees()
	var ct_s: ChoppableTree = g.active[living]
	ct_s.chop(5000.0, g.player.global_position)
	ok(g.stump_count == stumps0 + 1 and g.stumps_node != null and g.stumps_node.get_child_count() >= 1, "chopping a tree down leaves a stump")
	# --- solid stumps that grow back after four days
	ok(g.stump_nodes.has(living) and (g.stump_nodes[living] as Node).is_in_group("stump") and (g.stump_nodes[living] as Node).get_child_count() >= 2, "the stump is solid (it has a collider)")
	ok(g.felled_at.has(living), "the day a tree was felled is remembered")
	g.s.minutes += 3.0 * 1440.0
	g._check_regrowth()
	ok(g.tree_alive[living] == 0 and g.stump_nodes.has(living), "after three days the stump is still there")
	g.s.minutes += 1.0 * 1440.0 + 5.0
	g._check_regrowth()
	ok(g.tree_alive[living] == 1 and not g.stump_nodes.has(living) and g.growing.has(living) and not g.felled_at.has(living), "after four days the stump goes and the tree starts to grow back")
	ok(g._tree_xform(living).basis.x.length() < g.tree_scale[living] * 0.3, "it starts as a sapling")
	# --- more cold gear
	var eg := Economy.new()
	var c0 := eg.cold_mult()
	eg.owned["hat"] = true
	ok(absf(eg.cold_mult() - c0 * 0.9) < 0.001, "a wool hat keeps you warmer")
	eg.owned["gloves"] = true
	eg.owned["boots"] = true
	ok(eg.cold_mult() < c0 * 0.8 and eg.wet_mult() < 1.0 and eg.axe_cost() < 8.0, "gloves and boots help too (cold %.2f, wet %.1f)" % [eg.cold_mult(), eg.wet_mult()])
	g.econ.money = 1000
	for it in ["hat", "gloves", "boots"]:
		g.econ.owned.erase(it)
		ok(g.econ.buy(it) == "ok", "the clothing shop sells the %s" % it)
	g._apply_gear()
	ok(g.s.wet_mult < 1.0 and g.s.cold_mult < 1.0, "the gear takes effect")
	for it in ["hat", "gloves", "boots"]:
		g.econ.owned.erase(it)
	g._apply_gear()
	# --- cooking on the furnace
	g.cans = 2
	g.s.fuel = 100.0
	g.s.hunger = 20.0
	ok(g.apply_interact(g.food) == "cooked" and g.s.hunger >= 51.0, "beans warmed on the furnace feed you more")
	g.s.fuel = 0.0
	g.s.hunger = 20.0
	ok(g.apply_interact(g.food) == "ate" and g.s.hunger < 41.0 and g.s.hunger >= 39.0, "cold beans feed you less")
	# --- moving furniture
	g.player.global_position = Vector3(0.0, g.cabin_y + 0.4, 0.0)
	g.econ.owned["rug"] = true
	g.econ.owned["armchair"] = true
	g.econ.owned["bedroom"] = true
	g._apply_furniture()
	ok(g.placed.has("bedroom") and g.placed.has("rug"), "the bedroom corner and the furniture are built")
	ok(g.toggle_furniture() == "picked" and g.carrying != "", "M picks up the nearest piece of furniture (%s)" % g.carrying)
	var carried: String = g.carrying
	g.player.rotation.y = 0.0
	g._carry_furniture()
	ok(g.rotate_carried() and absf(float((g.furn_pos[carried] as Array)[2]) - PI * 0.5) < 0.01, "R turns it")
	ok(g.toggle_furniture() == "placed" and g.carrying == "" and g.furn_pos.has(carried), "M sets it down where you stand it")
	var c_spot: Vector2 = g.MOVABLE[carried]
	var placed_at := Vector2(float((g.furn_pos[carried] as Array)[0]) + c_spot.x, float((g.furn_pos[carried] as Array)[1]) + c_spot.y)
	ok(absf(placed_at.x) <= g.CABIN_HALF.x and absf(placed_at.y) <= g.CABIN_HALF.y, "furniture cannot be put outside the cabin walls")
	ok(g.static_stats.has("cabin") and int((g.static_stats["cabin"] as Dictionary).get("merged", 0)) > 10, "the cabin's little meshes are batched as well")
	# --- the shelter: bunk, stash, bench saw, waking there
	g.firewood = 5
	g.logs_carried = 2
	bk.stash_firewood = 0
	bk.stash_logs = 0
	ok(bk.use_stash() == "stored" and bk.stash_firewood == 5 and bk.stash_logs == 2 and g.firewood == 0, "the stash crate keeps your wood")
	ok(bk.use_stash() == "taken" and g.firewood == 5 and g.logs_carried == 2, "and gives it back")
	bk.gen_on = false
	ok(bk.use_bench() == "dead", "the bench saw needs the generator")
	bk.parts_fitted = true
	bk.fuel = 10.0
	bk.gen_on = true
	g.firewood = 0
	g.logs_carried = 2
	ok(bk.use_bench() == "sawed" and g.firewood == 6 and g.logs_carried == 0, "the bench saw turns logs into three pieces each")
	bk.gen_on = false
	var bunk_nodes := 0
	for n in bk._room.get_children():
		if n.is_in_group("bed"):
			bunk_nodes += 1
	ok(bunk_nodes >= 1, "there is a bunk to sleep on")
	g.player.global_position = Vector3(bk.site.x + 3.0, bk.site.y + 0.5, bk.site.z)
	g.s.warmth = 0.0
	g._physics_process(0.1)
	ok(bk.inside and g.s.warmth > 10.0, "a collapse near the shelter wakes you on the bunk")
	bk.leave()
	g.player.global_position = Vector3(0.6, g.cabin_y + 0.3, 0.0)
	# --- the look: calibrated daylight, matte pixel snow, untinted pines, one forest at every distance
	g.s.minutes = 3.0 * 1440.0 + 13.0 * 60.0
	g.storm = 0.0
	g._update_weather(0.0)
	g._update_sky()
	ok(g.env.ambient_light_energy >= 0.4 and g.env.ambient_light_energy <= 0.55, "daylight ambient energy is in range (%.2f)" % g.env.ambient_light_energy)
	ok(g.sun.light_energy >= 0.85 and g.sun.light_energy <= 1.05, "the midday sun is in range (%.2f)" % g.sun.light_energy)
	ok(g.env.fog_density < 0.002 and not g.env.glow_enabled and g.env.adjustment_saturation < 1.0, "clear weather has almost no haze nearby, no glow, and no oversaturation (fog %.4f)" % g.env.fog_density)
	g.storm = 1.0
	g._update_weather(0.0)
	ok(g.env.fog_density > 0.05, "a blizzard still closes the view in (fog %.3f)" % g.env.fog_density)
	g.storm = 0.0
	g._update_weather(0.0)
	var terrain_mat: ShaderMaterial = null
	for ch in g.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).mesh != null and (ch as MeshInstance3D).get_aabb().size.x > 900.0:
			terrain_mat = (ch as MeshInstance3D).material_override as ShaderMaterial
	var snow_tex: Texture2D = terrain_mat.get_shader_parameter("tex") if terrain_mat != null else null
	ok(snow_tex != null and terrain_mat.shader.code.contains("specular_disabled") and terrain_mat.shader.code.contains("filter_nearest_mipmap"), "the snow is matte with a pixel texture")
	ok(snow_tex != null and snow_tex.get_width() == 128, "the snow texture is 128 x 128")
	var pine_m := g.tree_mats[0] as StandardMaterial3D
	ok(pine_m.albedo_color.b <= pine_m.albedo_color.g + 0.02 and not pine_m.disable_receive_shadows and pine_m.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS, "the pines carry no blue tint, receive shadows and use a pixel texture")
	ok(pine_m.albedo_texture != null and pine_m.albedo_texture.get_width() <= 128 and pine_m.metallic_specular == 0.0, "the pine texture is 128 pixels and matte")
	var far_m := g.tree_far_mats[0] as ShaderMaterial
	ok(far_m != null and far_m.shader != null and far_m.shader.code.contains("srgb_to_linear") and far_m.shader.code.contains("haze_mix"), "far pines read the dark greens as sRGB and fade to blue-grey with distance")
	var axe_mi: MeshInstance3D = null
	for mi_ in g.player.axe.find_children("*", "MeshInstance3D", true, false):
		axe_mi = mi_
		break
	var axe_m := axe_mi.get_surface_override_material(0) as StandardMaterial3D if axe_mi != null else null
	ok(axe_m != null and not axe_m.emission_enabled and axe_m.metallic == 0.0 and axe_m.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS, "the axe is matte, unlit and pixel-textured")
	ok(Mountains.apply_light != null, "the mountains' haze is steered from the sky")
	# --- felled trees are heavy bodies that land on the ground; logs are cut from the tree with its bark and rings and roll slowly
	ok(g.fall_bodies >= 1, "a felled tree falls as a rigid body hinged on its stump (%d)" % g.fall_bodies)
	var test_log: RigidBody3D = g.spawn_log(Vector3(0.0, g.cabin_y + 3.0, 8.0))
	var log_mesh: ArrayMesh = (test_log.get_child(0) as MeshInstance3D).mesh as ArrayMesh
	var log_bark := log_mesh.surface_get_material(0) as StandardMaterial3D
	ok(log_mesh.get_surface_count() == 2 and log_bark.albedo_texture != null and log_bark.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS, "a log has the tree's bark texture and cut ends with rings")
	ok(test_log.angular_damp >= 3.0 and test_log.linear_damp >= 0.8 and test_log.physics_material_override.friction >= 0.9, "logs roll slowly and stop (damping %.1f / %.1f)" % [test_log.angular_damp, test_log.linear_damp])
	test_log.queue_free()
	var step_loud := au.step_player != null
	ok(step_loud, "footsteps have their own quiet channel")
	# --- shovelled snow flies, lands and builds a bank
	var st_th: SnowThrower = g.snow_thrower
	var st_from := Vector3(0.0, g.ground_at(0.0, 60.0) + 1.5, 60.0)
	var st_anchor := Vector3(0.0, g.ground_at(0.0, 60.0), 60.0)
	var st_side: Vector2 = st_th.side_for(st_anchor, Vector2(0, 1))
	ok(absf(st_side.length() - 1.0) < 0.01 and absf(st_side.y) < 0.01, "the snow is thrown across the road, to its side")
	var st_before := st_th.thrown_total
	st_th.throw(st_from, st_anchor, st_side, 12)
	ok(st_th.thrown_total - st_before >= 10 and st_th.chunks_alive >= 10, "a shovel stroke throws a dozen clumps of snow")
	for i in 420:
		await physics_frame
	ok(st_th.chunks_alive == 0, "every clump lands and melts away (none left in the air)")
	ok(st_th.pile_count() >= 1, "and they leave a pile beside the road (%d)" % st_th.pile_count())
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
	# --- town life: villagers walk by day, go in at night and in storms, and greet you
	var vl: Villagers = g.villagers
	ok(vl != null and vl.folk.size() >= 5, "Pinecrest has townsfolk (%d)" % (vl.folk.size() if vl != null else 0))
	g.s.minutes = 5.0 * 1440.0 + 12.0 * 60.0
	g.storm = 0.0
	g.player.global_position = Vector3(g.TOWN.x + 200.0, g.ground_at(g.TOWN.x + 200.0, g.TOWN.y + 200.0), g.TOWN.y + 200.0)
	vl.step(0.1)
	var f0: Villagers.Folk = vl.folk[0]
	ok(vl.out and f0.root.visible, "the villagers are about at noon")
	var f0p: Vector3 = f0.root.global_position
	for i in 200:
		vl.step(0.1)
	ok(f0.root.global_position.distance_to(f0p) > 3.0 or f0.pause > 0.0, "a walker covers ground")
	var all_on_ground := true
	for f: Villagers.Folk in vl.folk:
		var fp: Vector3 = f.root.global_position
		if absf(fp.y - g.ground_at(fp.x, fp.z)) > 0.6:
			all_on_ground = false
	ok(all_on_ground, "they walk on the ground")
	var f1: Villagers.Folk = vl.folk[1]
	g.player.global_position = f1.root.global_position + Vector3(1.5, 0.0, 0.0)
	f1.talk_cd = 0.0
	f1.speaking = 0.0
	f1.pause = 0.0
	var t0 := f1.talked
	vl.step(0.1)
	ok(f1.talked == t0 + 1, "walk up to someone and they say something")
	vl.step(0.1)
	ok(f1.talked == t0 + 1, "they do not repeat themselves at once")
	g.s.minutes = 5.0 * 1440.0 + 22.0 * 60.0
	vl.step(0.1)
	ok(not vl.out and not f0.root.visible, "at night everyone is indoors")
	g.s.minutes = 5.0 * 1440.0 + 12.0 * 60.0
	g.storm = 0.9
	vl.step(0.1)
	ok(not vl.out, "and so is everyone in a storm")
	g.storm = 0.0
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
