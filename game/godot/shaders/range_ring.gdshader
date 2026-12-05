// Tower range / selection ring on the ground. Used as a flat quad (works on every renderer) when
// Decals are unavailable; animated dashes so it reads as UI, not terrain.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, depth_test_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.85, 0.35, 0.9);
uniform float width = 0.03;
uniform float fill_alpha = 0.06;
uniform float dashes = 48.0;

void fragment() {
	vec2 d = UV - 0.5;
	float r = length(d) * 2.0;
	float ang = atan(d.y, d.x) / 6.2831853 + 0.5;
	float dash = step(0.35, fract(ang * dashes - TIME * 0.6));
	float ring = step(1.0 - width, r) * step(r, 1.0) * mix(0.55, 1.0, dash);
	float fill = step(r, 1.0) * fill_alpha;
	ALBEDO = color.rgb;
	ALPHA = (ring + fill) * color.a;
}
