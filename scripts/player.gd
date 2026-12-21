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
var grip: Node3D = null                      ## on the axe handle: the body's right hand holds it here
var body: Hero = null                        ## your own body (the main character), headless: look down and see your legs and arms; it casts your shadow

const BODY_BACK := 0.2                       ## the body sits this far behind the camera, so looking down shows the chest and feet, not the inside of the neck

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
	cam.position.y = EYE
	cam.fov = Settings.fov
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
	if Hero.exists():
		body = Hero.new()
		body.position = Vector3(0, 0, BODY_BACK)
		add_child(body)
		body.set_headless(true)
		body.set_layers(2)                        ## not drawn by the minimap camera, like the axe
		grip = Node3D.new()                       ## where his right hand holds the axe: low on the handle; the hand follows it through every swing
		grip.name = "Grip"
		axe.add_child(grip)
		_place_grip()
		for side in ["right", "left"]:
			var arm := (load("res://assets/people/arms_%s.glb" % side) as PackedScene).instantiate() as Node3D
			arm.top_level = true                  ## placed in the world each frame, on the handle
			arm.visible = false
			cam.add_child(arm)
			for m in arm.find_children("*", "MeshInstance3D", true, false):
				(m as MeshInstance3D).layers = 2
				(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			arms.append(arm)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

const EYE := 1.74          ## eye height (was 1.62: the player felt short, "like a minion")

const AXE_MODEL := "res://assets/tools/TOOL_axe.glb"
const AXE_SCALE := 1.1
const AXE_PIVOT := Vector3(0.34, -0.34, -0.72)        ## low and to the right, the hand on its handle just above the bottom of the screen
const AXE_SWING_POINT := Vector3(0.34, -0.95, 0.0)    ## below the screen, where the hands would be
const AXE_CENTRE := Vector3(0.165, 0.09, -0.16)     ## the middle of the model (model units), so it can be placed by its centre
const AXE_LEAN := -20.0                              ## degrees: turns the handle from 35 to 15 degrees off upright, blade edge leaning toward the tree

func _build_axe() -> Node3D:
	if ResourceLoader.exists(AXE_MODEL):
		# The Meshy axe on its own (no arms or gloves: the model's sleeves were cut away). It floats low and to the right, handle end off the bottom of the screen.
		var pivot := Node3D.new()
		pivot.position = AXE_PIVOT
		var model := (load(AXE_MODEL) as PackedScene).instantiate() as Node3D
		var lean := Basis(Vector3.BACK, deg_to_rad(AXE_LEAN))
		model.basis = lean * Basis.from_scale(Vector3.ONE * AXE_SCALE)
		model.position = -(lean * (AXE_CENTRE * AXE_SCALE))
		pivot.add_child(model)
		Kit.pixelate_node(model, 256)                          ## crisp pixels, matte steel and wood
		Kit.grade_node(model, 0.78, 0.9)                       ## the leather wrap, wood and steel share the environment's muted palette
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

## The grip: GRIP_UP of the way up the handle from its end, found from the axe model's own vertices (the lowest ones are the handle's end),
## turned so the hand's fingers close round the handle.
const GRIP_UP := 0.85                        ## of the way from the handle's end to the middle of its lower part: on the leather wrap
const GRIP_HEADLESS := Transform3D(Basis.IDENTITY, Vector3(-0.15, -0.09, 0.01))   ## about where GRIP_UP lands on the Meshy axe
func _place_grip() -> void:
	if DisplayServer.get_name() == "headless":                ## (no mesh data without a renderer: tests get the measured point)
		grip.transform = GRIP_HEADLESS
		return
	var pts: Array[Vector3] = []
	var to_axe := axe.global_transform.affine_inverse()
	for mi in axe.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or m == snow_load:
			continue
		var xf := to_axe * m.global_transform
		for si in m.mesh.get_surface_count():
			for v: Vector3 in m.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				pts.append(xf * v)
	if pts.is_empty():
		return
	var lo := 1e9
	var hi := -1e9
	for p in pts:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var h := hi - lo
	# the handle's line: its end (the lowest points) and the middle of its lower part (above the end, below the head)
	var end := Vector3.ZERO
	var ne := 0
	var mid := Vector3.ZERO
	var nm := 0
	for p in pts:
		if p.y < lo + h * 0.05:
			end += p
			ne += 1
		elif p.y > lo + h * 0.1 and p.y < lo + h * 0.4:
			mid += p
			nm += 1
	if ne == 0 or nm == 0:
		grip.transform = GRIP_HEADLESS
		return
	end /= ne
	mid /= nm
	var up := (mid - end).normalized()
	var at := end + (mid - end) * GRIP_UP
	grip.transform = Transform3D(Basis(up.cross(Vector3.BACK).normalized(), up, up.cross(Vector3.BACK).normalized().cross(up)).orthonormalized(), at)

func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m

func _unhandled_input(event: InputEvent) -> void:
	if locked:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * 0.0025 * Settings.mouse_sens)
		pitch = clampf(pitch - event.relative.y * 0.0025 * Settings.mouse_sens, -1.35, 1.35)
		cam.rotation.x = pitch
	elif event.is_action_pressed("swing"):
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			try_swing()
	elif event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()     ## or the same press reaches the truck you just got into, and gets you straight out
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

