// Tiny camera-facing HP / shield bar over units and towers (pixel style, drawn on top).
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled;

instance uniform float hp = 1.0;
instance uniform float shield = 0.0;
instance uniform vec4 bar_color : source_color = vec4(0.4, 0.9, 0.4, 1.0);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float x = floor(UV.x * 24.0) / 24.0;
	vec3 c = vec3(0.08, 0.06, 0.08);
	if (UV.y > 0.18 && UV.y < 0.82 && UV.x > 0.04 && UV.x < 0.96) {
		c = x < hp ? bar_color.rgb : vec3(0.25, 0.08, 0.08);
		if (shield > 0.0 && UV.y < 0.45 && x < shield) c = vec3(0.35, 0.85, 1.0);
	}
	ALBEDO = c;
	ALPHA = 0.95;
}
