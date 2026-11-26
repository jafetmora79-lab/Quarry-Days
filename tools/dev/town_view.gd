extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("C:/Users/Themo/Documents/mh_shots/gfx/%s.png" % name)
func run() -> void:
	OS.set_environment("TIMBERLINE_FRESH", "1")
	var g: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	for i in 40: await process_frame
	g.wildlife.set_process(false)
	g.predators.set_process(false)
	var d := 3
	while Weather.kind_for_day(d) != "clear":
		d += 1
	g.s.minutes = d * 1440.0 + 13.0 * 60.0
	g.storm = 0.0
	for i in 6: g._update_weather(60.0)
	g._update_sky()
	var T: Vector2 = g.TOWN
	# [u, v, yaw, name]  looks from (u,v) towards yaw
	var views := [[30.0, -36.0, 0.0, "f_saw"], [34.0, -50.0, 0.9, "f_in"], [52.0, -30.0, 0.6, "f_yard"], [10.0, -38.0, -0.7, "f_side"]]
	for v in views:
		var x: float = T.x + v[0]
		var z: float = T.y + v[1]
		g.player.global_position = Vector3(x, g.ground_at(x, z) + 0.4, z)
		g.player.rotation.y = v[2]
		g.player.cam.rotation.x = -0.12
		await create_timer(0.7).timeout
		await snap("tw_" + String(v[3]))
	quit()
