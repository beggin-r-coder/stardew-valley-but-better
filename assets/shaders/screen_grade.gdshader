// Full-screen atmosphere pass (drawn under the HUD):
// * aerial-perspective haze toward the top of the screen (= farther away in this
//   top-down view), tinted with the current sky/fog colour -> depth in ortho view
// * soft vignette, stronger at night
// * smooth (undithered) low-strength gradients: a colour grade, not a pixel effect
shader_type canvas_item;

uniform vec4 haze_color : source_color = vec4(0.62, 0.74, 0.8, 1.0);
uniform float haze_strength = 0.16;
uniform float vignette = 0.28;
uniform float night = 0.0;

float bayer(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[x + y * 4] + 0.5) / 16.0;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float haze = pow(1.0 - uv.y, 2.2) * haze_strength * (1.0 - night * 0.5);
	vec2 c = uv - 0.5;
	c.x *= 1.4;
	float v = smoothstep(0.35, 0.95, length(c)) * (vignette + night * 0.25);
	// premultiplied-style: haze lightens toward the sky colour, vignette darkens
	vec3 col = mix(vec3(0.0), haze_color.rgb, haze / max(haze + v, 0.001));
	COLOR = vec4(col, clamp(haze + v, 0.0, 0.6));
}
