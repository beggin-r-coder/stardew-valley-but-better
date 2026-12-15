// Enemy attack telegraph: a flat danger shape on the ground that fills as the
// attack charges. shape 0 = circle, 1 = rectangle (charge lane), 2 = cone.
// Pixel-quantised in world space (48 px/m) with a 2x2 dither so it matches the art.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.32, 0.22, 1.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform int shape = 0;
uniform float cone_half_angle = 0.8;
uniform vec2 px_count = vec2(48.0);  // texels across the quad's 0..1 UV per axis (size * 24 px/m)
uniform float alpha = 0.75;

float bayer2(vec2 p) {
	int x = int(mod(p.x, 2.0));
	int y = int(mod(p.y, 2.0));
	return float(x * 2 + y * 3 - (x * y) * 4 + 1) / 5.0;
}

void fragment() {
	vec2 g = (floor(UV * px_count) + 0.5) / px_count;   // pixel-snap (texel centres)
	vec2 c = g * 2.0 - 1.0;                           // -1..1
	float inside = 0.0;
	float edge = 0.0;
	float fillv = 0.0;
	vec2 pxv = 2.0 / px_count;
	float pxs = max(pxv.x, pxv.y);
	if (shape == 0) {
		float r = length(c);
		inside = step(r, 1.0);
		edge = inside * step(1.0 - pxs * 1.5, r);
		fillv = step(r, progress);
	} else if (shape == 1) {
		inside = step(abs(c.x), 1.0) * step(abs(c.y), 1.0);
		edge = inside * max(step(1.0 - pxv.x * 1.5, abs(c.x)), step(1.0 - pxv.y * 1.5, abs(c.y)));
		fillv = step(1.0 - g.y, progress);   // fills from the near end (v = 1) outwards
	} else {
		float r = length(vec2(c.x, g.y));
		float ang = abs(atan(c.x, g.y));
		inside = step(r, 1.0) * step(ang, cone_half_angle);
		edge = inside * step(1.0 - pxs * 1.5, r);
		fillv = step(r, progress);
	}
	if (inside < 0.5) {
		discard;
	}
	float a = edge > 0.5 ? 1.0 : (fillv > 0.5 ? 0.55 : 0.22);
	// dither the faint interior so it never reads as a flat smear
	if (edge < 0.5 && fillv < 0.5 && bayer2(floor(UV * px_count)) > 0.5) {
		discard;
	}
	ALBEDO = mix(color.rgb, vec3(1.0, 0.9, 0.7), edge * 0.5);
	ALPHA = a * alpha;
}
