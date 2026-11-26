extends SceneTree
## F2 review mode: toggles, and writes a note with its context to a scratch file.
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	OS.set_environment("TIMBERLINE_FRESH", "1")
	var g: Node3D = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(g)
	for i in 30: await process_frame
	var r: TimberlineReviewMode = g.get_node("ReviewMode")
	r.notes_path = "user://tl_notes_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(r.notes_path))
	r.notes.clear()          ## review mode already loaded the player's real notes on _ready; the test must start from an empty list so its first note is id 1
	r.shot_dir = "user://review_test"
	r.capture_screenshots = false
	var fails := 0
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.physical_keycode = KEY_F2
	r._input(ev)
	if not r.active:
		fails += 1
		print("FAIL: F2 did not switch review mode on")
	var note := r.add_note("asset", "test note", {"target": r.point_at()})
	if int(note.get("id", 0)) != 1 or not note.has("context") or not note.has("target"):
		fails += 1
		print("FAIL: note missing parts ", note.keys())
	r._input(ev)
	if r.active:
		fails += 1
		print("FAIL: F2 did not switch it off")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://tl_notes_test.json"))
	print("RESULT: review mode test, %d failures" % fails)
	quit(fails)
