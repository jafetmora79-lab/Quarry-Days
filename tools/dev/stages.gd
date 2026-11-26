extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("C:/Users/Themo/Documents/mh_shots/stages/%s.png" % name)
func at(g, day: int, hour: float) -> void:
	g.s.minutes = day * 1440.0 + hour * 60.0
	g.storm = 0.0
	for i in 6:
		g._update_weather(60.0)
	g._update_sky()
func view(g, name: String, x: float, z: float, yaw_deg: float, pitch: float) -> void:
	g.player.global_position = Vector3(x, g.ground_at(x, z) + 0.4, z)
	g.player.rotation.y = deg_to_rad(yaw_deg)
	g.player.cam.rotation.x = pitch
	await create_timer(0.6).timeout
	await snap(name)
func shots(g, tag: String) -> void:
	await view(g, tag + "_out", -1.5, 10.0, -8.0, 0.1)
	await view(g, tag + "_in", 0.4, 1.4, 12.0, -0.12)
func run() -> void:
	OS.set_environment("TIMBERLINE_FRESH", "1")
	DirAccess.make_dir_recursive_absolute("C:/Users/Themo/Documents/mh_shots/stages")
	var g: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	for i in 40: await process_frame
	g.wildlife.set_process(false)
	g.predators.set_process(false)
	var d := 3
	while Weather.kind_for_day(d) != "clear":
		d += 1
	at(g, d, 14.0)
	await shots(g, "s0")
	for id in ["seal", "insul"]:
		g.econ.owned[id] = true
	g._apply_furniture()
	await shots(g, "s1")
	for id in ["windows", "porch"]:
		g.econ.owned[id] = true
	g._apply_furniture()
	await shots(g, "s2")
	for id in ["furnace2", "workshop", "cellar", "bedroom", "lodge"]:
		g.econ.owned[id] = true
	g._apply_furniture()
	await shots(g, "s3")
	quit()
