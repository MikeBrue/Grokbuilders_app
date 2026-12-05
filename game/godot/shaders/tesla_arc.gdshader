// Tesla lightning ribbon (geometry rebuilt every frame as a jagged camera-facing strip).
// UV.y = across the ribbon. Hot white core, coloured halo, fast flicker. HDR values feed the glow.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec3 core_color : source_color = vec3(0.95, 0.98, 1.0);
uniform vec3 halo_color : source_color = vec3(1.0, 0.93, 0.35);
uniform float intensity = 4.0;

void fragment() {
	float x = abs(UV.y - 0.5) * 2.0;
	float core = 1.0 - smoothstep(0.0, 0.25, x);
	float halo = 1.0 - smoothstep(0.1, 1.0, x);
	float flick = 0.7 + 0.3 * step(0.5, fract(sin(floor(TIME * 30.0) * 12.9898) * 43758.5));
	ALBEDO = (core_color * core * 1.6 + halo_color * COLOR.rgb * halo * 0.8) * intensity * flick * COLOR.a;
}
