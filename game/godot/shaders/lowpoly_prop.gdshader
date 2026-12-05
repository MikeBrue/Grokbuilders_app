// Flat-shaded low-poly props (rocks, crystals, pipes, trees...). Face normals from screen-space
// derivatives give the faceted diorama look; COLOR = per-instance tint, INSTANCE_CUSTOM.r = emission.
shader_type spatial;
render_mode diffuse_lambert_wrap;

uniform vec3 albedo : source_color = vec3(1.0);
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float roughness = 0.85;

varying vec4 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
}

void fragment() {
	NORMAL = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	ALBEDO = albedo * COLOR.rgb;
	EMISSION = emission_color * v_custom.r * 2.5;
	ROUGHNESS = roughness;
}
