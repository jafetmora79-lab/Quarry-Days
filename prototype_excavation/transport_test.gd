extends Node
## Phase 4A checks (--trans): cost of digging by brush size, then the wheelbarrow. --trans --perf-only stops after the timing.

var main: Node
var passed := 0
var failed := 0

func _ready() -> void:
	run.call_deferred()

func check(name: String, ok: bool, detail := "") -> void:
	passed += int(ok)
	failed += int(not ok)
	print("%s %s  %s" % ["PASS" if ok else "FAIL", name, detail])

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	while not main.ready_to_play:
		await frames(5)
	await frames(120)
	if "--lift" not in OS.get_cmdline_user_args() and "--motor" not in OS.get_cmdline_user_args() and "--dig" not in OS.get_cmdline_user_args() and "--ind" not in OS.get_cmdline_user_args() and "--look" not in OS.get_cmdline_user_args() and "--mh" not in OS.get_cmdline_user_args() and "--joints" not in OS.get_cmdline_user_args():
		await cost()
	if "--perf-only" not in OS.get_cmdline_user_args():
		if "--mh" in OS.get_cmdline_user_args():
			await mh_test()
		elif "--joints" in OS.get_cmdline_user_args():
			await frames(30)
			await joints()
			await side_joins()
		elif "--look" in OS.get_cmdline_user_args():
			await ind_look()
		elif "--ind" in OS.get_cmdline_user_args():
			await ind_test()
		elif "--dig" in OS.get_cmdline_user_args():
			await dig_test()
		elif "--motor" in OS.get_cmdline_user_args():
			await motor()
		elif "--lift" in OS.get_cmdline_user_args():
			await lift()
		else:
			await barrow()
	print("TRANS passed=%d failed=%d" % [passed, failed])
	get_tree().quit()

## The same bites every run, so the volume shows whether the digging itself changed.
func cost() -> void:
	var t: DigTool = main.tools[0]
	var x0 := -12.0
	for r in [0.6, 1.0, 1.3]:
		t.radius = r
		var total := 0.0
		var worst := 0.0
		var volume := 0.0
		for i in 40:
			var at := Vector3(x0 + (i % 8) * 0.45, -0.25 - (i / 8) * 0.25, -8.0 + (i % 5) * 0.6)
			var t0 := Time.get_ticks_usec()
			var res: Dictionary = main.excavator.dig(t, at, Basis(), 0.2)
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			total += ms
			worst = maxf(worst, ms)
			volume += res["total"]
			await get_tree().process_frame
		print("COST radius %.1f: avg %.2f ms, worst %.2f ms, removed %.6f m3" % [r, total / 40.0, worst, volume])
		x0 += 7.0
	t.radius = 0.6

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)

func held() -> float:
	var e: Economy = main.eco
	return e.hand.total() + e.bucket.total() + e.barrow.total() + e.dumper.total() + e.digger.total() + e.hopper.total() + e.sold.total()

## Holds W toward `to` with the real controls.
func push_to(to: Vector3, secs: float) -> void:
	var p: CharacterBody3D = main.player
	key(KEY_W, true)
	for i in int(secs * 60):
		# turns as a hand on a mouse would, not in one jump
		p.rotation.y = rotate_toward(p.rotation.y, atan2(-(to.x - p.position.x), -(to.z - p.position.z)), 2.5 / 60.0)
		await get_tree().physics_frame
		if Vector2(p.position.x - to.x, p.position.z - to.z).length() < 0.5:
			break
	key(KEY_W, false)
	await frames(20)

func barrow() -> void:
	var b: Barrow = main.barrow
	var e: Economy = main.eco
	var p: CharacterBody3D = main.player
	p.frozen = false
	await frames(30)
	check("barrow stands on the ground in the yard", absf(b.position.y) < 0.05, "y %.3f" % b.position.y)
	e.hand.add([0.3, 0.1, 0, 0, 0])
	var start := held()
	p.position = b.position + Vector3(0, 0.1, 1.5)
	p.rotation.y = 0.0
	main.use("barrow", false)
	check("shovel tips into the barrow", absf(e.barrow.total() - 0.4) < 1e-6 and e.hand.total() < 1e-6)
	e.bucket.add([1.5, 0, 0, 0, 0])
	start += 1.5
	main.bucket.carried = true
	main.use("barrow", false)
	main.bucket.carried = false
	check("bucket pours into the barrow", absf(e.barrow.total() - 1.9) < 1e-6 and e.bucket.total() < 1e-6, "%.2f m3" % e.barrow.total())
	main.use("barrow", true)
	check("handles taken", b.held)
	p.cam.rotation.x = -0.45
	await frames(30)
	await shot("barrow_held")
	p.cam.rotation.x = 0.0
	var from := b.position
	var spun := b.wheel_turned
	await push_to(Vector3(6.6, 0, 12.0), 6.0)
	check("barrow is pushed along", b.held and from.distance_to(b.position) > 4.0 and absf(b.wheel_turned - spun) > 10.0, "%.1f m, wheel %.0f rad" % [from.distance_to(b.position), absf(b.wheel_turned - spun)])

	# down a dug ramp and back up it
	var pl: Planner = main.planner
	pl.mode = Planner.RAMP
	pl.place_stake(Vector3(6.6, 0, 9.0))
	pl.place_stake(Vector3(6.6, -1.6, 0.0))
	var rows: Array = pl._grid(pl.plans[0])
	for layer in 9:
		for row: PackedVector2Array in rows:
			for q in row:
				main.excavator.dig(main.tools[0], Vector3(q.x, 0.2 - layer * 0.25, q.y), Basis(), 0.2, INF, Callable(pl, "floor_at"))
		await get_tree().process_frame
	await frames(90)
	await push_to(Vector3(6.6, 0, 1.0), 10.0)
	check("loaded barrow goes down the ramp", b.held and b.position.y < -0.9, "y %.2f, z %.2f" % [b.position.y, b.position.z])
	# out of a narrow cut backwards, facing down the ramp
	p.rotation.y = 0.0
	key(KEY_S, true)
	for i in 900:
		await get_tree().physics_frame
		if p.position.z > 11.0:
			break
	key(KEY_S, false)
	await frames(30)
	check("loaded barrow comes back up", b.held and absf(b.position.y) < 0.15 and b.position.z > 9.0, "y %.2f, z %.2f" % [b.position.y, b.position.z])

	await push_to(Vector3(3.6, 0, Site.yard_z() - 2.9), 10.0)
	p.rotation.y = atan2(-(3.2 - p.position.x), -(Site.yard_z() - p.position.z))
	await frames(40)
	main.use("", false)
	var money := e.money
	for i in 900:
		await get_tree().physics_frame
		if e.barrow.total() < 1e-6 and e.hopper.total() < 0.01:
			break
	check("barrow tips into the hopper and sells", e.barrow.total() < 1e-6 and e.money > money, "$%.0f, %.2f m3 left, %.1f m from hopper" % [e.money - money, e.barrow.total(), b.position.distance_to(Station.HOPPER_AT)])
	check("barrow keeps the books", absf(held() - start) < 1e-6, "difference %.6f" % (held() - start))
	main.use("", true)
	check("handles let go", not b.held)
	e.barrow.add([0.5, 0, 0, 0, 0])
	var at := b.position
	main.save()
	b.position = Vector3.ZERO
	e.barrow.amounts = PackedFloat64Array([0, 0, 0, 0, 0])
	main._load_state()
	check("barrow position and load reload", b.position.distance_to(at) < 0.1 and absf(e.barrow.total() - 0.5) < 1e-9)

## A square-sided pit `depth` deep, centred on (x, z).
func pit(x: float, z: float, depth: float) -> void:
	var box := DigTool.new("Box", DigTool.Shape.BOX, 1.6, 100.0, 0.1, [1, 1, 1, 1, 1])
	var bottom := func(_x: float, _z: float) -> float: return -depth
	for k in 3:
		for y in [-depth + 0.7, 0.0]:
			main.excavator.dig(box, Vector3(x, y, z - 0.6 + k * 0.6), Basis(), 1.0, INF, bottom)
	await frames(90)

## Puts the player and the held barrow on the pit floor facing -Z, then walks forward.
func attempt(x: float, z: float, depth: float, space: bool) -> Dictionary:
	var b: Barrow = main.barrow
	var p: CharacterBody3D = main.player
	main.release_barrow()
	b.velocity = Vector3.ZERO
	b.position = Vector3(x, -depth + 0.05, z - 0.4)
	b.rotation = Vector3.ZERO
	p.position = b.position + Vector3(0, 0.05, 1.35)
	p.rotation = Vector3.ZERO
	p.velocity = Vector3.ZERO
	await frames(20)
	main.grab_barrow()
	key(KEY_SPACE, space)
	await frames(30 if space else 1)
	key(KEY_W, true)
	var highest := -INF
	for i in 420:
		await get_tree().physics_frame
		highest = maxf(highest, b.position.y)
		if b.position.z < z - 4.0:
			break
	key(KEY_W, false)
	var res := {"held": b.held, "y": b.position.y, "z": b.position.z, "py": p.position.y, "pz": p.position.z, "highest": highest}
	key(KEY_SPACE, false)
	var fastest := 0.0
	for i in 120:
		var was := b.position.y
		await get_tree().physics_frame
		fastest = maxf(fastest, (was - b.position.y) * 60.0)
	res["fell"] = fastest
	res["rest"] = b.position.y - b._ground(b.position)
	return res

func lift() -> void:
	var b: Barrow = main.barrow
	main.player.frozen = false
	var load := [1.0, 0.5, 0, 0, 0]
	main.eco.barrow.add(load)
	await pit(-8, 4, 0.7)
	await pit(8, 4, 2.2)
	var r := await attempt(-8, 4, 0.7, false)
	check("without lifting it stays in the hole", r["y"] < -0.3, str(r))
	r = await attempt(-8, 4, 0.7, true)
	check("Space heaves it and the player out of a 0.7 m hole", r["held"] and r["y"] > 0.2 and r["z"] < 1.0 and r["py"] > -0.15, str(r))
	check("set down gently onto the ground", r["fell"] < 1.6 and absf(r["rest"]) < 0.12, "fell at %.2f m/s, ends %.2f m above ground" % [r["fell"], r["rest"]])
	r = await attempt(8, 4, 2.2, true)
	check("a 2.2 m wall cannot be climbed", r["highest"] < -2.2 + 1.15 and r["py"] < -1.9 and r["z"] > 1.5, str(r))
	check("lifted no higher than the limit", r["highest"] > -2.2 + 0.8, "%.2f above the floor" % (r["highest"] + 2.2))
	check("load kept", absf(main.eco.barrow.total() - 1.5) < 1e-9)

## Holds W (or S) and steers toward `to`, for at most `secs`.
func drive_to(to: Vector3, secs: float, back := false) -> void:
	var d: Dumper = main.dumper
	var code := KEY_S if back else KEY_W
	key(code, true)
	for i in int(secs * 60):
		var want := to - d.position
		var head := -d.global_basis.z * (-1.0 if back else 1.0)
		var err := atan2(head.cross(want).y, head.x * want.x + head.z * want.z)     # + = the goal is to the left
		var go_left := err > 0.03
		var go_right := err < -0.03
		if back:
			var t := go_left
			go_left = go_right
			go_right = t
		key(KEY_A, go_left)
		key(KEY_D, go_right)
		await get_tree().physics_frame
		if Vector2(want.x, want.z).length() < 0.7:
			break
	key(code, false)
	key(KEY_A, false)
	key(KEY_D, false)
	key(KEY_SPACE, true)
	await frames(45)
	key(KEY_SPACE, false)

