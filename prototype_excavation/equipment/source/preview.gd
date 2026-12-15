extends SceneTree
## Loads the exported GLBs in Godot, lists their nodes and sizes, and renders them; containers get the game's fill mesh.

const ITEMS := ["pickaxe", "pickaxe_reinforced", "pickaxe_steel", "shovel_square", "shovel_pointed", "rake", "survey_level", "wheelbarrow", "bucket_small", "bucket", "bucket_large",
	"stake_orange", "stake_teal", "stake_plain"]

func _initialize() -> void:
	_run.call_deferred()

func studio() -> Camera3D:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.8, 0.84, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.86)
	env.environment.ambient_light_energy = 0.8
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45.0), deg_to_rad(30.0), 0.0)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	root.add_child(cam)
	return cam

func tree(n: Node, pad := "  ") -> void:
	var extra := ""
	if n is Node3D:
		extra = " at %s" % str((n as Node3D).position.snappedf(0.001))
	if n.has_meta("extras"):
		extra += " %s" % str(n.get_meta("extras"))
	print(pad, n.name, " (", n.get_class(), ")", extra)
	for c in n.get_children():
		tree(c, pad + "  ")

func bounds(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = m.global_transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

func render(path: String) -> void:
	for i in 12:
		await process_frame
	root.get_texture().get_image().save_png(path)

func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var cam := studio()
	var fill: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://equipment.json"))
	var store := MaterialStore.new(1.0)
	store.add([0.8, 0.2, 0.0, 0.0])
	for name in ITEMS:
		var model := (load("res://%s.glb" % name) as PackedScene).instantiate() as Node3D
		root.add_child(model)
		await process_frame
		var box := bounds(model)
		print("ITEM ", name, " size=", box.size.snappedf(0.001), " min=", box.position.snappedf(0.001))
		tree(model)
		var lp := model.find_child("LoadPoint", true, false) as Node3D
		if lp:
			var ex: Dictionary = fill[name]
			var r := float(ex["fill_radius"])
			var pile := Pile.new(r, minf(r * 0.45, 0.1))
			lp.add_child(pile)
			pile.show_mix(store)
			if name.begins_with("bucket"):
				pile.position.y = float(ex["fill_depth"]) * 0.7
				var taper := lerpf(0.76, 0.98, 0.7)     # the bucket widens upwards (as the game's Bucket.refresh does)
				pile.scale = Vector3(taper, 1.0, taper)
			elif name == "wheelbarrow":
				pile.scale = Vector3(1.0, 1.4, 1.3)     # (the tray is longer than it is wide)
			elif name.begins_with("shovel"):
				pile.rotation.x = PI * 0.5        # the pan stands upright with the tool: the heap leaves it sideways
		var wheel := model.find_child("Wheel", true, false) as Node3D
		if wheel:
			wheel.rotate_x(1.1)     # it must still sit on its axle after turning
		var centre := box.get_center()
		var span := maxf(box.size.x, maxf(box.size.y, box.size.z))
		cam.size = span * 1.25
		var dir := Vector3(0.75, 0.55, 0.65).normalized()
		if name in ["shovel_square", "shovel_pointed", "rake", "pickaxe", "pickaxe_reinforced", "pickaxe_steel"]:
			dir = Vector3(1.0, 0.1, 0.35).normalized() if name.begins_with("pickaxe") else dir
		if name in ["shovel_square", "shovel_pointed", "rake"]:
			dir = Vector3(0.45, 0.25, 1.0).normalized()
		if name == "survey_level":
			dir = Vector3(-0.65, 0.35, -0.7).normalized()     # from in front of the lens
		cam.position = centre + dir * 4.0
		cam.look_at(centre)
		await render(out + "/g_%s.png" % name)
		if name == "wheelbarrow":     # straight from the side and from the front, to check the axle
			for v in [["side", Vector3(1, 0, 0)], ["front", Vector3(0, 0.12, -1).normalized()]]:
				cam.position = centre + v[1] * 4.0
				cam.look_at(centre)
				await render(out + "/wheel_%s.png" % v[0])
		model.queue_free()
		await process_frame
	quit()
