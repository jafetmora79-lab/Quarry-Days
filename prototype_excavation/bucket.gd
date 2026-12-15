class_name Bucket
extends Node3D
## The portable bucket: stands on the ground (and settles when the ground under it is dug away) or rides in the player's hands.

const RADIUS := 0.27
const DEPTH := 0.42

var store: MaterialStore
var carried := false
var pile: Pile
var body: Node3D

func _init(s: MaterialStore) -> void:
	store = s
	body = Node3D.new()
	add_child(body)
	var tin := StandardMaterial3D.new()
	tin.albedo_color = Color(0.45, 0.58, 0.68)
	tin.metallic = 0.3
	tin.roughness = 0.45
	tin.cull_mode = BaseMaterial3D.CULL_DISABLED
	var wall := CylinderMesh.new()
	wall.top_radius = RADIUS
	wall.bottom_radius = RADIUS * 0.75
	wall.height = DEPTH
	wall.cap_top = false
	wall.radial_segments = 18
	_part(wall, tin, Vector3(0, DEPTH * 0.5, 0))
	var rim := TorusMesh.new()
	rim.inner_radius = RADIUS - 0.015
	rim.outer_radius = RADIUS + 0.02
	rim.rings = 18
	rim.ring_segments = 6
	_part(rim, tin, Vector3(0, DEPTH, 0))
	var handle := TorusMesh.new()
	handle.inner_radius = RADIUS - 0.012
	handle.outer_radius = RADIUS + 0.008
	handle.rings = 18
	handle.ring_segments = 5
	var h := _part(handle, tin, Vector3(0, DEPTH, -0.01))
	h.rotation.x = deg_to_rad(68.0)
	pile = Pile.new(RADIUS, 0.09)
	body.add_child(pile)

func _part(m: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	body.add_child(mi)
	return mi

## Where material flies to and from.
func mouth() -> Vector3:
	return body.global_position + body.global_basis.y * DEPTH

func refresh() -> void:
	var f := store.fraction()
	pile.show_mix(store)
	pile.position.y = 0.03 + f * (DEPTH - 0.06)
	var r := lerpf(0.76, 0.98, f)     # the bucket widens upwards
	pile.scale = Vector3(r, 1.0, r)

func _physics_process(delta: float) -> void:
	if carried or not is_inside_tree():
		return
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.35, 0), global_position + Vector3(0, -12, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		global_position.y = move_toward(global_position.y, hit["position"].y, delta * 4.0)
