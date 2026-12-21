extends Control
class_name Hud
## The heads-up display, drawn in the game's own style (UiStyle): everything scales with the window height.
## - Top left: the day card (time, day, sun or moon, the weather and the radio's forecast).
## - Top centre: a compass strip with the cabin and the town marked on it.
## - Top right: what you are carrying and what you own: furnace fuel, logs, firewood, money, planks at the mill.
## - Bottom left: the round minimap with the day/night ring round it, and beside it the three vitals with their icons and any status (shivering, wet, warm belly).
## - Middle: the crosshair (a ring shows round it when you can use what you look at), the prompt with its key drawn as a key cap, and messages under the compass.
## - Bottom middle while driving: speed and the fuel gauge.

var survival: Survival
var player: Node3D
var map_tex: Texture2D
var fog: FogMap
var map_radius: float = 70.0
var landmarks: Array = []
var logs: int = 0
var log_cap: int = 3
var money: int = 0
var goal: String = ""                    ## the next thing to do (Game.goal_text)
var planks: int = 0
var firewood: int = 0
var firewood_cap: int = 8
var prompt: String = ""
var drive_text: String = ""
var driving := false
var speed_kmh := 0.0
var fuel_l := 0.0
var fuel_max_l := 60.0
var weather_text: String = ""
var forecast_text: String = ""
var toast: String = ""
var toast_t: float = 0.0
var hidden_ui := false                   ## the main menu hides the whole HUD

var vignette: GradientTexture2D
var _shown_money := 0.0                  ## the money readout rolls toward the real figure

const DAY_COL := Color(0.98, 0.78, 0.42)
const NIGHT_COL := Color(0.16, 0.22, 0.42)
const MAP_R := 84.0
const RING_R := 96.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vg := Gradient.new()
	vg.set_offset(0, 0.6)
	vg.set_color(0, Color(0, 0, 0, 0))
	vg.set_offset(1, 1.0)
	vg.set_color(1, Color(0.02, 0.03, 0.06, 0.3))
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
	toast_t = 5.0

## The minimap's centre (the map disc and its markers draw themselves round it).
func map_center() -> Vector2:
	var size := get_viewport_rect().size
	return Vector2(24.0 + RING_R + 10.0, size.y - 24.0 - RING_R - 10.0)

func _process(delta: float) -> void:
	toast_t = maxf(0.0, toast_t - delta)
	_shown_money = lerpf(_shown_money, float(money), clampf(delta * 6.0, 0.0, 1.0))
	if absf(_shown_money - money) < 0.5:
		_shown_money = money
	for c in get_children():
		(c as CanvasItem).visible = not hidden_ui
	queue_redraw()

func _angle(minute: float) -> float:
	return (minute / Survival.DAY_MIN) * TAU - PI * 0.5      ## midnight at the top

func _draw() -> void:
	if survival == null or hidden_ui:
		return
	var size := get_viewport_rect().size
	var u := clampf(size.y / 720.0, 0.75, 2.0)
	var font := UiStyle.ui_font()
	var bold := UiStyle.ui_bold()
	draw_texture_rect(vignette, Rect2(Vector2.ZERO, size), false)
	_minimap_ring()
	_vitals(size, u, font, bold)
	_day_card(u, font, bold)
	_goal(u, font, bold)
	if Settings.show_compass:
		_compass(size, u, font, bold)
	_resources(size, u, font, bold)
	_centre(size, u, font, bold)
	if driving or drive_text != "":
		_drive(size, u, font, bold)
	_toast(size, u, font)

# ---- the minimap's day/night ring (the map and its dots are child nodes drawn on top) --------------------------------------------

