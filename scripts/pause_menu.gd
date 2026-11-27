extends Control
class_name PauseMenu
## Esc: the game freezes behind a soft blur and a panel slides in from the left with where you stand (day, time, money, what you carry) and
## Resume, Save, Settings, Controls, Main menu and Quit. Settings and Controls open in the same place; Esc steps back out of them, then closes.

signal closed

var game: Node
var msg_label: Label
var summary: Label
var main_col: Control
var side: Control
var sub: Control = null
var _t := 0.0

func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiStyle.menu_theme()
	# the frozen game behind, blurred and darkened
	var blur := ColorRect.new()
	blur.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, 2.5).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(l), c, 0.55) * 0.55;
	float edge = smoothstep(0.0, 0.55, SCREEN_UV.x);
	COLOR = vec4(mix(c * 0.45, c, edge), 1.0);
}"""
	bm.shader = sh
	if not OS.has_feature("web"):
		blur.material = bm                      ## WebGL on Godot 4.3 cannot build the mipmapped screen copy the blur reads: plain dimming there
	else:
		blur.color = Color(0.02, 0.025, 0.04, 0.6)
	blur.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(blur)
	# the side panel
	side = PanelContainer.new()
	side.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	side.offset_right = 420.0
	side.custom_minimum_size = Vector2(420, 0)
	var sb := UiStyle.panel_box(Color(0.05, 0.055, 0.07, 0.86), 0, Color(0, 0, 0, 0), 48.0)
	sb.border_color = Color(UiStyle.AMBER, 0.25)
	sb.border_width_right = 1
	sb.shadow_size = 24
	side.add_theme_stylebox_override("panel", sb)
	add_child(side)
	main_col = VBoxContainer.new()
	main_col.add_theme_constant_override("separation", 10)
	main_col.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_child(main_col)
	main_col.add_child(UiStyle.title_label("Paused", 46))
	summary = UiStyle.text_label("", 16, UiStyle.MUTED)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.custom_minimum_size = Vector2(324, 0)           ## a known width, or the wrapping label asks for a panel thousands of pixels tall
	main_col.add_child(summary)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	main_col.add_child(gap)
	main_col.add_child(_button("Resume", close_menu))
	main_col.add_child(_button("Save game", _save))
	main_col.add_child(_button("Settings", _open_settings))
	main_col.add_child(_button("Controls", _open_controls))
	main_col.add_child(_button("Main menu", _main_menu))
	main_col.add_child(_button("Save and quit to desktop", _quit))
	msg_label = UiStyle.text_label("", 15, UiStyle.MONEY)
	main_col.add_child(msg_label)

func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 20)
	b.custom_minimum_size = Vector2(0, 46)
	b.pressed.connect(cb)
	b.mouse_entered.connect(func() -> void:
		if game != null and game.get("audio") != null and game.audio.has_method("click"):
			game.audio.click())
	return b

func open_menu(g: Node) -> void:
	game = g
	msg_label.text = ""
	_close_sub()
	var s: Survival = g.s
	summary.text = "Day %d, %s   ·   %s\n$%d   ·   %d / %d logs   ·   %d firewood\nFurnace: %s" % [s.day() + 1, s.clock_text(), String(g.hud.weather_text),
		int(g.econ.money), int(g.hud.logs), int(g.hud.log_cap), int(g.hud.firewood), ("%dh %02dm" % [int(s.fuel / 60.0), int(s.fuel) % 60]) if s.furnace_burning() else "out"]
	visible = true
	_t = 0.0
	side.position.x = -60.0
	modulate.a = 0.0

func _process(delta: float) -> void:
	if not visible:
		return
	_t = minf(1.0, _t + delta * 5.0)
	var e := 1.0 - pow(1.0 - _t, 3.0)
	side.position.x = lerpf(-60.0, 0.0, e)
	modulate.a = e

func close_menu() -> void:
	if not visible:
		return
	_close_sub()
	visible = false
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		if sub != null:
			_close_sub()
		else:
			close_menu()
		get_viewport().set_input_as_handled()

func _open_sub(panel: Control) -> void:
	_close_sub()
	main_col.visible = false
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(panel)
	add_child(center)
	sub = center

func _close_sub() -> void:
	if sub != null:
		sub.queue_free()
		sub = null
	if main_col != null:
		main_col.visible = true

func _open_settings() -> void:
	_open_sub(MenuPanels.settings_panel(game, _close_sub))

func _open_controls() -> void:
	_open_sub(MenuPanels.controls_panel(_close_sub))

func _save() -> void:
	msg_label.text = "Game saved." if game.save_game() else "Could not save."

func _main_menu() -> void:
	game.save_game()
	game.get_tree().paused = false
	game.get_tree().reload_current_scene()            ## the scene opens on the main menu, with Continue

func _quit() -> void:
	game.save_game()
	game.get_tree().quit()
