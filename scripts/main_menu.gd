extends Control
class_name MainMenu
## The title screen. The world is built and waiting behind it (frozen), seen from a camera that drifts slowly round the cabin, with snow falling over
## the screen. Continue (when there is a saved game), New game (asks first if it would replace a save), Settings, Controls and Quit.
## The main character stands in the yard looking down the valley, seen from just behind his shoulder.
## Starting play hands the view back to the player's eyes and unfreezes the world.

static var skip_next := false            ## set before reloading the scene for a new game: start straight in, no title screen

var game: Node
var cam: Camera3D
var buttons: VBoxContainer
var sub: Control = null
var confirm: Control = null
var flakes: Array = []
var _t := 0.0
var _fade := 0.0
var _starting := false
var title: Label
var tagline: Label
var hero: Hero = null

const HERO_AT := Vector2(1.5, 20.0)        ## where he stands (x, z from the cabin), in the yard south of it

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiStyle.menu_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	# readability: dark on the left fading out to the right, and a soft vignette
	var shade := TextureRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var gt := GradientTexture2D.new()
	var gg := Gradient.new()
	gg.set_color(0, Color(0.02, 0.025, 0.04, 0.88))
	gg.set_color(1, Color(0.02, 0.025, 0.04, 0.0))
	gg.add_point(0.42, Color(0.02, 0.025, 0.04, 0.55))
	gt.gradient = gg
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(1, 0)
	gt.width = 256
	gt.height = 4
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	col.offset_left = 90
	col.offset_right = 560
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	title = UiStyle.title_label("TIMBERLINE", 84, UiStyle.CREAM)
	title.add_theme_constant_override("shadow_offset_y", 4)
	col.add_child(title)
	tagline = UiStyle.text_label("A winter on the mountain above Pinecrest", 20, UiStyle.AMBER)
	col.add_child(tagline)
	var rule := ColorRect.new()
	rule.color = Color(UiStyle.AMBER, 0.45)
	rule.custom_minimum_size = Vector2(320, 2)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(rule)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 30)
	col.add_child(gap)
	buttons = VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.custom_minimum_size = Vector2(340, 0)
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(buttons)
	var has_save: bool = game != null and FileAccess.file_exists(game.save_path) and not game.fresh
	if has_save:
		var day: int = int(game.s.day()) + 1
		buttons.add_child(_button("Continue", _continue, "Day %d, %s" % [day, game.s.clock_text()]))
	buttons.add_child(_button("New game", _new_game.bind(has_save)))
	buttons.add_child(_button("Settings", _open_settings))
	buttons.add_child(_button("Controls", _open_controls))
	buttons.add_child(_button("Quit", func() -> void: get_tree().quit()))
	var foot := UiStyle.text_label("Pinecrest Valley  ·  Godot 4.3  ·  F9 warm filter", 13, Color(1, 1, 1, 0.35))
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.position = Vector2(90, -44)
	foot.anchor_top = 1.0
	foot.anchor_bottom = 1.0
	foot.offset_top = -44
	add_child(foot)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 140:
		flakes.append(Vector4(rng.randf(), rng.randf(), rng.randf_range(0.6, 2.4), rng.randf_range(0.02, 0.08)))
	if buttons.get_child_count() > 0:
		(buttons.get_child(0) as Control).call_deferred("grab_focus")

func _button(text: String, cb: Callable, note: String = "") -> Button:
	var b := Button.new()
	b.text = text if note == "" else "%s      %s" % [text, note]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 22)
	b.custom_minimum_size = Vector2(0, 50)
	b.pressed.connect(cb)
	return b

