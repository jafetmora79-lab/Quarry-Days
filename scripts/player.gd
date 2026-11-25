extends CharacterBody3D
class_name FirstPerson
## First-person walker: mouse look, WASD, sprint (uses stamina), and the two actions the game reacts to.

signal swung
signal interacted

const WALK := 4.0
const SPRINT := 6.5
const GRAVITY := 20.0
const JUMP := 6.2
const REACH := 2.8

var cam: Camera3D
var survival: Survival
var locked: bool = false
var frozen: bool = false                 ## true while driving: the truck moves the player
var body_shape: CollisionShape3D
var swing_cd: float = 0.0
var pitch: float = 0.0
var axe: Node3D
var snow_load: MeshInstance3D                ## the snow heaped on the shovel after a scoop
var bob: float = 0.0

func _ready() -> void:
	body_shape = CollisionShape3D.new()
	var cs := body_shape
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	cam = Camera3D.new()
	cam.position.y = 1.62
	cam.fov = 75.0
	cam.far = 4000.0
	cam.current = true
	add_child(cam)
	axe = _build_axe()
	cam.add_child(axe)
	snow_load = MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.16
	lm.height = 0.2
	lm.radial_segments = 8
	lm.rings = 3
	snow_load.mesh = lm
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.97, 0.98, 1.0)
	snow_load.material_override = lmat
	snow_load.position = Vector3(0.1, 0.3, 0.0)
	snow_load.layers = 2
	snow_load.visible = false
	axe.add_child(snow_load)
	for m in axe.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).layers = 2       ## the minimap camera does not draw the axe
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_axe() -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(0.32, -0.34, -0.55)
	root.rotation_degrees = Vector3(0, 0, -12)
	var handle := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.05, 0.55, 0.05)
	handle.mesh = hm
	handle.material_override = _flat(Color(0.45, 0.3, 0.18))
	root.add_child(handle)
	var head := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.2, 0.12, 0.04)
	head.mesh = bm
	head.position = Vector3(0.09, 0.24, 0)
	head.material_override = _flat(Color(0.55, 0.57, 0.6))
	root.add_child(head)
	return root

func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m

func _unhandled_input(event: InputEvent) -> void:
	if locked:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * 0.0025)
		pitch = clampf(pitch - event.relative.y * 0.0025, -1.35, 1.35)
		cam.rotation.x = pitch
	elif event.is_action_pressed("swing"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			try_swing()
	elif event.is_action_pressed("interact"):
		interacted.emit()

## Jumps when standing on the ground (and not too tired). Returns whether it jumped.
func do_jump() -> bool:
	if locked or not is_on_floor():
		return false
	if survival != null:
		if survival.stamina < 4.0:
			return false
		survival.stamina -= 3.0
	velocity.y = JUMP
	return true

func try_swing() -> void:
	if swing_cd > 0.0:
		return
	swing_cd = 0.55
	var tw := create_tween()
	tw.tween_property(axe, "rotation_degrees", Vector3(-70, 0, -12), 0.12)
	tw.tween_property(axe, "rotation_degrees", Vector3(0, 0, -12), 0.25)
	swung.emit()

func set_loaded(on: bool) -> void:
	snow_load.visible = on

## What the crosshair points at: {collider, position} within reach, or an empty Dictionary.
func look_at_thing() -> Dictionary:
	var from := cam.global_position
	var to := from + (-cam.global_transform.basis.z) * REACH
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	q.collide_with_areas = false
	return get_world_3d().direct_space_state.intersect_ray(q)

func _physics_process(delta: float) -> void:
	swing_cd = maxf(0.0, swing_cd - delta)
	if frozen:
		return
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	if locked:
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return
	if Input.is_action_just_pressed("jump"):
		do_jump()
	var dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := (global_transform.basis * Vector3(dir.x, 0, dir.y)).normalized()
	var speed := WALK
	var tired := survival != null and survival.stamina < 5.0
	if Input.is_action_pressed("sprint") and dir != Vector2.ZERO and survival != null and survival.stamina > 0.0 and not tired:
		speed = SPRINT
		survival.stamina = maxf(0.0, survival.stamina - 14.0 * delta)
	var shiver := survival.shiver() if survival != null else 0.0
	speed *= lerpf(1.0, 0.78, shiver)                       ## shivering slows you down, smoothly from 40 warmth to freezing
	if survival != null and survival.hunger <= 0.0:
		speed *= 0.75                      ## weak with hunger: you never starve, but you are slow until you eat
	velocity.x = wish.x * speed
	velocity.z = wish.z * speed
	move_and_slide()
	# the cold narrows your view and sets the camera trembling
	cam.fov = lerpf(cam.fov, 75.0 - 8.0 * shiver, clampf(delta * 3.0, 0.0, 1.0))
	cam.rotation.z = sin(Time.get_ticks_msec() * 0.043) * 0.006 * shiver * shiver
	if dir != Vector2.ZERO and is_on_floor():
		bob += delta * speed * 1.7
		cam.position.y = 1.62 + sin(bob) * 0.025
	else:
		cam.position.y = lerpf(cam.position.y, 1.62, 0.2)
