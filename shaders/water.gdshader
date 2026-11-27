shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
// River, lake and waterfall water in the world's chunky pixel style (notes 23, 25, 26). Cheap: no screen or depth reads.
// The mesh tells the shader what it needs in its vertex colour:  r = how deep the water is there (0 at the shore, 1 at 1.6 m and more),
// g = how fast it flows (1 = the river, 0 = the still lake), b = churned water (white foam below the waterfall).
// UV.y runs downstream in metres / 4, so the streaks drift with the current; UV.x runs across.

uniform vec3 deep_col : source_color = vec3(0.07, 0.15, 0.2);
uniform vec3 shallow_col : source_color = vec3(0.26, 0.38, 0.42);       // cold winter water: grey-green-blue, not tropical cyan
uniform vec3 foam_col : source_color = vec3(0.86, 0.91, 0.95);
uniform float flow_speed = 0.55;
uniform float fall = 0.0;            // 1 on the waterfall sheet: fast, streaky, mostly white
uniform float pixels = 24.0;         // texels per UV unit: the same chunky look as the pixel textures

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float depth = COLOR.r;
	float flow = COLOR.g;
	float churn = COLOR.b;
	vec2 uv = floor(UV * pixels) / pixels;                      // snap to the pixel grid
	float spd = flow_speed * (flow + fall * 5.0);
	vec2 a = uv * vec2(9.0, 2.2) + vec2(0.0, -TIME * spd);
	vec2 b = uv * vec2(17.0, 4.5) + vec2(3.1, -TIME * spd * 1.6);
	float n1 = vnoise(a);
	float n2 = vnoise(b);
	float still = vnoise(uv * 6.0 + vec2(TIME * 0.05, TIME * 0.03));          // the lake: slow, broad ripples
	float n = mix(still, n1 * 0.6 + n2 * 0.4, clamp(flow + fall, 0.0, 1.0));
	vec3 c = mix(shallow_col, deep_col, smoothstep(0.0, 1.0, depth));
	float streak = smoothstep(0.62, 0.82, n) * (0.35 + 0.65 * clamp(flow + fall, 0.0, 1.0));      // the light catching the ripples
	c += vec3(0.1, 0.13, 0.14) * streak;
	float shore = 1.0 - smoothstep(0.04, 0.2 + 0.08 * n2, depth);              // a thin white line where the water meets the bank
	float foam = max(shore * 0.8, clamp(churn * (0.55 + 0.6 * n), 0.0, 1.0));
	foam = max(foam, fall * smoothstep(0.38, 0.62, n1 * 0.7 + n2 * 0.5));
	c = mix(c, foam_col, clamp(foam, 0.0, 1.0));
	c = mix(c, foam_col * 0.92, fall * 0.45);
	ALBEDO = c;
	ROUGHNESS = mix(0.38, 0.8, clamp(foam, 0.0, 1.0));
	SPECULAR = 0.3;
	METALLIC = 0.0;
	NORMAL_MAP = vec3(0.5 + (n1 - 0.5) * 0.35, 0.5 + (n2 - 0.5) * 0.35, 1.0);
}
