// Post pass over the 3D image (under the haze/HUD): HD-2D depth of field, light
// shafts and a colour grade.
//
// Depth of field (tilt-shift):
// In this fixed-pitch, low-angle perspective view, screen height tracks depth: the
// top of the screen is far away (land stretching to the horizon), the bottom is
// close to the lens. A sharp band follows the
// player's screen row; blur grows smoothly above it (far, strong) and below it
// (near, gentler). The blur is a golden-angle spiral gather (bokeh-like, bright
// texels bloom a little) with a radius per pixel, so the transition has no seams.
// Pixels inside the focus band take one texture read, so the cost is paid only
// where the image is actually blurred. Works in the Compatibility renderer.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float focus_y = 0.55;        // screen row of the focus plane (0 top .. 1 bottom)
uniform float focus_band = 0.28;     // half height of the fully sharp band
uniform float far_ramp = 0.42;       // distance above the band to reach full far blur
uniform float near_ramp = 0.34;
uniform float far_radius = 2.1;      // max blur radius in pixels (scaled by resolution)
uniform float near_radius = 1.6;
uniform float bokeh = 0.6;           // extra weight for bright samples
uniform float strength = 1.0;
uniform int taps = 16;               // samples per blurred pixel (quality)
// colour grade: cool lifted shadows, warm highlights, a gentle S-curve, calmer greens
uniform float grade = 1.0;
uniform float night = 0.0;
// light shafts: chunky diagonal sunbeams, strongest near trees with a low sun
uniform float shafts = 0.0;          // 0..1 overall strength
uniform float shaft_dir = -1.0;      // -1 = sun on the left (morning), +1 = right
uniform vec4 shaft_color : source_color = vec4(1.0, 0.86, 0.6, 1.0);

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

vec3 grade_color(vec3 c) {
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	// calmer, less neon greens: pull back saturation where green dominates
	float greenness = clamp((c.g - max(c.r, c.b)) * 3.0, 0.0, 1.0);
	c = mix(vec3(l), c, 1.0 - 0.16 * greenness);
	// split toning (night pushes everything a touch cooler)
	vec3 cool = mix(vec3(0.93, 0.99, 1.07), vec3(0.86, 0.93, 1.12), night);
	vec3 warm = mix(vec3(1.05, 1.01, 0.93), vec3(0.98, 1.0, 1.03), night);
	c *= mix(cool, warm, smoothstep(0.15, 0.75, l));
	// gentle S-curve for depth
	c = mix(c, c * c * (3.0 - 2.0 * c), 0.22);
	return c;
}

float shaft_mask(vec2 uv, vec2 px) {
	// chunky: evaluated on 4x4-pixel blocks and posterised to 3 levels
	vec2 q = floor(uv / (px * 4.0)) * px * 4.0;
	float aspect = px.y / px.x;
	vec2 p = vec2(q.x * aspect, q.y);
	float u = p.x * 0.8 + shaft_dir * p.y * 0.6;      // across the beams
	float t = TIME * 0.035;
	float b = sin(u * 9.0 + t * 6.0) * 0.5 + sin(u * 23.0 - t * 9.0 + 1.7) * 0.3 + sin(u * 4.0 + t * 3.0) * 0.4;
	b = smoothstep(0.35, 0.95, b);
	float fade = 1.0 - smoothstep(0.15, 1.05, q.y);     // beams pour in from the top
	// A fan of warm, broken light under the morning or evening canopy.
	float center = aspect * (shaft_dir < 0.0 ? .26 : .54);
	float gap = abs(u - center + sin(t*2.)*.025);
	float fan = 1.0 - smoothstep(.02,.16,gap);
	float s = max(b*.63,fan) * fade * fade;
	float slats = .62 + .23*sin(u*123.+t) + .15*sin(u*231.-t);
	return floor(s * slats * 9.0 + 0.5) / 9.0;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	// radius in pixels, scaled so the look is the same at 720p and 1440p
	float scale = (1.0 / SCREEN_PIXEL_SIZE.y) / 720.0;
	float r = coc(uv.y) * strength * scale;
	vec3 base = texture(screen_tex, uv).rgb;
	vec3 outc;
	if (r < 0.35) {
		outc = base;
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
		outc = acc / wsum;
	}
	if (shafts > 0.001) {
		float m = shaft_mask(uv, SCREEN_PIXEL_SIZE) * shafts;
		outc = 1.0 - (1.0 - outc) * (1.0 - shaft_color.rgb * m * 0.75);   // screen blend
	}
	if (grade > 0.001) {
		outc = mix(outc, grade_color(outc), grade);
	}
	COLOR = vec4(outc, 1.0);
}
