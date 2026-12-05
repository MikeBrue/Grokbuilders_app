// Breach gate core: pulsing energy orb with fresnel rim; pulse speeds up as the breach count rises.
shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 color : source_color = vec3(1.0, 0.25, 0.2);
uniform float pressure = 0.0; // 0..1 breached / quota (set by the view)

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float pulse = 0.6 + 0.4 * sin(TIME * (2.0 + pressure * 10.0));
	vec2 g = floor(UV * vec2(32.0, 16.0));
	float sp = step(0.9, fract(sin(dot(g, vec2(3.7, 9.1)) + floor(TIME * 8.0)) * 437.5));
	ALBEDO = color * (0.6 + fres * 2.5 + sp * 0.8) * pulse * (1.5 + pressure * 2.0);
}