func _minimap_ring() -> void:
	var ctr := map_center()
	draw_circle(ctr, RING_R + 12.0, Color(0.05, 0.055, 0.07, 0.9))
	draw_arc(ctr, RING_R + 12.0, 0.0, TAU, 96, UiStyle.EDGE, 1.5, true)
	draw_arc(ctr, MAP_R + 1.5, 0.0, TAU, 64, Color(0.98, 0.78, 0.42, 0.35), 2.0, true)
	draw_arc(ctr, RING_R, 0.0, TAU, 96, NIGHT_COL, 7.0, true)
	draw_arc(ctr, RING_R, _angle(survival.sunrise()), _angle(survival.sunset()), 64, Color(DAY_COL, 0.85), 7.0, true)
	for h in 24:                                              ## an hour tick every hour, longer at 6, 12, 18, 24
		var a := _angle(h * 60.0)
		var l := 6.0 if h % 6 == 0 else 3.0
		draw_line(ctr + Vector2(cos(a), sin(a)) * (RING_R + 4.0), ctr + Vector2(cos(a), sin(a)) * (RING_R + 4.0 + l), Color(1, 1, 1, 0.4), 1.0, true)
	var now := _angle(survival.time_of_day())
	var mark := ctr + Vector2(cos(now), sin(now)) * RING_R
	var night := survival.is_night()
	draw_circle(mark, 9.0, Color(0.05, 0.05, 0.07))
	UiStyle.icon(self, "moon" if night else "sun", mark, 15.0, Color(0.86, 0.9, 1.0) if night else Color(1.0, 0.9, 0.5))

# ---- vitals -----------------------------------------------------------------------------------------------------------------------

func _vitals(size: Vector2, u: float, font: Font, bold: Font) -> void:
	var ctr := map_center()
	var x := ctr.x + RING_R + 26.0
	var w := 248.0 * u
	var row := 30.0 * u
	var top := size.y - 24.0 - row * 3.0 - 20.0 * u
	UiStyle.draw_panel(self, Rect2(Vector2(x - 12.0 * u, top - 10.0 * u), Vector2(w + 24.0 * u, row * 3.0 + 22.0 * u)))
	var specs := [["flame", "Warmth", survival.warmth, UiStyle.WARM], ["bowl", "Hunger", survival.hunger, UiStyle.FOOD], ["bolt", "Stamina", survival.stamina, UiStyle.STAMINA]]
	for i in specs.size():
		var sp: Array = specs[i]
		var y := top + row * i + row * 0.5
		var v := clampf(float(sp[2]) / 100.0, 0.0, 1.0)
		var col: Color = sp[3]
		var low := v < 0.25
		var pulse := 0.65 + 0.35 * sin(Time.get_ticks_msec() * 0.008) if low else 1.0
		draw_circle(Vector2(x + 11.0 * u, y), 12.0 * u, Color(col, 0.18))
		UiStyle.icon(self, sp[0], Vector2(x + 11.0 * u, y), 17.0 * u, Color(col, pulse))
		var bx := x + 30.0 * u
		var bw := w - 78.0 * u
		var bh := 9.0 * u
		var bar := Rect2(Vector2(bx, y - bh * 0.5), Vector2(bw, bh))
		var track := StyleBoxFlat.new()
		track.bg_color = Color(1, 1, 1, 0.08)
		track.set_corner_radius_all(int(bh * 0.5))
		draw_style_box(track, bar)
		if v > 0.005:
			var fill := StyleBoxFlat.new()
			fill.bg_color = Color(col.lerp(UiStyle.DANGER, 0.5) if low else col, pulse)
			fill.set_corner_radius_all(int(bh * 0.5))
			draw_style_box(fill, Rect2(bar.position, Vector2(maxf(bh, bw * v), bh)))
		draw_string(bold, Vector2(x + w - 40.0 * u, y + 6.0 * u), "%d" % int(round(float(sp[2]))), HORIZONTAL_ALIGNMENT_RIGHT, 40.0 * u, int(16 * u), UiStyle.CREAM)
	# status pills above the panel
	var pills: Array = []
	var shiv := survival.shiver()
	if shiv > 0.35:
		pills.append(["snow", "Shivering", UiStyle.ICE])
	if survival.wet > 8.0:
		pills.append(["drop", "Damp" if survival.wet < 35.0 else ("Wet" if survival.wet < 70.0 else "Soaked"), Color(0.55, 0.78, 1.0)])
	if survival.buff > 0.0:
		pills.append(["bowl", "Warm belly", UiStyle.AMBER])
	if survival.at_fire:
		pills.append(["flame", "By the fire", UiStyle.WARM])
	var px := x - 12.0 * u
	for p: Array in pills:
		var tw := font.get_string_size(p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * u)).x
		var r := Rect2(Vector2(px, top - 40.0 * u), Vector2(tw + 34.0 * u, 24.0 * u))
		UiStyle.draw_panel(self, r, UiStyle.PANEL, 12.0, Color(p[2], 0.5))
		UiStyle.icon(self, p[0], r.position + Vector2(13.0 * u, 12.0 * u), 13.0 * u, p[2])
		draw_string(font, r.position + Vector2(24.0 * u, 17.0 * u), p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * u), p[2])
		px += r.size.x + 6.0 * u

