extends Control
class_name MapDisc
## The round map picture. A small shader darkens the parts of the world the player has not been to yet, using the FogMap texture.

const CODE := "
shader_type canvas_item;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform vec2 player_xz;
uniform float map_radius;
uniform float world_size;
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 w = player_xz + (UV - vec2(0.5)) * 2.0 * map_radius;
	vec2 f = w / world_size + vec2(0.5);
	float e = texture(fog_tex, f).r;
	float k = smoothstep(0.1, 0.65, e);
	vec3 dark = vec3(0.06, 0.07, 0.1);
	COLOR = vec4(mix(dark, c.rgb, k), 1.0);
}
"

var hud: Hud
var mat: ShaderMaterial

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = CODE
	mat = ShaderMaterial.new()
	mat.shader = sh
	material = mat

func _process(_delta: float) -> void:
	if hud == null or hud.player == null or hud.fog == null:
		return
	mat.set_shader_parameter("fog_tex", hud.fog.tex)
	mat.set_shader_parameter("player_xz", Vector2(hud.player.global_position.x, hud.player.global_position.z))
	mat.set_shader_parameter("map_radius", hud.map_radius)
	mat.set_shader_parameter("world_size", FogMap.WORLD)
	queue_redraw()

func _draw() -> void:
	if hud == null or hud.map_tex == null:
		return
	var ctr := hud.map_center()
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 64:
		var a := TAU * i / 64.0
		pts.append(ctr + Vector2(cos(a), sin(a)) * Hud.MAP_R)
		uvs.append(Vector2(0.5 + 0.5 * cos(a), 0.5 + 0.5 * sin(a)))
	draw_colored_polygon(pts, Color.WHITE, uvs, hud.map_tex)
