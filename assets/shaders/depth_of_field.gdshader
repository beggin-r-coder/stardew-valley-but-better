// HD-2D depth of field (tilt-shift), drawn over the 3D image and under the haze/HUD.
//
// In this fixed-pitch orthographic view, screen height is depth: the top of the
// screen is far away, the bottom is close to the lens. A sharp band follows the
// player's screen row; blur grows smoothly above it (far, strong) and below it
// (near, gentler). The blur is a golden-angle spiral gather (bokeh-like, bright
// texels bloom a little) with a radius per pixel, so the transition has no seams.
// Pixels inside the focus band take one texture read, so the cost is paid only
// where the image is actually blurred. Works in the Compatibility renderer.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float focus_y = 0.55;        // screen row of the focus plane (0 top .. 1 bottom)
uniform float focus_band = 0.17;     // half height of the fully sharp band
uniform float far_ramp = 0.42;       // distance above the band to reach full far blur
uniform float near_ramp = 0.34;
uniform float far_radius = 7.0;      // max blur radius in pixels (scaled by resolution)
uniform float near_radius = 4.5;
uniform float bokeh = 0.6;           // extra weight for bright samples
uniform float strength = 1.0;
uniform int taps = 16;               // samples per blurred pixel (quality)

const float GOLDEN = 2.39996323;

float coc(float y) {
	float d = y - focus_y;
	if (abs(d) <= focus_band) {
		return 0.0;
	}
	if (d < 0.0) {
		float t = smoothstep(0.0, far_ramp, -d - focus_band);
		return t * far_radius;
	}
	float t = smoothstep(0.0, near_ramp, d - focus_band);
	return t * near_radius;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	// radius in pixels, scaled so the look is the same at 720p and 1440p
	float scale = (1.0 / SCREEN_PIXEL_SIZE.y) / 720.0;
	float r = coc(uv.y) * strength * scale;
	vec3 base = texture(screen_tex, uv).rgb;
	if (r < 0.35) {
		COLOR = vec4(base, 1.0);
	} else {
		vec3 acc = base;
		float wsum = 1.0;
		for (int i = 1; i < taps; i++) {
			float fi = float(i);
			float rr = sqrt(fi / float(taps)) * r;
			float a = fi * GOLDEN;
			vec2 o = vec2(cos(a), sin(a)) * rr * SCREEN_PIXEL_SIZE;
			vec2 suv = uv + o;
			// keep sharp foreground from leaking: sample's own blur limits its reach
			float rs = coc(suv.y) * strength * scale;
			float reach = smoothstep(rr - 1.0, rr + 1.0, rs + 0.5 * r);
			vec3 c = texture(screen_tex, clamp(suv, vec2(0.0), vec2(1.0))).rgb;
			float w = reach * (1.0 + bokeh * dot(c, vec3(0.3, 0.55, 0.15)));
			acc += c * w;
			wsum += w;
		}
		COLOR = vec4(acc / wsum, 1.0);
	}
}
