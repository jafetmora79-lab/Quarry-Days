extends SceneTree
## Berry bushes: there are some in the forest and in town, E eats a handful (a little hunger back), the bush is bare until the berries regrow, and picked bushes survive a save.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	OS.set_environment("TIMBERLINE_FRESH", "1")
	var g: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	for i in 30: await process_frame
	var fails := 0
	var bushes: Array = g.berry_bushes
	var in_town := 0
	for b in bushes:
		if g.in_town(Vector2(b.global_position.x, b.global_position.z)):
			in_town += 1
	if bushes.size() < 20 or in_town < 1:
		fails += 1
		print("FAIL: too few berry bushes ", bushes.size(), " (in town ", in_town, ")")
	var b: Node = bushes[0]
	if not String(g.prompt_for(b)).begins_with("E: pick"):
		fails += 1
		print("FAIL: prompt ", g.prompt_for(b))
	g.s.hunger = 40.0
	var r: String = g.apply_interact(b)
	if r != "berries" or absf(g.s.hunger - (40.0 + g.BERRY_HUNGER)) > 0.01:
		fails += 1
		print("FAIL: picking gave ", r, " hunger ", g.s.hunger)
	if g.berries_on(b) or b.get_node("Full").visible or not b.get_node("Picked").visible:
		fails += 1
		print("FAIL: bush still shows berries after picking")
	if g.apply_interact(b) != "bare" or absf(g.s.hunger - (40.0 + g.BERRY_HUNGER)) > 0.01:
		fails += 1
		print("FAIL: a picked bush fed you again")
	var saved: Dictionary = g.berries_save()
	if not saved.has("0"):
		fails += 1
		print("FAIL: picked bush not in the save ", saved)
	g.s.minutes += g.BERRY_REGROW_DAYS * 1440.0 + 1.0
	g._check_berries()
	if not g.berries_on(b) or not b.get_node("Full").visible:
		fails += 1
		print("FAIL: berries did not grow back")
	print("RESULT: berries, %d failures" % fails)
	quit(1 if fails > 0 else 0)
