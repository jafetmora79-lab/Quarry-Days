extends CharacterBody3D
## Plain first-person walking with a little step-up, so the rough floor of a hole does not stop you.

var cam: Camera3D
var frozen := false

func _init() -> void:
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	shape.shape = cap
	shape.position.y = 0.85
	add_child(shape)
	cam = Camera3D.new()
	cam.position.y = 1.6
	cam.fov = 75.0
	cam.near = 0.05
	add_child(cam)
	floor_max_angle = deg_to_rad(58.0)
	floor_snap_length = 0.3

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-e.relative.x * 0.0025)
		cam.rotation.x = clampf(cam.rotation.x - e.relative.y * 0.0025, -1.55, 1.55)

func _physics_process(delta: float) -> void:
	if frozen:
		return
	var i := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))).limit_length()
	var run := 6.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 3.8
	var wish := global_basis * Vector3(i.x, 0.0, i.y) * run
	velocity.x = wish.x
	velocity.z = wish.z
	velocity.y -= 14.0 * delta
	if is_on_floor() and Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = 5.6
	var flat := Vector3(velocity.x, 0.0, velocity.z) * delta
	if is_on_floor() and flat.length() > 0.001 and test_move(global_transform, flat):
		var up := global_transform
		up.origin.y += 0.4
		if not test_move(global_transform, Vector3.UP * 0.4) and not test_move(up, flat):
			global_position.y += 0.4
	move_and_slide()