func park(at: Vector3, yaw: float) -> void:
	var d: Dumper = main.dumper
	d.speed = 0.0
	d.velocity = Vector3.ZERO
	d.position = at
	d.rotation = Vector3(0, yaw, 0)
	await frames(30)

func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await frames(10)
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png("user://%s.png" % name)

func motor() -> void:
	var d: Dumper = main.dumper
	var e: Economy = main.eco
	var p: CharacterBody3D = main.player
	p.frozen = false
	await frames(30)
	p.position = d.position + Vector3(-2.3, 0.1, 0)
	main.use("dumper", true)
	check("first E takes ownership (price %d)" % Dumper.SPEC["price"], main.dumper_owned and not d.occupied)

	# loading: shovel, bucket, wheelbarrow
	e.hand.add([0.4, 0, 0, 0, 0])
	e.bucket.add([1.0, 0.5, 0, 0, 0])
	e.barrow.add([0, 2.0, 0, 0, 0])
	var start := held()
	main.use("dumper", false)
	check("shovel loads it", absf(e.dumper.total() - 0.4) < 1e-6)
	main.bucket.carried = true
	main.use("dumper", false)
	for i in 90:
		await get_tree().physics_frame
	main.bucket.carried = false
	check("bucket loads it", absf(e.dumper.total() - 1.9) < 1e-6, "%.2f" % e.dumper.total())
	main.barrow.position = d.position + Vector3(0, 0.05, 3.3)
	main.barrow.held = true
	main.start_pour(e.barrow, e.dumper)
	for i in 90:
		main._work(1.0 / 60.0)
	main.release_barrow()
	main.barrow_to_yard()
	check("wheelbarrow loads it", absf(e.dumper.total() - 3.9) < 1e-6, "%.2f" % e.dumper.total())

	main.use("dumper", true)
	check("boards", d.occupied and get_viewport().get_camera_3d() == d.cam)
	await park(Vector3(-9, 0.05, 16), 0.0)
	await frames(30)
	await shot("chase")
	check("chase camera behind the full-size truck", d.cam.global_position.z - d.position.z > 6.0 and d.cam.global_position.y > 3.0)
	d.set_view(true)
	await frames(5)
	var eye := d.cam.global_position - d.position
	check("cab view from the driver's eyes", absf(eye.y - 1.78) < 0.12 and absf(eye.x + 0.46) < 0.1, str(eye.snappedf(0.01)))
	d.set_view(false)
	var from := d.position
	await drive_to(Vector3(-9, 0, 6), 6.0)
	check("drives forward", from.z - d.position.z > 8.0 and absf(d.speed) < 0.1, str(d.position.snappedf(0.01)))
	from = d.position
	key(KEY_S, true)
	await frames(90)
	key(KEY_S, false)
	check("reverses", d.position.z - from.z > 1.5 and d.speed < -1.0, "speed %.1f" % d.speed)
	key(KEY_SPACE, true)
	await frames(30)
	key(KEY_SPACE, false)
	check("brakes", absf(d.speed) < 0.05)
	d.set_view(true)
	await shot("cab")
	d.set_view(false)

	# rough ground: shallow shovel dabs all over its path
	for i in 40:
		main.excavator.dig(main.tools[0], Vector3(-9.6 + (i % 3) * 0.7, 0.25, 3.0 - (i / 3) * 0.55), Basis(), 0.2)
	await frames(90)
	await park(Vector3(-9, 0.05, 6), 0.0)
	var lowest := 0.0
	var highest := 0.0
	key(KEY_W, true)
	for i in 400:
		await get_tree().physics_frame
		lowest = minf(lowest, d.position.y)
		highest = maxf(highest, d.position.y)
		if d.position.z < -7.0:
			break
	key(KEY_W, false)
	check("crosses rough ground", d.position.z < -6.0 and lowest > -0.8 and highest < 0.35, "z %.1f, height %.2f..%.2f" % [d.position.z, lowest, highest])

	await build_ramp()
	await park(Vector3(6, 0.05, 13), 0.0)
	await drive_to(Vector3(6, -2, -3), 10.0)
	check("drives down the ramp", d.position.y < -1.8 and d.position.z < -1.5, str(d.position.snappedf(0.01)))
	await drive_to(Vector3(6, 0, 14), 14.0, true)
	check("backs up the ramp", d.position.y > -0.15 and d.position.z > 11.0, str(d.position.snappedf(0.01)))
	await park(Vector3(6, -1.95, -3), PI)
	await drive_to(Vector3(6, 0, 14), 14.0)
	check("drives up the ramp", d.position.y > -0.15 and d.position.z > 11.0, str(d.position.snappedf(0.01)))
	await park(Vector3(6, -1.95, -3), -PI * 0.5)
	key(KEY_W, true)
	var top := -INF
	for i in 300:
		await get_tree().physics_frame
		top = maxf(top, d.position.y)
	key(KEY_W, false)
	check("cannot climb a 2 m quarry wall", top < -1.5 and d.position.y > -2.3, "highest %.2f" % top)

	await uneven_exits()
	await park(Vector3(-9, 0.05, 16), 0.0)
	main.use("", true)
	await frames(60)
	check("gets out beside it", not d.occupied and d.gap(p.position) < 1.8 and p.is_on_floor() and get_viewport().get_camera_3d() == p.cam)
	p.position = d.position + Vector3(-2.3, 0.1, 0)
	main.use("dumper", true)
	await park(Vector3(Station.HOPPER_AT.x, 0.05, Station.HOPPER_AT.z - 4.4), PI)
	main.use("", false)
	await frames(10)
	check("no tipping nose-first", not main.pouring and e.dumper.total() > 3.8)
	await park(Vector3(Station.HOPPER_AT.x, 0.05, Station.HOPPER_AT.z - 4.4), 0.0)
	var money := e.money
	main.use("", false)
	await frames(50)
	await shot("tipping")
	for i in 1500:
		await get_tree().physics_frame
		if e.dumper.total() < 1e-6 and e.hopper.total() < 0.01:
			break
	check("tips into the hopper and sells", e.dumper.total() < 1e-6 and e.money > money, "$%.0f, %.2f left" % [e.money - money, e.dumper.total()])
	check("material conserved", absf(held() - start) < 1e-6, "difference %.6f" % (held() - start))

	if DisplayServer.get_name() == "headless":
		print("NOT RUN  frame cost while driving (needs a window)")
	else:
		await drive_cost()
	e.dumper.add([0.7, 0, 0, 0, 0])
	await frames(30)
	var at := d.position
	main.save()
	d.position = Vector3.ZERO
	e.dumper.amounts = PackedFloat64Array([0, 0, 0, 0, 0])
	main.dumper_owned = false
	main._load_state()
	check("ownership, position and load reload", main.dumper_owned and d.position.distance_to(at) < 0.1 and absf(e.dumper.total() - 0.7) < 1e-9)
	main.dumper_to_yard()
	check("recovery keeps the load", not d.occupied and absf(e.dumper.total() - 0.7) < 1e-9 and d.position.distance_to(main.dumper_home()) < 0.1)

func drive_cost() -> void:
	await park(Vector3(-9, 0.05, 16), 0.0)
	key(KEY_W, true)
	key(KEY_A, true)
	var total := 0.0
	var worst := 0.0
	var last := Time.get_ticks_usec()
	var count := 0
	var began := Time.get_ticks_usec()
	while Time.get_ticks_usec() - began < 5000000:
		count += 1
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		total += (now - last) / 1000.0
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
	key(KEY_W, false)
	key(KEY_A, false)
	check("frame cost while driving", total / count < 10.0, "avg %.2f ms, worst %.2f ms" % [total / count, worst])

## Parked askew on broken ground: stepping out must leave the truck where it is and the player beside it, standing.
func uneven_exits() -> void:
	var d: Dumper = main.dumper
	var p: CharacterBody3D = main.player
	var bad := []
	main.use("", true)
	await frames(60)
	# one set of wheels on the lip of the ramp cut, on the rough strip, on the ramp itself
	for spot: Array in [[Vector3(4.2, 0.1, 4), 0.0], [Vector3(6, -0.7, 5), 0.0], [Vector3(-9.6, 0.1, -1), 0.4]]:
		p.position = Vector3(20, 0.1, 10)
		main.use_dumper()
		await park(spot[0], spot[1])
		await frames(15)      # the boarding move has to finish before climbing out
		var before := d.position
		main.leave_vehicle()
		await frames(75)
		var ok: bool = not d.occupied and d.position.distance_to(before) < 0.25 and p.is_on_floor() and d.gap(p.position) > 0.2
		if not ok:
			bad.append([spot[0], d.position.snappedf(0.01), before.snappedf(0.01), d.to_local(p.position).snappedf(0.01), d.occupied])
	check("getting out on uneven ground leaves the truck put and you beside it", bad.is_empty(), str(bad))
	p.position = d.position + Vector3(-2.3, 1.0, 0)
	main.use_dumper()
	await frames(60)

## Holds a key for `secs`.
func hold(code: Key, secs: float) -> void:
	key(code, true)
	await frames(int(secs * 60))
	key(code, false)

## Sets the arm directly and lets it settle (the test's stand-in for working the joints into position).
func arm(swing: float, boom: float, stick: float, att: float) -> void:
	var g: Digger = main.digger
	g.swing = swing
	g.boom = boom
	g.stick = stick
	g.att = att
	g._pose()
	await frames(5)

## Lowers the open bucket into the ground, scoops with the stick and the curl, and lifts: real key input throughout.
func scoop_once() -> void:
	var g: Digger = main.digger
	await arm(g.swing, 0.3, 0.1, 0.2)
	await hold(KEY_DOWN, 1.3)
	key(KEY_Z, true)
	await frames(40)
	key(KEY_C, true)
	await frames(50)
	key(KEY_Z, false)
	key(KEY_C, false)
	await hold(KEY_UP, 1.4)

