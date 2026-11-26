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
	var bb: Node3D = null
	for b in g.berry_bushes:
		if g.in_town(Vector2(b.global_position.x, b.global_position.z)):
			bb = b
			break
	var bp := bb.global_position
	var views = [["berry_full", bp.x + 2.6, bp.y, bp.z + 1.2, bp.x, bp.y + 0.6, bp.z]]
	for v in views:
		var p := Vector3(v[1], v[2], v[3])
		var t := Vector3(v[4], v[5], v[6])
		g.player.global_position = p
		var dv := t - (p + Vector3(0, 1.62, 0))
		g.player.rotation.y = atan2(-dv.x, -dv.z)
		g.player.cam.rotation.x = atan2(dv.y, Vector2(dv.x, dv.z).length())
		await create_timer(0.7).timeout
		await snap("nv_" + String(v[0]))
	g.pick_berries(bb)
	await create_timer(0.4).timeout
	await snap("nv_berry_picked")
	quit()
