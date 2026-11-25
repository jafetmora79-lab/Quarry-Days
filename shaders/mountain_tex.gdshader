shader_type spatial;
render_mode fog_disabled, specular_disabled, cull_disabled;
// The Meshy mountain range, hazed with distance exactly like shaders/mountain.gdshader (soft, late, never total), but coloured by the painted texture instead of by vertex
// colours. No emission: the sun, the sky ambient and the time of day light it like everything else.

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_disable;
uniform vec3 haze_color : source_color = vec3(0.62, 0.74, 0.95);
uniform float haze_near = 1100.0;
uniform float haze_far = 5200.0;
uniform float fog_density = 0.001;          // the world's own fog density, so the foothills and the forest nearby are hazed like the playable forest
uniform vec3 fog_color : source_color = vec3(0.55, 0.62, 0.72);
uniform float fog_cap = 0.42;               // but never more than this in clear weather: the far peaks must stay readable
uniform float haze_max = 0.5;
uniform float tint_strength = 0.0;
uniform vec3 tint : source_color = vec3(0.86, 0.93, 1.1);
uniform float rock_contrast = 0.9;         // exposed rock is pushed to a slate grey so it stays readable against the snow
uniform vec3 slate : source_color = vec3(0.27, 0.29, 0.33);
uniform float saturation = 0.72;            // the painted texture is much bluer than natural rock and snow: pull it back toward grey

varying float vdist;
varying float wup;                          // how much a face points up: steep faces are bare rock, snow holds only on gentler ground

void vertex() {
	vdist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	wup = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

void fragment() {
	float t = smoothstep(haze_near, haze_far, vdist);
	vec3 c = texture(albedo_tex, UV).rgb;
	c = mix(c, c * tint, tint_strength);
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(lum), c, saturation);
	float rk = max(1.0 - smoothstep(0.45, 0.84, lum), 0.85 * (1.0 - smoothstep(0.25, 0.7, abs(wup))));
	c = mix(c, slate * (0.7 + 0.7 * lum), rk * rock_contrast);
	c *= mix(1.0, 0.88, smoothstep(0.6, 0.9, lum));         // and the snow is not allowed to glare
	c = mix(c, mix(vec3(lum), c * vec3(0.92, 0.98, 1.06), 0.6), t * 0.7);
	float f = min(1.0 - exp(-fog_density * vdist), fog_cap);
	c = mix(c, fog_color, f);
	ALBEDO = mix(c, haze_color, t * haze_max);
	ROUGHNESS = 1.0;
}
