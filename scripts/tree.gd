extends StaticBody3D
class_name ChoppableTree
## A pine you can fell. Takes a few axe hits, falls over, and leaves logs.

signal felled(tree: ChoppableTree, logs: int)

var health: float = 100.0
var size: float = 1.0
var logs: int = 2
var dead: bool = false

func setup(s: float) -> void:
	size = s
	logs = 2 if s < 1.2 else 3
	add_to_group("tree")
	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.18 * s
	tm.bottom_radius = 0.26 * s
	tm.height = 3.0 * s
	trunk.mesh = tm
	trunk.position.y = 1.5 * s
	trunk.material_override = _mat(Color(0.33, 0.22, 0.14))
	add_child(trunk)
	for i in 3:
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = (1.5 - 0.35 * i) * s
		cm.height = 2.0 * s
		cone.mesh = cm
		cone.position.y = (2.6 + i * 1.1) * s
		cone.material_override = _mat(Color(0.12, 0.3, 0.17).lerp(Color(0.85, 0.9, 0.95), 0.35 - 0.08 * i))
		add_child(cone)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.3 * s
	shape.height = 3.0 * s
	cs.shape = shape
	cs.position.y = 1.5 * s
	add_child(cs)

func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	return m

## An axe hit. Returns true when this blow felled the tree.
func chop(damage: float, from: Vector3) -> bool:
	if dead:
		return false
	health -= damage
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3(1.03, 0.97, 1.03), 0.05)
	tw.tween_property(self, "scale", Vector3.ONE, 0.1)
	if health > 0.0:
		return false
	dead = true
	var away := (global_position - from)
	away.y = 0.0
	away = away.normalized()
	var axis := Vector3.UP.cross(away).normalized()
	var base := transform.basis
	var fall := create_tween()
	## tips over from the base like a real tree: slow start, a thump at the end, a small bounce, then it lies there a moment
	fall.tween_method(func(a: float) -> void: transform.basis = Basis(axis, a) * base, 0.0, PI * 0.5 - 0.08, 1.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	fall.tween_method(func(a: float) -> void: transform.basis = Basis(axis, a) * base, PI * 0.5 - 0.08, PI * 0.5 - 0.14, 0.12)
	fall.tween_method(func(a: float) -> void: transform.basis = Basis(axis, a) * base, PI * 0.5 - 0.14, PI * 0.5 - 0.08, 0.12)
	fall.tween_interval(0.9)
	fall.tween_callback(func() -> void:
		felled.emit(self, logs)
		queue_free())
	for c in get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = true
	return true
