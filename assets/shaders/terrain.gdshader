// Pixel-art terrain with real per-pixel relief.
// * Blend material weights at the world pixel scale, keeping the source art sharp.
//   Vertex COLOR: r = dirt path, g = forest floor, b = riverbank sand, a = lush grass.
// * Each terrain texture stores a height map in its alpha channel; the shader derives
//   a per-texel normal from it so the sun, moon and campfires light pebbles, leaf
//   litter, grass clumps and rock ledges (shadow sides darken as the sun moves).
// * Baked ambient occlusion (UV.x, from the region builder) grounds trees, rocks
//   and buildings; macro colour variation breaks up tiling; drifting cloud shadows
//   (shared with sprites, see cloud_shadows.gdshaderinc) add life to the light.
shader_type spatial;
render_mode specular_disabled;
#include "res://assets/shaders/world_grid.gdshaderinc"

#include "res://assets/shaders/cloud_shadows.gdshaderinc"
#include "res://assets/shaders/season.gdshaderinc"

uniform sampler2D grass_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D lush_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D forest_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_nearest, repeat_enable;
uniform float texels_per_meter = 48.0;
uniform float tex_size = 128.0;
uniform float cliff_start = 0.62;   // normal.y below this -> rock
uniform float edge_noise = 0.4;
uniform float bump_strength = 1.5;  // relief strength of the height maps
uniform float ao_strength = 0.75;
uniform float macro_strength = 0.09;

varying vec3 v_world;
varying vec3 v_normal;
varying float v_ao;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_ao = UV.x;
}

#include "res://assets/shaders/ground_detail.gdshaderinc"

// Blend the height slopes along with the pigment. Forward differences avoid
// extra texture reads for the opposite side of every participating material.
void layer(sampler2D tex, vec2 uv, float amount, vec3 tint, vec3 tx, vec3 tz,
		inout vec3 pigment, inout vec3 slope) {
	if (amount <= 0.) return;
	vec4 c = texture(tex,uv);
	vec2 step_uv = vec2(1. / tex_size,0.);
	float dx = texture(tex,uv+step_uv).a - c.a;
	float dz = texture(tex,uv+step_uv.yx).a - c.a;
	pigment += amount * c.rgb * tint;
	slope += amount * (tx * dx + tz * dz);
}

void fragment() {
	vec2 px = floor(v_world.xz * ART_GRID);
	vec2 pos = (px + .5) / ART_GRID;
	vec2 uv = ground_uv(px,texels_per_meter,tex_size);
	float n = hash(px) - .5;
	float patches = vnoise(pos*2.3) - .5;
	float edge = edge_noise * (patches*.72 + (hash(floor(px/3.))-.5)*.43 + n*.42);
	float cliff = 1. - smoothstep(cliff_start-.12,cliff_start+.13,v_normal.y+edge*.22);
	float ground = 1. - cliff;
	float dirt = coverage(COLOR.r,edge) * ground;
	float sand = coverage(COLOR.b,-edge) * (ground-dirt);
	float turf = max(0.,ground-dirt-sand);
	float forest = coverage(COLOR.g,edge) * turf;
	float lush = coverage(COLOR.a,-edge) * (turf-forest);
	float grass = max(0.,turf-forest-lush);

	float mv = vnoise(pos*.1)*.56 + vnoise(pos*.35)*.44 - .5;
	float sun = clamp(.55 + mv*1.35 + patches*.25 + n*.12,0.,1.);
	vec3 green = mix(vec3(.43,.62,.66),vec3(1.22,1.03,.65),sun);
	vec3 col = vec3(0.);
	vec3 relief = vec3(0.);
	vec3 x = vec3(1.,0.,0.);
	vec3 z = vec3(0.,0.,1.);
	layer(grass_tex, uv, grass, green, x,z,col,relief);
	layer(lush_tex, uv, lush, green, x,z,col,relief);
	layer(forest_tex, uv, forest, green, x,z,col,relief);
	layer(sand_tex, uv, sand, vec3(.96,.95,.92), x,z,col,relief);
	if (dirt>0.) {
		vec3 soil = vec3(0.);
		vec3 slope = vec3(0.);
		layer(dirt_tex, uv, 1., vec3(1.), x,z,soil,slope);
		col += dirt * path_soil(soil,px);
		relief += dirt * slope;
	}
	if (cliff>0.) {
		float side = smoothstep(-.23,.23,abs(v_normal.x)-abs(v_normal.z));
		vec2 ux = (art_texel(vec2(v_world.z,-v_world.y),texels_per_meter)+.5)/tex_size;
		vec2 uz = (art_texel(vec2(v_world.x,-v_world.y),texels_per_meter)+.5)/tex_size;
		vec3 down = vec3(0.,-1.,0.);
		layer(rock_tex, ux, cliff*side, vec3(1.), z,down,col,relief);
		layer(rock_tex, uz, cliff*(1.-side), vec3(1.), x,down,col,relief);
	}
	col = season_ground(col, turf, v_normal.y, px);
	col *= 1. + mv*macro_strength*2.;
	col *= clamp(1. - (1.-v_ao)*ao_strength,.35,1.);
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(v_normal-relief*bump_strength,0.)).xyz);
	ROUGHNESS = 1.;
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	// two-band toon response keeps the pixel-art read while still showing relief
	float band = ndl < 0.12 ? ndl * 0.6 : (ndl < 0.55 ? 0.55 : 1.0) * ndl + 0.1;
	float cloud = LIGHT_IS_DIRECTIONAL ? cloud_light(v_world) : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * band * cloud / PI * 1.15;
}
