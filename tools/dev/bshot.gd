extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	DirAccess.make_dir_recursive_absolute("C:/Users/Themo/Documents/mh_shots/bs")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 35, 0)
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.8, 0.82, 0.88)
	ground.material_override = gm
	root.add_child(ground)
	var style: String = OS.get_environment("BSTYLE") if OS.get_environment("BSTYLE") != "" else "log"
	var big: bool = style == "barn"
	Kit.building(root, Vector3.ZERO, Vector2(14, 10) if big else Vector2(10, 8), 0.0, "", Color(0.45, 0.18, 0.14), {"wall": style, "h": 4.6 if big else 3.2, "door": 3.6 if big else 1.6, "chimney": false})
	var cam := Camera3D.new()
	cam.fov = 60
	root.add_child(cam)
	var views := [["corner", Vector3(12, 2.5, 12), Vector3(5, 2.6, 4)], ["eave", Vector3(10, 6, 11), Vector3(4.5, 4.2, 4)], ["gable", Vector3(17, 4.5, 0.5), Vector3(5, 4.2, 0)], ["back", Vector3(-14, 7, -13), Vector3(-1, 3.2, -2)], ["top", Vector3(0, 16, 12), Vector3(0, 4.5, 0)], ["front", Vector3(0, 3.0, 16), Vector3(0, 2.8, 4)]]
	for v in views:
		cam.global_position = v[1]
		cam.look_at(v[2])
		await create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("C:/Users/Themo/Documents/mh_shots/bs/%s.png" % v[0])
	quit()
