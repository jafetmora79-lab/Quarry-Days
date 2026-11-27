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
		## the same pixel snow as the ground (note 30), laid in world space so its pixels line up with the snow round it
		var white := StandardMaterial3D.new()
		white.albedo_color = Color(0.62, 0.63, 0.66)
		white.roughness = 1.0
		white.metallic_specular = 0.0
		var snow_tex := load("res://assets/textures/T_snow_pixel.png") as Texture2D
		if snow_tex != null:
			white.albedo_texture = snow_tex
			white.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			white.uv1_triplanar = true
			white.uv1_world_triplanar = true
			white.uv1_scale = Vector3(0.09, 0.09, 0.09)
		## lumpy heaps with low skirts that run out onto the road, so the drift grows out of the snow instead of sitting on it
		for spec in [[Vector3(0, 0.1, 0), Vector3(4.6, 1.6, 2.0)], [Vector3(-2.7, 0.0, 0.4), Vector3(2.0, 1.0, 1.5)], [Vector3(2.9, 0.0, -0.3), Vector3(1.8, 1.1, 1.4)], [Vector3(0.8, 0.0, 0.9), Vector3(2.2, 0.9, 1.2)],
				[Vector3(0, -0.05, 0), Vector3(6.2, 0.45, 3.0)], [Vector3(-4.4, -0.05, 0.2), Vector3(2.4, 0.35, 2.0)], [Vector3(4.5, -0.05, -0.2), Vector3(2.4, 0.38, 2.0)],
				[Vector3(-1.4, 0.6, -0.5), Vector3(1.6, 0.9, 1.1)], [Vector3(1.8, 0.5, 0.4), Vector3(1.4, 0.8, 1.0)]]:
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

## A shovelful of snow thrown up off the drift: chunks and powder that arc out and fall.
func _spray() -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 26
	p.lifetime = 1.1
	p.explosiveness = 0.9
	p.position = Vector3(randf_range(-2.0, 2.0), 0.9 * vis.scale.y + 0.3, randf_range(-0.6, 0.6))
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.5
	p.direction = Vector3(randf_range(-0.5, 0.5), 1.0, randf_range(0.4, 1.0))
	p.spread = 40.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.22
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.88, 0.9, 0.94)
	m.roughness = 1.0
	bm.material = m
	p.mesh = bm
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.6).timeout.connect(p.queue_free)

## One shovel stroke or axe blow. Returns true when this cleared it.
func hit(dmg: float) -> bool:
	hp -= dmg
	if kind == "drift":
		vis.scale = Vector3(1.0, maxf(0.15, hp / max_hp), 1.0)
		_spray()
	else:
		var tw := create_tween()
		tw.tween_property(vis, "rotation_degrees:y", 1.2, 0.05)
		tw.tween_property(vis, "rotation_degrees:y", 0.0, 0.12)
	if hp <= 0.0:
		cleared.emit(self)
		return true
	return false
