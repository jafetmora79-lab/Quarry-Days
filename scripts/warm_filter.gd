extends CanvasLayer
## The ambiance filter: a warm cinematic grade over the 3D view (shaders/warm_filter.gdshader). It sits on layer -1, so the HUD and menus draw on top of it, untouched.
## The warmth follows the time of day (full at sunrise and sunset, a little less at midday, quiet at night so moonlight stays cool) and eases off in a blizzard.
## F9 switches it on and off.

var game: Node = null
var mat: ShaderMaterial
var enabled := true
var _warmth := 1.0

func _init() -> void:
	layer = -1
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/warm_filter.gdshader") as Shader
	rect.material = mat
	add_child(rect)

func _process(delta: float) -> void:
	if game == null or not is_instance_valid(game) or game.get("s") == null:
		return
	var d: float = game.s.daylight()
	var t: float = game.s.time_of_day()
	var dusk := maxf(1.0 - clampf(absf(t - game.s.sunrise()) / 90.0, 0.0, 1.0), 1.0 - clampf(absf(t - game.s.sunset()) / 90.0, 0.0, 1.0))
	var target := lerpf(0.45, 0.62, clampf(d * 2.0, 0.0, 1.0)) + 0.38 * dusk       ## midday stays gentle (snow must not go yellow), golden hours get the full grade
	target *= 1.0 - 0.3 * float(game.get("storm"))
	_warmth = lerpf(_warmth, clampf(target, 0.0, 1.0), clampf(delta * 1.5, 0.0, 1.0))
	mat.set_shader_parameter("warmth", _warmth)
	mat.set_shader_parameter("strength", 1.0 if enabled else 0.0)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F9:
		enabled = not enabled
