// Stylised pixel-art river (opaque, mobile friendly), drawn on a shared world grid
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
#include "res://assets/shaders/world_grid.gdshaderinc"

uniform vec4 shore : source_color = vec4(0.49, 0.79, 0.65, 1.0);
uniform vec4 shallow : source_color = vec4(0.19, 0.68, 0.64, 1.0);
uniform vec4 mid : source_color = vec4(0.09, 0.46, 0.57, 1.0);
uniform vec4 deep : source_color = vec4(0.11, 0.29, 0.45, 1.0);
uniform vec4 bed : source_color = vec4(0.30, 0.36, 0.30, 1.0);
uniform vec4 foam : source_color = vec4(0.88, 0.95, 0.92, 1.0);
uniform vec4 streak : source_color = vec4(0.42, 0.64, 0.68, 1.0);
uniform vec4 sparkle : source_color = vec4(1.0, 0.98, 0.86, 1.0);
uniform bool signed_depth = false;
uniform float flow_speed = 0.55;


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
	vec2 tx = floor(v_world.xz * ART_GRID);     // texel grid
	vec2 px = (tx + 0.5) / ART_GRID;            // texel centre (m)
	float t = TIME * flow_speed;
	float d = signed_depth ? clamp((COLOR.g-.5)*2.35,0.,1.) : COLOR.g;
	// depth bands with a texel dither on their borders
	float dd = d + (hash(floor(tx/vec2(4.,2.))) - 0.5) * 0.04 + (vnoise(px * 1.7 + vec2(0.0, t * 0.3)) - 0.5) * 0.1;
	vec3 col = dd < 0.06 ? shore.rgb : dd < 0.3 ? shallow.rgb : mix(mid.rgb,deep.rgb,floor(smoothstep(.49,.72,dd)*3.+.5)/3.);
	// Broken horizontal reflections, with broad jade shallows and pools of
	// blue shadow. The shorter horizontal pixels keep the surface level.
	vec2 lane = vec2(floor(tx.x/5.),tx.y);
	float ripples = vnoise(vec2(px.x*.84,px.y*3.3)+vec2(t*.47,-t*.52));
	float sky = vnoise(px*vec2(.41,.69)+vec2(t*.13,0.));
	float facets = floor((sky*.69+ripples*.31)*6.)/5.;
	col *= .8 + facets*.4;
	if (ripples > .65 && hash(lane) > .36) col = mix(col, streak.rgb, .28);
	if (ripples > .82 && dd>.16) col = mix(col,foam.rgb,.45);
	if (dd < .44 && vnoise(px*4.1)>.69) col = mix(col,bed.rgb,.42);
	// A broken lace edge and receding wavelets follow the actual bank.
	float lap = .051 + .033*sin(t*2.5+px.x*1.3+px.y)+.04*(ripples-.5);
	if (d < lap) col = mix(col,foam.rgb,.86);
	else if (abs(d-lap-.115)<.025 && ripples>.38) col = mix(col,foam.rgb,.58);
	// Sparse cross glints. Quantize the animation as well as the geometry.
	vec2 cell = floor(tx/17.);
	vec2 off = abs(mod(tx,17.)-vec2(8.))*vec2(1.,.58);
	float star = sin(floor(t*10.)*.47 + hash(cell)*62.8);
	if (d>.18 && hash(cell+9.)>.45 && star>.61 && min(off.x,off.y)<.5 && off.x+off.y<floor(4.4*star))
		col = sparkle.rgb;
	ALBEDO = col;
	ROUGHNESS = 0.35;
	SPECULAR = 0.3;
}
