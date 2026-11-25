shader_type spatial;
render_mode fog_disabled, specular_disabled, cull_disabled;
// Distant landscape: the colours come from the mesh (albedo only, no baked light); the sun, the sky ambient and the time of day light it like everything else.
// Atmospheric perspective is done here, because the world's exponential fog would swallow anything past a few hundred metres:
// the further a surface is, the more it takes the colour of the horizon sky.

uniform vec3 haze_color : source_color = vec3(0.62, 0.74, 0.95);
uniform float haze_near = 450.0;
uniform float haze_far = 3200.0;
uniform float haze_max = 0.82;
uniform float fill = 0.1;                    // a little cool sky fill so faces turned from the sun are blue-grey, never black; follows the daylight

varying float vdist;

void vertex() {
	vdist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float t = smoothstep(haze_near, haze_far, vdist);
	t = t * t * (3.0 - 2.0 * t);
	ALBEDO = mix(COLOR.rgb, haze_color, t * haze_max);
	EMISSION = ALBEDO * vec3(0.8, 0.95, 1.25) * fill;
	ROUGHNESS = 1.0;
}
