extends Node
## Plays the Phase 3 demonstration on the engineering site through the same calls the player's clicks make, and checks
## conservation, level and ramp accuracy, walking, saving and cost. --eng [--verify] [--out=DIR]

var main: Node
var passed := 0
var failed := 0
var jolt := 0.0      ## biggest rise or fall of the eye in one physics frame while walking
var airborne := 0
var out := "user://"
const UPPER := -0.8
const LOWER := -3.0

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6) + "/"
	run.call_deferred()

func check(name: String, ok: bool, detail := "") -> void:
	passed += int(ok)
	failed += int(not ok)
	print("%s %s  %s" % ["PASS" if ok else "FAIL", name, detail])

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func look(eye: Vector3, at: Vector3) -> void:
	var p: CharacterBody3D = main.player
	p.position = eye - Vector3(0, 1.6, 0)
	var d := at - eye
	p.rotation.y = atan2(-d.x, -d.z)
	p.cam.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())

func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png(out + name + ".png")

## Solid volume of the whole site, measured from the terrain's own values.
func solid() -> float:
	var v := Excavator.VOXEL
	var lo := Vector3i(Vector3(-20.6, -11.6, -20.6) / v)
	var hi := Vector3i(Vector3(20.6, 0.8, 20.6) / v)
	var buf := VoxelBuffer.new()
	var size := hi - lo + Vector3i.ONE
	buf.create(size.x, size.y, size.z)
	main.excavator.tool.copy(lo, buf, 1 << VoxelBuffer.CHANNEL_SDF)
	var total := 0.0
	for z in size.z:
		for x in size.x:
			for y in size.y:
				total += clampf(0.5 - buf.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF), 0.0, 1.0)
	return total * v * v * v

func held() -> float:
	var e: Economy = main.eco
	return e.hand.total() + e.bucket.total() + e.hopper.total() + e.sold.total()

## One real bite; the load is booked straight to "sold" so the test does not walk to the hopper each time.
func bite(tool: int, at: Vector3, dt := 0.2) -> float:
	main.current = tool
	var r: Dictionary = main.strike(main.tools[tool], at, Vector3.DOWN, dt)
	main.eco.hand.move_to(main.eco.sold)
	return r["total"]

## Digs a plan down to its planned surface, layer by layer.
func excavate(i: int, tool: int, step := 0.5) -> void:
	var p: Dictionary = main.planner.plans[i]
	var rows: Array = main.planner._grid(p)
	var y := 0.2
	var lowest: float = minf(p["a"].y, p["b"].y) if p["type"] == Planner.RAMP else p["a"].y
	while y > lowest - 0.3:
		for row: PackedVector2Array in rows:
			for q in row:
				var h: float = main.planner.height(p, q.x, q.y)
				if not is_nan(h) and y >= h - 0.3:
					bite(tool, Vector3(q.x, y, q.y))
					if y < -1.2:
						bite(1, Vector3(q.x, y, q.y))     # the pickaxe for gravel
		y -= step
		await get_tree().process_frame

## Heights against the plan, away from its edges: [worst above, worst below, share within 0.15]
func accuracy(i: int, inset: float) -> Array:
	var p: Dictionary = main.planner.plans[i]
	var above := 0.0
	var below := 0.0
	var n := 0
	var good := 0
	var rows: Array = main.planner._grid(p)
	for j in range(2, rows.size() - 2):
		for k in range(2, rows[j].size() - 2):
			var q: Vector2 = rows[j][k]
			var g: float = main.planner.ground_at(q.x, q.y)
			var h: float = main.planner.height(p, q.x, q.y)
			above = maxf(above, g - h)
			below = maxf(below, h - g)
			n += 1
			good += int(absf(g - h) <= 0.15)
	return [above, below, float(good) / maxi(n, 1)]

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)

## Walks forward from `from` toward `to` for a few seconds, with real movement and collision.
func walk(from: Vector3, to: Vector3, secs: float) -> Vector3:
	var p: CharacterBody3D = main.player
	p.position = from
	p.velocity = Vector3.ZERO
	p.rotation.y = atan2(-(to.x - from.x), -(to.z - from.z))
	p.frozen = false
	key(KEY_W, true)
	jolt = 0.0
	airborne = 0
	var eye: float = p.cam.global_position.y
	for i in int(secs * 60):
		await get_tree().physics_frame
		if i > 20:
			jolt = maxf(jolt, absf(p.cam.global_position.y - eye))
			airborne += int(not p.is_on_floor())
		eye = p.cam.global_position.y
		if Vector2(p.position.x - to.x, p.position.z - to.z).length() < 0.4:
			break
	key(KEY_W, false)
	await frames(20)
	p.frozen = true
	return p.position

