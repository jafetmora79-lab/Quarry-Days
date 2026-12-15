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
	await cost()
	if "--perf-only" not in OS.get_cmdline_user_args():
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
	return e.hand.total() + e.bucket.total() + e.barrow.total() + e.hopper.total() + e.sold.total()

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