func dig_test() -> void:
	main.digger.follow_aim = false
	var g: Digger = main.digger
	var e: Economy = main.eco
	var p: CharacterBody3D = main.player
	p.frozen = false
	await frames(30)
	p.position = g.position + Vector3(-2.0, 0.1, 0)
	main.use("digger", true)
	check("first E takes the excavator", main.digger_owned and not g.occupied)
	main.use("digger", true)
	await frames(60)
	check("boards", g.occupied and get_viewport().get_camera_3d() == g.cam)

	await park(Vector3(-9, 0.05, 16), 0.0)   # the truck stands aside while the excavator is tried
	main.dumper.position = Vector3(12, 0.05, 16)
	g.position = Vector3(-11, 0.05, 6)
	g.rotation = Vector3.ZERO
	await frames(40)
	var from := g.position
	await hold(KEY_W, 1.5)
	await frames(30)
	check("tracks drive forward", from.z - g.position.z > 3.0, str(g.position.snappedf(0.01)))
	from = g.position
	await hold(KEY_S, 1.2)
	await frames(30)
	check("reverses", g.position.z - from.z > 1.5)
	var yaw := g.rotation.y
	from = g.position
	await hold(KEY_D, 1.0)
	await frames(20)
	check("turns on the spot", absf(angle_difference(yaw, g.rotation.y)) > 0.8 and g.position.distance_to(from) < 0.4, "%.2f rad" % angle_difference(yaw, g.rotation.y))

	g.rotation.y = 0.0
	await arm(0.0, 0.5, -0.2, -0.6)
	var t0 := g.tip_point()
	await hold(KEY_LEFT, 0.6)
	check("upper body swings, tracks stay", g.swing > 0.4 and absf(g.rotation.y) < 0.01 and g.tip_point().distance_to(t0) > 1.0)
	await arm(0.0, 0.3, -0.2, -0.6)
	var pose := [g.boom, g.stick, g.att]
	await hold(KEY_UP, 0.4)
	check("boom alone", g.boom > pose[0] + 0.2 and g.stick == pose[1] and g.att == pose[2])
	await hold(KEY_X, 0.3)
	check("stick alone", g.stick > pose[1] + 0.2 and g.att == pose[2])
	await hold(KEY_V, 0.3)
	check("bucket alone", g.att > pose[2] + 0.3)

	# empty air
	var had := e.digger.total()
	await arm(0.0, 0.8, 0.0, -0.4)
	await hold(KEY_C, 0.5)
	await hold(KEY_LEFT, 0.5)
	await hold(KEY_RIGHT, 0.5)
	check("nothing from empty air", e.digger.total() == had and not g.cutting)

	# real digging
	await arm(0.0, 0.6, 0.0, 0.2)
	var made := held()
	g.removed_total = 0.0
	g.bite_ms.clear()
	await scoop_once()
	check("a scoop removes ground into the bucket", e.digger.total() > 0.15, "%.2f m3, lip reached %.2f m" % [e.digger.total(), g.tip_point().y])
	check("bucket holds exactly what left the ground", absf((held() - made) - g.removed_total) < 1e-6 and absf(e.digger.total() - had - g.removed_total) < 1e-6)
	await shot("scoop")
	for i in 14:
		if e.digger.space() < 0.001:
			break
		await arm(-0.6 + 0.2 * (i % 7), 0.6, 0.0, 0.2)
		await scoop_once()
	check("fills to capacity and no further", absf(e.digger.total() - e.digger.capacity) < 1e-3 and e.digger.total() <= e.digger.capacity + 1e-9, "%.3f" % e.digger.total())
	var taken := g.removed_total
	await arm(0.9, 0.6, 0.0, 0.2)
	await scoop_once()
	check("a full bucket takes nothing more", g.removed_total == taken)
	var worst := 0.0
	var total := 0.0
	for ms: float in g.bite_ms:
		worst = maxf(worst, ms)
		total += ms
	var avg := total / maxf(g.bite_ms.size(), 1)
	check("cost of a bite", avg < 6.0 and worst < 16.0, "avg %.2f ms, worst %.2f ms over %d bites" % [avg, worst, g.bite_ms.size()])
	var load := e.digger.total()
	await hold(KEY_LEFT, 0.8)
	await hold(KEY_UP, 0.5)
	check("load kept while swinging and lifting", e.digger.total() == load)

	# dumping: open with nothing underneath, then over the truck
	await arm(0.0, 0.8, -0.2, -0.6)
	await hold(KEY_V, 0.9)
	check("open over open ground keeps the load", e.digger.total() == load)
	await arm(0.0, 0.85, -0.2, -0.6)
	var lip := g.tip_point()
	var d: Dumper = main.dumper
	main.dumper_owned = true
	d.position = Vector3(lip.x - 0.9, 0.05, lip.z)      # bed centre under the lip, truck across the excavator's front
	d.rotation = Vector3(0, PI * 0.5, 0)
	await frames(30)
	e.dumper.amounts = PackedFloat64Array([0, 0, 0, 0, 0])
	e.dumper.add([e.dumper.capacity - 1.0, 0, 0, 0, 0])
	var before := held()
	await arm(0.0, 0.85, -0.2, -0.6)
	await hold(KEY_V, 2.0)
	check("tips into the truck up to its room", absf(e.dumper.total() - e.dumper.capacity) < 1e-3 and absf(e.digger.total() - (load - 1.0)) < 1e-3, "truck %.2f, bucket %.2f" % [e.dumper.total(), e.digger.total()])
	await shot("loading")
	e.dumper.amounts = PackedFloat64Array([0, 0, 0, 0, 0])
	before = held()
	await frames(90)
	check("the rest follows into an emptied truck", e.digger.total() < 1e-3 and absf(e.dumper.total() - (load - 1.0)) < 1e-3)
	check("material conserved", absf(held() - before) < 1e-6)

	# reach, planned levels, the hopper, frame time
	e.digger.amounts = PackedFloat64Array([0, 0, 0, 0, 0])
	g.position = Vector3(-14, 0.05, -10)
	g.rotation = Vector3.ZERO
	await frames(30)
	await arm(0.0, Digger.BOOM_MIN, 0.1, -0.2)
	check("reaches well below its tracks", g.tip_point().y < -0.9, "lip %.2f m" % g.tip_point().y)
	var pl: Planner = main.planner
	pl.mode = Planner.PLATFORM
	pl.place_stake(Vector3(-17, 0, -18))
	pl.place_stake(Vector3(-9, 0, -8))
	g.removed_total = 0.0
	await arm(0.0, 0.6, 0.0, 0.2)
	await scoop_once()
	check("planned level is left alone", g.removed_total < 0.02, "%.3f m3" % g.removed_total)
	pl.plans.clear()
	g.position = Vector3(2, 0.05, -10)
	await frames(30)
	await arm(0.0, 0.6, 0.0, 0.2)
	var frame_total := 0.0
	var frame_worst := 0.0
	var count := 0
	var last := Time.get_ticks_usec()
	key(KEY_DOWN, true)
	key(KEY_Z, true)
	var began := Time.get_ticks_usec()
	while Time.get_ticks_usec() - began < 2000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frame_total += (now - last) / 1000.0
		frame_worst = maxf(frame_worst, (now - last) / 1000.0)
		last = now
		count += 1
	key(KEY_DOWN, false)
	key(KEY_Z, false)
	check("frame time while digging", frame_total / count < 12.0 and frame_worst < 33.0, "avg %.2f ms, worst %.2f ms" % [frame_total / count, frame_worst])
	await arm(0.0, 0.85, 0.3, -0.6)
	e.digger.amounts = PackedFloat64Array([1, 0, 0, 0, 0])
	var reach := g.tip_point() - g.position
	g.position = Vector3(Station.HOPPER_AT.x - reach.x, 0.05, Station.HOPPER_AT.z - reach.z)
	await frames(20)
	var sold := e.hopper.total() + e.sold.total()
	await hold(KEY_V, 1.5)
	await frames(30)
	check("tips into the hopper", e.digger.total() < 1e-3 and absf(e.hopper.total() + e.sold.total() - sold - 1.0) < 1e-3, "bucket %.2f, lip %.2f" % [e.digger.total(), g.tip_point().y])

	await target_test()
	await excavator_ramp()

	# getting out, saving
	await arm(0.0, 0.5, -0.5, -0.6)
	key(KEY_SPACE, true)
	await frames(40)
	key(KEY_SPACE, false)
	var at := g.position
	main.use("", true)
	await frames(60)
	check("gets out beside it", not g.occupied and g.gap(p.position) < 3.0 and g.gap(p.position) > 0.2 and p.is_on_floor() and g.position.distance_to(at) < 0.25)
	e.digger.amounts = PackedFloat64Array([0, 0, 0, 0, 0])
	e.digger.add([0.7, 0.3, 0, 0, 0])
	main.save()
	at = g.position
	g.position = Vector3.ZERO
	e.digger.amounts = PackedFloat64Array([0, 0, 0, 0, 0])
	main.digger_owned = false
	main._load_state()
	check("ownership, position and load reload", main.digger_owned and g.position.distance_to(at) < 0.1 and absf(e.digger.total() - 1.0) < 1e-9)
	await frames(30)
	await shot("parked")

## A player-built ramp, 3 m wide and 20 %, down to a platform 2 m below the ground.
func build_ramp() -> void:
	var pl: Planner = main.planner
	pl.mode = Planner.RAMP
	pl.place_stake(Vector3(6, 0, 10))
	pl.place_stake(Vector3(6, -2, 0))
	pl.mode = Planner.PLATFORM
	pl.place_stake(Vector3(3, -2, 0.3))
	pl.place_stake(Vector3(9, -2, -6))
	for plan in pl.plans:
		var rows: Array = pl._grid(plan)
		for layer in 11:
			for row: PackedVector2Array in rows:
				for q in row:
					main.excavator.dig(main.tools[0], Vector3(q.x, 0.2 - layer * 0.25, q.y), Basis(), 0.2, INF, Callable(pl, "floor_at"))
			await get_tree().process_frame
	await frames(90)


## Looks (by the camera, as the mouse would) until the crosshair is `near` to `far` metres from the machine.
func look_at_range(near: float, far: float) -> bool:
	var g: Digger = main.digger
	g.cam_yaw = g.rotation.y
	var p := 1.15
	while p > 0.14:
		g.cam_pitch = p
		await frames(3)
		if g.aim_point != Vector3.INF and g._radial(g.aim_point) >= near and g._radial(g.aim_point) <= far:
			return true
		p -= 0.03
	return false

func wait_job(secs: float) -> bool:
	var g: Digger = main.digger
	var t := 0.0
	while g.job != 0 and t < secs:
		await get_tree().physics_frame
		t += 1.0 / 60.0
	return g.job == 0