# ---- the day card -----------------------------------------------------------------------------------------------------------------

func _day_card(u: float, font: Font, bold: Font) -> void:
	var r := Rect2(Vector2(16, 16) * u, Vector2(236, 66) * u)
	if forecast_text != "":
		r.size.y += 18.0 * u
	UiStyle.draw_panel(self, r)
	var night := survival.is_night()
	UiStyle.icon(self, "moon" if night else "sun", r.position + Vector2(28, 33) * u, 30.0 * u, Color(0.86, 0.9, 1.0) if night else Color(1.0, 0.86, 0.45))
	draw_string(UiStyle.title_font(), r.position + Vector2(54, 38) * u, survival.clock_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, int(26 * u), UiStyle.CREAM)
	draw_string(bold, r.position + Vector2(54, 58) * u, "DAY %d" % (survival.day() + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * u), UiStyle.AMBER)
	var wcol := UiStyle.DANGER if weather_text == "BLIZZARD" else (Color(1.0, 0.75, 0.45) if weather_text.begins_with("Storm") else Color(0.8, 0.9, 1.0))
	if weather_text != "":
		UiStyle.icon(self, "snow", r.position + Vector2(148, 28) * u, 13.0 * u, wcol)
		draw_string(font, r.position + Vector2(160, 33) * u, weather_text, HORIZONTAL_ALIGNMENT_LEFT, 72.0 * u, int(14 * u), wcol)
	if forecast_text != "":
		draw_string(font, r.position + Vector2(16, 78) * u, forecast_text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 24.0 * u, int(12 * u), UiStyle.MUTED)

# ---- the goal, under the day card -------------------------------------------------------------------------------------------------

func _goal(u: float, font: Font, bold: Font) -> void:
	if goal == "":
		return
	var fs := int(14 * u)
	var w := 236.0 * u
	var th := font.get_multiline_string_size(goal, HORIZONTAL_ALIGNMENT_LEFT, w - 28.0 * u, fs).y
	var top := (16.0 + 66.0 + (18.0 if forecast_text != "" else 0.0) + 8.0) * u
	var r := Rect2(Vector2(16.0 * u, top), Vector2(w, th + 34.0 * u))
	UiStyle.draw_panel(self, r)
	draw_string(bold, r.position + Vector2(14, 18) * u, "NEXT", HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u), UiStyle.AMBER)
	draw_multiline_string(font, r.position + Vector2(14.0 * u, 24.0 * u + font.get_ascent(fs)), goal, HORIZONTAL_ALIGNMENT_LEFT, w - 28.0 * u, fs, -1, UiStyle.CREAM)

# ---- the compass ------------------------------------------------------------------------------------------------------------------

