// Energy shield bubble (fresnel + hex shimmer + hit ripple). instance uniform `strength` = shield/max.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;

uniform vec3 color : source_color = vec3(0.25, 0.77, 1.0);
instance uniform float strength = 1.0;

void fragment() {
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec2 hx = UV * vec2(24.0, 12.0);
	vec2 g = abs(fract(hx + vec2(0.5 * floor(mod(hx.y, 2.0)), 0.0)) - 0.5);
	float hex = step(0.42, max(g.x, g.y));
	float shimmer = 0.5 + 0.5 * sin(TIME * 3.0 + UV.y * 30.0);
	ALBEDO = color * (fres * 1.8 + hex * 0.12 * shimmer * (0.3 + fres)) * clamp(strength, 0.15, 1.0);
}
