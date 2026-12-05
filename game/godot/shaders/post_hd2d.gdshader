// HD-2D post pass (canvas layer over the 3D sub-viewport): curve colour grade (lift/gain,
// saturation, contrast, warm highlights / cool shadows), vignette, film grain, and a screen-space
// tilt-shift blur used as the fallback when the renderer has no real depth of field.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec3 lift = vec3(0.02, 0.02, 0.05);
uniform vec3 gain = vec3(1.05, 1.0, 0.94);
uniform float saturation = 1.1;
uniform float contrast = 1.05;
uniform float split_tone = 0.06;
uniform float vignette = 0.4;
uniform float grain = 0.035;
uniform bool tilt_shift = false;
uniform float tilt_center = 0.56;
uniform float tilt_band = 0.24;
uniform float tilt_strength = 1.6;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 c;
	if (tilt_shift) {
		float d = max(0.0, abs(uv.y - tilt_center) - tilt_band);
		float lod = clamp(d * tilt_strength * 12.0, 0.0, 4.0);
		c = textureLod(screen_tex, uv, lod).rgb;
	} else {
		c = texture(screen_tex, uv).rgb;
	}
	c = c * gain + lift * (1.0 - c);
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c += mix(vec3(-0.6, -0.1, 0.8), vec3(0.8, 0.35, -0.6), smoothstep(0.2, 0.8, l)) * split_tone * 0.1;
	c = mix(vec3(l), c, saturation);
	c = (c - 0.5) * contrast + 0.5;
	vec2 v = uv - 0.5;
	v.x *= 1.3;
	c *= 1.0 - vignette * smoothstep(0.15, 0.75, length(v));
	float n = fract(sin(dot(FRAGCOORD.xy + fract(TIME * 7.13) * vec2(97.1, 31.7), vec2(12.9898, 78.233))) * 43758.5453);
	c += (n - 0.5) * grain;
	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
