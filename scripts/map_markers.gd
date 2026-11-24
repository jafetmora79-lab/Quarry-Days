extends Control
class_name MapMarkers
## Dots for the places the player knows (cabin, town) and the arrow for the player. A place not yet seen is only a faint arrow on the map's
## rim, so the way to town is never lost.

var hud: Hud

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if hud == null or hud.player == null:
		return
	var ctr := hud.map_center()
	var pp := hud.player.global_position
	var k := Hud.MAP_R / hud.map_radius
	for lm: Dictionary in hud.landmarks:
		var lp: Vector2 = lm["pos"]
		var off := Vector2(lp.x - pp.x, lp.y - pp.z)
		var col: Color = lm["col"]
		var known: bool = hud.fog == null or hud.fog.explored_at(lp.x, lp.y)
		if off.length() * k <= Hud.MAP_R - 6.0:
			if known:
				var q := ctr + off * k
				draw_circle(q, 6.0, Color(0, 0, 0, 0.8))
				draw_circle(q, 4.5, col)
		else:
			var dir := off.normalized()
			var q2 := ctr + dir * (Hud.MAP_R - 7.0)
			var side := Vector2(-dir.y, dir.x)
			var c2 := col if known else Color(col.r, col.g, col.b, 0.45)
			draw_colored_polygon(PackedVector2Array([q2 + dir * 8.0, q2 - dir * 4.0 + side * 6.0, q2 - dir * 4.0 - side * 6.0]), c2)
	var fwd := -hud.player.global_transform.basis.z
	var f := Vector2(fwd.x, fwd.z).normalized()
	var sd := Vector2(-f.y, f.x)
	draw_colored_polygon(PackedVector2Array([ctr + f * 9.0, ctr - f * 6.0 + sd * 6.0, ctr - f * 3.0, ctr - f * 6.0 - sd * 6.0]), Color(1, 1, 1))
