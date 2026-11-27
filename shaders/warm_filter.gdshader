shader_type canvas_item;
// Warm cinematic grade over the 3D view only (the HUD sits on a layer above and is not touched).
// Shadows go to a warm brown instead of blue, highlights to cream-gold, a gentle S-curve, a soft halation around bright snow and sky,
// a warm vignette and a whisper of film grain. Cheap: one screen read plus one blurred read, no loops.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength : hint_range(0.0, 1.0) = 1.0;     // 0 = untouched picture
uniform float warmth : hint_range(0.0, 1.0) = 1.0;       // driven by the time of day: full at golden hours, quieter at night
uniform vec3 shadow_tint : source_color = vec3(0.33, 0.20, 0.13);
uniform vec3 highlight_tint : source_color = vec3(1.0, 0.86, 0.66);
uniform float saturation = 1.06;
uniform float contrast = 1.07;
uniform float halation = 0.22;
uniform float vignette = 0.34;
uniform float grain = 0.016;

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

void fragment() {
	vec3 src = texture(screen_tex, SCREEN_UV).rgb;
	vec3 c = src;
	// soft halation: the blurred bright parts bleed a warm glow into their surroundings. A wide blur (mip 5, ~32 px), so only big bright areas (snow fields, sky)
	// glow; a single snowflake close to the camera averages out to nothing instead of blooming into a glowing ball.
	vec3 blur = textureLod(screen_tex, SCREEN_UV, 5.0).rgb;
	c += max(blur - 0.78, 0.0) * halation * 1.3 * vec3(1.0, 0.72, 0.45);
	// S-curve around mid grey
	c = (c - 0.5) * contrast + 0.5;
	// split toning: warm brown in the shadows, cream-gold in the highlights
	float l = luma(c);
	vec3 shade = mix(vec3(1.0), shadow_tint * 2.6, (1.0 - smoothstep(0.0, 0.55, l)) * 0.55 * warmth);
	vec3 light = mix(vec3(1.0), highlight_tint, smoothstep(0.35, 1.0, l) * 0.6 * warmth);
	c *= shade * light;
	// overall warm cast
	c *= mix(vec3(1.0), vec3(1.04, 0.985, 0.90), warmth);
	// saturation
	c = mix(vec3(luma(c)), c, saturation);
	// vignette (warm dark corners)
	vec2 q = SCREEN_UV - 0.5;
	float v = smoothstep(0.30, 0.95, length(q * vec2(1.0, 0.85)));
	c = mix(c, c * vec3(0.62, 0.52, 0.45), v * vignette);
	// film grain
	float g = fract(sin(dot(SCREEN_UV * vec2(1280.0, 720.0) + TIME, vec2(12.9898, 78.233))) * 43758.5453);
	c += (g - 0.5) * grain;
	COLOR = vec4(mix(src, clamp(c, 0.0, 1.0), strength), 1.0);
}
