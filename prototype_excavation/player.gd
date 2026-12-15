extends CharacterBody3D
## Plain first-person walking with a little step-up, so the rough floor of a hole does not stop you.

var cam: Camera3D
var frozen := false
var speed_scale := 1.0      ## below 1 while pushing the wheelbarrow (which also stops running and jumping)
var _lag := 0.0      ## the eye catches up after a step instead of jumping with the body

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
	floor_constant_speed = true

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
	if speed_scale < 1.0:
		run = 3.8 * speed_scale
	var wish := global_basis * Vector3(i.x, 0.0, i.y) * run
	velocity.x = wish.x
	velocity.z = wish.z
	velocity.y -= 14.0 * delta
	if is_on_floor() and speed_scale >= 1.0 and Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = 5.6
	var flat := Vector3(velocity.x, 0.0, velocity.z) * delta
	# Step up only onto a real ledge. A ramp also stops a flat probe, but it is walkable: move_and_slide climbs it.
	var wall := KinematicCollision3D.new()
	if is_on_floor() and flat.length() > 0.001 and test_move(global_transform, flat, wall) and wall.get_normal().angle_to(Vector3.UP) > floor_max_angle:
		var up := global_transform
		up.origin.y += 0.4
		if not test_move(global_transform, Vector3.UP * 0.4) and not test_move(up, flat):
			var down := KinematicCollision3D.new()
			var rise := 0.4
			if test_move(up.translated(flat), Vector3.DOWN * 0.4, down):
				rise = clampf(0.4 + down.get_travel().y + 0.02, 0.0, 0.4)     # only as high as the ledge is
			global_position.y += rise
			_lag = minf(_lag + rise, 0.4)
	_lag = move_toward(_lag, 0.0, delta * maxf(1.2, _lag * 8.0))
	cam.position.y = 1.6 - _lag
	move_and_slide()
