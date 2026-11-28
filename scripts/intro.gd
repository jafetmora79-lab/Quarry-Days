extends Node
class_name Intro
## The new-game intro: the main character walks up the yard to the cabin, seen over his shoulder, with a caption; then the camera glides
## into his eyes and play begins in first person, right where he stopped. Any key or click skips it. Only on a new game (not on Continue).

const WALK_FROM := 13.0                  ## metres south of the player's start where he begins
const WALK_TIME := 7.0                   ## seconds to walk up to the start
const INTO_EYES := 1.4                   ## seconds for the camera to glide into his eyes at the end

var game: Node
var hero: Hero
var cam: Camera3D
var caption: Label
var title_box: Control
var layer: CanvasLayer
var t := 0.0
var start: Vector3                       ## the player's start: where he stops
var done := false


func setup(g: Node) -> void:
	game = g
	process_mode = Node.PROCESS_MODE_ALWAYS
	var p: FirstPerson = g.player
	start = p.global_position
	p.locked = true
	if p.body != null:
		p.body.visible = false
	g.hud.hidden_ui = true
	g.hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	hero = Hero.new()
	g.add_child(hero)
	hero.play("walk")
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.far = 4000.0
	g.add_child(cam)
	cam.current = true
	layer = CanvasLayer.new()
	layer.layer = 25
	add_child(layer)
	var box := VBoxContainer.new()                       ## the caption, centred near the top, clear of him
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	box.offset_top = 70
	box.add_theme_constant_override("separation", 4)
	layer.add_child(box)
	caption = UiStyle.title_label("The Harlan place", 44, UiStyle.CREAM)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(caption)
	var sub := UiStyle.text_label("Pinecrest Valley, the first morning of winter", 18, UiStyle.AMBER)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	box.modulate.a = 0.0
	caption = null
	title_box = box
	_pose(0.0)


## Where he is along the walk (0 at the bottom of the yard, 1 at the start), standing on the ground.
func _hero_at(k: float) -> Vector3:
	var p := start + Vector3(0, 0, WALK_FROM * (1.0 - k))
	p.y = float(game.call("ground_at", p.x, p.z))
	return p


func _pose(delta: float) -> void:
	var k := clampf(t / WALK_TIME, 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k) if k > 0.85 else k              ## eases to a stop at the end
	hero.global_position = _hero_at(e)
	hero.rotation.y = 0.0                                              ## facing north, up the yard to the cabin
	if k >= 1.0:
		hero.play("idle")
	# over his right shoulder, a little behind, drifting in closer as he walks; at the end, into his eyes
	var eyes := hero.global_position + Vector3(0, FirstPerson.EYE, 0)
	var over := hero.global_position + Vector3(1.6 - 0.6 * k, 2.1 - 0.2 * k, 3.6 - 1.2 * k)
	var look := hero.global_position + Vector3(-0.4, 1.4, -9.0)
	var g := clampf((t - WALK_TIME) / INTO_EYES, 0.0, 1.0)
	g = g * g * (3.0 - 2.0 * g)
	var at := over.lerp(eyes, g)
	var to := look.lerp(eyes + Vector3(0, 0, -10.0), g)
	cam.global_position = at
	cam.look_at(to, Vector3.UP)
	# the caption fades in after a moment and out before the end
	var c := clampf((t - 1.2) / 1.2, 0.0, 1.0) * clampf((WALK_TIME - 0.6 - t) / 1.0, 0.0, 1.0)
	title_box.modulate.a = c
	# as the camera reaches his eyes, his head (the camera now) goes, like the player's own body; his body stays below the view
	hero.set_headless(g > 0.05)


func _process(delta: float) -> void:
	if done:
		return
	t += delta
	_pose(delta)
	if t >= WALK_TIME + INTO_EYES:
		finish()


func _unhandled_input(event: InputEvent) -> void:
	if done:
		return
	if (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed):
		get_viewport().set_input_as_handled()
		finish()


## Hands over to the player, at the start, looking up the yard to the cabin.
func finish() -> void:
	if done:
		return
	done = true
	var p: FirstPerson = game.player
	p.global_position = start
	p.rotation.y = 0.0
	p.pitch = 0.0
	p.cam.rotation.x = 0.0
	p.cam.current = true
	p.locked = false
	if p.body != null:
		p.body.visible = true
	game.hud.hidden_ui = false
	game.hud.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	hero.queue_free()
	cam.queue_free()
	queue_free()
