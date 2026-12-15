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
	if "--lift" not in OS.get_cmdline_user_args() and "--motor" not in OS.get_cmdline_user_args():
		await cost()
	if "--perf-only" not in OS.get_cmdline_user_args():
		if "--motor" in OS.get_cmdline_user_args():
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
	return e.hand.total() + e.bucket.total() + e.barrow.total() + e.dumper.total() + e.hopper.total() + e.sold.total()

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
	await RenderingServer.frame_post_draw
	main.get_viewport().get_texture().get_image().save_png("C:/Users/Themo/AppData/Local/Temp/claude/s/841998656719/scratchpad/barrow_held.png")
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
	main.get_viewport().get_texture().get_image().save_png("C:/Users/Themo/AppData/Local/Temp/claude/s/841998656719/scratchpad/%s.png" % name)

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

	# a player-built ramp: 3 m wide, 20 %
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
		main.leave_dumper()
		await frames(75)
		var ok: bool = not d.occupied and d.position.distance_to(before) < 0.25 and p.is_on_floor() and d.gap(p.position) > 0.2
		if not ok:
			bad.append([spot[0], d.position.snappedf(0.01), before.snappedf(0.01), d.to_local(p.position).snappedf(0.01), d.occupied])
	check("getting out on uneven ground leaves the truck put and you beside it", bad.is_empty(), str(bad))
	p.position = d.position + Vector3(-2.3, 1.0, 0)
	main.use_dumper()
	await frames(60)
