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
uniform float frost : hint_range(0.0, 1.0) = 0.0;       // how cold the player is (Survival.shiver): ice creeps in from the screen edges. Shown even with the grade off (F9).

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) { v += a * vnoise(p); p = p * 2.03 + vec2(17.0, 9.0); a *= 0.5; }
	return v;
}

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
	vec3 outc = mix(src, clamp(c, 0.0, 1.0), strength);
	// frost at the edges of the view while shivering (note 29): frozen crystals grow in from the corners, the picture behind them blurs and goes icy white-blue
	if (frost > 0.002) {
		float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
		vec2 fp = SCREEN_UV * vec2(aspect, 1.0);
		float n = fbm(fp * 7.0);
		float ridge = 1.0 - abs(vnoise(fp * 38.0 + n * 6.0) * 2.0 - 1.0);       // thin bright veins, like feathers of ice on a window
		float r = length((SCREEN_UV - 0.5) * vec2(1.0, 0.9)) * 2.0;           // 0 in the middle, ~1.35 in the corners
		float reach = 1.18 - 0.62 * frost;                                     // more cold, further in
		float edge = smoothstep(reach, reach + 0.28, r + (n - 0.5) * 0.45);
		vec3 behind = textureLod(screen_tex, SCREEN_UV + (n - 0.5) * 0.012 * edge, 2.5).rgb;
		vec3 ice = mix(behind, vec3(0.84, 0.92, 1.0), 0.5) + vec3(0.18, 0.22, 0.26) * pow(ridge, 6.0);
		outc = mix(outc, ice, clamp(edge * (0.55 + 0.45 * frost), 0.0, 0.92));
		// the whole picture goes a little colder and greyer
		outc = mix(outc, vec3(luma(outc)) * vec3(0.9, 0.97, 1.08), 0.3 * frost);
	}
	COLOR = vec4(clamp(outc, 0.0, 1.0), 1.0);
}
