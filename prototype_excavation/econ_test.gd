extends Node
## Self-test of the resource economy (godot -- --econ, then -- --econ --verify). The ground that disappears is measured
## independently of the digging code, and must always equal what is in the shovel, bucket, hopper and sold together.

var main: Node
var eco: Economy
var failed := 0
var passed := 0
var before := 0.0
var spent := 0.0
var granted := 0.0
var frames := PackedFloat32Array()
var measuring := false

const LO := Vector3i(-40, -22, -40)
const SIZE := Vector3i(81, 27, 81)

func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run.call_deferred()

func _process(delta: float) -> void:
	if measuring:
		frames.append(delta * 1000.0)
		if delta > 0.0167:
			print("SPIKE frame ", frames.size(), " ms=", delta * 1000.0, " carried=", main.bucket.carried, " pouring=", main.pouring)

func check(name: String, ok: bool, detail: Variant = "") -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("PASS " if ok else "FAIL "), name, "  ", detail)

func wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout

## Cubic metres of solid ground in the test box, straight from the terrain.
func solid() -> float:
	var vt: Object = main.terrain.get_voxel_tool()
	vt.channel = VoxelBuffer.CHANNEL_SDF
	var buf := VoxelBuffer.new()
	buf.create(SIZE.x, SIZE.y, SIZE.z)
	vt.copy(LO, buf, 1 << VoxelBuffer.CHANNEL_SDF)
	var s := 0.0
	for z in SIZE.z:
		for y in SIZE.y:
			for x in SIZE.x:
				s += clampf(0.5 - buf.get_voxel_f(x, y, z, VoxelBuffer.CHANNEL_SDF), 0.0, 1.0)
	return s * 0.008

func held() -> float:
	return eco.hand.total() + eco.bucket.total() + eco.hopper.total() + eco.sold.total()

func conserved(when: String) -> void:
	var gone := before - solid()
	check("conservation " + when, absf(gone - held()) < 0.001, "terrain lost %.5f m3, containers+sold %.5f" % [gone, held()])
	var worth := 0.0
	for m in 4:
		worth += eco.sold.amounts[m] * Economy.PRICES[m]
	check("money " + when, absf(eco.money + spent - granted - worth) < 0.001, "money %.3f spent %.0f sold worth %.3f" % [eco.money, spent, worth])

func look(from: Vector3, at: Vector3) -> void:
	main.player.global_position = from - Vector3(0, 1.6, 0)
	main.player.rotation = Vector3.ZERO
	main.player.cam.look_at(at)

func ground(x: float, z: float) -> float:
	var h: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 3, z), Vector3(x, -10, z), 1))
	return h["position"].y if h else -99.0

var spot := 0
func bite(tool: DigTool) -> Dictionary:
	spot += 1
	var x := cos(spot * 0.61) * (0.3 + (spot % 17) * 0.13)
	var z := sin(spot * 0.61) * (0.3 + (spot % 17) * 0.13)
	var r: Dictionary = main.strike(tool, Vector3(x, ground(x, z), z), Vector3.DOWN, 0.05)
	return r

func shot(name: String) -> void:
	await wait(0.25)
	if DisplayServer.get_name() == "headless":
		return
	get_viewport().get_texture().get_image().save_png("user://%s.png" % name)