var overhead := false                        ## aiming at a log on the chopping block: the axe comes straight down (Game sets this)

func try_swing() -> void:
	if swing_cd > 0.0:
		return
	if overhead:
		_chop_down()
		return
	swing_cd = WIND_UP + STRIKE + RECOVER + 0.05
	var wind := Vector3(-22.0, -2.0, -10.0)             ## (yaw, pitch, roll) in degrees: right, a touch up, the axe leaning right
	var hit := Vector3(12.0, 10.0, 12.0)                  ## the swing stops with the axe at the middle of the screen, where the crosshair (and so the tree) is
	var tw := create_tween()
	tw.tween_method(_swing_pose, Vector3.ZERO, wind, WIND_UP).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_method(_swing_pose, wind, hit, STRIKE).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: swung.emit())
	tw.tween_method(_swing_pose, hit, Vector3.ZERO, RECOVER).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

## Splitting: lift the axe high in front of you, edge forward, bring it straight down through the middle of the view, then lift it back.
var arms: Array[Node3D] = []                 ## right, left: rigid first-person arms (tools/make_view_arms.py), so they can never stretch
var two_handed := false                      ## both on the handle, for the splitting swing
const HAND_SIZE := 1.35                      ## the fists are drawn a bit bigger, to close round the thick handle

## Puts each arm on the handle: thumb up the handle, the forearm running back toward the bottom corner of its side of the view.
func _place_arms() -> void:
	for i in arms.size():
		var a := arms[i]
		a.visible = axe.visible and body.visible and (i == 0 or two_handed)
		if not a.visible:
			continue
		var handle := grip.global_basis.y.normalized()
		var from := Vector3(0.3, -0.85, 0.45) if i == 0 else Vector3(-0.4, -0.85, 0.4)
		if i == 0 and not two_handed:
			from = Vector3(0.6, -0.7, 0.45)
		var back := cam.global_basis * from.normalized()
		back = back.lerp(back - handle * back.dot(handle), 0.35).normalized()   ## the wrist bends, as a real one does: the forearm is not forced square to the handle
		handle = (handle - back * handle.dot(back)).normalized()
		var at := grip.global_position + (handle * 0.12 if i == 1 else Vector3.ZERO)
		a.global_transform = Transform3D(Basis(handle.cross(back), handle, back) * Basis.from_scale(Vector3.ONE * body.model.scale.x * HAND_SIZE), at)

func _process(_delta: float) -> void:
	if body != null:
		_place_arms()

func _chop_down() -> void:
	swing_cd = 0.6 + 0.14 + 0.5 + 0.05
	var rest := Transform3D(Basis.from_euler(axe_rest_rot * (PI / 180.0)), axe_rest_pos)
	var up := _chop_at(50.0, Vector3(0.02, 0.95, -1.35))          ## both arms up, the axe back over your head, out of the top of the view
	var down := _chop_at(-68.0, Vector3(0.0, -0.15, -1.35))     ## the edge in the middle of the view, on the log
	two_handed = true
	var tw := create_tween()
	tw.tween_property(axe, "transform", up, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(axe, "transform", down, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: swung.emit())
	tw.tween_interval(0.12)
	tw.tween_property(axe, "transform", rest, 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void: two_handed = false)

## The axe held for splitting: edge facing away, handle pitched `pitch` degrees (+ back over your head), its head at `head` in the view.
const AXE_HEAD := Vector3(-0.06, 0.25, 0.0)
func _chop_at(pitch: float, head: Vector3) -> Transform3D:
	var b := Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.BACK, deg_to_rad(-15.0)) \
		* Basis.from_euler(axe_rest_rot * (PI / 180.0))
	return Transform3D(b, head - b * AXE_HEAD)

## Poses the held axe by turning it about a point below the bottom of the screen (where the hands would be), so the handle end barely moves and the head sweeps through the swing.
func _swing_pose(p: Vector3) -> void:
	var shoulder := AXE_SWING_POINT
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

func _physics_process(delta: float) -> void:
	swing_cd = maxf(0.0, swing_cd - delta)
	if body != null:
		body.visible = not frozen and not locked     ## in the truck the cab is your body; behind menus and the intro, the intro's own figure is you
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
	cam.fov = lerpf(cam.fov, Settings.fov - 8.0 * shiver, clampf(delta * 3.0, 0.0, 1.0))
	cam.rotation.z = sin(Time.get_ticks_msec() * 0.043) * 0.006 * shiver * shiver
	if body != null:                             ## the body walks, runs or stands with you
		var moving := Vector2(velocity.x, velocity.z).length()
		if moving > SPRINT * 0.85:
			body.play("run", moving / SPRINT)
		elif moving > 0.4:
			body.play("walk", moving / WALK)
		else:
			body.play("idle")
		var sway := body.gait(delta) * 0.8      ## the axe moves with his steps
		if swing_cd <= 0.0 and axe != null:
			axe.position = axe.position.lerp(axe_rest_pos + sway, clampf(delta * 14.0, 0.0, 1.0))
	if dir != Vector2.ZERO and is_on_floor():
		bob += delta * speed * 1.7
		cam.position.y = EYE + sin(bob) * 0.025
	else:
		cam.position.y = lerpf(cam.position.y, EYE, 0.2)
