// Cryo frost overlay: cold tint, crystalline sparkle texels and a pale rim while slowed.
vec3 frost_overlay(vec3 col, vec2 texel, float amount, float time) {
	if (amount <= 0.0) return col;
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 icy = mix(vec3(lum), vec3(0.62, 0.86, 1.0), 0.65) * 1.1;
	float h = fract(sin(dot(floor(texel / 2.0), vec2(12.9898, 78.233))) * 43758.5453);
	float sparkle = step(0.93, h) * (0.5 + 0.5 * sin(time * 6.0 + h * 40.0));
	return mix(col, icy + vec3(sparkle) * 0.6, clamp(amount, 0.0, 1.0) * 0.75);
}
