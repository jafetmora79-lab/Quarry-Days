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
var axe_rest_pos := Vector3.ZERO
var axe_rest_rot := Vector3.ZERO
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
	axe_rest_pos = axe.position
	axe_rest_rot = axe.rotation_degrees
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
		(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

const AXE_MODEL := "res://assets/tools/TOOL_axe_arms.glb"

func _build_axe() -> Node3D:
	if ResourceLoader.exists(AXE_MODEL):
		# the Meshy axe with its own arms (plaid sleeves, work gloves): seen from behind, so the model is already modelled as seen from behind the arms
		var pivot := Node3D.new()
		pivot.position = Vector3(0.0, -0.36, -0.85)
		var model := (load(AXE_MODEL) as PackedScene).instantiate() as Node3D
		model.rotation_degrees = Vector3(0, 0, 0)
		model.scale = Vector3.ONE * 0.7
		for mi0 in model.find_children("*", "MeshInstance3D", true, false):
			(mi0 as MeshInstance3D).mesh = _lengthen_arms((mi0 as MeshInstance3D).mesh as ArrayMesh)
		pivot.add_child(model)
		pivot.rotation_degrees = Vector3(0, 0, -6)
		Kit.pixelate_node(model, 256)                          ## crisp pixels, matte steel, wool and leather
		Kit.grade_node(model, 0.78, 0.9)                              ## the plaid, leather and steel share the environment's muted palette
		return pivot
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

## The model's sleeves stop short, and in first person the cut ends show at the bottom of the screen. This stretches the far end of each sleeve further along its own
## direction (smoothly, so nothing tears), which puts the cut ends below the edge of the view. Model units: the arm axes were measured from the model.
const ARM_EXTRA := 1.3
const ARM_HANDS := [Vector3(-0.08, -0.05, 0.0), Vector3(0.08, -0.05, 0.06)]
const ARM_ENDS := [Vector3(-0.343, -0.363, -0.02), Vector3(0.356, -0.298, 0.116)]

func _lengthen_arms(src: ArrayMesh) -> ArrayMesh:
	if src == null or src.get_surface_count() == 0:
		return src
	var arr := src.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var out_v := vs.duplicate()
	for side in 2:
		var h: Vector3 = ARM_HANDS[side]
		var e: Vector3 = ARM_ENDS[side]
		var d := (e - h).normalized()
		var t_end := (e - h).length()
		var t0 := t_end * 0.5
		for i in vs.size():
			var rel := vs[i] - h
			var t := rel.dot(d)
			if t <= t0:
				continue
			var perp := (rel - d * t).length()
			if perp > 0.16:
				continue                                     ## not part of this sleeve (the axe, the other arm)
			var w := smoothstep(t0, t_end + 0.02, t)
			out_v[i] = out_v[i] + d * ARM_EXTRA * w
	arr[Mesh.ARRAY_VERTEX] = out_v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, src.surface_get_material(0))
	return m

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

## A chop is a sidearm swing: a slow push of the axe to the right (the wind-up), then a hard swing across to the left into the trunk, then it comes back. The hit lands at the end of the
## hard swing, not when you click.
const WIND_UP := 0.42
const STRIKE := 0.1
const RECOVER := 0.34

func try_swing() -> void:
	if swing_cd > 0.0:
		return
	swing_cd = WIND_UP + STRIKE + RECOVER + 0.05
	var wind := Vector3(-22.0, -2.0, -10.0)             ## (yaw, pitch, roll) in degrees: right, a touch up, the axe leaning right
	var hit := Vector3(12.0, 10.0, 12.0)                  ## the swing stops with the axe at the middle of the screen, where the crosshair (and so the tree) is
	var tw := create_tween()
	tw.tween_method(_swing_pose, Vector3.ZERO, wind, WIND_UP).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_method(_swing_pose, wind, hit, STRIKE).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: swung.emit())
	tw.tween_method(_swing_pose, hit, Vector3.ZERO, RECOVER).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## Poses the held axe by turning it about the shoulders (below and behind the hands), so the arms sweep like arms and the cut ends of the sleeves hardly move.
func _swing_pose(p: Vector3) -> void:
	var shoulder := Vector3(0.0, -0.8, 0.1)
	var r := Basis(Vector3.UP, deg_to_rad(p.x)) * Basis(Vector3.RIGHT, deg_to_rad(p.y)) * Basis(Vector3.BACK, deg_to_rad(p.z))
	var rest := Transform3D(Basis.from_euler(axe_rest_rot * (PI / 180.0)), axe_rest_pos)
	axe.transform = Transform3D(r, shoulder - r * shoulder) * rest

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

## Survey mode (F4): a free-flying camera for looking over the buildings. No gravity, no collision, no needs; W A S D fly along where you look, Space up, Ctrl down, Shift fast (Alt very fast).
var survey := false
var _survey_mask := 0
var _survey_layer := 0

func set_survey(on: bool) -> void:
	if on == survey:
		return
	survey = on
	if on:
		_survey_mask = collision_mask
		_survey_layer = collision_layer
		collision_mask = 0
		collision_layer = 0
	else:
		collision_mask = _survey_mask
		collision_layer = _survey_layer
		velocity = Vector3.ZERO

func _survey_move(delta: float) -> void:
	var dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var fwd := -cam.global_transform.basis.z
	var right := global_transform.basis.x
	var wish := fwd * -dir.y + right * dir.x
	if Input.is_physical_key_pressed(KEY_SPACE):
		wish.y += 1.0
	if Input.is_physical_key_pressed(KEY_CTRL):
		wish.y -= 1.0
	var spd := 9.0
	if Input.is_physical_key_pressed(KEY_SHIFT):
		spd = 28.0
	if Input.is_physical_key_pressed(KEY_ALT):
		spd = 90.0
	velocity = Vector3.ZERO
	global_position += wish.limit_length(1.0) * spd * delta
	cam.position.y = 1.62
	cam.rotation.z = 0.0

func _physics_process(delta: float) -> void:
	swing_cd = maxf(0.0, swing_cd - delta)
	if frozen:
		return
	if survey:
		_survey_move(delta)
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
