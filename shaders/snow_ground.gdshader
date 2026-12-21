shader_type spatial;
render_mode specular_disabled;
// Fresh snow for the ground and the heaps: the pixel texture kept faint, soft wind-shaped swells in the light, and a few glints close by.
uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 tint = vec3(1.08, 1.09, 1.12);
uniform float grain = 0.3;       // how strongly the pixel texture shows (1.0 = as it was)

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float swell(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec3 t = texture(tex, wpos.xz * 0.09).rgb;
	vec3 avg = max(textureLod(tex, vec2(0.5), 12.0).rgb, vec3(0.05));
	vec3 col = COLOR.rgb * tint * avg * mix(vec3(1.0), t / avg, grain) * 1.04;
	vec2 p = wpos.xz * 0.55;
	float dx = swell(p + vec2(0.15, 0.0)) - swell(p - vec2(0.15, 0.0));
	float dz = swell(p + vec2(0.0, 0.15)) - swell(p - vec2(0.0, 0.15));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-dx, 0.0, -dz, 0.0)).xyz * 0.9);
	float near = 1.0 - smoothstep(6.0, 22.0, length(VERTEX));
	float glint = step(0.994, hash(floor(wpos.xz * 16.0))) * near;
	ALBEDO = col * (1.0 + 0.45 * glint);
	ROUGHNESS = 1.0;
}