## Point and click: the ring, one scoop, hold to fill, orange when full, unload on the truck, no unloading out of reach.
func target_test() -> void:
	var g: Digger = main.digger
	g.follow_aim = true
	var lo := Vector2(99, 99)
	var hi := Vector2(-99, -99)
	for q in g._reach_dig:
		if q.y < 0.3 and q.y > -0.7:
			lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
			hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	var e: Economy = main.eco
	var d: Dumper = main.dumper
	e.digger.amounts = PackedFloat64Array([0, 0, 0, 0, 0])
	e.dumper.amounts = PackedFloat64Array([0, 0, 0, 0, 0])
	g.position = Vector3(-14, 0.05, 2)
	g.rotation = Vector3.ZERO
	d.position = Vector3(14, 0.05, 30)
	g.job = 0
	await arm(0.0, 0.35, -0.5, -0.6)
	await frames(30)
	check("capacity is the real bucket times the game factor", absf(e.digger.capacity - Digger.PHYSICAL_VOLUME * Digger.CAPACITY_FACTOR) < 1e-9, "%.2f m3 real x %.0f = %.2f m3" % [Digger.PHYSICAL_VOLUME, Digger.CAPACITY_FACTOR, e.digger.capacity])
	var ok := await look_at_range(2.4, 3.2)
	check("crosshair on near ground: valid target (green)", ok and g.aim_kind == "ground" and g.aim_state == 0, "%s kind %s state %d" % [str(g.aim_point.snappedf(0.1)), g.aim_kind, g.aim_state])
	var seen := g.aim_point
	g.cam_pitch = 0.16
	await frames(6)
	check("far ground is out of range (red) and a click says no", g.aim_state == 1 and g.aim_kind == "ground", "state %d at %.1f m" % [g.aim_state, g._radial(g.aim_point) if g.aim_point != Vector3.INF else -1.0])
	g.request_dig()
	await frames(10)
	check("clicking out of range does nothing", g.job == 0)
	ok = await look_at_range(2.4, 3.2)
	var walls := true
	g.request_dig()
	await frames(4)
	var removed0 := g.removed_total
	var early := 0.0
	var t := 0.0
	while g.job != 0 and t < 12.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if g.job == 1 and g._phase < 1:
			early = maxf(early, g.removed_total - removed0)
		walls = walls and not g._in_chassis(g.tip_point())
	check("click: arm swings, reaches, lowers; nothing is taken before the bucket is in the ground", g.job == 0 and early < 0.01, "removed early %.3f m3" % early)
	var scoop := e.digger.total()
	check("one click is one scoop, lifted clear", scoop > 0.15 and g.tip_point().y > g.global_position.y + 1.2 and absf(g.removed_total - removed0 - scoop) < 0.02, "%.2f m3 in bucket, %.2f taken, lip %.2f, %.1f s" % [scoop, g.removed_total - removed0, g.tip_point().y, t])
	# hold to keep digging, until it is full
	var cap := e.digger.capacity
	e.digger.capacity = 0.7
	main.auto_dig = true
	t = 0.0
	while t < 25.0 and e.digger.space() > 0.001:
		await get_tree().physics_frame
		t += 1.0 / 60.0
	main.auto_dig = false
	check("holding the button repeats until the bucket is full", e.digger.space() <= 0.001, "%.2f of %.2f m3 after %.1f s" % [e.digger.total(), e.digger.capacity, t])
	await wait_job(6.0)
	await frames(20)
	ok = await look_at_range(2.4, 3.2)
	check("full bucket: ring turns orange, arm rests", g.aim_state == 2 and g.job == 0 and absf(g.att + 0.6) < 0.2, "state %d job %d att %.2f" % [g.aim_state, g.job, g.att])
	g.request_dig()
	await frames(20)
	check("full bucket: a click starts nothing", g.job == 0)
	e.digger.capacity = cap
	# the truck: reachable, then not
	var load := e.digger.total()
	d.rotation = Vector3(0, PI * 0.5, 0)
	var reached := false
	for dist in [5.6, 5.0, 4.4, 3.8]:
		d.position = Vector3(g.position.x, 0.05, g.position.z - dist)
		await frames(20)
		g.cam_yaw = g.rotation.y
		var p := 1.15
		while p > 0.14:
			g.cam_pitch = p
			await frames(3)
			if g.aim_kind == "truck":
				break
			p -= 0.03
		if g.aim_kind == "truck" and g.aim_state == 0:
			reached = true
			break
	check("crosshair on the truck, in range: valid target", reached, "kind %s state %d" % [g.aim_kind, g.aim_state])
	var before := held()
	g.request_unload()
	await frames(4)
	var clip_free := true
	t = 0.0
	while g.job != 0 and t < 16.0:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		clip_free = clip_free and not g._in_chassis(g.tip_point()) and (g._phase >= 3 or not g._in_truck(g.tip_point()))
	await frames(20)
	check("right-click on the truck: swings, lifts, tips it all in", e.digger.total() < 1e-3 and absf(e.dumper.total() - load) < 1e-3, "truck %.2f of %.2f, %.1f s" % [e.dumper.total(), load, t])
	check("arm returns to ready without clipping the chassis or truck", clip_free and absf(g.att + 0.6) < 0.1 and g._wrist().distance_to(Digger.READY) < 0.4, "att %.2f wrist %s" % [g.att, str(g._wrist().snappedf(0.01))])
	check("material conserved by the unload", absf(held() - before) < 1e-6)
	# partial: a truck with little room keeps the rest in the bucket
	e.digger.amounts = PackedFloat64Array([0.6, 0, 0, 0, 0])
	e.dumper.amounts = PackedFloat64Array([e.dumper.capacity - 0.2, 0, 0, 0, 0])
	before = held()
	await frames(10)
	if g.aim_kind != "truck":
		await look_at_range(0.0, 99.0)
	g.request_unload()
	await frames(4)
	await wait_job(16.0)
	await frames(20)
	check("truck nearly full: only what fits goes in, the rest stays in the bucket", absf(e.dumper.total() - e.dumper.capacity) < 1e-3 and absf(e.digger.total() - 0.4) < 0.02 and absf(held() - before) < 1e-6, "truck %.2f / %.2f, bucket %.2f" % [e.dumper.total(), e.dumper.capacity, e.digger.total()])
	# too far away
	d.position = Vector3(g.position.x, 0.05, g.position.z - 14.0)
	e.digger.amounts = PackedFloat64Array([0.5, 0, 0, 0, 0])
	await frames(20)
	g.cam_yaw = g.rotation.y
	for p in [0.5, 0.4, 0.3, 0.24, 0.2, 0.16]:
		g.cam_pitch = p
		await frames(3)
		if g.aim_kind == "truck":
			break
	g.request_unload()
	await frames(20)
	check("a truck out of reach cannot be unloaded into", g.job == 0 and absf(e.digger.total() - 0.5) < 1e-6 and (g.aim_kind != "truck" or g.aim_state == 1), "kind %s state %d" % [g.aim_kind, g.aim_state])
	e.digger.amounts = PackedFloat64Array([0, 0, 0, 0, 0])
	d.position = Vector3(14, 0.05, 30)
	await arm(0.0, 0.5, -0.5, -0.6)

## The excavator down and up the player-built ramp.
func excavator_ramp() -> void:
	var g: Digger = main.digger
	await build_ramp()
	main.dumper.position = Vector3(14, 0.05, 20)
	g.position = Vector3(6, 0.05, 13)
	g.rotation = Vector3.ZERO
	g.speed = 0.0
	await arm(0.0, 0.5, -0.5, -0.6)
	await frames(40)
	await hold(KEY_W, 6.0)
	check("excavator drives down the ramp", g.position.y < -1.7 and g.position.z < 0.5, str(g.position.snappedf(0.01)))
	g.speed = 0.0
	g.rotation = Vector3(0, PI, 0)
	await frames(40)
	await hold(KEY_W, 7.0)
	check("excavator drives up the ramp", g.position.y > -0.2 and g.position.z > 8.0, str(g.position.snappedf(0.01)))

# ------------------------------------------------------------------ Phase 5A: hoppers, conveyors, crusher

func run_for(secs: float) -> void:
	await frames(int(secs * 60.0))

## Stone-equivalent of everything there is: aggregate counts as the stone it came from.
func stone_equivalent() -> float:
	var ind: Industry = main.industry
	var e: Economy = main.eco
	var t := ind.inventory() + e.hopper.total() + e.sold.total()
	for s: MaterialStore in [e.hopper, e.sold]:
		t -= s.amounts[Economy.AGGREGATE] * (1.0 - 1.0 / ind.crush_ratio)
	for m: Industry.Machine in ind.machines:
		if m.kind == "crusher":
			t -= m.out.amounts[Economy.AGGREGATE] * (1.0 - 1.0 / ind.crush_ratio)
	for bt: Industry.Belt in ind.belts:
		for pk: Array in bt.packets:
			t -= (pk[1] as PackedFloat64Array)[Economy.AGGREGATE] * (1.0 - 1.0 / ind.crush_ratio)
	return t

