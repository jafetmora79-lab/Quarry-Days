class_name Barrow
extends CharacterBody3D
## The wheelbarrow. Handling is the original game's (scripts/cart.gd): while held it is eased toward a spot ahead of the player and
## slides along walls through move_and_slide(); if it cannot keep up, the player lets go. No rigid-body physics.
## It carries material like the bucket does (Economy.barrow).

const OFFSET := 1.35          ## origin this far ahead of the player while held
const BREAK_AT := 0.9         ## further than this from where it should be: it is stuck, let go
const WHEEL_RADIUS := 0.19
const WHEEL_Z := -0.52
const LIFT_SPEED := 1.8       ## m/s going up
const LOWER_SPEED := 1.2      ## m/s being set down

var store: MaterialStore
var held := false
var stuck_for := 0.0
var lift_height := 1.0        ## how far above the player's feet it can be heaved
var lifting := false
var _lowering := false
var _heave := 0.0             ## 0..1, for the look of it
var tipping := false
var wheel_turned := 0.0       ## radians rolled in all (tests)
var pile: Pile
var tilt: Node3D              ## pitches with the ground and tips the load out over the wheel
var _wheel: Node3D
var _tip := 0.0
var _pitch := 0.0
var _roll := 0.0
var _prev := Vector3.INF
var _prev_yaw := 0.0
var _bob := 0.0

func _init(s: MaterialStore) -> void:
	store = s
	collision_layer = 16
	collision_mask = 1 | 8
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(50.0)
	floor_constant_speed = true
	# two balls, under the wheel and under the legs: a long box would catch its corners on ramps
	for z in [WHEEL_Z + 0.1, 0.25]:
		var c := CollisionShape3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 0.24
		c.shape = ball
		c.position = Vector3(0, 0.24, z)
		add_child(c)
	tilt = Node3D.new()
	tilt.position = Vector3(0, WHEEL_RADIUS, WHEEL_Z)     # the axle
	add_child(tilt)
	var model := Equipment.model("wheelbarrow")
	model.position = -tilt.position
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	tilt.add_child(model)
	_wheel = model.find_child("Wheel", true, false)
	var load_point := model.find_child("LoadPoint", true, false) as Node3D
	pile = Pile.new(0.27, 0.11)
	load_point.add_child(pile)

## Where material flies to and from.
func mouth() -> Vector3:
	return pile.global_position + Vector3.UP * 0.12

func refresh() -> void:
	var f := store.fraction()
	pile.show_mix(store)
	pile.position.y = -0.12 + f * 0.11
	var k := lerpf(0.7, 1.0, f)
	pile.scale = Vector3(k, 0.4 + f, k * 1.3)      # the tray is longer than it is wide

## Eases toward its place ahead of the player. False once it has been held up for a while, or left far behind.
func follow(player: Node3D, delta: float) -> bool:
	var target := player.position - player.global_basis.z * OFFSET
	var d := target - position
	d.y = 0.0
	var v := d * 9.0
	if v.length() > 7.0:
		v = v.normalized() * 7.0
	velocity.x = v.x
	velocity.z = v.z
	if lifting:
		# held up at a height measured from the player's own feet, so it can never be walked up a wall
		velocity.y = clampf((player.position.y + lift_height - position.y) * 6.0, -LOWER_SPEED, LIFT_SPEED)
		floor_snap_length = 0.0
		_lowering = true
	else:
		velocity.y -= 20.0 * delta
		if _lowering:
			velocity.y = maxf(velocity.y, -LOWER_SPEED)
			_lowering = not is_on_floor()
		if not _lowering:
			floor_snap_length = 0.35
	rotation.y = lerp_angle(rotation.y, player.rotation.y, minf(1.0, delta * 9.0))
	move_and_slide()
	var rest := target - position
	rest.y = 0.0
	stuck_for = stuck_for + delta if rest.length() > BREAK_AT and not lifting else 0.0
	return stuck_for < 1.5 and rest.length() < 3.2

func _physics_process(delta: float) -> void:
	if not held:
		lifting = false
	# standing: settle onto the ground, which may have been dug away. Before the ground exists (still loading), stay put.
	if not held and _has_ground():
		velocity = Vector3(0, velocity.y - 20.0 * delta, 0)
		move_and_slide()
	_animate(delta)

## The wheel turns with the distance really rolled; the body pitches with the slope, leans into turns and jiggles; tipping lifts
## the handles so the load slides out over the wheel.
func _animate(delta: float) -> void:
	var fwd := -global_basis.z
	var travelled := 0.0
	if _prev != Vector3.INF:
		var moved := global_position - _prev
		moved.y = 0.0
		if moved.length() < 2.0:
			travelled = moved.dot(fwd)
	_prev = global_position
	_wheel.rotate_x(-travelled / WHEEL_RADIUS)
	wheel_turned += -travelled / WHEEL_RADIUS
	var yaw_rate := angle_difference(_prev_yaw, rotation.y) / maxf(delta, 0.0001)
	_prev_yaw = rotation.y
	_roll = lerpf(_roll, clampf(yaw_rate * absf(travelled / maxf(delta, 0.0001)) * 0.012, -0.09, 0.09), 1.0 - exp(-8.0 * delta))
	_bob += absf(travelled) * 5.0
	var slope := 0.0
	var front := _ground(global_position + fwd * 0.55)
	var back := _ground(global_position - fwd * 0.55)
	if not is_nan(front) and not is_nan(back) and absf(front - back) < 0.6:
		slope = atan2(front - back, 1.1)
	_pitch = lerpf(_pitch, slope, 1.0 - exp(-10.0 * delta))
	_tip = move_toward(_tip, 1.0 if tipping else 0.0, delta * 2.5)
	_heave = move_toward(_heave, 1.0 if lifting else 0.0, delta * 3.0)
	var h := smoothstep(0.0, 1.0, _heave)
	# held, the legs are off the ground; heaved, the handles come up further and it wobbles with the strain
	var lift := (0.08 if held else 0.0) + 0.16 * h + sin(Time.get_ticks_msec() * 0.011) * 0.012 * h
	tilt.rotation = Vector3(_pitch - lift - 0.7 * _tip + sin(_bob) * 0.01, 0.0, _roll)

func _has_ground() -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.7, global_position + Vector3.DOWN * 16.0, 1)
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _ground(at: Vector3) -> float:
	if not is_inside_tree():
		return NAN
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.7, at + Vector3.DOWN * 1.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"].y if hit else NAN
