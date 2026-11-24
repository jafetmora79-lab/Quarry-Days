extends Control
class_name Hud
## Bars (warmth, hunger, stamina), the round day/night clock in the corner, the carried logs and the prompt in the middle.

var survival: Survival
var logs: int = 0
var log_cap: int = 2
var prompt: String = ""
var toast: String = ""
var toast_t: float = 0.0
var vignette: float = 0.0

const DAY_COL := Color(0.95, 0.78, 0.35)
const NIGHT_COL := Color(0.12, 0.17, 0.35)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func say(text: String) -> void:
	toast = text
	toast_t = 3.5

func _process(delta: float) -> void:
	toast_t = maxf(0.0, toast_t - delta)
	queue_redraw()

func _draw() -> void:
	if survival == null:
		return
	var font := ThemeDB.fallback_font
	var size := get_viewport_rect().size
	# cold frost around the screen edge
	var frost := clampf((40.0 - survival.warmth) / 40.0, 0.0, 1.0)
	if frost > 0.0:
		for i in 6:
			var r := Rect2(Vector2(i * 6.0, i * 6.0), size - Vector2(i * 12.0, i * 12.0))
			draw_rect(r, Color(0.8, 0.9, 1.0, frost * 0.07), false, 14.0)
	# crosshair
	var c := size * 0.5
	draw_circle(c, 2.0, Color(1, 1, 1, 0.8))
	# bars
	_bar(Vector2(24, size.y - 96), "Warmth", survival.warmth, Color(0.95, 0.55, 0.25), font)
	_bar(Vector2(24, size.y - 66), "Hunger", survival.hunger, Color(0.75, 0.6, 0.3), font)
	_bar(Vector2(24, size.y - 36), "Stamina", survival.stamina, Color(0.4, 0.75, 0.5), font)
	# round clock
	var ctr := Vector2(size.x - 84, 84)
	var radius := 56.0
	draw_circle(ctr, radius + 8.0, Color(0.07, 0.07, 0.09, 0.85))
	var sun_a := _angle(Survival.SUNRISE)
	var sun_b := _angle(Survival.SUNSET)
	draw_arc(ctr, radius, 0.0, TAU, 64, NIGHT_COL, 7.0)
	draw_arc(ctr, radius, sun_a, sun_b, 48, DAY_COL, 7.0)
	var now := _angle(survival.time_of_day())
	var mark := ctr + Vector2(cos(now), sin(now)) * radius
	var night := survival.is_night()
	draw_circle(mark, 7.0, Color(0.85, 0.88, 1.0) if night else Color(1.0, 0.95, 0.6))
	draw_circle(ctr, radius - 12.0, Color(0.1, 0.12, 0.16, 0.9))
	var txt := survival.clock_text()
	draw_string(font, ctr + Vector2(-26, 6), txt, HORIZONTAL_ALIGNMENT_CENTER, 52, 20, Color(1, 1, 1))
	draw_string(font, ctr + Vector2(-26, 26), "Day %d" % (survival.day() + 1), HORIZONTAL_ALIGNMENT_CENTER, 52, 12, Color(0.8, 0.85, 0.9))
	# furnace fuel and carried logs
	var fuel_h := int(survival.fuel / 60.0)
	var fuel_m := int(survival.fuel) % 60
	draw_string(font, Vector2(size.x - 190, 176), "Furnace %dh %02dm" % [fuel_h, fuel_m], HORIZONTAL_ALIGNMENT_RIGHT, 170, 14, Color(1.0, 0.8, 0.5) if survival.furnace_burning() else Color(0.6, 0.65, 0.75))
	draw_string(font, Vector2(size.x - 190, 196), "Logs %d / %d" % [logs, log_cap], HORIZONTAL_ALIGNMENT_RIGHT, 170, 14, Color(0.9, 0.85, 0.7))
	# prompt and toast
	if prompt != "":
		draw_string(font, Vector2(c.x - 200, c.y + 46), prompt, HORIZONTAL_ALIGNMENT_CENTER, 400, 18, Color(1, 1, 1))
	if toast_t > 0.0:
		draw_string(font, Vector2(c.x - 300, 80), toast, HORIZONTAL_ALIGNMENT_CENTER, 600, 20, Color(1.0, 0.95, 0.7, minf(1.0, toast_t)))

func _angle(minute: float) -> float:
	return (minute / Survival.DAY_MIN) * TAU - PI * 0.5      ## midnight at the top

func _bar(pos: Vector2, label: String, value: float, col: Color, font: Font) -> void:
	draw_rect(Rect2(pos, Vector2(180, 14)), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(pos, Vector2(180.0 * clampf(value / 100.0, 0.0, 1.0), 14)), col)
	draw_string(font, pos + Vector2(188, 12), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1))