func run() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	while not main.ready_to_play:
		await frames(5)
	await frames(120)
	if "--verify" in OS.get_cmdline_user_args():
		await verify()
	else:
		await demo()
	print("ENG passed=%d failed=%d" % [passed, failed])
	get_tree().quit()

func demo() -> void:
	var pl: Planner = main.planner
	var start := solid()
	var geo: Geology = main.geology
	var layers := {}
	for y in range(0, -55, -1):
		layers[geo.at(Vector3(0.1, y * 0.2 - 0.1, 8.1))] = true
	check("layers present in one column", layers.has(Geology.TOPSOIL) and layers.has(Geology.DIRT) and layers.has(Geology.GRAVEL) and layers.has(Geology.BEDROCK))

	# planning never digs
	pl.mode = Planner.BOUNDARY
	pl.place_stake(Vector3(-6, 0, 13))
	pl.place_stake(Vector3(6, 0, -13))
	pl.mode = Planner.PLATFORM
	pl.place_stake(Vector3(-4, UPPER, 12))
	pl.place_stake(Vector3(4, UPPER, 6))
	pl.place_stake(Vector3(-4, LOWER, -5))
	pl.place_stake(Vector3(4, LOWER, -11))
	pl.mode = Planner.RAMP
	var said: String = pl.place_stake(Vector3(0, UPPER, 6.0))
	said = pl.place_stake(Vector3(0, LOWER, -5.0))
	check("planning moves no ground", absf(solid() - start) < 1e-6)
	check("ramp plan is valid", pl.status(3)["valid"], said)
	pl.place_stake(Vector3(12, 0, 0))
	pl.place_stake(Vector3(14, -3, 0))
	check("steep ramp is refused", not pl.status(4)["valid"], pl.status(4)["reason"])
	pl.remove(4)
	check("hard rock resists the rake", DigTool.rake().power[Geology.BEDROCK] == 0.0)
	await shot_from(Vector3(9, 4.5, 15), Vector3(0, -1, 0), "1_planned", 3)

	await compare()

	# topsoil off with the shovel, then the platform finished with the rake
	await excavate(1, 0, 0.4)
	main.select(2)
	for pass_i in 2:
		var z := 6.4
		while z < 11.8:
			var x := -3.6
			while x < 3.8:
				main.stroking = false
				for k in 8:
					bite(2, Vector3(x, UPPER, z), 0.1)
				x += 0.8
			z += 0.7
			await get_tree().process_frame
	await frames(90)
	var a := accuracy(1, 0.5)
	check("upper platform is flat and never below", a[1] < 0.12 and a[2] > 0.9, "above %.2f below %.2f level %d%%" % [a[0], a[1], a[2] * 100])
	await shot_from(Vector3(3.5, 1.4, 12.5), Vector3(1.5, UPPER, 10.6), "2_rake", 2)

	await excavate(2, 0)
	await frames(90)
	a = accuracy(2, 0.5)
	check("lower level reaches its height and no lower", a[1] < 0.15 and a[2] > 0.85, "above %.2f below %.2f level %d%%" % [a[0], a[1], a[2] * 100])

	await excavate(3, 0, 0.4)
	await frames(120)
	pl.refresh(3)
	var s := pl.status(3)
	a = accuracy(3, 0.5)
	check("ramp built to its surface, still valid", s["valid"] and a[1] < 0.2 and a[2] > 0.8, "built %d%%, above %.2f below %.2f" % [s["done"] * 100, a[0], a[1]])

	var end: Vector3 = await walk(Vector3(0, UPPER + 0.2, 8.0), Vector3(0, LOWER, -7.0), 8.0)
	check("walked down the ramp", end.z < -6.0 and absf(end.y - LOWER) < 0.35, str(end))
	end = await walk(end, Vector3(0, UPPER, 8.0), 8.0)
	check("ramp climb is smooth", jolt < 0.05 and airborne < 4, "biggest step %.3f m a frame, %d frames off the ground" % [jolt, airborne])
	check("walked back up", end.z > 7.0 and absf(end.y - UPPER) < 0.35, str(end))
	await shot_from(Vector3(6, 3.0, 9), Vector3(-0.5, -2.6, -3), "3_ramp", 3)

	# the vein: open a face with the pickaxe until ore comes out
	var ore: float = main.eco.sold.amounts[Geology.ORE]
	var y := 0.2
	while y > -3.0:
		for dx in [-0.6, 0.0, 0.6, 1.2]:
			for dz in [-1.8, -1.2, -0.6, 0.0, 0.6]:
				bite(0, Vector3(-8.2 + dx, y, 1.2 + dz))
				bite(1, Vector3(-8.2 + dx, y, 1.2 + dz))
		y -= 0.4
		await get_tree().process_frame
	await frames(90)
	check("mineral vein exposed and extracted", main.eco.sold.amounts[Geology.ORE] - ore > 0.3, "%.2f m3 copper" % (main.eco.sold.amounts[Geology.ORE] - ore))
	await shot_from(Vector3(-4.5, 1.6, 3.5), Vector3(-8.2, -2.2, 0.5), "4_vein", 1)

	# collect, tip, pour and sell the ordinary way
	var e: Economy = main.eco
	var money: float = e.money
	main.current = 0
	main.place_bucket(Vector3(-6.0, 0.2, 4.0))
	main.player.position = Vector3(-6.0, 0.1, 5.2)
	var got := 0.0
	for i in 40:
		var x := -5.0 + fmod(i * 0.37, 1.0)
		var z := -0.5 + (i % 7) * 0.3
		var r: Dictionary = main.strike(main.tools[1], Vector3(x, pl.ground_at(x, z), z), Vector3.DOWN, 0.2)
		await frames(2)
		got += r["total"]
		if e.hand.total() > 0.01:
			main.tip_time = 0.0
			main.tip("bucket")
	check("shovel loads tip into the bucket", e.bucket.total() > 0.0, "%.2f m3" % e.bucket.total())
	await frames(30)
	await shot_from(Vector3(-5.0, 1.5, 5.3), Vector3(-6.0, 0.2, 4.0), "5_bucket", 1)
	e.bucket.move_to(e.hopper)
	for i in 600:
		main._work(1.0 / 30.0)
	check("materials sell at the hopper", e.money > money, "$%.0f" % e.money)

	var diff := start - solid() - held()
	check("material conserved", absf(diff) < 0.001 * maxf(1.0, held()), "removed %.3f m3, held and sold %.3f, difference %.5f" % [start - solid(), held(), diff])

	await cost()

	# first-person views of each tool
	e.hand.add([0.25, 0.1, 0, 0, 0])
	main.place_bucket(Vector3(8, 0.1, 8))
	for tool in 4:
		main.select(tool)
		main.rake_level = UPPER
		look(Vector3(1.5, UPPER + 1.6, 10.5), Vector3(0.5, UPPER, 8.2))
		await frames(20)
		await shot("t%d" % tool)
	main.select(0)
	for i in 3:
		main.auto_hold = true
		look(Vector3(1.5, UPPER + 1.6, 10.5), Vector3(5.0, 0.0, 9.0))
		await get_tree().create_timer(0.17).timeout
		await shot("scoop%d" % i)
	main.auto_hold = false
	main.select(2)
	main.auto_hold = true
	look(Vector3(1.5, UPPER + 1.6, 10.5), Vector3(0.5, UPPER, 8.8))
	await get_tree().create_timer(0.4).timeout
	await shot("raking")
	main.auto_hold = false
	main.select(0)
	e.hand.move_to(e.sold)
	e.bucket.add([0.5, 0.3, 0, 0, 0])
	main.bucket.refresh()
	main.player.position = Vector3(8, 0.1, 9.2)
	look(Vector3(8, 1.6, 9.4), Vector3(8, 0.2, 8.0))
	main.use("bucket", true)
	look(Vector3(8, 1.6, 9.4), Vector3(8, 1.0, 4.0))
	await frames(40)
	await shot("carried")
	look(Vector3(3.2, 1.65, Site.yard_z() - 3.4), Vector3(4.2, 0.6, Site.yard_z()))
	await frames(20)
	await shot("yard")
	main.place_bucket(Vector3(1.3, 0.3, 15.2))
	main.player.position = Vector3(1.3, 0.3, 17)
	await frames(30)

	var heights := []
	for q in [Vector2(0, 9), Vector2(0, -8), Vector2(0, 0), Vector2(2, 2), Vector2(-8.2, 0.6)]:
		heights.append(pl.ground_at(q.x, q.y))
	var tracker: Object = main.save()
	while tracker != null and not tracker.is_complete():
		await frames(5)
	await frames(30)
	var f := FileAccess.open("user://eng_expect.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"heights": heights, "plans": pl.plans.size(), "money": e.money, "solid": solid(), "held": held()}, "", true, true))

func verify() -> void:
	var want: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://eng_expect.json"))
	var pl: Planner = main.planner
	var i := 0
	var worst := 0.0
	for q in [Vector2(0, 9), Vector2(0, -8), Vector2(0, 0), Vector2(2, 2), Vector2(-8.2, 0.6)]:
		worst = maxf(worst, absf(pl.ground_at(q.x, q.y) - float(want["heights"][i])))
		i += 1
	check("terrain reloads as dug", worst < 0.02 and absf(solid() - float(want["solid"])) < 0.01, "worst %.3f m" % worst)
	check("plans and markers reload", pl.plans.size() == int(want["plans"]))
	check("money and stores reload", absf(main.eco.money - float(want["money"])) < 1e-6 and absf(held() - float(want["held"])) < 1e-6)
	var roads: Array = JSON.parse_string(FileAccess.get_file_as_string(main.save_state.replace("state.json", "road_data.json")))
	check("road centreline kept", roads.size() == 1 and roads[0]["centerline"].size() > 8, "%d points, gradient %.2f, built %.2f" % [roads[0]["centerline"].size(), roads[0]["gradient"], roads[0]["built"]])

func shot_from(eye: Vector3, at: Vector3, name: String, tool: int) -> void:
	var keep: Vector3 = main.player.position
	main.select(tool)
	look(eye, at)
	await frames(20)
	await shot(name)
	main.player.position = keep

## Holds the dig button for `secs` of game time while the view sweeps a 2 x 1.6 m patch centred at `mid`.
func work_patch(tool: int, mid: Vector3, secs: float) -> float:
	main.select(tool)
	var before := held()
	main.player.frozen = true
	var t := 0.0
	main.auto_hold = false
	await frames(3)
	while t < secs:
		var aim := mid + Vector3(sin(t * 2.3) * 0.8, 0, sin(t * 0.9) * 0.6)
		look(mid + Vector3(0, 1.7, 1.7), aim)
		main.auto_hold = true
		await get_tree().physics_frame
		main.eco.hand.move_to(main.eco.sold)
		t += 1.0 / 60.0
	main.auto_hold = false
	await frames(60)
	return held() - before

## Mean distance of the ground from `level` over a patch.
func roughness(mid: Vector3, level: float) -> float:
	var sum := 0.0
	var n := 0
	for i in 17:
		for j in 13:
			sum += absf(main.planner.ground_at(mid.x - 0.8 + i * 0.1, mid.z - 0.6 + j * 0.1) - level)
			n += 1
	return sum / n

## A bumpy patch: flat at -0.4 with mounds up to 0.2 m on it.
func make_bumps(mid: Vector3) -> void:
	var lumps := func(x: float, z: float) -> float:
		return -0.4 + 0.2 * maxf(0.0, sin((x - mid.x) * 5.0) * sin((z - mid.z) * 5.0))
	for pass_i in 4:
		for i in 9:
			for j in 8:
				var at := Vector3(mid.x - 1.6 + i * 0.4, -0.25, mid.z - 1.4 + j * 0.4)
				main.excavator.dig(main.tools[0], at, Basis(), 0.2, INF, lumps)
		await get_tree().process_frame

## The rake against the shovel on equal ground for equal time, and what the rake must not be able to do.
func compare() -> void:
	var pl: Planner = main.planner
	var keep := pl.assist
	pl.assist = false
	main.rake_locked = false
	# the test's own digging is booked, so the conservation check covers it
	var lost := solid() + held()
	var flat_a := Vector3(12, 0, 8)
	var flat_b := Vector3(16, 0, 8)
	var dug_shovel: float = await work_patch(0, flat_a, 8.0)
	main.rake_locked = true
	main.rake_level = -0.25
	var dug_rake: float = await work_patch(2, flat_b, 8.0)
	check("shovel moves far more than the rake in 8 s", dug_shovel > dug_rake * 4.0 and dug_rake > 0.01, "shovel %.2f m3, rake %.2f m3 (%.3f m3/s)" % [dug_shovel, dug_rake, dug_rake / 8.0])
	var deepest := 0.0
	for i in 21:
		deepest = minf(deepest, pl.ground_at(flat_b.x - 1.0 + i * 0.1, flat_b.z))
	check("rake never goes below its level", deepest > -0.27, "deepest %.3f, level -0.25" % deepest)
	main.rake_level = -2.0
	var nothing: float = await work_patch(2, Vector3(16, 0, 3), 3.0)
	check("rake cannot sink into a deep level", nothing < 1e-6, "%.4f m3 taken" % nothing)
	main.rake_locked = false
	nothing = await work_patch(2, Vector3(12, 0, 3), 2.0)
	check("an auto stroke on flat ground takes nothing", nothing < 0.002, "%.4f m3" % nothing)

	var diff_before := solid() + held() - lost
	var a := Vector3(12, -0.4, -2)
	var b := Vector3(16, -0.4, -2)
	var booked := solid() + held()
	await make_bumps(Vector3(a.x, 0, a.z))
	await make_bumps(Vector3(b.x, 0, b.z))
	await frames(90)
	main.eco.sold.add([booked - solid() - held(), 0, 0, 0, 0])
	var rough := roughness(a, -0.4)
	main.rake_locked = true
	main.rake_level = -0.4
	var raked: float = await work_patch(2, a, 10.0)
	main.rake_locked = false
	var shovelled: float = await work_patch(0, b, 10.0)
	var after_rake := roughness(a, -0.4)
	var after_shovel := roughness(b, -0.4)
	check("rake leaves a flatter surface for less material", after_rake < rough * 0.5 and after_rake < after_shovel * 0.5 and raked < shovelled,
		"bumps %.3f m, raked %.3f (%.2f m3), shovelled %.3f (%.2f m3)" % [rough, after_rake, raked, after_shovel, shovelled])
	check("raking keeps the books", absf(diff_before) < 0.001 * maxf(1.0, held()), "difference %.5f" % diff_before)
	pl.assist = keep
	main.rake_locked = false
	main.select(0)

## Cost of one bite by brush size, frame times while a big brush digs for a while, and the planner's redraw.
func cost() -> void:
	var t: DigTool = main.tools[0]
	for r in [0.6, 1.0, 1.3]:
		t.radius = r
		var total := 0
		var worst := 0
		for i in 30:
			var at := Vector3(12.0 + fmod(i * 0.7, 4.0), -0.3 - i * 0.03, -6.0 + (i % 5) * 0.8)
			var t0 := Time.get_ticks_usec()
			bite(0, at, 0.033)
			var us := Time.get_ticks_usec() - t0
			total += us
			worst = maxi(worst, us)
			await get_tree().process_frame
		print("COST dig radius %.1f: avg %.2f ms, worst %.2f ms" % [r, total / 30000.0, worst / 1000.0])
	t.radius = 0.6
	var t0 := Time.get_ticks_usec()
	main.planner.refresh(1)
	main.planner.refresh(3)
	print("COST redraw two plans: %.2f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	main.select(0)
	t.radius = 1.3
	look(Vector3(14, 1.6, 4), Vector3(14, -0.5, 1.5))
	main.auto_hold = true
	var times: Array = []
	var last := Time.get_ticks_usec()
	for i in 600:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		main.eco.hand.move_to(main.eco.sold)
		if i % 100 == 99:
			look(Vector3(14, 1.6, 4), Vector3(13 + i / 300.0, -1.5, 1.5 - i / 200.0))
	main.auto_hold = false
	t.radius = 0.6
	var sum := 0.0
	for x in times:
		sum += x
	times.sort()
	print("COST holding a 1.3 m brush: avg frame %.2f ms, 99th %.2f ms, worst %.2f ms" % [sum / times.size(), times[int(times.size() * 0.99)], times[-1]])
	check("large brush stays playable", sum / times.size() < 16.7)
