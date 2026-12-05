// Burn / heat-distortion stand-in for flamer streams: refracts the already-rendered scene behind a
// camera-facing quad with scrolling noise, plus a faint orange heat glow.
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, blend_mix;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
instance uniform float intensity = 1.0;

float n2(vec2 p) {
	return fract(sin(dot(p, vec2(23.14, 91.7))) * 9137.3);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(n2(i), n2(i + vec2(1, 0)), f.x), mix(n2(i + vec2(0, 1)), n2(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 c = UV - 0.5;
	float mask = (1.0 - smoothstep(0.15, 0.5, length(c))) * clamp(intensity, 0.0, 1.0);
	vec2 off = vec2(vn(UV * 6.0 + vec2(0.0, -TIME * 3.0)), vn(UV * 6.0 + vec2(5.2, -TIME * 2.4))) - 0.5;
	vec3 bg = texture(screen_tex, SCREEN_UV + off * 0.025 * mask).rgb;
	ALBEDO = bg + vec3(1.0, 0.45, 0.12) * mask * 0.15;
	ALPHA = mask;
}