func _compass(size: Vector2, u: float, font: Font, bold: Font) -> void:
	if player == null:
		return
	var w := 460.0 * u
	var h := 30.0 * u
	var r := Rect2(Vector2((size.x - w) * 0.5, 16.0 * u), Vector2(w, h))
	UiStyle.draw_panel(self, r, Color(0.06, 0.07, 0.09, 0.55), 15.0)
	var cam := player.get_viewport().get_camera_3d()
	var fwd := -(cam.global_transform.basis.z if cam != null else player.global_transform.basis.z)
	var yaw := rad_to_deg(atan2(fwd.x, -fwd.z))
	var span := 120.0                                          ## degrees shown across the strip
	var cx := r.position.x + w * 0.5
	var names := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}
	for deg in range(0, 360, 15):
		var d := wrapf(float(deg) - yaw, -180.0, 180.0)
		if absf(d) > span * 0.5:
			continue
		var x := cx + d / (span * 0.5) * (w * 0.5 - 14.0 * u)
		var fade := 1.0 - absf(d) / (span * 0.5)
		if names.has(deg):
			var label: String = names[deg]
			var big := label.length() == 1
			var col := UiStyle.AMBER if deg == 0 else UiStyle.CREAM
			draw_string(bold if big else font, Vector2(x - 20.0 * u, r.position.y + h * 0.5 + (6.0 if big else 5.0) * u), label, HORIZONTAL_ALIGNMENT_CENTER, 40.0 * u, int((15 if big else 11) * u), Color(col, 0.35 + 0.65 * fade))
		else:
			draw_line(Vector2(x, r.position.y + h * 0.36), Vector2(x, r.position.y + h * 0.64), Color(1, 1, 1, 0.3 * fade), 1.0)
	var pp := player.global_position
	for lm: Dictionary in landmarks:
		var lp: Vector2 = lm["pos"]
		var bearing := rad_to_deg(atan2(lp.x - pp.x, -(lp.y - pp.z)))
		var d2 := clampf(wrapf(bearing - yaw, -180.0, 180.0), -span * 0.5, span * 0.5)
		var x2 := cx + d2 / (span * 0.5) * (w * 0.5 - 14.0 * u)
		var col2: Color = lm.get("col", UiStyle.AMBER)
		var tip := Vector2(x2, r.position.y + h + 3.0 * u)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-5, 7) * u, tip + Vector2(5, 7) * u]), col2)
		var dist := Vector2(lp.x - pp.x, lp.y - pp.z).length()
		if dist > 30.0:
			draw_string(font, tip + Vector2(-40.0 * u, 20.0 * u), "%s %dm" % [lm.get("name", ""), int(dist)], HORIZONTAL_ALIGNMENT_CENTER, 80.0 * u, int(11 * u), Color(col2, 0.85))
	draw_line(Vector2(cx, r.position.y + 3.0 * u), Vector2(cx, r.position.y + h - 3.0 * u), Color(UiStyle.AMBER, 0.9), 2.0)

# ---- what you carry and own -------------------------------------------------------------------------------------------------------

func _resources(size: Vector2, u: float, font: Font, bold: Font) -> void:
	var w := 228.0 * u
	var row := 28.0 * u
	var rows := 4 + (1 if planks > 0 else 0)
	var r := Rect2(Vector2(size.x - w - 16.0 * u, 16.0 * u), Vector2(w, row * rows + 18.0 * u))
	UiStyle.draw_panel(self, r)
	var x := r.position.x + 14.0 * u
	var y := r.position.y + 9.0 * u + row * 0.5
	# the furnace: hours left and a thin gauge
	var burning := survival.furnace_burning()
	var fcol := UiStyle.WARM if burning else Color(0.6, 0.65, 0.75)
	UiStyle.icon(self, "furnace", Vector2(x + 9.0 * u, y), 18.0 * u, fcol)
	draw_string(font, Vector2(x + 26.0 * u, y + 5.0 * u), "Furnace", HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * u), UiStyle.MUTED)
	var fuel_h := int(survival.fuel / 60.0)
	var fuel_m := int(survival.fuel) % 60
	draw_string(bold, Vector2(r.end.x - 110.0 * u, y + 5.0 * u), ("%dh %02dm" % [fuel_h, fuel_m]) if burning else "out", HORIZONTAL_ALIGNMENT_RIGHT, 96.0 * u, int(15 * u), fcol)
	var fmax := maxf(float(survival.get("fuel_max")) if survival.get("fuel_max") != null else 480.0, 1.0)
	draw_rect(Rect2(Vector2(x + 26.0 * u, y + 9.0 * u), Vector2(w - 54.0 * u, 2.0 * u)), Color(1, 1, 1, 0.08))
	draw_rect(Rect2(Vector2(x + 26.0 * u, y + 9.0 * u), Vector2((w - 54.0 * u) * clampf(survival.fuel / fmax, 0.0, 1.0), 2.0 * u)), Color(fcol, 0.8))
	y += row
	_count_row(x, y, r, u, font, bold, "log", "Logs", logs, log_cap, Color(0.86, 0.68, 0.46))
	y += row
	_count_row(x, y, r, u, font, bold, "firewood", "Firewood", firewood, firewood_cap, Color(0.98, 0.7, 0.4))
	y += row
	UiStyle.icon(self, "coin", Vector2(x + 9.0 * u, y), 18.0 * u, Color(0.95, 0.8, 0.35))
	draw_string(font, Vector2(x + 26.0 * u, y + 5.0 * u), "Money", HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * u), UiStyle.MUTED)
	draw_string(bold, Vector2(r.end.x - 110.0 * u, y + 6.0 * u), "$%d" % int(round(_shown_money)), HORIZONTAL_ALIGNMENT_RIGHT, 96.0 * u, int(17 * u), UiStyle.MONEY)
	if planks > 0:
		y += row
		UiStyle.icon(self, "plank", Vector2(x + 9.0 * u, y), 18.0 * u, Color(0.86, 0.72, 0.5))
		draw_string(font, Vector2(x + 26.0 * u, y + 5.0 * u), "Planks at the mill", HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * u), UiStyle.MUTED)
		draw_string(bold, Vector2(r.end.x - 110.0 * u, y + 5.0 * u), "%d" % planks, HORIZONTAL_ALIGNMENT_RIGHT, 96.0 * u, int(15 * u), UiStyle.CREAM)

