shader_type spatial;
render_mode specular_disabled, cull_disabled;
// The cheap far pines (vertex-coloured). Same sun, ambient and shadows as every other material; only the colour changes with distance, as in real air: contrast and
// saturation fall away and a blue-grey creeps in, so distant forests recede without the white fog that was removed earlier. The world's own fog still applies on top.

uniform vec3 tint = vec3(1.0, 1.0, 1.0);
uniform vec3 haze_color : source_color = vec3(0.42, 0.5, 0.6);
uniform float haze_start = 40.0;
uniform float haze_end = 500.0;
uniform float desaturate = 0.7;          // how much of the colour is gone at haze_end
uniform float flatten = 0.35;            // how much of the contrast is gone at haze_end
uniform float haze_mix = 0.5;            // how much blue-grey is mixed in at haze_end

varying float vdist;

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / vec3(1.055), vec3(2.4)), c / vec3(12.92), vec3(lessThan(c, vec3(0.04045))));
}

void vertex() {
	vdist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec3 c = srgb_to_linear(COLOR.rgb) * tint;
	float t = 1.0 - exp(-max(vdist - haze_start, 0.0) / (haze_end * 0.45));      // atmosphere builds quickly with the first few hundred metres and then levels off
	float lum = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(c, vec3(lum), t * desaturate);
	c = mix(c, vec3(0.16, 0.18, 0.21), t * flatten);
	c = mix(c, haze_color, t * haze_mix);
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
