// Stylised pixel-art river (opaque, mobile friendly), drawn on a chunky 16 px/m grid
// to match the trees.
// COLOR.r = distance-from-centre factor, COLOR.g = true water depth over the terrain
// (0 at the shoreline .. 1 at 1.2 m, baked by the region builder), UV.x = flow
// distance along the river.
// * posterised depth bands (sandy shallows -> teal -> deep blue), dithered borders
// * pebbles on the riverbed show through the shallows
// * foam that laps at the real shoreline, plus a broken second line
// * thin flow streaks drifting downstream, sun glints in open water
shader_type spatial;
render_mode specular_disabled, cull_disabled;

uniform vec4 shore : source_color = vec4(0.36, 0.50, 0.42, 1.0);
uniform vec4 shallow : source_color = vec4(0.20, 0.42, 0.45, 1.0);
uniform vec4 mid : source_color = vec4(0.13, 0.31, 0.40, 1.0);
uniform vec4 deep : source_color = vec4(0.08, 0.20, 0.31, 1.0);
uniform vec4 bed : source_color = vec4(0.30, 0.36, 0.30, 1.0);
uniform vec4 foam : source_color = vec4(0.88, 0.95, 0.92, 1.0);
uniform vec4 streak : source_color = vec4(0.42, 0.64, 0.68, 1.0);
uniform vec4 sparkle : source_color = vec4(1.0, 0.98, 0.86, 1.0);
uniform float flow_speed = 0.55;
uniform float texels_per_meter = 16.0;

varying vec3 v_world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 tx = floor(v_world.xz * texels_per_meter);     // texel grid
	vec2 px = (tx + 0.5) / texels_per_meter;            // texel centre (m)
	float t = TIME * flow_speed;
	float d = COLOR.g;
	// depth bands with a texel dither on their borders
	float dd = d + (hash(tx) - 0.5) * 0.08 + (vnoise(px * 1.7 + vec2(0.0, t * 0.3)) - 0.5) * 0.1;
	vec3 col = dd < 0.06 ? shore.rgb : dd < 0.3 ? shallow.rgb : dd < 0.6 ? mid.rgb : deep.rgb;
	// riverbed pebbles through the shallows
	if (dd < 0.32) {
		float pb = vnoise(px * 3.1);
		if (pb > 0.7) {
			col = mix(col, bed.rgb, 0.45);
		}
	}
	// flow streaks: thin 1-texel lines drifting downstream (along -z)
	float col_sel = hash(vec2(tx.x, 7.0));
	if (col_sel > 0.8 && dd > 0.25) {
		float s = vnoise(vec2(tx.x * 0.37, (px.y + t * 1.6) * 2.4));
		if (s > 0.8) {
			col = mix(col, streak.rgb, 0.55);
		}
	}
	// shoreline foam: a lapping band at the waterline and a broken line just outside it
	float lap = 0.025 + 0.015 * sin(t * 2.2 + px.y * 1.3) + (vnoise(px * 2.6 + vec2(t, 0.0)) - 0.5) * 0.02;
	if (d < lap) {
		col = foam.rgb;
	} else if (abs(d - lap - 0.045) < 0.01 && vnoise(px * 4.0 + vec2(0.0, -t)) > 0.5) {
		col = mix(col, foam.rgb, 0.75);
	}
	// sun glints in open water
	float sp = step(0.93, vnoise(px * 5.0 + vec2(-t * 2.0, t))) * step(0.4, d);
	col = mix(col, sparkle.rgb, sp * 0.85);
	ALBEDO = col;
	ROUGHNESS = 0.35;
	SPECULAR = 0.3;
}
