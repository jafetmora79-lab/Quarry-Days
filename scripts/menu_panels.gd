extends RefCounted
class_name MenuPanels
## The pieces both menus share: the Settings panel (volumes, mouse, field of view, fullscreen, warm filter, compass; every change applies at once and is
## saved) and the Controls panel (every key the game uses).

const CONTROLS := [
	["W A S D", "Walk"], ["Shift", "Sprint (uses stamina)"], ["Space", "Jump"], ["Mouse", "Look around"],
	["Left click", "Swing the axe, dig, throw snow"], ["E", "Use, pick up, talk, open shops, get in and out of the truck"],
	["R", "Pour a jerry can into the truck, or turn what you carry"], ["F", "Light a signal flare"], ["G", "Bear spray"],
	["M", "Move furniture"], ["H", "Truck horn"], ["F9", "Warm colour filter on or off"], ["F2", "Review notes"], ["Esc", "Pause menu"],
]

## A titled card with a back button at the bottom; `body` is where the rows go.
static func card(title: String, width: float, on_back: Callable) -> Array:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(width, 0)
	panel.add_theme_stylebox_override("panel", UiStyle.panel_box(UiStyle.PANEL_SOLID, 12, UiStyle.EDGE, 26.0))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	vb.add_child(UiStyle.title_label(title, 30))
	var rule := ColorRect.new()
	rule.color = Color(UiStyle.AMBER, 0.35)
	rule.custom_minimum_size = Vector2(0, 1)
	vb.add_child(rule)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	vb.add_child(body)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(0, 42)
	back.pressed.connect(on_back)
	vb.add_child(back)
	return [panel, body]

static func settings_panel(game: Node, on_back: Callable) -> Control:
	var parts := card("Settings", 520.0, on_back)
	var body: VBoxContainer = parts[1]
	var apply := func() -> void:
		Settings.apply(game)
		Settings.save_settings()
	body.add_child(_section("SOUND"))
	body.add_child(_slider("Master volume", 0.0, 1.0, 0.05, Settings.master, func(v: float) -> void:
		Settings.master = v
		apply.call(), true))
	body.add_child(_slider("Music", 0.0, 1.0, 0.05, Settings.music, func(v: float) -> void:
		Settings.music = v
		apply.call(), true))
	body.add_child(_slider("Effects and ambience", 0.0, 1.0, 0.05, Settings.effects, func(v: float) -> void:
		Settings.effects = v
		apply.call(), true))
	body.add_child(_section("CONTROLS"))
	body.add_child(_slider("Mouse sensitivity", 0.3, 2.5, 0.05, Settings.mouse_sens, func(v: float) -> void:
		Settings.mouse_sens = v
		apply.call(), false))
	body.add_child(_section("VIDEO"))
	body.add_child(_slider("Field of view", 60.0, 95.0, 1.0, Settings.fov, func(v: float) -> void:
		Settings.fov = v
		apply.call(), false, "%d°"))
	body.add_child(_toggle("Fullscreen", Settings.fullscreen, func(on: bool) -> void:
		Settings.fullscreen = on
		apply.call()))
	body.add_child(_toggle("Warm colour filter", Settings.warm_filter, func(on: bool) -> void:
		Settings.warm_filter = on
		apply.call()))
	body.add_child(_toggle("Compass at the top of the screen", Settings.show_compass, func(on: bool) -> void:
		Settings.show_compass = on
		apply.call()))
	return parts[0]

static func controls_panel(on_back: Callable) -> Control:
	var parts := card("Controls", 600.0, on_back)
	var body: VBoxContainer = parts[1]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 8)
	body.add_child(grid)
	for row: Array in CONTROLS:
		var key := Label.new()
		key.text = row[0]
		key.add_theme_font_override("font", UiStyle.ui_bold())
		key.add_theme_font_size_override("font_size", 16)
		key.add_theme_color_override("font_color", UiStyle.AMBER)
		key.custom_minimum_size = Vector2(110, 0)
		grid.add_child(key)
		grid.add_child(UiStyle.text_label(row[1], 16, UiStyle.CREAM))
	return parts[0]

static func _section(text: String) -> Label:
	var l := UiStyle.text_label(text, 12, UiStyle.AMBER_DIM)
	l.add_theme_font_override("font", UiStyle.ui_bold())
	return l

static func _slider(label: String, lo: float, hi: float, step: float, value: float, on_change: Callable, percent: bool, fmt: String = "%.2f") -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := UiStyle.text_label(label, 16, UiStyle.CREAM)
	l.custom_minimum_size = Vector2(190, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var v := UiStyle.text_label("", 15, UiStyle.MUTED)
	v.custom_minimum_size = Vector2(52, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	var show := func(x: float) -> void:
		v.text = ("%d%%" % int(round(x * 100.0))) if percent else (fmt % x)
	show.call(value)
	s.value_changed.connect(func(x: float) -> void:
		show.call(x)
		on_change.call(x))
	return row

static func _toggle(label: String, on: bool, on_change: Callable) -> Control:
	var c := CheckButton.new()
	c.text = label
	c.button_pressed = on
	c.add_theme_font_size_override("font_size", 16)
	c.toggled.connect(on_change)
	return c
