extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	DirAccess.make_dir_recursive_absolute("C:/Users/Themo/Documents/mh_shots/kit")
	var names := ["roof_section","barn_roof","gable"]
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	root.add_child(cam)
	for n in names:
		var ps := load("res://assets/house_kit/HK_%s.glb" % n) as PackedScene
		var m := ps.instantiate() as Node3D
		root.add_child(m)
		var lo := Vector3(1e9, 1e9, 1e9)
		var hi := Vector3(-1e9, -1e9, -1e9)
		var tris := 0
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			var mm := mi as MeshInstance3D
			var bb: AABB = mm.global_transform * mm.mesh.get_aabb()
			lo = lo.min(bb.position)
			hi = hi.max(bb.end)
			for s in mm.mesh.get_surface_count():
				tris += (mm.mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		var c := (lo + hi) * 0.5
		var r := (hi - lo).length() * 0.5
		print("KIT ", n, " size=", hi - lo, " tris=", tris)
		cam.global_position = c + Vector3(0.3, 0.15, 1.0).normalized() * r * 2.4
		cam.look_at(c)
		await create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		root.get_viewport().get_texture().get_image().save_png("C:/Users/Themo/Documents/mh_shots/kit/%s.png" % n)
		m.queue_free()
	quit()
