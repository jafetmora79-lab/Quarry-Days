extends CharacterBody3D
class_name QuarryCart
## Phase 9.6: a hand cart or wheelbarrow standing in the yard. It is a real container (QuarryState.cart_load): the player loads it from
## the bag or the storage crate, pushes (wheelbarrows) or pulls (hand cart) it, and unloads it into the crate or the selling station.
## Movement is deliberately simple and stable: while held, the cart is eased toward a spot in front of (or behind) the player and slides
## along walls through move_and_slide(); if it cannot keep up the main script lets go of it. No rigid-body physics.

const SIZE := {"hand_cart": Vector3(0.95, 0.9, 1.5), "wheelbarrow": Vector3(0.7, 0.9, 1.6), "reinforced_wheelbarrow": Vector3(0.8, 0.95, 1.7)}

const WHEELBARROW_GLB := "res://assets/vehicles/VEH_QD_Wheelbarrow.glb"     ## Blender wheelbarrow; hand carts keep the procedural prop
const WHEEL_R := 0.26

var cart_id := ""
var wheel: Node3D
var body: Node3D
var _tip_tween: Tween
var _load: Node3D
const LOAD_LOCAL := Vector3(0, 0.42, 0.75)            ## the pile's place in the tray, in the body frame
var model: Node3D
var held := false

## "push": the player stands behind the handles; "pull": the player walks ahead of the pull bar.
static func mode_of(id: String) -> String:
	return "pull" if id == "hand_cart" else "push"

## Where the cart origin should be relative to the player: distance along the player's facing (negative = behind).
static func offset_of(id: String) -> float:
	return -2.0 if id == "hand_cart" else 1.8

func setup(id: String) -> void:
	cart_id = id
	name = "Cart_" + id
	collision_layer = 1
	collision_mask = 1
	floor_snap_length = 0.4
	set_meta("kind", "cart")
	set_meta("cart", id)
	model = _blender_wheelbarrow(id) if (id == "wheelbarrow" or id == "reinforced_wheelbarrow") and ResourceLoader.exists(WHEELBARROW_GLB) else null
	if model == null:
		model = GearModels.build_prop(id)
	add_child(model)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var sz: Vector3 = SIZE.get(id, Vector3(0.9, 0.9, 1.5))
	box.size = sz
	cs.shape = box
	cs.position = Vector3(0, sz.y * 0.5, 0.15)
	add_child(cs)

## The Blender wheelbarrow: spinning wheel, tray / frame / handles on a body node that tips about the axle, the usual "Load" pile inside the tray.
## Returns null (the procedural prop is used) if the file cannot be loaded.
func _blender_wheelbarrow(id: String) -> Node3D:
	var scene: PackedScene = load(WHEELBARROW_GLB)
	if scene == null:
		return null
	var n: Node3D = scene.instantiate()
	n.name = "Gear_" + id
	body = n.find_child("Body", true, false)
	wheel = n.find_child("Wheel", true, false)
	if body == null or wheel == null:
		return null
	var paint: Material = load("res://assets/vehicles/materials/M_QD_WornRed.tres") if id == "wheelbarrow" else load("res://assets/materials/M_QD_SteelPlate.tres")
	for node in n.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var imp := mi.mesh.surface_get_material(s)
			var nm := imp.resource_name if imp != null else ""
			var path := "res://assets/vehicles/materials/M_QD_%s.tres" % nm
			if not ResourceLoader.exists(path):
				path = "res://assets/materials/M_QD_%s.tres" % nm
			var mat: Material = paint if nm == "CabPaint" else (load(path) if ResourceLoader.exists(path) else null)
			if mat != null:
				mi.set_surface_override_material(s, mat)
	for hull in n.find_children("ColHull_*", "MeshInstance3D", true, false):
		hull.queue_free()
	var pile := GearModels._load_pile(n, body.transform * LOAD_LOCAL, Vector3(0.6, 0.34, 0.7))       # a direct child of the prop, like the procedural ones
	_load = pile
	return n

## Tip the tray forward about the wheel axle (handles up) and back: used when the load is emptied. Does nothing for hand carts.
func tip() -> void:
	if body == null:
		return
	if _tip_tween != null and _tip_tween.is_valid():
		_tip_tween.kill()
	_tip_tween = create_tween()
	_tip_tween.tween_method(_set_tip, 0.0, -0.85, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tip_tween.tween_interval(0.35)
	_tip_tween.tween_method(_set_tip, -0.85, 0.0, 0.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _set_tip(angle: float) -> void:
	body.rotation.x = angle
	if _load != null:
		_load.position = body.transform * LOAD_LOCAL                # the pile rides in the tray as it tips
		_load.rotation.x = angle

## Eases toward `target` (world position) and turns to `yaw`. Returns how far the cart still is from the target (metres).
func follow(target: Vector3, yaw: float, delta: float) -> float:
	var d := target - global_position
	d.y = 0.0
	var v := d * 9.0
	if v.length() > 7.0:
		v = v.normalized() * 7.0
	velocity.x = v.x
	velocity.z = v.z
	velocity.y -= 20.0 * delta
	rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, delta * 9.0))
	move_and_slide()
	if wheel != null:
		wheel.rotate_x(-velocity.dot(-global_transform.basis.z) * delta / WHEEL_R)       # the wheel rolls with the cart
	var rest := target - global_position
	rest.y = 0.0
	return rest.length()

## Shows what the cart carries: the pile grows with the load and takes the colour of the main material.
func show_load(contents: Dictionary, capacity: int) -> void:
	var load: Node3D = model.find_child("Load", true, false) if model else null
	if load == null:
		return
	var total := 0
	var top := ""
	var top_n := -1
	for k in contents:
		total += int(contents[k])
		if int(contents[k]) > top_n:
			top_n = int(contents[k])
			top = str(k)
	var fill := clampf(float(total) / float(maxi(1, capacity)), 0.0, 1.0)
	load.visible = total > 0
	load.scale = Vector3(1.0, 0.25 + 0.9 * fill, 1.0)
	if top != "":
		(load.get_meta("pile") as MeshInstance3D).material_override = MeshKit.mat(QuarryArt.ROCK_MAT.get(top, "RockLimestone"))
