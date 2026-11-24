extends StaticBody3D
class_name ChoppableTree
## The collider of one pine near the player. The pine itself is an instance of the forest MultiMesh; this only takes the axe hits
## and tells the game when to shake or fell it (the game owns the visuals).

signal hit(tree: ChoppableTree, from: Vector3)
signal felled(tree: ChoppableTree, from: Vector3)

var index: int = -1
var health: float = 100.0
var dead: bool = false

func setup(i: int, size: float) -> void:
	index = i
	health = 110.0 * size
	add_to_group("tree")
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.4 * size
	shape.height = 12.0 * size
	cs.shape = shape
	cs.position.y = 6.0 * size
	add_child(cs)

## An axe hit. Returns true when this blow felled the tree.
func chop(damage: float, from: Vector3) -> bool:
	if dead:
		return false
	health -= damage
	if health > 0.0:
		hit.emit(self, from)
		return false
	dead = true
	for c in get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = true
	felled.emit(self, from)
	return true
