// Blocky diorama terrain (MultiMesh of boxes). Top faces: grass/stone with per-cell variation and a
// pixel-scale noise texture; side faces: layered cliff strata. Creep (organic overlay near the
// spawn hive) comes from INSTANCE_CUSTOM.b. COLOR carries the per-cell tint.
shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;

uniform vec3 top_a : source_color = vec3(0.37, 0.56, 0.24);
uniform vec3 top_b : source_color = vec3(0.47, 0.65, 0.29);
uniform vec3 side_a : source_color = vec3(0.48, 0.35, 0.26);
uniform vec3 side_b : source_color = vec3(0.27, 0.2, 0.15);
uniform vec3 trench : source_color = vec3(0.35, 0.27, 0.2);
uniform vec3 creep : source_color = vec3(0.48, 0.25, 0.63);
uniform float texel = 0.125; // world size of one "pixel" of ground texture (8 texels per tile)

varying vec3 v_wpos;
varying vec3 v_wnorm;
varying vec4 v_custom;

float hash2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_custom = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 px = floor(v_wpos.xz / texel);
	float n = hash2(px);
	float kind = v_custom.r; // 0 ground, 1 trench, 2 outer cliffs
	vec3 col;
	if (v_wnorm.y > 0.5) {
		if (kind > 0.5 && kind < 1.5) {
			col = trench * (0.85 + 0.25 * n);
			col *= 1.0 - 0.25 * step(0.92, hash2(px * 1.7)); // pebbles
		} else {
			col = mix(top_a, top_b, step(0.5, v_custom.g)) * (0.88 + 0.2 * n);
			// tuft / speckle texels
			col = mix(col, top_b * 1.25, step(0.94, hash2(px + 3.1)) * 0.6);
			// darker cell border (reads as tiles in the diorama)
			vec2 f = fract(v_wpos.xz);
			float border = step(f.x, 0.04) + step(0.96, f.x) + step(f.y, 0.04) + step(0.96, f.y);
			col *= 1.0 - 0.12 * clamp(border, 0.0, 1.0);
			float cr = v_custom.b;
			if (cr > 0.0) {
				float vein = step(0.62, hash2(floor(v_wpos.xz / (texel * 2.0)) + 7.0));
				col = mix(col, creep * (0.7 + 0.5 * vein), clamp(cr, 0.0, 1.0) * 0.85);
				EMISSION = creep * vein * cr * 0.35;
			}
		}
		if (kind > 1.5) col *= 0.7;
	} else {
		float band = step(0.5, fract(v_wpos.y * 1.6 + hash2(vec2(floor(v_wpos.x), floor(v_wpos.z))) * 0.3));
		col = mix(side_a, side_b, band * 0.6) * (0.9 + 0.15 * hash2(floor(vec2(v_wpos.x + v_wpos.z, v_wpos.y) / texel)));
		// lip of grass on the top edge of cliffs
		col = mix(col, top_a * 0.8, step(-0.08, v_wpos.y - v_custom.a) * step(kind, 0.5));
		col *= mix(0.45, 1.0, clamp((v_wpos.y + 3.0) / 4.0, 0.0, 1.0)); // darker toward the abyss
	}
	ALBEDO = col * COLOR.rgb;
	ROUGHNESS = 0.92;
}
