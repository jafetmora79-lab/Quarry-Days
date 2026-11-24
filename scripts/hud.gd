extends Control
class_name Hud
## Bottom left: the round minimap (a real overhead picture, north up) with the day/night clock running around it like a ring.
## Next to it: warmth, hunger and stamina. Top right: furnace fuel and carried logs. Middle: crosshair, prompt and messages.

var survival: Survival
var player: Node3D
var map_tex: Texture2D
var map_radius: float = 70.0
var landmarks: Array = []
var logs: int = 0
var log_cap: int = 3
var money: int = 0
var firewood: int = 0
var firewood_cap: int = 8
var prompt: String = ""
var toast: String = ""
var toast_t: float = 0.0

const DAY_COL := Color(0.95, 0.78, 0.35)
const NIGHT_COL := Color(0.12, 0.17, 0.35)
const MAP_R := 84.0
const RING_R := 96.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func say(text: String) -> void:
	toast = text
	toast_t = 4.5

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
	var c := size * 0.5
	draw_circle(c, 2.0, Color(1, 1, 1, 0.8))
	# --- minimap with the clock ring around it
	var ctr := Vector2(24.0 + RING_R + 10.0, size.y - 24.0 - RING_R - 10.0)
	draw_circle(ctr, RING_R + 10.0, Color(0.06, 0.06, 0.08, 0.88))
	if map_tex != null:
		var pts := PackedVector2Array()
		var uvs := PackedVector2Array()
		for i in 64:
			var a := TAU * i / 64.0
			pts.append(ctr + Vector2(cos(a), sin(a)) * MAP_R)
			uvs.append(Vector2(0.5 + 0.5 * cos(a), 0.5 + 0.5 * sin(a)))
		draw_colored_polygon(pts, Color.WHITE, uvs, map_tex)
	_draw_markers(ctr)
	draw_arc(ctr, MAP_R + 1.0, 0.0, TAU, 64, Color(0.3, 0.3, 0.34), 2.0)
	draw_arc(ctr, RING_R, 0.0, TAU, 96, NIGHT_COL, 8.0)
	draw_arc(ctr, RING_R, _angle(Survival.SUNRISE), _angle(Survival.SUNSET), 64, DAY_COL, 8.0)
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
	_bar(Vector2(bx, size.y - 100), "Warmth", survival.warmth, Color(0.95, 0.55, 0.25), font)
	_bar(Vector2(bx, size.y - 72), "Hunger", survival.hunger, Color(0.75, 0.6, 0.3), font)
	_bar(Vector2(bx, size.y - 44), "Stamina", survival.stamina, Color(0.4, 0.75, 0.5), font)
	# --- fuel and logs, top right
	var fuel_h := int(survival.fuel / 60.0)
	var fuel_m := int(survival.fuel) % 60
	draw_string(font, Vector2(size.x - 210, 34), "Furnace %dh %02dm" % [fuel_h, fuel_m], HORIZONTAL_ALIGNMENT_RIGHT, 190, 16, Color(1.0, 0.8, 0.5) if survival.furnace_burning() else Color(0.6, 0.65, 0.75))
	draw_string(font, Vector2(size.x - 210, 56), "Logs %d / %d" % [logs, log_cap], HORIZONTAL_ALIGNMENT_RIGHT, 190, 16, Color(0.9, 0.85, 0.7))
	draw_string(font, Vector2(size.x - 210, 78), "Firewood %d / %d" % [firewood, firewood_cap], HORIZONTAL_ALIGNMENT_RIGHT, 190, 16, Color(0.95, 0.75, 0.45))
	draw_string(font, Vector2(size.x - 210, 100), "$ %d" % money, HORIZONTAL_ALIGNMENT_RIGHT, 190, 18, Color(0.7, 0.95, 0.6))
	if prompt != "":
		draw_rect(Rect2(Vector2(c.x - 170, c.y + 28), Vector2(340, 28)), Color(0.05, 0.05, 0.07, 0.55))
		draw_string(font, Vector2(c.x - 170, c.y + 48), prompt, HORIZONTAL_ALIGNMENT_CENTER, 340, 18, Color(1, 1, 1))
	if toast_t > 0.0:
		var tw := minf(size.x - 40.0, 1000.0)
		draw_rect(Rect2(Vector2(c.x - tw * 0.5, 56), Vector2(tw, 36)), Color(0.05, 0.05, 0.07, 0.55 * minf(1.0, toast_t)))
		draw_string(font, Vector2(c.x - tw * 0.5, 80), toast, HORIZONTAL_ALIGNMENT_CENTER, tw, 20, Color(1.0, 0.95, 0.7, minf(1.0, toast_t)))

## Landmarks (cabin, town) as dots on the map; one that is off the map sits on the rim and points the way.
func _draw_markers(ctr: Vector2) -> void:
	if player == null:
		return
	var pp := player.global_position
	var k := MAP_R / map_radius
	for lm: Dictionary in landmarks:
		var lp: Vector2 = lm["pos"]
		var off := Vector2(lp.x - pp.x, lp.y - pp.z)
		var col: Color = lm["col"]
		if off.length() * k <= MAP_R - 6.0:
			var q := ctr + off * k
			draw_circle(q, 6.0, Color(0, 0, 0, 0.8))
			draw_circle(q, 4.5, col)
		else:
			var dir := off.normalized()
			var q := ctr + dir * (MAP_R - 7.0)
			var side := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([q + dir * 8.0, q - dir * 4.0 + side * 6.0, q - dir * 4.0 - side * 6.0]), col)
	# the player: an arrow pointing the way they face
	var fwd := -player.global_transform.basis.z
	var f := Vector2(fwd.x, fwd.z).normalized()
	var sd := Vector2(-f.y, f.x)
	draw_colored_polygon(PackedVector2Array([ctr + f * 9.0, ctr - f * 6.0 + sd * 6.0, ctr - f * 3.0, ctr - f * 6.0 - sd * 6.0]), Color(1, 1, 1))

func _bar(pos: Vector2, label: String, value: float, col: Color, font: Font) -> void:
	draw_rect(Rect2(pos, Vector2(180, 14)), Color(0, 0, 0, 0.55))
	draw_rect(Rect2(pos, Vector2(180.0 * clampf(value / 100.0, 0.0, 1.0), 14)), col)
	draw_string(font, pos + Vector2(188, 12), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1))