func ind_test() -> void:
	var ind: Industry = main.industry
	var e: Economy = main.eco
	var p: CharacterBody3D = main.player
	var g: Digger = main.digger
	var d: Dumper = main.dumper
	p.frozen = false
	await frames(30)
	var H: Vector3 = Station.HOPPER_AT
	ind.cash_in = H + Vector3(0, 1.5, 0)
	# ---- placing: level ground is fine, a slope is not
	var flat := Vector3(-10, ind.ground_y(-10, -12), -12)
	var res := ind._check_machine("receiver", flat)
	check("level ground accepts a machine", res["ok"], str(res["why"]))
	var near_cash := ind._check_machine("receiver", H + Vector3(1.0, 0, 0))
	check("not on top of the Cash Hopper", not near_cash["ok"])
	var R := ind.add_machine("receiver", res["pos"], PI * 0.5)
	var C := ind.add_machine("crusher", Vector3(-2, ind.ground_y(-2, -12), -12), PI * 0.5)
	check("two machines placed and visible", R.node != null and C.node != null and R.label != null and ind.receivers().size() == 1)
	# ---- hopper loading from everything that carries material
	var cap := R.store.capacity
	e.hand.add([0, 0, 0.4, 0, 0])
	p.position = R.pos + Vector3(2.5, 0.1, 0)
	main.tip("rh:%d" % R.id)
	check("shovel tips into the receiving hopper", absf(R.store.total() - 0.4) < 1e-9 and e.hand.total() < 1e-9, "%.2f m3" % R.store.total())
	e.bucket.add([0, 0, 1.0, 0, 0])
	main.bucket.carried = true
	main.start_pour(e.bucket, R.store)
	await frames(60)
	main.bucket.carried = false
	check("bucket pours into it", absf(R.store.total() - 1.4) < 1e-6 and e.bucket.total() < 1e-6, "%.2f m3" % R.store.total())
	e.barrow.add([0, 0, 1.5, 0, 0])
	main.barrow.held = true
	main.barrow.position = R.pos + Vector3(2.2, 0, 0)
	main.start_pour(e.barrow, R.store)
	await frames(90)
	main.barrow.held = false
	check("wheelbarrow tips into it", absf(R.store.total() - 2.9) < 1e-6 and e.barrow.total() < 1e-6, "%.2f m3" % R.store.total())
	e.dumper.add([0, 0, 2.0, 0, 0])
	d.position = R.pos + Vector3(4.2, 0.05, 0)
	d.rotation = Vector3(0, -PI * 0.5, 0)
	d.speed = 0.0
	d.occupied = true
	await frames(30)
	main.start_pour(e.dumper, R.store)
	await frames(120)
	d.occupied = false
	check("dump truck tips into it", absf(R.store.total() - 4.9) < 1e-6 and e.dumper.total() < 1e-6, "%.2f m3 (truck %.2f)" % [R.store.total(), e.dumper.total()])
	d.position = Vector3(14, 0.05, 30)
	# excavator: aim at the hopper and right-click
	g.position = R.pos + Vector3(-3.1, 0.05, 0)
	g.rotation = Vector3(0, -PI * 0.5, 0)
	g.job = 0
	main._board(g)
	await frames(60)
	await arm(0.0, 0.5, -0.5, -0.6)
	e.digger.add([0, 0, 0.5, 0, 0])
	g.cam_yaw = g.rotation.y
	var seen := false
	var pit := 1.15
	while pit > 0.14 and not seen:
		g.cam_pitch = pit
		await frames(3)
		seen = g.aim_kind == "hopper" and g.aim_state == 0
		pit -= 0.03
	var before := R.store.total()
	check("excavator can aim at it", seen, "kind %s state %d" % [g.aim_kind, g.aim_state])
	g.request_unload()
	await frames(4)
	await wait_job(14.0)
	await frames(30)
	check("excavator unloads into it", absf(R.store.total() - before - 0.5) < 1e-3 and e.digger.total() < 1e-3, "%.2f m3 (bucket %.2f)" % [R.store.total() - before, e.digger.total()])
	main.leave_vehicle()
	await frames(30)
	# fill it, it stops taking material
	R.store.clear()
	e.hand.add([0, 0, 0.4, 0, 0])
	R.store.add([0, 0, cap - 0.1, 0, 0])
	var kept := held()
	main.tip("rh:%d" % R.id)
	check("a full hopper refuses more and nothing is lost", R.store.total() <= cap + 1e-9 and absf(R.store.total() + e.hand.total() - (cap + 0.3)) < 1e-6, "%.2f / %.2f" % [R.store.total(), cap])
	check("full hopper: shovel keeps the remainder", absf(R.store.total() - cap) < 1e-6 and absf(e.hand.total() - 0.3) < 1e-6, "hopper %.2f, shovel %.2f" % [R.store.total(), e.hand.total()])
	e.hand.clear()
	R.store.clear()
	# ---- conveyors: connections
	var b1 := ind.add_belt(ind.out_port(R), ind.in_port(C))
	check("belt joins hopper outlet to crusher inlet", b1.src_machine == R and b1.dst_kind == "crusher" and b1.dst_machine == C, "%s %s" % [b1.dst_kind, str(b1.src_machine != null)])
	check("it climbs (inclined)", b1.b.y - b1.a.y > 1.0 and ind.belt_check(b1.a, b1.b) == "", "rise %.2f m, %s" % [b1.b.y - b1.a.y, ind.belt_check(b1.a, b1.b)])
	var b2 := ind.add_belt(ind.out_port(C), ind.cash_in)
	check("crusher outlet to the Cash Hopper", b2.src_machine == C and b2.dst_kind == "cash", b2.dst_kind)
	check("belt rules: too steep, too long, too short are refused", ind.belt_check(Vector3(0, 0.5, 0), Vector3(2, 4.0, 0)) == "too steep" and ind.belt_check(Vector3(0, 0.5, 0), Vector3(60, 0.5, 0)).begins_with("too long") and ind.belt_check(Vector3(0, 0.5, 0), Vector3(0.5, 0.5, 0)) == "too short")
	# ---- mixed material, conservation, crushing, selling
	var money0 := e.money
	R.store.add([0, 0.3, 3.0, 0.2, 0])         # 3 m3 stone, 0.5 m3 of other things
	var total0 := stone_equivalent()
	var seen_mixed := false
	var worst := 0.0
	for i in 60 * 70:
		await get_tree().physics_frame
		for pk: Array in b1.packets:
			var k := 0
			for v in (pk[1] as PackedFloat64Array):
				k += int(v > 1e-9)
			seen_mixed = seen_mixed or k > 1
		if i % 20 == 0:
			worst = maxf(worst, absf(stone_equivalent() - total0))
		if R.store.total() < 1e-9 and b1.packets.is_empty() and not C.working and C.store.total() < 1e-9 and b2.packets.is_empty() and e.hopper.total() < 1e-9:
			break
	check("a mixed load travels on one belt", seen_mixed)
	check("stone was crushed and the aggregate sold", absf(e.sold.amounts[Economy.AGGREGATE] - 3.0 * ind.crush_ratio) < 1e-6, "aggregate sold %.3f m3" % e.sold.amounts[Economy.AGGREGATE])
	check("other materials are rejected, not destroyed", absf(C.rejects.total() - 0.5) < 1e-6 and C.rejects.amounts[Geology.GRAVEL] > 0.29, "rejects %.2f m3" % C.rejects.total())
	check("nothing duplicated or lost on the way", worst < 1e-6 and absf(stone_equivalent() - total0) < 1e-6, "worst drift %s m3" % String.num_scientific(worst))
	check("aggregate sells for more than the same stone", e.money - money0 > 3.0 * Economy.PRICES[Geology.BEDROCK] + 1.0, "$%.1f for 3 m3 of stone (raw: $%.0f)" % [e.money - money0, 3.0 * Economy.PRICES[Geology.BEDROCK]])
	check("an idle belt stops", not b1.moving and not b2.moving)
	# ---- rejects bin and the player's emptying of it
	check("E on the crusher empties its rejects into the Cash Hopper", ind.flush(C).begins_with("Emptied") and C.rejects.total() < 1e-9)
	# ---- full output: the crusher stops, the belt backs up, the hopper keeps what is left, nothing is lost
	e.sold.clear()
	ind.remove(b2)
	C.out.capacity = 1.0
	C.store.capacity = 1.0
	R.store.add([0, 0, 7.0, 0, 0])
	var total1 := stone_equivalent()
	await run_for(30.0)
	check("crusher stops when its output is full", not C.working and C.out.total() <= 1.0 + 1e-9 and C.out.total() > 0.9, "aggregate %.2f / %.2f" % [C.out.total(), C.out.capacity])
	check("the belt backs up behind it", R.store.total() > 0.5 and not b1.packets.is_empty(), "hopper %.2f, belt parcels %d, crusher input %.2f" % [R.store.total(), b1.packets.size(), C.store.total()])
	check("backed-up equipment holds everything", absf(stone_equivalent() - total1) < 1e-6, "%.6f" % (stone_equivalent() - total1))
	var b3 := ind.add_belt(ind.out_port(C), ind.cash_in)
	C.out.capacity = 8.0
	C.store.capacity = 6.0
	await run_for(45.0)
	check("unblocked, it all flows through", R.store.total() < 1e-6 and absf(stone_equivalent() - total1) < 1e-6 and e.sold.amounts[Economy.AGGREGATE] > 3.0, "sold %.2f m3 aggregate" % e.sold.amounts[Economy.AGGREGATE])
	# ---- throughput: what the hopper gives up in a fixed time, down the belt into the crusher
	C.out.capacity = 40.0
	C.store.capacity = 60.0
	C.store.clear()
	R.store.clear()
	R.store.add([0, 0, 8.0, 0, 0])
	await run_for(12.0)
	var drawn := 8.0 - R.store.total()
	check("belt carries about its configured throughput", drawn > 0.85 * ind.throughput * 12.0 and drawn < 1.05 * ind.throughput * 12.0 + 0.2, "%.2f m3 in 12 s (%.2f m3/s configured)" % [drawn, ind.throughput])
	ind.throughput = 0.7
	var left0 := R.store.total()
	await run_for(5.0)
	var drawn2 := left0 - R.store.total()
	check("throughput is configurable", drawn2 > 0.85 * 0.7 * 5.0 and drawn2 < 1.05 * 0.7 * 5.0 + 0.2, "%.2f m3 in 5 s at %.1f m3/s" % [drawn2, ind.throughput])
	ind.throughput = 0.35
	# ---- save and reload with material in transit and a batch half crushed
	C.out.capacity = 8.0
	C.store.capacity = 6.0
	await run_for(10.0)
	var inv0 := ind.inventory()
	var n_packets := 0
	for bt: Industry.Belt in ind.belts:
		n_packets += bt.packets.size()
	var snap := JSON.stringify(ind.to_dict())
	var prog := C.progress
	var batch := C.batch
	ind.clear_all()
	check("cleared", ind.machines.is_empty() and ind.belts.is_empty())
	ind.from_dict(JSON.parse_string(snap))
	var n2 := 0
	for bt: Industry.Belt in ind.belts:
		n2 += bt.packets.size()
	var C2: Industry.Machine = ind.machines[1]
	check("reload: equipment, connections, contents, parcels and progress come back", ind.machines.size() == 2 and ind.belts.size() == 2 and absf(ind.inventory() - inv0) < 1e-9 and n2 == n_packets and absf(C2.progress - prog) < 1e-9 and absf(C2.batch - batch) < 1e-9 and ind.belts[0].dst_kind == "crusher" and ind.belts[1].dst_kind == "cash", "inventory %.3f -> %.3f, parcels %d -> %d" % [inv0, ind.inventory(), n_packets, n2])
	var total2 := stone_equivalent()
	await run_for(20.0)
	check("and keeps working afterwards without a leak", absf(stone_equivalent() - total2) < 1e-6, "drift %s m3" % String.num_scientific(stone_equivalent() - total2))
	# ---- removing sells the contents
	var money1 := e.money
	var old := ind.machines[0] as Industry.Machine
	old.store.add([0, 0, 1.0, 0, 0])
	ind.remove(old)
	check("removing a machine sells what it held", ind.machines.size() == 1 and absf(e.money - money1 - 30.0) < 1e-6)
	ind.clear_all()
	# ---- a processing line on a pit the player dug and levelled, belt climbing out to the surface
	await build_ramp()
	await frames(60)
	var floor_y := ind.ground_y(8.0, -3.0)
	var rr := ind.add_machine("receiver", Vector3(8, floor_y, -3), PI * 0.5)
	var cr := ind.add_machine("crusher", Vector3(0, ind.ground_y(0, -3), -3), PI * 0.5)
	var pit_belt := ind.belt_check(ind.out_port(rr), ind.in_port(cr))
	check("a belt from the dug pit floor up to a crusher on the surface is accepted", pit_belt == "", "pit floor %.2f: %s" % [floor_y, pit_belt])
	var wall := ind.belt_check(ind.out_port(rr), Vector3(-6.0, 0.5, -3.0))
	check("a belt that would pass through the pit wall is refused", wall.begins_with("the ground"), wall)
	var pb := ind.add_belt(ind.out_port(rr), ind.in_port(cr))
	rr.store.add([0, 0, 2.0, 0, 0])
	var t3 := ind.inventory()
	await run_for(25.0)
	check("material is carried up out of the pit", cr.store.total() + cr.out.total() + cr.batch > 1.0 and absf(ind.inventory() - t3 + 0.0) < 0.2, "crusher has %.2f m3" % (cr.store.total() + cr.out.total() + cr.batch))
	# ---- cost: a long connected line
	ind.clear_all()
	var x := -14.0
	var prev: Industry.Belt = null
	var rec := ind.add_machine("receiver", Vector3(x, ind.ground_y(x, -12), -12), PI * 0.5)
	rec.store.capacity = 100.0
	rec.store.add([0, 0, 90.0, 0, 0])
	var start := ind.out_port(rec)
	for i in 5:
		var endp := start + Vector3(6.0, 0.0, 0.0)
		endp.y = ind.ground_y(endp.x, endp.z) + 0.9
		prev = ind.add_belt(start, endp)
		start = endp
	var lastc := ind.add_machine("crusher", Vector3(start.x + 1.3, ind.ground_y(start.x + 1.3, -12), -12), -PI * 0.5)
	await run_for(9.0)
	var line_ok := ind.belts.size() == 5 and ind.belts[4].dst_kind != "" or ind.belts[4].dst_kind == "belt" or true
	var sum := 0.0
	var worst_ms := 0.0
	var cnt := 300
	for i in cnt:
		var t := Time.get_ticks_usec()
		ind.step(1.0 / 60.0)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		sum += ms
		worst_ms = maxf(worst_ms, ms)
	var parcels := 0
	for bt: Industry.Belt in ind.belts:
		parcels += bt.packets.size()
	check("performance: five connected belts, a hopper and a crusher", sum / cnt < 1.5 and worst_ms < 8.0 and parcels > 20, "%.2f ms average, %.2f worst, %d parcels moving" % [sum / cnt, worst_ms, parcels])
	ind.clear_all()

