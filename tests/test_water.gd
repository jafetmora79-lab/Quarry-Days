extends SceneTree
## Batch 4 notes: the river and lake have real depth, nobody swims, the south road ends in a tunnel that turns the player back, no trees stand in the water,
## yard gates open on the door side.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	OS.set_environment("TIMBERLINE_FRESH", "1")
	var g: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	for i in 30: await process_frame
	var fails := 0
	# depth: the river bed under the town is well below the water, the bank above it, and the lake is deeper still in the middle
	var bed: float = g.ground_at(60.0, 505.0)
	var bank: float = g.ground_at(60.0, 514.0)
	if not (bed < Waterways.TOWN_LEVEL - 1.2 and bank > Waterways.TOWN_LEVEL):
		fails += 1
		print("FAIL: river is not a channel (bed %.2f, bank %.2f)" % [bed, bank])
	if g.ground_at(Waterways.LAKE.x, Waterways.LAKE.y) > Waterways.TOWN_LEVEL - 2.0:
		fails += 1
		print("FAIL: the lake is shallow (%.2f)" % g.ground_at(Waterways.LAKE.x, Waterways.LAKE.y))
	# the river runs from the waterfall down to the lake, never uphill
	var prev := INF
	var s := 0.0
	while s < Waterways.river_length():
		var lv := Waterways.river_level(s)
		if lv > prev + 0.001:
			fails += 1
			print("FAIL: the river runs uphill at %.0f m" % s)
			break
		prev = lv
		s += 10.0
	if g.get_node_or_null("Waterways/Waterfall") == null or g.get_node_or_null("Waterways/River") == null or g.get_node_or_null("Waterways/Lake") == null:
		fails += 1
		print("FAIL: missing water meshes")
	# followable: there is water all the way from the tarn down the stream, over the falls (stream end at the cliff, river start at its foot) and down to the lake
	var gaps := 0
	var w := 0.0
	while w <= Waterways.stream_length():
		if is_nan(Waterways.water_level(Waterways.stream_point(w))):
			gaps += 1
		w += 3.0
	w = 0.0
	while w <= Waterways.river_length():
		if is_nan(Waterways.water_level(Waterways._point_at(w))):
			gaps += 1
		w += 3.0
	var drop := Waterways.STREAM[Waterways.STREAM.size() - 1].distance_to(Waterways.RIVER[0])
	if gaps > 0 or drop > 20.0 or g.get_node_or_null("Waterways/Stream") == null or g.get_node_or_null("Waterways/Cascade") == null or g.get_node_or_null("Waterways/Bridge") == null:
		fails += 1
		print("FAIL: the water cannot be followed (%d dry points, falls %.1f m wide)" % [gaps, drop])
	# no swimming: walk the player into the river and it is put back on the bank
	var dry := Vector3(60.0, g.ground_at(60.0, 516.0) + 0.05, 516.0)
	g.player.global_position = dry
	for i in 3: await physics_frame
	g.player.global_position = Vector3(60.0, bed + 0.05, 505.0)
	for i in 3: await physics_frame
	if g.player.global_position.distance_to(dry) > 1.0:
		fails += 1
		print("FAIL: the player stayed in the river at ", g.player.global_position)
	# the bridge deck is dry
	g.player.global_position = Vector3(30.0, 0.5, 505.0)
	for i in 3: await physics_frame
	if absf(g.player.global_position.z - 505.0) > 1.5:
		fails += 1
		print("FAIL: the bridge counts as water ", g.player.global_position)
	# the tunnel: the road reaches the portal, and walking into it puts you back with the line of text
	if g.road_distance(Vector2(Waterways.TUNNEL_X, Waterways.PORTAL_Z - 1.0)) > 1.0:
		fails += 1
		print("FAIL: the south road does not reach the tunnel")
	var outside := Vector3(Waterways.TUNNEL_X, g.ground_at(Waterways.TUNNEL_X, 536.0) + 0.05, 536.0)
	g.player.global_position = outside
	for i in 3: await physics_frame
	g.water_cd = 0.0
	g.player.global_position = Vector3(Waterways.TUNNEL_X, Waterways.TUNNEL_FLOOR + 0.05, Waterways.PORTAL_Z - 1.0)
	for i in 3: await physics_frame
	if g.player.global_position.z > 540.0 or String(g.hud.toast).find("next town") < 0:
		fails += 1
		print("FAIL: the tunnel did not turn the player back (", g.player.global_position, ") msg: ", g.hud.toast)
	# no trees in the water
	var wet_trees := 0
	for i in g.tree_pos.size():
		var t: Vector3 = g.tree_pos[i]
		if Waterways.water_distance(Vector2(t.x, t.z)) < 0.0 or Waterways.near_tunnel(Vector2(t.x, t.z), 0.0):
			wet_trees += 1
	if wet_trees > 0:
		fails += 1
		print("FAIL: %d trees stand in the water or the tunnel" % wet_trees)
	print("RESULT: water, %d failures" % fails)
	quit(1 if fails > 0 else 0)
