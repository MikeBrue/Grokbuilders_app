// HD-2D billboard sprite: Y-axis billboard (stays upright), texel snapping, nearest sampling,
// lit by the scene (sun + point lights, casts shadows) with a pixel rim light and an emission map.
// Per-instance effects: hit flash, dissolve (death/breach), cryo frost, burn glow, iridescence,
// selection highlight, tint. Used by Sprite3D via material_override (UVs come from Sprite3D frames).
shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, diffuse_lambert_wrap, specular_disabled, depth_prepass_alpha;

#include "res://shaders/inc/pixel_snap.gdshaderinc"
#include "res://shaders/inc/hit_flash.gdshaderinc"
#include "res://shaders/inc/dissolve.gdshaderinc"
#include "res://shaders/inc/frost.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform sampler2D emission_tex : source_color, filter_nearest, repeat_disable;
uniform vec3 cam_right = vec3(1.0, 0.0, 0.0); // main camera right axis (shadow passes reuse it)
uniform float pixel_size = 0.05;
uniform vec3 rim_color : source_color = vec3(1.0, 0.9, 0.7);
uniform float rim_strength = 0.55;
uniform vec2 rim_dir = vec2(1.0, -1.0);
uniform float emission_strength = 2.4;
uniform float normal_up_bias = 0.55;

instance uniform float flash = 0.0;
instance uniform float dissolve = 0.0;
instance uniform vec3 dissolve_color : source_color = vec3(1.0, 0.55, 0.2);
instance uniform float frost = 0.0;
instance uniform float burn = 0.0;
instance uniform float irid = 0.0;
instance uniform float highlight = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);

varying vec3 v_world;

vec3 hue_shift(vec3 c, float a) {
	const vec3 k = vec3(0.57735);
	float ca = cos(a);
	return c * ca + cross(k, c) * sin(a) + k * dot(k, c) * (1.0 - ca);
}

void vertex() {
	vec3 right = normalize(vec3(cam_right.x, 0.0, cam_right.z) + vec3(1e-5, 0.0, 0.0));
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 facing = normalize(cross(right, up));
	vec3 origin = snap_to_texel(MODEL_MATRIX[3].xyz, pixel_size);
	vec3 wp = origin + right * VERTEX.x + up * VERTEX.y;
	v_world = wp;
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
	vec3 n = normalize(facing + up * normal_up_bias);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void fragment() {
	vec2 tsize = vec2(textureSize(albedo_tex, 0));
	vec2 uv = texel_center_uv(UV, tsize);
	vec2 texel = floor(UV * tsize);
	vec4 c = texture(albedo_tex, uv);
	float a = c.a * tint.a;
	a *= dissolve_keep(texel, dissolve);
	vec3 col = c.rgb * tint.rgb;
	if (irid > 0.0) {
		col = mix(col, hue_shift(col, TIME * 0.9 + v_world.x * 0.35 + texel.y * 0.08), clamp(irid, 0.0, 1.0) * 0.6);
	}
	col = frost_overlay(col, texel, frost, TIME);
	col = hit_flash_albedo(col, flash);
	// pixel rim light: lit edge where the neighbouring texel toward the key light is empty
	float nb = texture(albedo_tex, uv + rim_dir / tsize).a;
	float rim = (1.0 - nb) * step(0.5, c.a) * rim_strength;
	// selection outline-ish glow: any empty 4-neighbour
	float edge = 0.0;
	edge = max(edge, 1.0 - texture(albedo_tex, uv + vec2(1.0, 0.0) / tsize).a);
	edge = max(edge, 1.0 - texture(albedo_tex, uv - vec2(1.0, 0.0) / tsize).a);
	edge = max(edge, 1.0 - texture(albedo_tex, uv + vec2(0.0, 1.0) / tsize).a);
	edge = max(edge, 1.0 - texture(albedo_tex, uv - vec2(0.0, 1.0) / tsize).a);
	vec3 em = texture(emission_tex, uv).rgb * emission_strength;
	em += rim_color * rim * 0.9;
	em += hit_flash_emission(flash);
	em += vec3(1.0, 0.85, 0.35) * highlight * edge * 1.8;
	float flick = 0.6 + 0.4 * sin(TIME * 22.0 + texel.y * 1.3 + texel.x * 0.7);
	em += vec3(1.0, 0.42, 0.08) * clamp(burn, 0.0, 1.0) * flick * (0.4 + 0.6 * step(0.5, fract(texel.y * 0.37 + TIME * 3.0)));
	em += dissolve_edge(texel, dissolve, dissolve_color);
	em += vec3(0.4, 0.75, 1.0) * frost * 0.25;
	ALBEDO = col;
	EMISSION = em;
	ROUGHNESS = 1.0;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
