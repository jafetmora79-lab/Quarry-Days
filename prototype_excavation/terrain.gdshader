shader_type spatial;
render_mode cull_back;
uniform sampler3D materials : filter_nearest, repeat_disable;
uniform vec3 grid_min;
uniform vec3 grid_size;
uniform vec3 colors[5];
uniform float half_size = 10.0;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void fragment() {
	vec3 inside = wp - wn * 0.1;
	int m = int(texture(materials, (inside - grid_min) / grid_size).r * 255.0 + 0.5);
	float big = noise(wp * 2.2);
	float fine = noise(wp * 11.0);
	vec3 c = colors[m] * (0.82 + 0.26 * big + 0.14 * fine);
	float rough = 0.95;
	if (m == 1) {
		c *= 0.9 + 0.22 * smoothstep(0.45, 0.65, noise(wp * 9.0));
	}
	if (m == 2) {
		c *= 0.88 + 0.24 * smoothstep(0.35, 0.65, noise(vec3(wp.x * 0.7, wp.y * 6.0, wp.z * 0.7)));
	}
	if (m == 3) {
		float speck = step(0.62, noise(wp * 13.0));
		c = mix(c * 0.8, vec3(1.0, 0.82, 0.35), speck);
		rough = 0.35;
		EMISSION = c * 0.12;
	}
	if (wp.y > -0.12 && wn.y > 0.75) {
		c = vec3(0.28, 0.48, 0.19) * (0.8 + 0.3 * big + 0.2 * fine);
		if (abs(wp.x) > half_size || abs(wp.z) > half_size) {
			c *= 0.75;
		}
	}
	ALBEDO = c;
	ROUGHNESS = rough;
}
