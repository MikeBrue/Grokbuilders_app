// Spawn hive portal: swirling vortex disc (polar UV spiral), pixel-quantised, HDR emissive.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec3 color_a : source_color = vec3(0.65, 0.25, 1.0);
uniform vec3 color_b : source_color = vec3(0.35, 1.0, 0.55);
uniform float intensity = 2.5;

void fragment() {
	vec2 uv = floor(UV * 40.0) / 40.0 - 0.5;
	float r = length(uv) * 2.0;
	float a = atan(uv.y, uv.x);
	float sw = sin(a * 3.0 + r * 10.0 - TIME * 4.0) * 0.5 + 0.5;
	float m = (1.0 - smoothstep(0.75, 1.0, r));
	vec3 c = mix(color_a, color_b, sw * (1.0 - r));
	ALBEDO = c * m * (0.4 + sw * 0.9 + (1.0 - r) * 0.8) * intensity;
}
