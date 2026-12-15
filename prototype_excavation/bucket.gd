class_name Bucket
extends Node3D
## The portable bucket: stands on the ground (and settles when the ground under it is dug away) or rides in the player's hands.

const RADIUS := 0.27
const DEPTH := 0.42

var store: MaterialStore
var carried := false
var pouring := false
var pile: Pile
var body: Node3D
var radius := RADIUS
var depth := DEPTH
var _tier := -1
var _model: Node3D
var _handle: Node3D
var _swing := 0.0
var _swing_speed := 0.0
var _yaw := 0.0
var _tilt := 0.0

var tag: Label3D

func _init(s: MaterialStore, number := 1) -> void:
	store = s
	tag = Label3D.new()
	tag.text = str(number)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.pixel_size = 0.004
	tag.outline_size = 10
	tag.no_depth_test = true
	tag.position = Vector3(0, 0.78, 0)
	add_child(tag)
	body = Node3D.new()
	add_child(body)
	set_tier(0)

## A bigger-looking bucket after a few upgrades (the capacity itself is Economy's).
func set_tier(level: int) -> void:
	var tier := 1 if level >= 3 else 0
	if tier == _tier:
		return
	_tier = tier
	var name := "bucket_large" if tier == 1 else "bucket"
	if _model:
		_model.queue_free()
		pile.queue_free()
	var sizes: Dictionary = Equipment.fill_sizes()[name]
	radius = float(sizes["fill_radius"])
	depth = float(sizes["fill_depth"])
	_model = Equipment.model(name)
	body.add_child(_model)
	_handle = _model.find_child("Handle", true, false)
	for m: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	pile = Pile.new(radius, 0.09)
	body.add_child(pile)

## Where material flies to and from.
func mouth() -> Vector3:
	return body.global_position + body.global_basis.y * depth

func refresh() -> void:
	var f := store.fraction()
	pile.show_mix(store)
	pile.position.y = 0.03 + f * (depth - 0.06)
	var r := lerpf(0.76, 0.98, f)     # the bucket widens upwards
	pile.scale = Vector3(r, 1.0, r)

## Carried, the handle stands up in the hand and the bucket sways under it as the view turns; put down, the handle falls
## to one side; pouring, the bucket tips forward while the handle stays upright.
func _process(delta: float) -> void:
	var yaw := global_rotation.y
	var turn := angle_difference(_yaw, yaw)
	_yaw = yaw
	_swing_speed += (-_swing * 40.0 - _swing_speed * 5.0) * delta + (turn * 2.5 if carried else 0.0)
	_swing = clampf(_swing + _swing_speed * delta, -0.35, 0.35)
	_tilt = move_toward(_tilt, 1.0 if pouring else 0.0, delta * 3.5)
	body.rotation = Vector3(-1.05 * _tilt, 0.0, _swing if carried else 0.0)
	body.position = Vector3(0.0, 0.18 * _tilt, -0.1 * _tilt)
	if _handle:
		var rest := 1.05 * _tilt if carried else -1.42
		_handle.rotation.x = move_toward(_handle.rotation.x, rest, delta * 7.0)

func _physics_process(delta: float) -> void:
	tag.visible = not carried
	if carried or not is_inside_tree():
		return
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.35, 0), global_position + Vector3(0, -12, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		global_position.y = move_toward(global_position.y, hit["position"].y, delta * 4.0)
