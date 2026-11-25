extends Node3D
class_name SnowThrower
## Shovelled snow with real physics: every stroke at a drift throws clumps of snow (small rigid bodies) in an arc over the verge. They fly, hit the ground, bounce and roll a
## little, then melt into a pile at the side of the road; where clumps keep landing the pile grows into a bank. The clumps collide with the ground only (not with you or each
## other), there are never more than a few dozen alive, and the piles are capped, so it stays cheap.

const GRAVITY := 9.8
const LIFETIME := 2.6                         ## seconds a clump lives after landing before it melts into the pile
const MAX_PILES := 70
const CELL := 2.3                             ## clumps landing within this distance feed the same pile
const MAX_AMOUNT := 46.0

var game
var piles: Dictionary = {}                    ## Vector2i -> {node, amount}
var order: Array = []
var chunk_mesh: SphereMesh
var chunk_mat: StandardMaterial3D
var pile_mesh: SphereMesh
var pile_mat: StandardMaterial3D
var chunks_alive := 0
var thrown_total := 0
var rng := RandomNumberGenerator.new()

func setup(g) -> void:
	game = g
	name = "SnowThrower"
	rng.seed = 808
	g.add_child(self)
	chunk_mesh = SphereMesh.new()
	chunk_mesh.radius = 0.12
	chunk_mesh.height = 0.24
	chunk_mesh.radial_segments = 6
	chunk_mesh.rings = 3
	chunk_mat = StandardMaterial3D.new()
	chunk_mat.albedo_color = Color(0.97, 0.98, 1.0)
	chunk_mat.roughness = 0.9
	pile_mesh = SphereMesh.new()
	pile_mesh.radius = 1.0
	pile_mesh.height = 2.0
	pile_mesh.radial_segments = 10
	pile_mesh.rings = 5
	pile_mat = StandardMaterial3D.new()
	pile_mat.albedo_color = Color(0.96, 0.98, 1.0)
	pile_mat.roughness = 0.9

func pile_count() -> int:
	return piles.size()

## Which way to throw from `pos` across a road running along `tangent` (both on the ground plane): to the downhill side, unless trees stand there.
func side_for(pos: Vector3, tangent: Vector2) -> Vector2:
	var n := Vector2(-tangent.y, tangent.x).normalized()
	var best := n
	var best_score := -1e9
	for s: float in [1.0, -1.0]:
		var q := Vector2(pos.x, pos.z) + n * s * 6.5
		var score: float = -game.ground_at(q.x, q.y)
		if game.tree_near(q, 1.8):
			score -= 100.0
		if game.road_distance(q) < 2.0:
			score -= 100.0
		if score > best_score:
			best_score = score
			best = n * s
	return best

## Throws `count` clumps from `from` (the shovel) so that they land about `reach` metres to `side` of `anchor` (a point on the drift).
func throw(from: Vector3, anchor: Vector3, side: Vector2, count: int, reach: float = 6.0) -> void:
	for i in count:
		if chunks_alive >= 70:
			return
		var spread := Vector2(-side.y, side.x) * rng.randf_range(-1.6, 1.6)
		var tgt2 := Vector2(anchor.x, anchor.z) + side * (reach + rng.randf_range(-0.6, 1.0)) + spread
		var target := Vector3(tgt2.x, game.ground_at(tgt2.x, tgt2.y) + 0.15, tgt2.y)
		var t := rng.randf_range(0.7, 1.0)
		var d := target - from
		var v := Vector3(d.x / t, (d.y + 0.5 * GRAVITY * t * t) / t, d.z / t)
		_spawn(from + Vector3(rng.randf_range(-0.15, 0.15), rng.randf_range(0.0, 0.2), rng.randf_range(-0.15, 0.15)), v)

