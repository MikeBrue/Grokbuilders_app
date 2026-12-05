// Texel-density helpers shared by every billboard sprite. All sprites use the same world pixel size,
// so 1 sprite texel is the same size on screen everywhere (HD-2D rule: no mixed pixel scales).
vec3 snap_to_texel(vec3 p, float px) {
	return vec3(round(p.x / px) * px, round(p.y / px) * px, round(p.z / px) * px);
}

// Texel-centre UV so nearest sampling never lands on a texel boundary while the camera moves.
vec2 texel_center_uv(vec2 uv, vec2 tex_size) {
	return (floor(uv * tex_size) + 0.5) / tex_size;
}
