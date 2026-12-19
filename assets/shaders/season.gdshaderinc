// Seasons (see scripts/world/season_look.gd). Two globals drive every
// foliage surface:
//   season_grade.rgb  the colour foliage turns towards (times its luminance)
//   season_grade.a    how far it turns (0 in spring)
//   season_snow       snow cover on upward-facing foliage (winter)
// Only green pixels change, so paths, sand, rock, bark and clothes keep their look.
global uniform vec4 season_grade;
global uniform float season_snow;

float season_green(vec3 c) {
	return clamp((c.g - max(c.r * .86, c.b)) * 9., 0., 1.);
}

float season_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// c: albedo, w: how much of this pixel is foliage, up: 0..1 facing the sky,
// cell: a pixel-art cell id for the snow dither.
// k scales only the colour turn (ground turns less than canopies); snow
// cover is unaffected.
vec3 season_apply_k(vec3 c, float w, float up, vec2 cell, float k) {
	if (season_grade.a <= 0. && season_snow <= 0.) return c;
	float l = dot(c, vec3(.3, .59, .11));
	// Patches drift between gold, orange and rust (and stay a little greener in
	// places) so a turned season is not one flat tint.
	float v = season_hash(floor(cell / 9.));
	vec3 tint = season_grade.rgb * mix(vec3(1.), vec3(1.06, .74, .72), v * season_grade.a);
	c = mix(c, l * tint, season_grade.a * w * k * (.78 + .22 * season_hash(floor(cell / 23.) + 3.)));
	if (season_snow > 0.) {
		float n = season_hash(cell);
		float cover = season_snow * w * smoothstep(.45, .85, up);
		// Narrow dither band: settled snow reads as drifts, not static.
		float s = step(mix(.5, n, .5), cover * 1.3);
		vec3 snow = vec3(.86, .9, .97) * (.9 + .12 * season_hash(cell + 7.));
		c = mix(c, snow, s);
	}
	return c;
}

vec3 season_apply(vec3 c, float w, float up, vec2 cell) {
	return season_apply_k(c, w, up, cell, 1.);
}

// Ground cover (turf, grass blades): dries to olive and straw, not gold.
vec3 season_ground(vec3 c, float w, float up, vec2 cell) {
	return season_apply_k(c, w, up, cell, .55);
}

// Painted sprites have no normals: their highlights face the sky, so snow
// settles on the lit leaves and the shaded ones stay dark.
float season_lit(vec3 c) {
	return clamp(dot(c, vec3(.3, .59, .11)) * 1.9 + .05, 0., 1.);
}