## Throws `count` clumps from the shovel to land around `target` (wherever the player aimed): the flight time grows with the distance, so a long throw is a high lob.
func throw_at(from: Vector3, target: Vector3, count: int, scatter: float = 0.9) -> void:
	var dist := Vector2(target.x - from.x, target.z - from.z).length()
	for i in count:
		if chunks_alive >= 70:
			return
		var off := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * scatter * (0.4 + dist * 0.05)
		var tgt := Vector3(target.x + off.x, game.ground_at(target.x + off.x, target.z + off.y) + 0.15, target.z + off.y)
		var t := clampf(dist / 11.0, 0.45, 1.15) * rng.randf_range(0.9, 1.1)
		var d := tgt - from
		var v := Vector3(d.x / t, (d.y + 0.5 * GRAVITY * t * t) / t, d.z / t)
		_spawn(from + Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.0, 0.15), rng.randf_range(-0.12, 0.12)), v)

func _spawn(pos: Vector3, vel: Vector3) -> void:
	var rb := RigidBody3D.new()
	rb.collision_layer = 4
	rb.collision_mask = 1                      ## the ground (and its trees and buildings), nothing else
	rb.mass = 0.3
	rb.linear_damp = 0.05
	rb.angular_damp = 1.5
	var pm := PhysicsMaterial.new()
	pm.friction = 1.0
	pm.bounce = 0.12
	rb.physics_material_override = pm
	rb.contact_monitor = true
	rb.max_contacts_reported = 2
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.12
	cs.shape = sh
	rb.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = chunk_mesh
	mi.material_override = chunk_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rb.add_child(mi)
	var sc := rng.randf_range(0.7, 1.6)
	mi.scale = Vector3.ONE * sc
	cs.scale = Vector3.ONE * sc
	add_child(rb)
	rb.global_position = pos
	rb.linear_velocity = vel
	rb.angular_velocity = Vector3(rng.randf_range(-5, 5), rng.randf_range(-5, 5), rng.randf_range(-5, 5))
	chunks_alive += 1
	thrown_total += 1
	var landed := [false]
	rb.body_entered.connect(func(_b: Node) -> void:
		if landed[0]:
			return
		landed[0] = true
		_melt_later(rb, sc))
	# a clump that never lands (thrown off the map) is removed anyway
	get_tree().create_timer(6.0).timeout.connect(func() -> void:
		if is_instance_valid(rb):
			_finish(rb, sc))

func _melt_later(rb: RigidBody3D, sc: float) -> void:
	get_tree().create_timer(rng.randf_range(0.4, LIFETIME)).timeout.connect(func() -> void:
		if is_instance_valid(rb):
			_finish(rb, sc))

## The clump has settled: it melts into the pile at that spot.
func _finish(rb: RigidBody3D, sc: float) -> void:
	if not is_instance_valid(rb) or rb.is_queued_for_deletion():
		return
	var p := rb.global_position
	chunks_alive = maxi(0, chunks_alive - 1)
	rb.queue_free()
	_feed_pile(p, sc)

func _feed_pile(p: Vector3, amount: float) -> void:
	if game.road_distance(Vector2(p.x, p.z)) < 2.2:
		return                                  ## snow landing on the road just melts into it; the banks build up beside it
	var key := Vector2i(int(roundf(p.x / CELL)), int(roundf(p.z / CELL)))
	var entry: Dictionary
	if piles.has(key):
		entry = piles[key]
	else:
		var mi := MeshInstance3D.new()
		mi.mesh = pile_mesh
		mi.material_override = pile_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		mi.global_position = Vector3(key.x * CELL, game.ground_at(key.x * CELL, key.y * CELL), key.y * CELL)
		entry = {"node": mi, "amount": 0.0}
		piles[key] = entry
		order.append(key)
		if order.size() > MAX_PILES:
			var old: Vector2i = order.pop_front()
			if piles.has(old):
				(piles[old]["node"] as Node).queue_free()
				piles.erase(old)
	entry["amount"] = minf(MAX_AMOUNT, float(entry["amount"]) + amount * 1.6)
	var a: float = entry["amount"]
	var r := 0.35 + 0.28 * sqrt(a)
	var h := 0.12 + 0.12 * sqrt(a)
	var node: MeshInstance3D = entry["node"]
	node.scale = Vector3(r, h, r)
	node.global_position.y = game.ground_at(node.global_position.x, node.global_position.z) - h * 0.35
