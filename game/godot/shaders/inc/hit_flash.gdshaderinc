// Hit flash: a short white-out when a unit/tower takes damage (driven by an instance uniform 0..1).
vec3 hit_flash_albedo(vec3 col, float amount) {
	return mix(col, vec3(1.0), clamp(amount, 0.0, 1.0) * 0.85);
}

vec3 hit_flash_emission(float amount) {
	return vec3(1.0, 0.96, 0.9) * clamp(amount, 0.0, 1.0) * 1.6;
}
