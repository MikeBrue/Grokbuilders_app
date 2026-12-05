// Organic creep spreading from the spawn hive: a ground-hugging transparent overlay with veins
// that pulse slowly. Drawn on a flat quad just above the ground (a shader "decal" that also works
// on the Compatibility renderer).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform vec3 creep_color : source_color = vec3(0.48, 0.25, 0.63);
uniform float texel_count = 64.0;

float h(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = floor(UV * texel_count) / texel_count; // pixelated
	vec2 d = uv - 0.5;
	float r = length(d) * 2.0;
	float n = vnoise(uv * 9.0) * 0.6 + vnoise(uv * 23.0) * 0.4;
	float mask = (1.0 - smoothstep(0.35, 1.0, r + (n - 0.5) * 0.6));
	float vein = smoothstep(0.47, 0.5, abs(fract(n * 4.0) - 0.5)) ;
	float pulse = 0.65 + 0.35 * sin(TIME * 1.7 - r * 6.0);
	ALBEDO = creep_color * (0.35 + vein * pulse * 1.4);
	ALPHA = mask * (0.55 + vein * 0.35);
}
