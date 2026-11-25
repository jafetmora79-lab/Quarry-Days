extends Control
class_name PauseMenu
## Esc: resume, save, start over, or quit. The game is paused while it is open.

signal closed

var game: Node
var msg_label: Label
var new_btn: Button
var confirm_new: bool = false
var music_btn: Button
var sound_btn: Button

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(380, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.09, 0.08, 0.96)
	sb.border_color = Color(0.75, 0.6, 0.35)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	var title := Label.new()
	title.text = "PAUSED"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(0.98, 0.88, 0.6))
	vb.add_child(title)
	msg_label = Label.new()
	msg_label.add_theme_font_size_override("font_size", 15)
	msg_label.add_theme_color_override("font_color", Color(0.7, 0.95, 0.6))
	vb.add_child(msg_label)
	vb.add_child(_button("Resume", close_menu))
	vb.add_child(_button("Save game", _save))
	music_btn = _button("Music: on", _toggle_music)
	vb.add_child(music_btn)
	sound_btn = _button("Sound: on", _toggle_sound)
	vb.add_child(sound_btn)
	new_btn = _button("New game", _new)
	vb.add_child(new_btn)
	vb.add_child(_button("Save and quit", _quit))

func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 18)
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(cb)
	return b

func open_menu(g: Node) -> void:
	game = g
	confirm_new = false
	new_btn.text = "New game"
	msg_label.text = ""
	visible = true

func close_menu() -> void:
	if not visible:
		return
	visible = false
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_menu()
		get_viewport().set_input_as_handled()

func _save() -> void:
	msg_label.text = "Game saved." if game.save_game() else "Could not save."

func _new() -> void:
	if not confirm_new:
		confirm_new = true
		new_btn.text = "Really start over? Click again"
		return
	game.new_game()

func _quit() -> void:
	game.save_game()
	game.get_tree().quit()

func _toggle_music() -> void:
	if game != null and game.audio != null:
		music_btn.text = "Music: on" if game.audio.toggle_music() else "Music: off"

func _toggle_sound() -> void:
	if game != null and game.audio != null:
		sound_btn.text = "Sound: on" if game.audio.toggle_sound() else "Sound: off"