## Freezes the world behind the menu and takes over the view.
func show_over(g: Node) -> void:
	game = g
	cam = Camera3D.new()
	cam.name = "MenuCamera"
	cam.fov = 60.0
	cam.far = 4000.0
	g.add_child(cam)
	cam.current = true
	if Hero.exists():
		hero = Hero.new()
		g.add_child(hero)
		hero.global_position = Vector3(HERO_AT.x, float(g.call("ground_at", HERO_AT.x, HERO_AT.y)), HERO_AT.y)
		hero.rotation.y = PI                       ## facing south, down the valley
		hero.play("idle")
	_place_camera()
	g.get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _place_camera() -> void:
	if cam == null or game == null:
		return
	if hero != null:
		# low, just behind his right shoulder (facing south, the camera's right is -x): him on the right of the picture (the menu is on the left), the valley and the peaks beyond
		var h := hero.global_position
		var sway := sin(_t * 0.08)
		cam.global_position = h + Vector3(1.9 + sway * 0.25, 2.05 + sin(_t * 0.05) * 0.05, -3.4)
		cam.look_at(h + Vector3(5.0 + sway * 1.5, -6.0, 60.0), Vector3.UP)
		return
	# high over the yard, south of the cabin (clear of the forest round it), drifting slowly side to side: the cabin below, the big mountain behind it
	var base := Vector3(0.0, float(game.cabin_y), 0.0)
	var sway := sin(_t * 0.06)
	var pos := base + Vector3(sway * 6.0, 13.0 + sin(_t * 0.045) * 1.0, 26.0)
	cam.global_position = pos
	cam.look_at(base + Vector3(sway * 18.0 + 10.0, -22.0, 190.0), Vector3.UP)          ## south, down the valley: the yard, the road, Pinecrest and the peaks beyond

func _process(delta: float) -> void:
	_t += delta
	_place_camera()
	if _starting:
		_fade = minf(1.0, _fade + delta * 2.5)
		modulate.a = 1.0 - _fade
		if _fade >= 1.0:
			_finish_start()
	else:
		modulate.a = minf(1.0, modulate.a + delta * 1.5)
	queue_redraw()

func _draw() -> void:
	var size := get_viewport_rect().size
	for f: Vector4 in flakes:
		var y := fposmod(f.y + _t * f.w, 1.0)
		var x := fposmod(f.x + sin(_t * 0.6 + f.y * 20.0) * 0.01, 1.0)
		draw_circle(Vector2(x * size.x, y * size.y), f.z, Color(1, 1, 1, 0.35 + 0.25 * (f.z / 2.4)))

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if confirm != null:
			_close_confirm()
		elif sub != null:
			_close_sub()
		get_viewport().set_input_as_handled()

func _continue() -> void:
	_starting = true
	_fade = 0.0

## Hands the view back to the player and unfreezes the world.
func _finish_start() -> void:
	if game == null:
		return
	game.call("start_play")
	if cam != null:
		cam.queue_free()
	if hero != null:
		hero.queue_free()
	queue_free()

func _new_game(has_save: bool) -> void:
	if not has_save:
		_continue()
		return
	if confirm != null:
		return
	var parts := MenuPanels.card("Start a new winter?", 460.0, _close_confirm)
	var body: VBoxContainer = parts[1]
	var msg := UiStyle.text_label("Your saved game will be lost: the cabin, the money and everything you have built.", 17, UiStyle.CREAM)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(msg)
	var go := Button.new()
	go.text = "Start over"
	go.custom_minimum_size = Vector2(0, 44)
	go.pressed.connect(func() -> void:
		game.delete_save()
		MainMenu.skip_next = true
		get_tree().paused = false
		get_tree().reload_current_scene())
	body.add_child(go)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(parts[0])
	add_child(center)
	confirm = center
	buttons.visible = false

func _close_confirm() -> void:
	if confirm != null:
		confirm.queue_free()
		confirm = null
	buttons.visible = sub == null

func _open_settings() -> void:
	_open_sub(MenuPanels.settings_panel(game, _close_sub))

func _open_controls() -> void:
	_open_sub(MenuPanels.controls_panel(_close_sub))

func _open_sub(panel: Control) -> void:
	_close_sub()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(panel)
	add_child(center)
	sub = center
	buttons.visible = false
	title.visible = false
	tagline.visible = false

func _close_sub() -> void:
	if sub != null:
		sub.queue_free()
		sub = null
	buttons.visible = confirm == null
	title.visible = true
	tagline.visible = true
