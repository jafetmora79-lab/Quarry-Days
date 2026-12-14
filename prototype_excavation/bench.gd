extends Node
## Self-running test (godot -- --bench): digs 1500 times while measuring, checks collision, resources and walking, takes
## pictures, saves, and writes bench.json. A second run with --bench --verify checks the saved ground comes back.

var main: Node
var frames := PackedFloat32Array()
var dig_ms := PackedFloat32Array()
var coll_ms := PackedFloat32Array()
var report := {}
var measuring := false
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 7
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run.call_deferred()

func _process(delta: float) -> void:
	if measuring:
		frames.append(delta * 1000.0)

func wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout

func ray(from: Vector3, to: Vector3) -> Dictionary:
	return main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))

func down(x: float, z: float) -> float:
	var h := ray(Vector3(x, 3, z), Vector3(x, -10, z))
	return h["position"].y if h else -99.0

func look(from: Vector3, at: Vector3) -> void:
	main.player.global_position = from - Vector3(0, 1.6, 0)
	main.player.rotation = Vector3.ZERO
	main.player.cam.look_at(at)

func shot(name: String) -> void:
	await wait(0.6)
	get_viewport().get_texture().get_image().save_png("user://%s.png" % name)

func _run() -> void:
	while not main.ready_to_play:
		await get_tree().physics_frame
	await wait(1.0)
	if "--reset" in OS.get_cmdline_user_args():
		if Engine.has_meta("reset_done"):
			await wait(1.0)
			print("RESET ground_at_centre=", down(0, 0), " mined=", main.mined)
			get_tree().quit()
		else:
			print("RESET before: ground_at_centre=", down(0, 0), " mined=", main.mined)
			Engine.set_meta("reset_done", true)
			main.new_ground()
		return
	if "--big" in OS.get_cmdline_user_args():
		_big()
		return
	if "--look" in OS.get_cmdline_user_args():
		_look()
		return
	if "--verify" in OS.get_cmdline_user_args():
		_verify()
		return
	var shovel: DigTool = DigTool.shovel()
	var pick: DigTool = DigTool.pickaxe()
	var ex: Excavator = main.excavator
	# 1. empty air pays nothing
	report["air_volume_m3"] = ex.dig(shovel, Vector3(5, 2, 5), Basis(), 0.5)["total"]
	# 2. collision follows one dig, and how long it takes
	look(Vector3(0, 1.8, 3), Vector3(0, 0, 0))
	var before := down(0, 0)
	var t0 := Time.get_ticks_usec()
	main.strike(shovel, Vector3(0, before, 0), Vector3.DOWN, 0.4)
	while absf(down(0, 0) - before) < 0.02 and Time.get_ticks_usec() - t0 < 2000000:
		await get_tree().physics_frame
	report["first_dig"] = {"surface_before": before, "surface_after": down(0, 0), "collision_ms": (Time.get_ticks_usec() - t0) / 1000.0}
	# 3. sustained digging: a widening pit, 1500 bites at 30 a second
	look(Vector3(1, 4.5, 6), Vector3(0, -1.5, 0))
	measuring = true
	var mem0 := OS.get_static_memory_usage()
	var total := 0.0
	for i in 1500:
		var a := i * 0.137
		var r := 0.3 + 2.6 * float(i % 500) / 500.0
		var x := cos(a) * r
		var z := sin(a) * r
		var y := down(x, z)
		var tool: DigTool = shovel if y > -1.6 else pick
		var t := Time.get_ticks_usec()
		var res: Dictionary = main.strike(tool, Vector3(x, y, z), Vector3.DOWN, 0.12)
		dig_ms.append((Time.get_ticks_usec() - t) / 1000.0)
		total += res["total"]
		if i % 100 == 50:
			await _collision_sample(shovel, pick)
		for n in 2:
			await get_tree().physics_frame
	await wait(1.0)
	measuring = false
	report["sustained"] = {"bites": 1500, "removed_m3": total, "deepest_m": down(0, 0),
		"memory_before_mb": mem0 / 1048576.0, "memory_after_mb": OS.get_static_memory_usage() / 1048576.0,
		"video_memory_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0}
	report["frames"] = _stats(frames)
	report["first_third_frames"] = _stats(frames.slice(0, frames.size() / 3))
	report["last_third_frames"] = _stats(frames.slice(frames.size() * 2 / 3))
	report["dig_call_ms"] = _stats(dig_ms)
	report["collision_update_ms"] = _stats(coll_ms)
	await shot("1_pit")
	# 4. sideways and underneath: a tunnel from the pit wall, with ground left above it
	var floor_y := -2.6
	for i in 260:
		var zz := -1.5 - 3.5 * float(i) / 260.0
		for t in [shovel, pick]:
			ex.dig(t, Vector3(rng.randf_range(-0.4, 0.4), floor_y + rng.randf_range(0.0, 1.0), zz), Basis(), 0.15)
		if i % 8 == 0:
			await get_tree().physics_frame
	# open a doorway from the pit into it
	for i in 60:
		for t in [shovel, pick]:
			ex.dig(t, Vector3(0, floor_y + rng.randf_range(0.0, 1.0), rng.randf_range(-2.0, 1.0)), Basis(), 0.2)
	await wait(0.8)
	var roof := ray(Vector3(0, floor_y + 0.7, -3.5), Vector3(0, 3, -3.5))
	var bottom := ray(Vector3(0, floor_y + 0.7, -3.5), Vector3(0, -9, -3.5))
	report["tunnel"] = {"roof_y": roof["position"].y if roof else null, "floor_y": bottom["position"].y if bottom else null,
		"ground_on_top_y": down(0, -3.5)}
	look(Vector3(0.3, floor_y + 1.5, 0.8), Vector3(0, floor_y + 0.5, -4.0))
	await shot("2_tunnel")
	# 5. walking down there: drop the player in and walk into the tunnel
	main.player.global_position = Vector3(0, floor_y + 0.6, 0.0)
	main.player.velocity = Vector3.ZERO
	main.player.rotation = Vector3.ZERO
	main.player.cam.rotation = Vector3.ZERO
	main.player.frozen = false
	await wait(1.0)
	var stood: Vector3 = main.player.global_position
	for i in 70:
		main.player.velocity.z = -3.0
		main.player.move_and_slide()
		main.player.velocity.y -= 0.23
		await get_tree().physics_frame
	var at: Vector3 = main.player.global_position
	var under := ray(at + Vector3(0, 0.3, 0), at + Vector3(0, -2, 0))
	var vt: Object = main.terrain.get_voxel_tool()
	vt.channel = VoxelBuffer.CHANNEL_SDF
	report["walk"] = {"stood_at_y": stood.y, "on_floor": main.player.is_on_floor(), "walked_to": str(at),
		"ground_under_feet_gap_m": at.y - under["position"].y if under else null,
		"sdf_at_chest": vt.get_voxel_f(Vector3i(((at + Vector3(0, 0.9, 0)) / 0.2).round()))}
	# falling through: drop the player all over the dug ground and see where they come to rest
	var bad := []
	var space: Object = main.terrain.get_voxel_tool()
	space.channel = VoxelBuffer.CHANNEL_SDF
	for i in 40:
		var a := rng.randf() * TAU
		var r := rng.randf() * 3.0
		var x := cos(a) * r
		var z := sin(a) * r
		main.player.global_position = Vector3(x, down(x, z) + 0.6, z)
		main.player.velocity = Vector3.ZERO
		main.player.frozen = false
		await wait(1.2)
		main.player.frozen = true
		var p: Vector3 = main.player.global_position
		var inside: float = space.get_voxel_f(Vector3i(((p + Vector3(0, 0.9, 0)) / 0.2).round()))
		if inside < 0.0 or p.y < Excavator.DIG_FLOOR - 0.5:
			bad.append([x, z, str(p), inside])
	report["drop_test"] = {"drops": 40, "ended_inside_ground_or_below_floor": bad.size(), "cases": bad.slice(0, 3)}
	# the ore pays: bite straight into the outcrop
	var mined_before: float = main.mined[Geology.ORE]
	for i in 10:
		main.strike(pick, Geology.VEIN[0] + Vector3(0, 0.0, 0), Vector3.DOWN, 0.2)
		await get_tree().physics_frame
	report["ore_from_outcrop_m3"] = main.mined[Geology.ORE] - mined_before
	main.player.frozen = true
	# 6. the vein, where it shows at the surface and below
	look(Vector3(-2.0, 1.8, -1.0), Vector3(-3.3, -0.2, -3.8))
	await shot("3_vein_outcrop")
	for i in 90:
		var v: Vector3 = Geology.VEIN[0].lerp(Geology.VEIN[1], float(i) / 90.0)
		ex.dig(pick, v + Vector3(0.5, 0.3, 0.5), Basis(), 0.25)
		ex.dig(shovel, v + Vector3(0.5, 0.7, 0.5), Basis(), 0.25)
	await wait(0.8)
	look(Vector3(-1.2, 1.6, -2.0), Vector3(-4.0, -1.4, -4.8))
	await shot("4_vein_followed")
	# 7. save and remember what to check next run
	var tracker: Object = main.save()
	while tracker != null and not tracker.is_complete():
		await get_tree().process_frame
	await wait(1.0)
	report["probes"] = [down(0, 0), down(1.5, 1.0), down(-4.0, -4.6), down(0, -3.5)]
	FileAccess.open("user://bench.json", FileAccess.WRITE).store_string(JSON.stringify(report, "  "))
	print(JSON.stringify(report, "  "))
	get_tree().quit()

## Holds the dig button while aiming, as a player would: down into the ground, then into the side of the hole.
func _look() -> void:
	main.player.global_position = Vector3(0, 0.05, 2.0)
	look(Vector3(0, 1.65, 2.0), Vector3(0, 0, 0.3))
	main.auto_hold = true
	await wait(1.0)
	await shot("5_after_1s")
	for z in [0.3, -0.2, 0.6, 0.0]:
		look(Vector3(0, 1.65, 2.0), Vector3(randf() - 0.5, -0.6, z))
		await wait(1.5)
	main.auto_hold = false
	print("HELD mined=", main.mined)
	await shot("6_hole")
	look(Vector3(0, 1.2, 1.4), Vector3(0, -1.2, -0.6))
	main.auto_hold = true
	await wait(3.0)
	main.auto_hold = false
	await shot("7_side")
	main.get_viewport().debug_draw = Viewport.DEBUG_DRAW_WIREFRAME
	for c in main.get_children():
		if c is DirectionalLight3D:
			c.shadow_enabled = false
	main.get_viewport().debug_draw = Viewport.DEBUG_DRAW_DISABLED
	await shot("8_no_shadow")
	get_tree().quit()

## The largest brush the player can choose, held down: what it costs.
func _big() -> void:
	main.tools[0].radius = 1.3
	main.tools[0].strength = 4.0
	main.player.global_position = Vector3(0, 0.05, 2.0)
	look(Vector3(0, 1.65, 2.0), Vector3(0, 0, -0.3))
	await wait(1.0)
	measuring = true
	main.auto_hold = true
	for i in 8:
		look(Vector3(0, 1.65, 2.0), Vector3(randf() * 2.0 - 1.0, -0.6, -randf()))
		await wait(1.0)
	main.auto_hold = false
	var ms := PackedFloat32Array()
	for i in 60:
		var t := Time.get_ticks_usec()
		main.strike(main.tools[0], Vector3(cos(i) * 3.0, down(cos(i) * 3.0, sin(i) * 3.0), sin(i) * 3.0), Vector3.DOWN, 0.033)
		ms.append((Time.get_ticks_usec() - t) / 1000.0)
		await get_tree().physics_frame
	print("BIG frames=", _stats(frames), " dig=", _stats(ms))
	get_tree().quit()

## Second run: the ground and the totals must be what the first run saved.
func _verify() -> void:
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://bench.json"))
	var now := [down(0, 0), down(1.5, 1.0), down(-4.0, -4.6), down(0, -3.5)]
	var worst := 0.0
	for i in now.size():
		worst = maxf(worst, absf(now[i] - float(old["probes"][i])))
	var total := 0.0
	for v in main.mined:
		total += v
	print("RELOAD probes_saved=", old["probes"], " probes_loaded=", now, " worst_difference_m=", worst, " mined_total_m3=", total)
	get_tree().quit()

func _collision_sample(shovel: DigTool, pick: DigTool) -> void:
	var a := rng.randf() * TAU
	var x := cos(a) * 4.5
	var z := sin(a) * 4.5 + 0.5
	var y := down(x, z)
	var t0 := Time.get_ticks_usec()
	main.strike(shovel if y > -1.6 else pick, Vector3(x, y, z), Vector3.DOWN, 0.4)
	while absf(down(x, z) - y) < 0.02 and Time.get_ticks_usec() - t0 < 500000:
		await get_tree().process_frame
	coll_ms.append((Time.get_ticks_usec() - t0) / 1000.0)

func _stats(a: PackedFloat32Array) -> Dictionary:
	if a.is_empty():
		return {}
	var s := a.duplicate()
	s.sort()
	var sum := 0.0
	for v in s:
		sum += v
	return {"n": s.size(), "average": sum / s.size(), "median": s[s.size() / 2], "p99": s[int(s.size() * 0.99)], "worst": s[-1],
		"over_16_7": s.size() - s.bsearch(16.7)}