func _run() -> void:
	while not main.ready_to_play:
		await get_tree().physics_frame
	await wait(1.0)
	eco = main.eco
	if "--verify" in OS.get_cmdline_user_args():
		_verify()
		return
	var shovel: DigTool = main.tools[0]
	var pick: DigTool = main.tools[1]
	before = solid()

	# stores on their own
	var a := MaterialStore.new(1.0)
	var b := MaterialStore.new(0.3)
	a.add([0.4, 0.2, 0.0, 0.1])
	a.move_to(b)
	check("partial transfer fills and keeps mix", absf(b.total() - 0.3) < 1e-9 and absf(a.total() - 0.4) < 1e-9 and absf(b.amounts[0] / b.total() - 4.0 / 7.0) < 1e-9, [a.amounts, b.amounts])
	a.move_to(b)
	check("full container takes nothing", absf(b.total() - 0.3) < 1e-9 and absf(a.total() - 0.4) < 1e-9)

	# empty air
	look(Vector3(0, 1.65, 6), Vector3(0, 3, 0))
	var air: Dictionary = main.strike(shovel, Vector3(3, 2.5, 3), Vector3.DOWN, 0.5)
	check("air gives nothing", air["total"] == 0.0 and eco.hand.total() == 0.0)

	# a full shovel takes nothing more from the ground
	main.bucket.position = Vector3(7, 0, 7)
	look(Vector3(0, 1.65, 3), Vector3(0, 0, 0))
	var bites := 0
	var over := false
	while eco.hand.space() >= 0.004 and bites < 60:
		bite(shovel)
		bites += 1
		over = over or eco.hand.total() > eco.hand.capacity + 1e-6
		await get_tree().physics_frame
	check("shovel fills and never overfills", not over and eco.hand.space() < 0.02, "%d bites, %.4f of %.2f" % [bites, eco.hand.total(), eco.hand.capacity])
	var s0 := solid()
	for i in 5:
		bite(shovel)
		await get_tree().physics_frame
	check("full shovel removes no ground", absf(solid() - s0) < eco.hand.space() + 0.001 and eco.hand.total() <= eco.hand.capacity + 1e-6, s0 - solid())
	conserved("after filling shovel")
	await shot("1_full_shovel")

	# bucket beside the player: the shovel empties itself into it
	main.place_bucket(Vector3(0.9, 0.05, 2.4))
	await wait(0.3)
	var n := 0
	while eco.bucket.space() > 0.004 and n < 300:
		if main.tip_time <= 0.0:
			bite(shovel)
			n += 1
		await get_tree().physics_frame
		over = over or eco.bucket.total() > eco.bucket.capacity + 1e-6
	check("bucket fills and never overfills", not over and eco.bucket.space() <= 0.004, "%d bites, %.4f m3" % [n, eco.bucket.total()])
	for i in 30:
		if main.tip_time <= 0.0:
			bite(shovel)
		await get_tree().physics_frame
	check("shovel keeps its load when the bucket is full", eco.hand.total() > 0.2, eco.hand.total())
	conserved("after filling bucket")
	await wait(1.0)     # it settles into whatever was dug under it
	look(main.bucket.position + Vector3(-0.6, 1.4, 1.0), main.bucket.position + Vector3(0, 0.2, 0))
	check("crosshair finds the bucket", main.aimed() == "bucket", main.aimed())
	await shot("2_full_bucket")

	# carry it to the hopper and pour
	main.use("bucket", true)
	check("bucket picked up", main.bucket.carried)
	look(Vector3(3.2, 1.65, 8.9), Vector3(3.2, 1.0, 11.4))
	check("crosshair finds the hopper", main.aimed() == "hopper", main.aimed())
	main.use("hopper", false)
	await wait(0.2)
	await shot("3_pouring")
	await wait(1.0)
	check("bucket poured out", eco.bucket.total() < 1e-6 and eco.hopper.total() > 0.3, [eco.bucket.total(), eco.hopper.total()])
	await wait(2.0)
	conserved("while selling")
	check("hopper pays as it works", eco.money > 5.0, eco.money)

	# mixed load: copper from the outcrop with the pickaxe, dirt with the shovel, into a shovel then tipped to the hopper
	look(Vector3(-2, 1.65, -1.5), Vector3(-3, 0, -3.5))
	var aside := eco.hand.move_to(eco.sold)     # (an empty shovel to start with; booked as sold, unpaid)
	for m in 4:
		granted -= aside[m] * Economy.PRICES[m]
	for i in 3:
		main.strike(pick, Geology.VEIN[0], Vector3.DOWN, 0.1)
		await get_tree().physics_frame
	var ore := eco.hand.amounts[Geology.ORE]
	main.strike(shovel, Vector3(-1.6, ground(-1.6, -2.0), -2.0), Vector3.DOWN, 0.05)
	check("mixed load on the shovel", ore > 0.0 and eco.hand.amounts[Geology.DIRT] > 0.0, eco.hand.amounts)
	look(Vector3(3.2, 1.65, 8.9), Vector3(3.2, 1.0, 11.4))
	await wait(0.4)
	var held_before := eco.hand.total() + eco.hopper.total()
	main.tip("hopper")
	check("shovel tips straight into the hopper", eco.hand.total() < 1e-9 and eco.hopper.total() > 0.0 and eco.hopper.total() <= held_before + 1e-9, eco.hopper.amounts)
	conserved("after mixed deposit")

	# repeated deposits until the hopper is full: the rest stays in the bucket and follows as it sells
	for k in 3:
		main.place_bucket(Vector3(3.2, 0.05, 8.0))
		eco.bucket.add([0.0, 0.0, 0.0, 0.0])
		look(Vector3(0, 1.65, 3), Vector3(0, 0, 0))
		main.bucket.position = Vector3(0.9, main.bucket.position.y, 2.4)
		var m := 0
		await wait(0.4)
		while eco.bucket.space() > 0.004 and m < 300:
			if main.tip_time <= 0.0:
				bite(shovel)
				m += 1
			await get_tree().physics_frame
		main.use("bucket", true)
		look(Vector3(3.2, 1.65, 8.9), Vector3(3.2, 1.0, 11.4))
		if k == 2:
			eco.hopper.capacity = eco.hopper.total() + 0.4     # nearly full: only part of the bucket fits
		main.use("hopper", false)
		await wait(0.9 if k < 2 else 0.2)
		check("deposit %d within hopper capacity" % (k + 1), eco.hopper.total() <= eco.hopper.capacity + 1e-6, "hopper %.3f bucket %.3f" % [eco.hopper.total(), eco.bucket.total()])
	check("full hopper leaves the rest in the bucket", eco.bucket.total() > 0.3 and eco.hopper.space() < 0.1, [eco.hopper.total(), eco.bucket.total()])
	eco.hopper.capacity = Economy.HOPPER_CAPACITY
	conserved("after repeated deposits")
	await shot("4_hopper_full")

	# upgrades
	var cash := eco.money
	var price := eco.cost("shovel")
	check("can afford the first upgrade after one bucket or two", cash >= price, cash)
	check("buying takes exactly the price", eco.buy("shovel") and eco.levels["shovel"] == 1 and absf(cash - eco.money - price) < 1e-9, cash - eco.money)
	spent += price
	var keep := eco.money
	eco.money = 0.0
	check("no money, no upgrade", not eco.buy("bucket") and eco.levels["bucket"] == 0)
	eco.money = keep + 10000.0
	granted += 10000.0
	var cap := eco.hand.capacity
	var bcap := eco.bucket.capacity
	var rate := eco.value("selling")
	var speed := eco.value("speed")
	var total_before := eco.money
	for key in Economy.UPGRADES:
		main._buy(key)
	spent += total_before - eco.money
	check("each upgrade improves its own number", eco.hand.capacity > cap and eco.bucket.capacity > bcap and eco.value("selling") > rate and eco.value("speed") > speed,
		[eco.hand.capacity, eco.bucket.capacity, eco.value("selling"), eco.value("speed")])
	look(Vector3(-3.4, 1.65, 8.6), Vector3(-3.4, 1.2, 11.2))
	await shot("5_upgrades")
	conserved("after upgrades")

	# normal play, measured: hold dig beside the bucket, walk it to the hopper, pour, come back
	await wait(1.0)
	main.place_bucket(Vector3(0.9, 0.05, 2.4))
	var free := eco.hopper.move_to(eco.sold)     # (empty the hopper without paying, and remember what that was worth)
	for m in 4:
		granted -= free[m] * Economy.PRICES[m]
	measuring = true
	var nodes0 := get_tree().get_node_count()
	var peak_rocks := 0
	for round in 8:
		main.bucket.position = Vector3(0.9, ground(0.9, 2.4), 2.4)
		main.auto_hold = true
		for i in 14:
			look(Vector3(0, 1.65, 2.6), Vector3(randf() * 2.4 - 1.2, -0.3, randf() * 1.6 - 0.8))
			await wait(0.5)
			peak_rocks = maxi(peak_rocks, _rocks_showing())
		main.auto_hold = false
		await wait(0.4)
		main.use("bucket", true)
		for i in 90:
			look(Vector3(lerpf(0.0, 3.2, i / 89.0), 1.65, lerpf(2.6, 8.9, i / 89.0)), Vector3(3.2, 1.0, 11.4))
			await get_tree().physics_frame
		main.use("hopper", false)
		await wait(2.5)
		look(Vector3(0, 1.65, 2.6), Vector3(0, 0, 0))
		main.place_bucket(Vector3(0.9, 0.05, 2.4))
	measuring = false
	var third := frames.size() / 3
	var head := 0.0
	var tail := 0.0
	for i in third:
		head += frames[i]
		tail += frames[frames.size() - 1 - i]
	print("FRAMES first_third_ms=", head / third, " last_third_ms=", tail / third)
	check("stones were thrown, never more than the pool", peak_rocks > 0 and peak_rocks <= main.rocks.size(), peak_rocks)

	# debris: gone within 4 seconds, and its going changes nothing
	for store: MaterialStore in [eco.hand, eco.bucket]:     # (room to dig: empty them unpaid)
		var aside2 := store.move_to(eco.sold)
		for m in 4:
			granted -= aside2[m] * Economy.PRICES[m]
	main.auto_hold = true
	look(Vector3(-6.0, 1.65, 1.0), Vector3(-6.0, 0.0, -0.8))     # (untouched ground)
	await wait(0.6)
	main.auto_hold = false
	var had := held()
	var ground_now := solid()
	await wait(1.0)
	check("fresh stones are still there after 1 s", _rocks_showing() > 0, _rocks_showing())
	await wait(3.3)
	check("no stones left after 4 s", _rocks_showing() == 0, _rocks_showing())
	check("every stone is frozen back in the pool", main.rocks.all(func(r: RigidBody3D) -> bool: return r.freeze and r.position.y < -30.0))
	check("no transfer lumps or dust left", main.flyers.all(func(f: Node3D) -> bool: return not f.visible) and main.dirt.all(func(p: CPUParticles3D) -> bool: return not p.emitting))
	check("vanishing debris makes and loses no material", absf(held() - had) < 1e-9 and absf(solid() - ground_now) < 1e-9, [held() - had, solid() - ground_now])
	check("no objects piled up", get_tree().get_node_count() <= nodes0 + 2, [nodes0, get_tree().get_node_count()])
	var out := eco.bucket.move_to(eco.sold)     # (empty it unpaid, and remember what that was worth)
	for m in 4:
		granted -= out[m] * Economy.PRICES[m]
	main.bucket.refresh()
	check("an emptied bucket shows nothing", not main.bucket.pile.visible)
	look(Vector3(0, 1.65, 3.4), Vector3(0.4, -0.3, 0.4))
	await shot("6_after_cleanup")
	conserved("after cleanup")
	frames.sort()
	var sum := 0.0
	for v in frames:
		sum += v
	print("FRAMES n=", frames.size(), " average_ms=", sum / frames.size(), " p99_ms=", frames[int(frames.size() * 0.99)], " worst_ms=", frames[-1],
		" over_16.7=", frames.size() - frames.bsearch(16.7))
	conserved("after normal play")

	# save, to be compared by the next run
	await wait(0.5)
	main.pouring = false
	var tracker: Object = main.save()
	var expected := eco.to_dict()
	expected["solid"] = solid()
	expected["bucket_at"] = [main.bucket.position.x, main.bucket.position.y, main.bucket.position.z]
	while tracker != null and not tracker.is_complete():
		await get_tree().process_frame
	FileAccess.open("user://econ.json", FileAccess.WRITE).store_string(JSON.stringify(expected, "", true, true))
	print("ECON passed=", passed, " failed=", failed)
	get_tree().quit()

