// Pixelated dissolve for deaths / breaches: per-texel hash threshold + glowing edge.
float dissolve_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// 1.0 = keep the texel, 0.0 = dissolved. `texel` is the integer texel coordinate.
float dissolve_keep(vec2 texel, float amount) {
	if (amount <= 0.0) return 1.0;
	// bias upward so the sprite dissolves from the feet toward the head (rises like ash)
	float n = dissolve_hash(texel) * 0.75 + 0.25 * (1.0 - fract(texel.y / 32.0));
	return step(amount, n);
}

vec3 dissolve_edge(vec2 texel, float amount, vec3 edge_color) {
	if (amount <= 0.0) return vec3(0.0);
	float n = dissolve_hash(texel) * 0.75 + 0.25 * (1.0 - fract(texel.y / 32.0));
	float e = step(n, amount + 0.12) * step(amount, n);
	return edge_color * e * 3.0;
}
