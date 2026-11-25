extends SceneTree
## Run windowed:  godot --path . --resolution 1920x1080 -s tools/fps_probe.gd   (visits key places and prints fps, draw calls and triangles)
## Windowed frame-rate probe: visits key places in set conditions, lets the frame time settle, then averages the fps over a few seconds.
var out := ""

func _initialize() -> void:
	call_deferred("run")

func sample(label: String, secs: float = 3.0) -> void:
	await create_timer(1.0).timeout
	var t := 0.0
	var n := 0
	var worst := 0.0
	var last := Time.get_ticks_usec()
	while t < secs:
		await process_frame
		var now := Time.get_ticks_usec()
		var dt := float(now - last) / 1e6
		last = now
		t += dt
		n += 1
		worst = maxf(worst, dt)
	var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var pr := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var ob := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	var line := "%-34s %6.1f fps  worst %5.1f ms  draws %5d  tris %8d  objs %5d" % [label, float(n) / t, worst * 1000.0, dc, pr, ob]
	print(line)
	out += line + "\n"

func place(g: Node3D, p: Vector3, yaw: float, pitch: float = 0.0) -> void:
	g.player.global_position = Vector3(p.x, g.ground_at(p.x, p.z) + 0.5, p.z)
	g.player.rotation.y = yaw
	g.player.cam.rotation.x = pitch

func run() -> void:
	OS.set_environment("TIMBERLINE_FRESH", "1")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	print("GPU: ", RenderingServer.get_video_adapter_name(), "  size ", root.size)
	var g: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	for i in 60:
		await process_frame
	g.wildlife.set_process(true)
	var d := 3
	while Weather.kind_for_day(d) != "clear":
		d += 1
	g.s.minutes = d * 1440.0 + 12.0 * 60.0
	g.storm = 0.0
	for i in 6:
		g._update_weather(60.0)
	g._update_sky()
	await sample("cabin yard, clear noon")
	place(g, Vector3(0, 0, 40), 3.14)
	await sample("cabin, looking down the slope")
	var rp: Dictionary = g.road_point(300.0)
	var p: Vector2 = rp["pos"]
	place(g, Vector3(p.x, 0, p.y), 1.6)
	await sample("road, 300 m, view over valley")
	place(g, Vector3(p.x, 0, p.y), 4.7)
	await sample("road, 300 m, mountains")
	var forest := Vector3(-40, 0, -120)
	for yaw in [0.0, 2.0]:
		place(g, forest, yaw)
		await sample("forest, yaw %.1f" % yaw)
	place(g, Vector3(g.TOWN.x, 0, g.TOWN.y), 0.0)
	await sample("town plaza, noon")
	place(g, Vector3(g.TOWN.x - 40, 0, g.TOWN.y + 36), -1.57)
	await sample("town street, looking along")
	# the shelter
	g.bunker.reveal()
	g.bunker.enter()
	await sample("shelter interior")
	g.bunker.leave()
	# weather: blizzard at the cabin
	place(g, Vector3(0, 0, 14), 0.0)
	g.weather_kind = "blizzard"
	g.storm = 1.0
	for i in 4:
		g._update_weather(60.0)
	g._update_sky()
	await sample("cabin yard, blizzard")
	place(g, Vector3(g.TOWN.x, 0, g.TOWN.y), 0.0)
	await sample("town, blizzard")
	# night
	g.weather_kind = "clear"
	g.storm = 0.0
	for i in 4:
		g._update_weather(60.0)
	g.s.minutes = d * 1440.0 + 22.0 * 60.0
	g._update_sky()
	await sample("town, night")
	place(g, Vector3(0, 0, 14), 0.0)
	await sample("cabin yard, night")
	# an event: predators with a wolf pack
	g.s.minutes = (d + 2) * 1440.0 + 12.0 * 60.0
	g._update_sky()
	place(g, Vector3(60, 0, -80), 0.0)
	g.predators.start_event("wolves", Vector3(1, 0, 0))
	for i in 100:
		g.predators.step(0.2)
	await sample("wolf pack in view")
	g.predators._end()
	# the truck
	g.enter_truck()
	await sample("in the truck")
	var f := FileAccess.open("user://fps_result.txt", FileAccess.WRITE)
	f.store_string(out)
	f.close()
	quit()