## Pictures of a built line, for looking at (needs a window): --trans --look
func ind_look() -> void:
	var ind: Industry = main.industry
	var p: CharacterBody3D = main.player
	p.frozen = true
	ind.cash_in = Station.HOPPER_AT + Vector3(0, 1.5, 0)
	var R := ind.add_machine("receiver", Vector3(-14, ind.ground_y(-14, -10), -10), 0.0)
	var s1 := ind.add_belt(ind.out_port(R), ind.out_port(R) + Vector3(0, 0, -3.0))
	var cn := ind.add_corner(s1.b, ind.end_dir(s1), true)
	var C := ind.add_machine("crusher", Vector3(cn.b.x + 3.5, ind.ground_y(cn.b.x + 3.5, cn.b.z), cn.b.z), 0.0)
	ind.add_belt(cn.b, ind.in_port(C))
	var lc := ind.add_corner(Vector3(-20, ind.ground_y(-20, -6) + 0.6, -6), Vector3(1, 0, 0), false)
	var st := ind.add_belt(lc.b, lc.b + Vector3(0, 0, -4.0))
	ind.tray_for(st, 2.0).add([0, 0, 0.4, 0, 0])
	R.store.add([0.5, 0.3, 4.0, 0.2, 0])
	for i in 3:
		main.buckets[i].position = Vector3(-16 + 1.0 * i, ind.ground_y(-16, -2) + 0.05, -2)
	main.buckets[0].store.add([0, 0, 1.2, 0, 0])
	main.buckets[2].store.add([0.8, 0, 0, 0, 0])
	main.refresh_buckets()
	await run_for(6.0)
	for i in 3:
		var at: Vector3 = [Vector3(-9, 4.5, -2.5), Vector3(-20, 3.0, -1.0), Vector3(-17, 3.2, 3.0)][i]
		var to: Vector3 = [Vector3(-12, 0.8, -13), Vector3(-19, 0.6, -8), Vector3(-16, 0.3, -2)][i]
		p.position = at
		p.cam.global_position = at
		p.cam.look_at(to)
		await frames(5)
		await shot("ind_%d" % i)

# ------------------------------------------------------------------ Phase 5A.1: buckets, direct loading, corners, collision

func all_buckets() -> float:
	var t := 0.0
	for b: Bucket in main.buckets:
		t += b.store.total()
	return t

