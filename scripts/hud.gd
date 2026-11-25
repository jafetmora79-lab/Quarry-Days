extends Control
class_name Hud
## Bottom left: the round minimap (a real overhead picture, north up, dark where you have not been) with the day/night clock running around it
## like a ring. Next to it: warmth, hunger and stamina. Top right: furnace fuel, logs, firewood and money. Middle: crosshair, prompt and messages.

var survival: Survival
var player: Node3D
var map_tex: Texture2D
var fog: FogMap
var map_radius: float = 70.0
var landmarks: Array = []
var logs: int = 0
var log_cap: int = 3
var money: int = 0
var planks: int = 0
var firewood: int = 0
var firewood_cap: int = 8
var prompt: String = ""
var drive_text: String = ""
var weather_text: String = ""
var forecast_text: String = ""
var toast: String = ""
var toast_t: float = 0.0

var vignette: GradientTexture2D

const DAY_COL := Color(0.95, 0.78, 0.35)
const NIGHT_COL := Color(0.12, 0.17, 0.35)
const MAP_R := 84.0
const RING_R := 96.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vg := Gradient.new()
	vg.set_offset(0, 0.55)
	vg.set_color(0, Color(0, 0, 0, 0))
	vg.set_offset(1, 1.0)
	vg.set_color(1, Color(0.02, 0.03, 0.06, 0.38))
	vignette = GradientTexture2D.new()
	vignette.gradient = vg
	vignette.fill = GradientTexture2D.FILL_RADIAL
	vignette.fill_from = Vector2(0.5, 0.5)
	vignette.fill_to = Vector2(1.0, 1.0)
	vignette.width = 128
	vignette.height = 128
	var disc := MapDisc.new()
	disc.hud = self
	add_child(disc)
	var mk := MapMarkers.new()
	mk.hud = self
	add_child(mk)

func say(text: String) -> void:
	toast = text
	toast_t = 4.5

func map_center() -> Vector2:
	var size := get_viewport_rect().size
	return Vector2(24.0 + RING_R + 10.0, size.y - 24.0 - RING_R - 10.0)

func _process(delta: float) -> void:
	toast_t = maxf(0.0, toast_t - delta)
	queue_redraw()

func _angle(minute: float) -> float:
	return (minute / Survival.DAY_MIN) * TAU - PI * 0.5      ## midnight at the top

