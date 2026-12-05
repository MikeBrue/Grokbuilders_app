// The enemy path ribbon in the trench: packed dirt with wheel ruts plus an animated energy flow
// (chevrons streaming toward the breach). UV.x = distance along the path (world units), UV.y = across.
shader_type spatial;
render_mode diffuse_lambert_wrap;

uniform vec3 dirt : source_color = vec3(0.35, 0.27, 0.2);
uniform vec3 flow_color : source_color = vec3(1.0, 0.72, 0.3);
uniform float flow_strength = 0.4;
uniform float flow_speed = 1.6;
uniform float texel = 0.125;

float h(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 15731.743);
}

void fragment() {
	vec2 px = floor(vec2(UV.x, UV.y * 1.7) / texel);
	float across = abs(UV.y - 0.5) * 2.0;
	vec3 col = dirt * (0.85 + 0.25 * h(px));
	col *= 1.0 - 0.18 * step(0.55, across) * step(across, 0.7); // ruts
	col *= 1.0 - 0.3 * smoothstep(0.8, 1.0, across);              // shaded edges
	// chevrons
	float s = UV.x * 0.8 - TIME * flow_speed * 0.8;
	float chev = fract(s - across * 0.35);
	float c = step(0.85, chev) * step(across, 0.55);
	float core = (1.0 - smoothstep(0.0, 0.25, across)) * (0.5 + 0.5 * sin(UV.x * 3.0 - TIME * flow_speed * 4.0));
	vec3 em = flow_color * (c * 0.9 + core * 0.35) * flow_strength;
	ALBEDO = col;
	EMISSION = em;
	ROUGHNESS = 0.95;
}