## A row with an icon, a name, the count out of the cap, and a pip per slot.
func _count_row(x: float, y: float, r: Rect2, u: float, font: Font, bold: Font, ic: String, label: String, n: int, cap: int, col: Color) -> void:
	UiStyle.icon(self, ic, Vector2(x + 9.0 * u, y), 18.0 * u, col)
	draw_string(font, Vector2(x + 26.0 * u, y + 5.0 * u), label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(14 * u), UiStyle.MUTED)
	var full := n >= cap
	draw_string(bold, Vector2(r.end.x - 110.0 * u, y + 5.0 * u), "%d / %d" % [n, cap], HORIZONTAL_ALIGNMENT_RIGHT, 96.0 * u, int(15 * u), UiStyle.AMBER if full else UiStyle.CREAM)
	var pip_w := minf(8.0 * u, (r.size.x - 150.0 * u) / maxf(cap, 1))
	for k in mini(cap, 16):
		var pc := Vector2(x + 96.0 * u + k * pip_w, y + 1.0 * u)
		draw_circle(pc, pip_w * 0.3, Color(col, 0.9) if k < n else Color(1, 1, 1, 0.12))

# ---- crosshair, prompt ------------------------------------------------------------------------------------------------------------

func _centre(size: Vector2, u: float, font: Font, bold: Font) -> void:
	var c := size * 0.5
	draw_circle(c, 2.2 * u, Color(1, 1, 1, 0.85))
	if prompt == "":
		return
	draw_arc(c, 9.0 * u, 0.0, TAU, 32, Color(UiStyle.AMBER, 0.8), 1.5 * u, true)
	var fs := int(17 * u)
	var key := ""
	var text := prompt
	var colon := prompt.find(": ")
	if colon > 0 and colon <= 11:
		key = prompt.substr(0, colon)
		text = prompt.substr(colon + 2)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var kw := 0.0
	if key != "":
		kw = bold.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs * 0.85)).x + fs * 1.6
	var total := tw + kw + 28.0 * u
	var r := Rect2(Vector2(c.x - total * 0.5, c.y + 26.0 * u), Vector2(total, 34.0 * u))
	UiStyle.draw_panel(self, r, Color(0.06, 0.07, 0.09, 0.66), 8.0)
	var px := r.position.x + 12.0 * u
	if key != "":
		px += UiStyle.key_cap(self, Vector2(px, r.position.y + r.size.y * 0.5), key, int(fs * 0.85)) + 10.0 * u
	draw_string(font, Vector2(px, r.position.y + r.size.y * 0.5 + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiStyle.CREAM)

# ---- driving ----------------------------------------------------------------------------------------------------------------------

func _drive(size: Vector2, u: float, font: Font, bold: Font) -> void:
	var w := 300.0 * u
	var r := Rect2(Vector2((size.x - w) * 0.5, size.y - 92.0 * u), Vector2(w, 72.0 * u))
	UiStyle.draw_panel(self, r)
	draw_string(UiStyle.title_font(), Vector2(r.position.x + 18.0 * u, r.position.y + 50.0 * u), "%d" % int(round(speed_kmh)), HORIZONTAL_ALIGNMENT_LEFT, -1, int(40 * u), UiStyle.CREAM)
	draw_string(bold, Vector2(r.position.x + 96.0 * u, r.position.y + 50.0 * u), "km/h", HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * u), UiStyle.AMBER)
	var gx := r.position.x + 150.0 * u
	var gw := w - 168.0 * u
	UiStyle.icon(self, "truck", Vector2(gx + 10.0 * u, r.position.y + 24.0 * u), 18.0 * u, UiStyle.MUTED)
	draw_string(font, Vector2(gx + 26.0 * u, r.position.y + 29.0 * u), "Fuel %d L" % int(round(fuel_l)), HORIZONTAL_ALIGNMENT_LEFT, -1, int(13 * u), UiStyle.CREAM)
	var fv := clampf(fuel_l / maxf(fuel_max_l, 1.0), 0.0, 1.0)
	draw_rect(Rect2(Vector2(gx, r.position.y + 38.0 * u), Vector2(gw, 6.0 * u)), Color(1, 1, 1, 0.1))
	draw_rect(Rect2(Vector2(gx, r.position.y + 38.0 * u), Vector2(gw * fv, 6.0 * u)), UiStyle.DANGER if fv < 0.15 else UiStyle.AMBER)
	var kx := gx
	kx += UiStyle.key_cap(self, Vector2(kx, r.position.y + 58.0 * u), "H", int(11 * u)) + 5.0 * u
	draw_string(font, Vector2(kx, r.position.y + 62.0 * u), "horn", HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u), UiStyle.MUTED)
	kx += 42.0 * u
	kx += UiStyle.key_cap(self, Vector2(kx, r.position.y + 58.0 * u), "E", int(11 * u)) + 5.0 * u
	draw_string(font, Vector2(kx, r.position.y + 62.0 * u), "get out", HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u), UiStyle.MUTED)

