// Ground shockwave ring (mortar splash, pulse / EMP rings, tower deaths). Drawn by a MultiMesh of flat
// quads: INSTANCE_CUSTOM.x = progress 0..1, COLOR = tint. Pixelated ring with a bright leading edge.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform float pixels = 48.0;

varying vec4 v_custom;
varying vec4 v_color;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	v_color = COLOR;
}

void fragment() {
	vec2 uv = floor(UV * pixels) / pixels + 0.5 / pixels;
	float r = length(uv - 0.5) * 2.0;
	float p = clamp(v_custom.x, 0.0, 1.0);
	float ring = smoothstep(p - 0.18, p, r) * (1.0 - smoothstep(p, p + 0.05, r));
	float fill = (1.0 - smoothstep(0.0, p, r)) * 0.15;
	float fade = 1.0 - p;
	ALBEDO = v_color.rgb * (ring * 2.6 + fill) * fade * 2.0;
}