func _draw() -> void:
	if survival == null:
		return
	var font := ThemeDB.fallback_font
	var size := get_viewport_rect().size
	var frost := clampf((40.0 - survival.warmth) / 40.0, 0.0, 1.0)
	if frost > 0.0:
		for i in 6:
			var r := Rect2(Vector2(i * 6.0, i * 6.0), size - Vector2(i * 12.0, i * 12.0))
			draw_rect(r, Color(0.8, 0.9, 1.0, frost * 0.07), false, 14.0)
	draw_texture_rect(vignette, Rect2(Vector2.ZERO, size), false)
	var shiv := survival.shiver()
	if shiv > 0.0:
		draw_texture_rect(vignette, Rect2(Vector2.ZERO, size), false, Color(0.75, 0.88, 1.0, minf(1.0, shiv * 1.4)))      ## the edges of the view close in and go pale
	var c := size * 0.5
	draw_circle(c, 2.0, Color(1, 1, 1, 0.8))
	# --- the clock ring around the map (the map itself and its dots are child nodes drawn on top of this backing)
	var ctr := map_center()
	draw_circle(ctr, RING_R + 10.0, Color(0.06, 0.06, 0.08, 0.88))
	draw_arc(ctr, MAP_R + 1.0, 0.0, TAU, 64, Color(0.3, 0.3, 0.34), 2.0)
	draw_arc(ctr, RING_R, 0.0, TAU, 96, NIGHT_COL, 8.0)
	draw_arc(ctr, RING_R, _angle(survival.sunrise()), _angle(survival.sunset()), 64, DAY_COL, 8.0)
	var now := _angle(survival.time_of_day())
	var mark := ctr + Vector2(cos(now), sin(now)) * RING_R
	var night := survival.is_night()
	draw_circle(mark, 8.0, Color(0.05, 0.05, 0.07))
	draw_circle(mark, 6.0, Color(0.85, 0.88, 1.0) if night else Color(1.0, 0.95, 0.55))
	draw_arc(ctr, RING_R + 10.0, 0.0, TAU, 96, Color(0.35, 0.36, 0.4), 2.0)
	# --- time and bars, to the right of the map
	var bx := ctr.x + RING_R + 28.0
	draw_rect(Rect2(Vector2(bx - 10.0, size.y - 152.0), Vector2(300, 128)), Color(0.05, 0.05, 0.07, 0.6))
	draw_string(font, Vector2(bx, size.y - 128), "%s   Day %d" % [survival.clock_text(), survival.day() + 1], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1))
	if survival.wet > 8.0:
		var wet_word := "Damp" if survival.wet < 35.0 else ("Wet" if survival.wet < 70.0 else "Soaked")
		draw_string(font, Vector2(bx + 150, size.y - 128), wet_word, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.55, 0.78, 1.0))
	if shiv > 0.35:
		draw_string(font, Vector2(bx + 215, size.y - 128), "Shivering", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.9, 0.55, 0.45))
	_bar(Vector2(bx, size.y - 100), "Warmth", survival.warmth, Color(0.95, 0.55, 0.25), font)
	_bar(Vector2(bx, size.y - 72), "Hunger", survival.hunger, Color(0.75, 0.6, 0.3), font)
	_bar(Vector2(bx, size.y - 44), "Stamina", survival.stamina, Color(0.4, 0.75, 0.5), font)
	if survival.buff > 0.0:
		draw_string(font, Vector2(bx + 150, size.y - 128), "Warm belly", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.8, 0.5))
	# --- fuel, logs, firewood and money, top right
	var fuel_h := int(survival.fuel / 60.0)
	var fuel_m := int(survival.fuel) % 60
	draw_string(font, Vector2(size.x - 210, 34), "Furnace %dh %02dm" % [fuel_h, fuel_m], HORIZONTAL_ALIGNMENT_RIGHT, 190, 16, Color(1.0, 0.8, 0.5) if survival.furnace_burning() else Color(0.6, 0.65, 0.75))
	draw_string(font, Vector2(size.x - 210, 56), "Logs %d / %d" % [logs, log_cap], HORIZONTAL_ALIGNMENT_RIGHT, 190, 16, Color(0.9, 0.85, 0.7))
	draw_string(font, Vector2(size.x - 210, 78), "Firewood %d / %d" % [firewood, firewood_cap], HORIZONTAL_ALIGNMENT_RIGHT, 190, 16, Color(0.95, 0.75, 0.45))
	draw_string(font, Vector2(size.x - 210, 100), "$ %d" % money, HORIZONTAL_ALIGNMENT_RIGHT, 190, 18, Color(0.7, 0.95, 0.6))
	draw_string(font, Vector2(size.x - 210, 120), "Planks at the mill %d" % planks, HORIZONTAL_ALIGNMENT_RIGHT, 190, 13, Color(0.85, 0.75, 0.55))
	if weather_text != "":
		draw_string(font, Vector2(size.x - 230, 146), weather_text, HORIZONTAL_ALIGNMENT_RIGHT, 210, 16, Color(0.8, 0.9, 1.0))
	if forecast_text != "":
		draw_string(font, Vector2(size.x - 230, 164), forecast_text, HORIZONTAL_ALIGNMENT_RIGHT, 210, 13, Color(0.7, 0.8, 0.9))
	if drive_text != "":
		draw_rect(Rect2(Vector2(c.x - 90, size.y - 74), Vector2(180, 44)), Color(0.05, 0.05, 0.07, 0.6))
		draw_string(font, Vector2(c.x - 90, size.y - 42), drive_text, HORIZONTAL_ALIGNMENT_CENTER, 180, 26, Color(1.0, 0.9, 0.6))
	if prompt != "":
		draw_rect(Rect2(Vector2(c.x - 170, c.y + 28), Vector2(340, 28)), Color(0.05, 0.05, 0.07, 0.55))
		draw_string(font, Vector2(c.x - 170, c.y + 48), prompt, HORIZONTAL_ALIGNMENT_CENTER, 340, 18, Color(1, 1, 1))
	if toast_t > 0.0:
		# the notification wraps onto as many lines as it needs, within a column that keeps clear of the corner readouts, and scales with the window
		var fs := clampi(int(round(size.y / 900.0 * 20.0)), 15, 26)
		var tw := minf(size.x * 0.58, 860.0)
		var ts := font.get_multiline_string_size(toast, HORIZONTAL_ALIGNMENT_CENTER, tw, fs)
		var fade := minf(1.0, toast_t)
		draw_rect(Rect2(Vector2(c.x - tw * 0.5 - 12.0, 50), Vector2(tw + 24.0, ts.y + 18.0)), Color(0.05, 0.05, 0.07, 0.55 * fade))
		draw_multiline_string(font, Vector2(c.x - tw * 0.5, 58.0 + font.get_ascent(fs)), toast, HORIZONTAL_ALIGNMENT_CENTER, tw, fs, -1, Color(1.0, 0.95, 0.7, fade))

func _bar(pos: Vector2, label: String, value: float, col: Color, font: Font) -> void:
	draw_rect(Rect2(pos, Vector2(180, 14)), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(pos, Vector2(180.0 * clampf(value / 100.0, 0.0, 1.0), 14)), col)
	draw_string(font, pos + Vector2(188, 12), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1))
