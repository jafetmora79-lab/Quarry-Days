extends StaticBody3D
class_name RoadBlock
## Something the overnight storm left on the road: a snow drift (dig it out with a shovel) or a fallen pine (chop it up). The truck cannot
## pass until it is gone. Both stop a walker as well as the truck.

signal cleared(block: RoadBlock)

var id: String = ""
var kind: String = "drift"
var hp: float = 100.0
var max_hp: float = 100.0
var vis: Node3D

func setup(block_id: String, k: String, tree_mesh: Mesh, tree_mat: Material) -> void:
	id = block_id
	kind = k
	add_to_group("blockage")
	vis = Node3D.new()
	add_child(vis)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	if kind == "drift":
		hp = 100.0
		max_hp = 100.0
		collision_layer = 3                     ## the truck and the walker both stop (shovel it out, or walk round)
		collision_mask = 0
		sh.size = Vector3(8.0, 1.5, 3.0)
		cs.position = Vector3(0, 0.75, 0)
		var white := StandardMaterial3D.new()
		white.albedo_color = Color(0.6, 0.62, 0.66)
		white.roughness = 0.85
		for spec in [[Vector3(0, 0.1, 0), Vector3(4.6, 1.6, 2.0)], [Vector3(-2.7, 0.0, 0.4), Vector3(2.0, 1.0, 1.5)], [Vector3(2.9, 0.0, -0.3), Vector3(1.8, 1.1, 1.4)], [Vector3(0.8, 0.0, 0.9), Vector3(2.2, 0.9, 1.2)]]:
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 1.0
			sm.height = 2.0
			sm.radial_segments = 12
			sm.rings = 6
			mi.mesh = sm
			mi.material_override = white
			mi.position = spec[0]
			mi.scale = spec[1]
			vis.add_child(mi)
	else:
		hp = 150.0
		max_hp = 150.0
		collision_layer = 3                     ## blocks the truck and the player
		collision_mask = 0
		sh.size = Vector3(12.5, 2.4, 3.4)
		cs.position = Vector3(0.5, 1.2, 0)
		var tree := MeshInstance3D.new()
		tree.mesh = tree_mesh
		tree.material_override = tree_mat
		tree.rotation_degrees.z = -90.0
		tree.position = Vector3(-5.5, 0.5, 0)
		tree.scale = Vector3(0.85, 0.85, 0.85)
		vis.add_child(tree)
	cs.shape = sh
	add_child(cs)

## One shovel stroke or axe blow. Returns true when this cleared it.
func hit(dmg: float) -> bool:
	hp -= dmg
	if kind == "drift":
		vis.scale = Vector3(1.0, maxf(0.15, hp / max_hp), 1.0)
	else:
		var tw := create_tween()
		tw.tween_property(vis, "rotation_degrees:y", 1.2, 0.05)
		tw.tween_property(vis, "rotation_degrees:y", 0.0, 0.12)
	if hp <= 0.0:
		cleared.emit(self)
		return true
	return false