# ---- messages ---------------------------------------------------------------------------------------------------------------------

func _toast(size: Vector2, u: float, font: Font) -> void:
	if toast_t <= 0.0 or toast == "":
		return
	var fs := int(17 * u)
	var tw := minf(size.x * 0.5, 640.0 * u)
	var ts := font.get_multiline_string_size(toast, HORIZONTAL_ALIGNMENT_CENTER, tw, fs)
	var fade := minf(1.0, toast_t * 2.0) * minf(1.0, (5.0 - toast_t) * 6.0 + 0.2)
	var slide := (1.0 - minf(1.0, (5.0 - toast_t) * 5.0)) * -8.0 * u
	var top := (78.0 if Settings.show_compass else 20.0) * u + slide
	var r := Rect2(Vector2(size.x * 0.5 - tw * 0.5 - 16.0 * u, top), Vector2(tw + 32.0 * u, ts.y + 20.0 * u))
	UiStyle.draw_panel(self, r, Color(0.06, 0.07, 0.09, 0.72 * fade), 10.0, Color(UiStyle.AMBER, 0.35 * fade))
	draw_rect(Rect2(r.position + Vector2(0, 8.0 * u), Vector2(3.0 * u, r.size.y - 16.0 * u)), Color(UiStyle.AMBER, 0.9 * fade))
	draw_multiline_string(font, Vector2(r.position.x + 16.0 * u, r.position.y + 10.0 * u + font.get_ascent(fs)), toast, HORIZONTAL_ALIGNMENT_CENTER, tw, fs, -1, Color(UiStyle.CREAM, fade))
