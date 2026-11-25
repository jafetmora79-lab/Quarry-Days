shader_type spatial;
render_mode fog_disabled, specular_disabled, cull_disabled;
// Distant landscape. The colours come from the mesh (albedo only: nothing baked in, and no emission); the sun, the sky ambient and the time of day light it
// like everything else. The world's exponential fog would swallow anything past a few hundred metres, so the atmospheric perspective is done here, but only as
// a soft, late veil: the haze starts far out and never exceeds `haze_max`, so snow, rock and gullies stay readable even on the furthest range. With distance the
// colours cool first, then blend toward the horizon colour while keeping the surface's own brightness structure.

uniform vec3 haze_color : source_color = vec3(0.62, 0.74, 0.95);
uniform float haze_near = 1100.0;
uniform float haze_far = 5200.0;
uniform float fog_density = 0.001;          // the world's own fog density, so the foothills and the forest nearby are hazed like the playable forest
uniform vec3 fog_color : source_color = vec3(0.55, 0.62, 0.72);
uniform float fog_cap = 0.42;               // but never more than this in clear weather: the far peaks must stay readable
uniform float haze_max = 0.58;

varying float vdist;

void vertex() {
	vdist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float t = smoothstep(haze_near, haze_far, vdist);
	vec3 c = COLOR.rgb;
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, mix(vec3(lum), c * vec3(0.9, 0.98, 1.12), 0.6), t * 0.7);
	float f = min(1.0 - exp(-fog_density * vdist), fog_cap);
	c = mix(c, fog_color, f);
	ALBEDO = mix(c, haze_color, t * haze_max);
	ROUGHNESS = 1.0;
}