func _verify() -> void:
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://econ.json"))
	for key in ["hand", "bucket", "sold"]:
		var now: PackedFloat64Array = eco.get(key).amounts
		var worst := 0.0
		for m in 4:
			worst = maxf(worst, absf(now[m] - float(old[key][m])))
		# (the hopper is selling while we look, so "sold" may have grown by a moment's work)
		check("reload " + key, worst < (0.3 if key == "sold" else 1e-9), worst)
	check("reload hopper + sold", absf(eco.hopper.total() + eco.sold.total() - _sum(old["hopper"]) - _sum(old["sold"])) < 1e-9)
	var same := true
	for key in eco.levels:
		same = same and eco.levels[key] == int(old["levels"][key])
	check("reload upgrades", same, eco.levels)
	check("reload money", eco.money >= float(old["money"]) - 1e-6 and eco.money - float(old["money"]) < 100.0, [eco.money, old["money"]])
	check("reload ground", absf(solid() - float(old["solid"])) < 1e-6, solid() - float(old["solid"]))
	check("reload bucket place", main.bucket.position.distance_to(Vector3(old["bucket_at"][0], old["bucket_at"][1], old["bucket_at"][2])) < 0.2, main.bucket.position)
	print("VERIFY passed=", passed, " failed=", failed)
	get_tree().quit()

func _sum(a: Array) -> float:
	var s := 0.0
	for v in a:
		s += float(v)
	return s

func _rocks_showing() -> int:
	return main.rocks.filter(func(r: RigidBody3D) -> bool: return r.visible).size()
