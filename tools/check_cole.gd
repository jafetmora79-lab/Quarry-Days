extends SceneTree
## Import check for CHR_QD_Cole.glb without the editor import step: loads it through GLTFDocument, checks the humanoid bones the game's VeilRig needs,
## the sockets, the clips, triangle budget, and poses it through VeilRig for a few frames.
##   godot --headless --path . -s tools/check_cole.gd
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var fails := 0
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err := doc.append_from_file("res://assets/characters/CHR_QD_Cole.glb", st)
	print("append_from_file: ", err)
	var scene: Node = doc.generate_scene(st)
	root.add_child(scene)
	var sk: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	var need := ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "RightShoulder", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm",
		"LeftHand", "RightHand", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot", "LeftToes", "RightToes",
		"Socket_Head", "Socket_Back", "Socket_LeftHand", "Socket_RightHand"]
	for b in need:
		if sk.find_bone(b) < 0:
			fails += 1
			printerr("FAIL missing bone ", b)
	print("bones: ", sk.get_bone_count())
	var tris := 0
	var mats := {}
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var m: ArrayMesh = (mi as MeshInstance3D).mesh
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			mats[m.surface_get_material(s)] = true
	print("triangles: ", tris, " surfaces/materials: ", mats.size())
	if tris > 8000: fails += 1; printerr("FAIL triangle budget")
	var ap: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0] if not scene.find_children("*", "AnimationPlayer", true, false).is_empty() else null
	print("clips: ", ap.get_animation_list() if ap else "none")
	if ap == null or not ap.has_animation("Idle") or not ap.has_animation("Walk"): fails += 1; printerr("FAIL clips")
	# faces -Z: the toes are in front of the heel; left is -X
	var toe := sk.get_bone_global_rest(sk.find_bone("LeftToes")).origin
	var foot := sk.get_bone_global_rest(sk.find_bone("LeftFoot")).origin
	var rt := sk.get_bone_global_rest(sk.find_bone("RightFoot")).origin
	print("faces -Z: ", toe.z < foot.z, "  left is -X: ", foot.x < rt.x)
	if not (toe.z < foot.z and foot.x < rt.x): fails += 1; printerr("FAIL orientation")
	var h := sk.get_bone_global_rest(sk.find_bone("Head")).origin.y
	print("head bone height: ", h)
	# VeilRig drives it
	var rig := VeilRig.new()
	rig.setup(sk, 1.0)
	for i in 60:
		rig.pose(1.0 / 60.0, "walk", 1.4, "miner", false)
	var ok := true
	for i in sk.get_bone_count():
		ok = ok and sk.get_bone_global_pose(i).origin.is_finite()
	print("VeilRig walk poses are finite: ", ok)
	if not ok: fails += 1
	print("RESULT: %d failures" % fails)
	quit(1 if fails > 0 else 0)