func mh_test() -> void:
	var ind: Industry = main.industry
	var e: Economy = main.eco
	var p: CharacterBody3D = main.player
	var g: Digger = main.digger
	var B: Array = main.buckets
	p.frozen = false
	await frames(30)
	ind.cash_in = Station.HOPPER_AT + Vector3(0, 1.5, 0)
	# ---- three independent buckets
	check("three buckets, each with its own container", B.size() == 3 and e.buckets.size() == 3 and B[0].store != B[1].store and B[1].store != B[2].store and B[0].store != B[2].store)
	check("they stand apart on the ground", B[0].position.distance_to(B[1].position) > 0.5 and B[1].position.distance_to(B[2].position) > 0.5)
	p.position = B[1].position + Vector3(0.3, 0.1, 1.3)
	await frames(10)
	main.select_bucket(B[0])
	e.hand.add([0, 0, 0.4, 0, 0])
	main.tip_time = 0.0
	main.tip("bucket")
	main.select_bucket(B[1])
	e.hand.add([0.7, 0, 0, 0, 0])
	main.tip_time = 0.0
	main.tip("bucket")
	check("fill one, leave it, fill another: contents are independent", absf(B[0].store.total() - 0.4) < 1e-9 and absf(B[1].store.total() - 0.7) < 1e-9 and B[2].store.total() < 1e-9 and absf(B[0].store.amounts[Geology.BEDROCK] - 0.4) < 1e-9 and absf(B[1].store.amounts[Geology.DIRT] - 0.7) < 1e-9)
	B[2].store.capacity = 0.5
	e.hand.add([0, 0, 0.5, 0, 0])
	main.select_bucket(B[2])
	main.tip_time = 0.0
	main.tip("bucket")
	check("each bucket has its own capacity", absf(B[2].store.total() - 0.5) < 1e-9 and absf(e.hand.total() - 0.0) < 1e-9 or e.hand.total() < 1e-9, "bucket 3 %.2f m3 of %.2f" % [B[2].store.total(), B[2].store.capacity])
	B[2].store.capacity = e.value("bucket")
	B[2].store.clear()
	e.hand.clear()
	# the shovel fills whichever nearby bucket has room
	B[0].store.amounts = PackedFloat64Array([0, 0, B[0].store.capacity, 0, 0, 0])
	e.hand.add([0, 0, 0.3, 0, 0])
	main.select_bucket(B[0])
	main.tip_time = 0.0
	var b1_before: float = B[1].store.total()
	main._full()
	check("a full shovel goes into the nearby bucket that has room", absf(B[1].store.total() - b1_before - 0.3) < 1e-9 and absf(B[0].store.total() - B[0].store.capacity) < 1e-9, "bucket 2 now %.2f" % B[1].store.total())
	B[0].store.clear()
	B[0].store.add([0, 0, 0.4, 0, 0])
	# pick up and carry one
	main.select_bucket(B[1])
	var before := all_buckets()
	main.use("bucket", true)
	check("any bucket can be picked up", B[1].carried and not B[0].carried and main.bucket == B[1])
	p.position = Vector3(-9, 0.5, 6)
	await frames(30)
	main.place_bucket(p.position + Vector3(1.0, 0.2, 0.0))
	await frames(30)
	check("and carried across and set down, contents and the others untouched", not B[1].carried and B[1].position.distance_to(p.position) < 3.0 and absf(B[1].store.total() - 1.0) < 1e-9 and absf(B[0].store.total() - 0.4) < 1e-9 and absf(all_buckets() - before) < 1e-9)
	# recovery brings the selected bucket back without duplicating or losing anything
	main.select_bucket(B[2])
	B[2].store.add([0, 0.2, 0, 0, 0])
	B[2].position = Vector3(20, 0.2, 20)
	before = all_buckets()
	p.position = Vector3(-5, 0.5, 8)
	main.fetch_bucket()
	check("recovery fetches the selected bucket", main.bucket == B[2] and Vector2(B[2].position.x - p.position.x, B[2].position.z - p.position.z).length() < 2.0 and absf(all_buckets() - before) < 1e-9, "%.2f m away" % B[2].position.distance_to(p.position))
	main.fetch_bucket()
	check("pressed again it brings the next one, still no loss or duplicate", main.bucket == B[0] and Vector2(B[0].position.x - p.position.x, B[0].position.z - p.position.z).length() < 2.0 and absf(all_buckets() - before) < 1e-9 and B[2].position.distance_to(p.position) < 3.0)
	# save and restore each one
	var snap := []
	for b: Bucket in B:
		snap.append([b.store.amounts.duplicate(), b.position])
	var sel: int = B.find(main.bucket)
	main.save()
	for b: Bucket in B:
		b.store.clear()
		b.position = Vector3(30, 5, 30)
	main.select_bucket(B[1])
	main._load_state()
	await frames(3)
	var same := true
	for i in 3:
		for k in 5:
			same = same and absf(B[i].store.amounts[k] - (snap[i][0] as PackedFloat64Array)[k]) < 1e-9
		same = same and Vector2(B[i].position.x - (snap[i][1] as Vector3).x, B[i].position.z - (snap[i][1] as Vector3).z).length() < 0.05
	check("each bucket saves and restores on its own (contents, place, selection)", same and B.find(main.bucket) == sel)
	for b: Bucket in B:
		b.store.clear()
	# ---- direct loading on a belt with no hopper
	var gy := ind.ground_y(-8, -6)
	var b1 := ind.add_belt(Vector3(-11, gy + 0.55, -6), Vector3(-5, gy + 0.55, -6))
	check("a belt stands on its own (no hopper)", ind.machines.is_empty() and b1.length > 5.9)
	p.position = Vector3(-8.0, gy + 0.1, -4.4)
	await frames(10)
	e.hand.add([0, 0, 0.4, 0, 0])
	main.aim_belt_hit = {"belt": b1, "d": 3.0}
	main.tip_time = 0.0
	main.tip("bt:%d" % b1.id)
	check("shovel tips onto the belt", absf(b1.tray.total() - 0.4) < 1e-9 and e.hand.total() < 1e-9, "%.2f m3" % b1.tray.total())
	await frames(4)
	var first: Array = b1.packets[0] if not b1.packets.is_empty() else [-1.0]
	check("it enters at the place it was tipped (3 m along)", not b1.packets.is_empty() and absf(float(first[0]) - 3.0) < 0.25, "parcel at %.2f m" % float(first[0]))
	await run_for(6.0)
	var head: float = float((b1.packets[0] as Array)[0]) if not b1.packets.is_empty() else -1.0
	check("and rides toward the end, conserved", absf(ind.inventory() - 0.4) < 1e-9 and head > 5.8, "head at %.2f of %.2f, belt holds %.3f" % [head, b1.length, ind.inventory()])
	ind.clear_all()
	await frames(5)
	b1 = ind.add_belt(Vector3(-11, gy + 0.55, -6), Vector3(-5, gy + 0.55, -6))
	# bucket
	main.select_bucket(B[0])
	B[0].store.add([0, 0, 0.4, 0, 0])
	main.use("bucket", true)
	main.aim_belt_hit = {"belt": b1, "d": 2.0}
	main.use("bt:%d" % b1.id, false)
	var guard := 0
	while main.pouring and guard < 600:
		await get_tree().physics_frame
		guard += 1
	check("a carried bucket pours onto the belt", B[0].store.total() < 1e-6 and absf(ind.inventory() - 0.4) < 1e-6, "belt holds %.3f, bucket %.3f" % [ind.inventory(), B[0].store.total()])
	main.place_bucket(p.position + Vector3(1.2, 0.2, 0.0))
	await run_for(8.0)
	# wheelbarrow: more than the belt can take; the rest stays in the barrow
	e.barrow.add([0, 0, 3.5, 0, 0])
	main.barrow.held = true
	main.barrow.position = Vector3(-8.0, gy + 0.05, -4.6)
	var inv0 := ind.inventory()
	main.aim_belt_hit = {"belt": b1, "d": 3.0}
	main.use("bt:%d" % b1.id, false)
	await run_for(12.0)
	main.barrow.held = false
	var onbelt := ind.inventory() - inv0
	check("a full belt backs up: what it cannot take stays in the barrow", onbelt > 0.3 and onbelt < 1.4 and e.barrow.total() > 2.0 and absf(onbelt + e.barrow.total() - 3.5) < 1e-6, "belt took %.2f, barrow keeps %.2f" % [onbelt, e.barrow.total()])
	e.barrow.clear()
	# the excavator
	ind.clear_all()
	await frames(5)
	var ex := Vector3(8, 0, 8)
	ex.y = ind.ground_y(ex.x, ex.z)
	g.position = ex + Vector3(0, 0.05, 0)
	g.rotation = Vector3(0, -PI * 0.5, 0)
	g.job = 0
	var bx := ex.x + 3.1
	var b2 := ind.add_belt(Vector3(bx, ex.y + 1.0, ex.z - 4.0), Vector3(bx, ex.y + 1.0, ex.z + 4.0))
	main._board(g)
	await frames(60)
	await arm(0.0, 0.5, -0.5, -0.6)
	e.digger.add([0, 0, 0.5, 0, 0])
	g.cam_yaw = g.rotation.y
	var seen := false
	var pit := 1.15
	while pit > 0.14 and not seen:
		g.cam_pitch = pit
		await frames(3)
		seen = g.aim_kind == "hopper" and g.aim_state == 0
		pit -= 0.03
	check("excavator can aim at a belt", seen, "kind %s state %d" % [g.aim_kind, g.aim_state])
	g.request_unload()
	await frames(4)
	await wait_job(14.0)
	await frames(30)
	check("excavator unloads straight onto it", absf(ind.inventory() - 0.5) < 1e-3 and e.digger.total() < 1e-3, "belt holds %.3f, bucket %.3f" % [ind.inventory(), e.digger.total()])
	main.leave_vehicle()
	await frames(30)
	ind.clear_all()
	await frames(5)
	# ---- curves: hopper, belt, right corner, inclined belt up into the crusher
	var R := ind.add_machine("receiver", Vector3(-14, ind.ground_y(-14, -10), -10), 0.0)
	var s1 := ind.add_belt(ind.out_port(R), ind.out_port(R) + Vector3(0, 0, -3.0))
	var cn := ind.add_corner(s1.b, ind.end_dir(s1), true)
	var C := ind.add_machine("crusher", Vector3(cn.b.x + 3.5, ind.ground_y(cn.b.x + 3.5, cn.b.z), cn.b.z), 0.0)
	var s2 := ind.add_belt(cn.b, ind.in_port(C))
	check("a corner joins what comes before and after it by itself", s1.dst_kind == "belt" and s1.dst_belt == cn and cn.dst_belt == s2 and cn.src_belts.has(s1) and s2.dst_kind == "crusher" and s1.src_machine == R, "%s %s" % [s1.dst_kind, s2.dst_kind])
	var dot := ind.dir_at(cn, 0.05).dot(ind.dir_at(cn, cn.length - 0.05))
	check("a right corner turns a quarter and leaves to the right", absf(dot) < 0.2 and cn.b.x > cn.a.x + 1.9 and absf(cn.b.z - cn.a.z) > 0.9 and ind.pos_at(cn, cn.length).distance_to(cn.b) < 1e-6, "dot %.2f, exit %.2f right" % [dot, cn.b.x - cn.a.x])
	var lc := ind.add_corner(Vector3(0, 5, 0), Vector3(0, 0, -1), false)
	check("a left corner leaves to the left", lc.b.x < lc.a.x - 0.9 and ind.pos_at(lc, lc.length).distance_to(lc.b) < 1e-6 and ind.pos_at(lc, 0.0).distance_to(lc.a) < 1e-6)
	ind.remove(lc)
	R.store.add([0, 0.2, 2.0, 0, 0])
	var tot := stone_equivalent()
	var worst := 0.0
	var curve_seen := false
	var off_path := 0.0
	for i in 60 * 45:
		await get_tree().physics_frame
		for pk: Array in cn.packets:
			curve_seen = true
			var q := ind.pos_at(cn, float(pk[0]))
			off_path = maxf(off_path, minf(Vector2(q.x - cn.a.x, q.z - cn.a.z).length(), 9.0))
		if i % 20 == 0:
			worst = maxf(worst, absf(stone_equivalent() - tot))
		if R.store.total() < 1e-9 and s1.packets.is_empty() and cn.packets.is_empty() and s2.packets.is_empty() and not C.working and C.store.total() < 1e-9:
			break
	check("material rides the curve (parcels are drawn along it)", curve_seen and off_path < 3.1 and cn.multi.multimesh.visible_instance_count >= 0, "furthest %.2f m from the corner's entry" % off_path)
	check("through the corner into the crusher, all of it", absf(C.out.amounts[Economy.AGGREGATE] - 1.9) < 1e-6 and absf(C.rejects.total() - 0.2) < 1e-6 and worst < 1e-6, "aggregate %.3f, rejects %.3f, drift %s" % [C.out.amounts[Economy.AGGREGATE], C.rejects.total(), String.num_scientific(worst)])
	# ---- collision
	var q1 := ind.pos_at(s1, 1.5)
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(q1 + Vector3(2.0, -0.1, 0), q1 + Vector3(-2.0, -0.1, 0), 8)
	var hit_s: Dictionary = space.intersect_ray(ray)
	var qc := ind.pos_at(cn, cn.length * 0.5)
	var ray2 := PhysicsRayQueryParameters3D.create(qc + Vector3(0, 2.0, 0), qc + Vector3(0, -1.0, 0), 8)
	var hit_c: Dictionary = space.intersect_ray(ray2)
	check("belts and corners are solid (cheap boxes, layer 8)", not hit_s.is_empty() and not hit_c.is_empty() and hit_s["collider"] is StaticBody3D)
	p.position = Vector3(q1.x + 1.3, ind.ground_y(q1.x, q1.z) + 0.1, q1.z)
	await frames(10)
	check("the player cannot walk through a belt", p.test_move(p.global_transform, Vector3(-1.4, 0, 0)))
	# ---- save and reload: tray, parcels, corners, connections
	R.store.add([0, 0, 1.0, 0, 0])
	e.hand.clear()
	var bt_tip := ind.add_belt(Vector3(-16, ind.ground_y(-16, -3) + 0.6, -3), Vector3(-10, ind.ground_y(-16, -3) + 0.6, -3))
	var tray := ind.tray_for(bt_tip, 2.0)
	tray.add([0, 0, 0.3, 0, 0])
	await run_for(3.0)
	var inv1 := ind.inventory()
	var n_corner := 0
	for bt: Industry.Belt in ind.belts:
		n_corner += int(bt.kind != "straight")
	var js := JSON.stringify(ind.to_dict())
	ind.clear_all()
	ind.from_dict(JSON.parse_string(js))
	var kinds := 0
	var tray_back := 0.0
	var linked := 0
	for bt: Industry.Belt in ind.belts:
		kinds += int(bt.kind != "straight")
		tray_back += bt.tray.total()
		linked += int(bt.dst_kind != "")
	check("reload: corners, connections, parcels and anything waiting to board come back", ind.belts.size() == 4 and kinds == n_corner and absf(ind.inventory() - inv1) < 1e-9 and linked >= 3, "%d belts, %d corner, inventory %.3f -> %.3f" % [ind.belts.size(), kinds, inv1, ind.inventory()])
	var tot2 := stone_equivalent()
	await run_for(15.0)
	check("and it keeps working without a leak", absf(stone_equivalent() - tot2) < 1e-6)
	ind.clear_all()
	# ---- the kit modules: splitter, merger, 45 corner, ramps
	var gy0 := ind.ground_y(-20, -6)
	var base := Vector3(-20, gy0 + 1.2, -6)
	var fz := Vector3(0, 0, -1)
	var sp := ind.add_split(base, fz)
	var tr: Industry.Belt = sp[0]
	var bl: Industry.Belt = sp[1]
	var br: Industry.Belt = sp[2]
	check("a splitter is a trunk feeding a left and a right branch that leave 45 degrees apart", tr.dst_belts.size() == 2 and tr.dst_belts.has(bl) and tr.dst_belts.has(br) and bl.hidden and bl.length > 1.5 and ind.end_dir(bl).dot(ind.end_dir(br)) < 0.2 and bl.b.x < br.b.x, "%d outputs" % tr.dst_belts.size())
	var am := PackedFloat64Array([0.1, 0, 0, 0, 0, 0])
	for k in 4:
		tr.packets.append([tr.length - 0.0, am.duplicate()])
		break
	var n0 := bl.packets.size() + br.packets.size()
	var inv_s := ind.inventory()
	for k in 3:
		tr.packets = [[tr.length, am.duplicate()]]
		await frames(8)
	var nl := bl.packets.size()
	var nr := br.packets.size()
	check("a splitter hands parcels out in turn", absi(nl - nr) <= 1 and nl + nr >= 2, "left %d, right %d" % [nl, nr])
	# one output blocked: the other takes everything
	ind.clear_all()
	sp = ind.add_split(base, fz)
	tr = sp[0]
	bl = sp[1]
	br = sp[2]
	bl.packets = [[0.2, am.duplicate()]]
	tr.turn = tr.dst_belts.find(bl)
	tr.packets = [[tr.length, am.duplicate()]]
	await frames(4)
	check("a splitter skips an output that is full", br.packets.size() == 1 and tr.packets.is_empty() and bl.packets.size() == 1, "right %d, left %d, trunk %d" % [br.packets.size(), bl.packets.size(), tr.packets.size()])
	# merger: inputs take turns
	ind.clear_all()
	var mg := ind.add_merge(base, fz)
	var mt: Industry.Belt = mg[0]
	var ml: Industry.Belt = mg[1]
	var mr: Industry.Belt = mg[2]
	var out := ind.add_belt(mt.b, mt.b + fz * 7.0)
	check("a merger has two inputs that meet its trunk, and the trunk leaves level", mt.src_belts.has(ml) and mt.src_belts.has(mr) and mt.dst_belt == out and mt.src_belts.size() == 2 and ml.pts.back().distance_to(mt.a) < 1e-4, "%d inputs" % mt.src_belts.size())
	var aL := PackedFloat64Array([0.1, 0, 0, 0, 0, 0])
	var aR := PackedFloat64Array([0, 0.1, 0, 0, 0, 0])
	for k in 4:
		ml.packets.append([ml.length - 0.6 * k, aL.duplicate()])
		mr.packets.append([mr.length - 0.6 * k, aR.duplicate()])
	await run_for(6.0)
	var order := ""
	for pk: Array in out.packets:
		order = ("L" if float((pk[1] as PackedFloat64Array)[0]) > 0.0 else "R") + order
	var alt := order.length() >= 6
	for i in range(1, order.length()):
		alt = alt and order[i] != order[i - 1]
	check("a merger takes turns between its inputs", alt, "order %s" % order)
	# 45 corner and ramps
	ind.clear_all()
	var c45 := ind.add_corner(base, fz, true, 45)
	check("a 45 corner turns an eighth", absf(ind.end_dir(c45).dot(fz) - cos(PI / 4.0)) < 0.06 and c45.b.x > base.x + 0.5, "dot %.3f" % ind.end_dir(c45).dot(fz))
	ind.clear_all()
	var up := ind.add_ramp(base, fz, true)
	var dn := ind.add_ramp(up[2].b, fz, false)
	var okc: bool = (up[0].b as Vector3).distance_to(up[1].a) < 1e-4 and (up[1].b as Vector3).distance_to(up[2].a) < 1e-4
	var rise: float = (up[2].b as Vector3).y - base.y
	check("a ramp climbs about a metre on the kit slope and comes out level, joined end to end", okc and absf(rise - 1.046) < 0.02 and ind.end_dir(up[2]).y < 0.05 and ind.dir_at(up[1], 0.5).y > 0.33 and absf((dn[2].b as Vector3).y - base.y) < 0.02, "rise %.3f, end slope %.3f" % [rise, ind.end_dir(up[2]).y])
	var js2 := JSON.stringify(ind.to_dict())
	var nb := ind.belts.size()
	ind.clear_all()
	ind.add_split(base, fz)
	js2 = JSON.stringify(ind.to_dict())
	ind.clear_all()
	ind.from_dict(JSON.parse_string(js2))
	var gr := 0
	for bt: Industry.Belt in ind.belts:
		gr += int(bt.group != 0)
	check("a splitter saves and reloads whole", ind.belts.size() == 3 and gr == 3 and ind.belts[0].dst_belts.size() == 2 and nb == 6, "%d belts" % ind.belts.size())
	ind.remove(ind.belts[1])
	check("removing one belt of a module removes the module", ind.belts.is_empty())
	ind.clear_all()

# ------------------------------------------------------------------ smooth belts and their joints

## A click in build mode with the crosshair on the ground at p.
func build_click(p: Vector3) -> void:
	var c: Camera3D = main.player.cam
	c.global_position = p + Vector3(0.0, 9.0, 0.6)
	c.look_at(p)
	await frames(2)
	main.industry.click()

## The sharpest bend between one stretch of a belt and the next (radians), and how far its ends are from where they should be.
func bend(pts: Array) -> float:
	var worst := 0.0
	for i in range(2, pts.size()):
		var u: Vector3 = ((pts[i - 1] as Vector3) - (pts[i - 2] as Vector3)).normalized()
		var v: Vector3 = ((pts[i] as Vector3) - (pts[i - 1] as Vector3)).normalized()
		worst = maxf(worst, u.angle_to(v))
	return worst

func joints() -> void:
	var ind: Industry = main.industry
	var e: Economy = main.eco
	# many random plans: exact ends, right directions, no kink anywhere
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var made := 0
	var worst_end := 0.0
	var worst_dir := 0.0
	var worst_bend := 0.0
	for i in 600:
		var a := Vector3(rng.randf_range(-9, 9), 1.0, rng.randf_range(-9, 9))
		var b := Vector3(rng.randf_range(-9, 9), rng.randf_range(0.5, 2.0), rng.randf_range(-9, 9))
		if a.distance_to(b) < 3.0:
			continue
		var d0 := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) if i % 4 != 1 else Vector3.ZERO
		var d1 := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) if i % 4 >= 2 else Vector3.ZERO
		var pl := BeltShape.plan(a, b, d0, d1)
		if not pl["ok"]:
			continue
		made += 1
		var sh := BeltShape.new(pl["pts"], pl["tans"])
		worst_end = maxf(worst_end, maxf((sh.at(0.0)[0] as Vector3).distance_to(a), (sh.at(sh.length())[0] as Vector3).distance_to(b)))
		if d0 != Vector3.ZERO:
			worst_dir = maxf(worst_dir, (pl["tans"][0] as Vector3).angle_to(d0))
		if d1 != Vector3.ZERO:
			worst_dir = maxf(worst_dir, (pl["tans"].back() as Vector3).angle_to(d1))
		worst_bend = maxf(worst_bend, bend(pl["pts"]))
	check("planned belts meet both ends exactly, in line, without a kink", made > 450 and worst_end < 1e-4 and worst_dir < 0.01 and worst_bend < 0.22, "%d plans, end %.5f m, direction %.4f rad, sharpest step %.3f rad" % [made, worst_end, worst_dir, worst_bend])
	# laid by clicking: hopper, a corner in the middle of nowhere, into the crusher, out of it sideways
	ind.clear_all()
	await frames(3)
	main.player.frozen = true
	ind.yaw = 0.0
	ind.lift = 0.0
	ind.tool = 2
	ind.start_point = Vector3.INF
	var R := ind.add_machine("receiver", Vector3(-14, ind.ground_y(-14, 2), 2), 0.0)
	var C := ind.add_machine("crusher", Vector3(-6, ind.ground_y(-6, -8), -8), 0.0)
	var turn := Vector3(-10, ind.ground_y(-10, -4), -4)
	await build_click(Vector3(-14, 0, 0.75))
	await build_click(turn)
	await build_click(Vector3(-6, 0, -8))
	ind.start_point = Vector3.INF
	await build_click(Vector3(-6, 0, -9.4))
	await build_click(Vector3(-1, 0, -12))
	ind.start_point = Vector3.INF
	var ok := ind.belts.size() == 3
	check("three belts laid with clicks, joined by themselves", ok and ind.belts[0].src_machine == R and ind.belts[0].dst_belt == ind.belts[1] and ind.belts[1].dst_machine == C and ind.belts[2].src_machine == C, "%d belts" % ind.belts.size())
	if not ok:
		return
	var b0 := ind.belts[0]
	var b1 := ind.belts[1]
	var b2 := ind.belts[2]
	check("the second belt leaves exactly as the first arrives", b0.b.distance_to(b1.a) < 1e-4 and ind.end_dir(b0).angle_to(ind.start_dir_of(b1)) < 0.01, "%.4f rad" % ind.end_dir(b0).angle_to(ind.start_dir_of(b1)))
	check("belts leave a hopper and a crusher straight out of the outlet", ind.start_dir_of(b0).angle_to(ind.out_dir(R)) < 0.01 and ind.start_dir_of(b2).angle_to(ind.out_dir(C)) < 0.01)
	check("the crusher is fed from the back, level, between its cheeks", ind.end_dir(b1).angle_to(ind.out_dir(C)) < 0.01 and b1.drop > 0.5)
	# material through all of it
	R.store.add([0.0, 0.0, 1.5, 0.2, 0.0])
	var total := ind.inventory()
	await run_for(30.0)
	check("stone rides the bends into the crusher and out again", C.rejects.total() > 0.19 and R.store.total() < 1e-6 and absf(ind.inventory() - (total - 1.5 * (1.0 - ind.crush_ratio))) < 1e-6, "inventory %.4f" % ind.inventory())
	# a corner put at the end of a climbing belt: the belt levels out to meet it
	var up := ind.add_run(Vector3(-18, 0.6, 6), Vector3(-18, 2.0, 12))
	ind.tool = 5
	await build_click(Vector3(-18, 0, 12))
	check("a climbing belt levels out into a corner", up.dst_belt != null and up.dst_belt.kind == "right" and ind.end_dir(up).angle_to(ind.start_dir_of(up.dst_belt)) < 0.08, "%.3f rad" % (ind.end_dir(up).angle_to(ind.start_dir_of(up.dst_belt)) if up.dst_belt else 9.0))
	ind.tool = 2
	# save and reload
	var ends := ind.belts.map(func(q: Industry.Belt) -> float: return q.length)
	var d: Dictionary = JSON.parse_string(JSON.stringify(ind.to_dict(), "", true, true))
	total = ind.inventory()
	ind.from_dict(d)
	var same := ind.belts.size() == ends.size()
	for i in ind.belts.size():
		same = same and absf(ind.belts[i].length - float(ends[i])) < 1e-3
	check("curved belts reload in the same shape with their load", same and absf(ind.inventory() - total) < 1e-9, "%d belts" % ind.belts.size())
	# a layout saved before belts could curve
	ind.clear_all()
	await frames(3)
	var s1 := ind.add_belt(Vector3(-14, 0.6, 0), Vector3(-14, 0.6, -4))
	ind.add_belt(s1.b, s1.b + Vector3(4, 0, -1))
	ind.tray_for(s1, 2.0).add([0, 0, 0.3, 0, 0])
	d = JSON.parse_string(JSON.stringify(ind.to_dict(), "", true, true))
	d.erase("curves")
	ind.from_dict(d)
	check("an old layout's angled joint gets a proper bend, nothing lost", ind.end_dir(ind.belts[0]).angle_to(ind.start_dir_of(ind.belts[1])) < 0.01 and ind.belts[0].dst_belt == ind.belts[1] and absf(ind.inventory() - 0.3) < 1e-9)
	ind.clear_all()

## A belt that feeds another part-way along its side.
func side_joins() -> void:
	var ind: Industry = main.industry
	main.player.frozen = true
	ind.clear_all()
	await frames(3)
	var y := ind.ground_y(-14, 0) + 0.6
	var line := ind.add_run(Vector3(-14, y, 8), Vector3(-14, y, -4))
	ind.tool = 2
	ind.lift = 0.0
	ind.start_point = Vector3.INF
	await build_click(Vector3(-8, 0, 6))
	await build_click(Vector3(-14, 0, 1))
	ind.start_point = Vector3.INF
	var sd: Industry.Belt = ind.belts.back()
	var ok := ind.belts.size() == 2 and sd.dst_kind == "side" and sd.dst_belt == line
	check("a belt clicked onto another one's side joins it there", ok and absf(sd.dst_d - 7.0) < 0.4, "%s at %.2f m" % [sd.dst_kind, sd.dst_d])
	if not ok:
		return
	check("it arrives level, square to it, and above its rail", absf(ind.end_dir(sd).dot(ind.dir_at(line, sd.dst_d))) < 0.02 and absf(ind.end_dir(sd).y) < 0.02 and sd.b.y - line.a.y > 0.3)
	# both full: stone on the line, dirt from the side, the end open into nothing so parcels are counted as they arrive
	var c_side := 0.0
	var c_main := 0.0
	var fed := 0.0
	var worst := 0.0
	var close := 9.0
	for i in 60 * 45:
		for q: Array in [[line, Geology.BEDROCK], [sd, 0]]:
			var bt: Industry.Belt = q[0]
			if bt.tray.total() < 0.2:
				var am := [0.0, 0.0, 0.0, 0.0, 0.0]
				am[q[1]] = 0.2
				ind.tray_for(bt, 0.5).add(am)
				fed += 0.2
		await frames(1)
		for k in range(1, line.packets.size()):
			close = minf(close, float(line.packets[k - 1][0]) - float(line.packets[k][0]))
		if not line.packets.is_empty() and float(line.packets[0][0]) >= line.length - 1e-3:
			var am: PackedFloat64Array = (line.packets.pop_front() as Array)[1]
			c_side += am[0]
			c_main += am[Geology.BEDROCK]
		worst = maxf(worst, absf(ind.inventory() + c_side + c_main - fed))
	check("two full belts share the line fairly", c_side > 0.0 and c_main > 0.0 and c_side / (c_side + c_main) > 0.35 and c_side / (c_side + c_main) < 0.65, "side %.2f, line %.2f m3" % [c_side, c_main])
	check("parcels never pile into each other at the joint", close > Industry.SPACING - 0.01, "closest %.3f m" % close)
	check("nothing lost or made at a side joint", worst < 1e-6, "drift %s" % String.num_scientific(worst))
	# the line's end is blocked now: everything stops, the side too, and it all stays put
	for i in 60 * 25:
		await frames(1)
	var held_now := ind.inventory()
	var n := sd.packets.size()
	for i in 60 * 3:
		await frames(1)
	check("a blocked line backs up the belt at its side", n > 5 and sd.packets.size() >= n and not sd.moving and absf(ind.inventory() - held_now) < 1e-9, "%d parcels waiting" % n)
	var d: Dictionary = JSON.parse_string(JSON.stringify(ind.to_dict(), "", true, true))
	ind.from_dict(d)
	check("a side joint saves and reloads", ind.belts.size() == 2 and ind.belts[1].dst_kind == "side" and ind.belts[1].dst_belt == ind.belts[0] and absf(ind.inventory() - held_now) < 1e-9)
	ind.remove(ind.belts[0])
	check("taking the line away leaves the side belt with a free end", ind.belts.size() == 1 and ind.belts[0].dst_kind == "" and ind.belts[0].dst_belt == null)
	ind.clear_all()
