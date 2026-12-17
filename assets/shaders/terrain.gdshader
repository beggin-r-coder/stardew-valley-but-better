// Pixel-art terrain with real per-pixel relief.
// * Splat materials picked per texel (crisp pixel borders, no blurry blends).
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

// sample the chosen material + its height at 3 texels for a finite-difference normal
vec4 mat_sample(int m, vec2 uv) {
	if (m == 1) return texture(lush_tex, uv);
	if (m == 2) return texture(forest_tex, uv);
	if (m == 3) return texture(sand_tex, uv);
	if (m == 4) return texture(dirt_tex, uv);
	if (m == 5) return texture(rock_tex, uv);
	return texture(grass_tex, uv);
}

// Material id for a texel: vertex weights pushed around by smooth clump noise that
// is sampled per 3x3-texel block, so borders form organic blobs with chunky stepped
// edges (the reference look) instead of per-texel static.
int pick(vec2 texel, vec4 weights) {
	vec2 blk = floor(texel / 3.0);
	vec2 bw = (blk * 3.0 + 1.5) / texels_per_meter;
	// one-block jitter steps the edges like hand-placed pixels (no straight triangle seams)
	float j = (hash(blk) - 0.5) * 0.45;
	float n1 = vnoise(bw * 2.2) * 0.55 + vnoise(bw * 5.3 + 7.3) * 0.45 - 0.5 + j;
	float n2 = vnoise(bw * 1.9 + 31.7) * 0.55 + vnoise(bw * 4.7 + 2.1) * 0.45 - 0.5 + j;
	vec4 w = weights + vec4(n1, n2, -n1, n2 * 0.8) * edge_noise;
	int m = 0;
	float best = 0.42;
	if (w.a > best) { best = w.a; m = 1; }
	if (w.g > best) { best = w.g; m = 2; }
	if (w.b > best) { best = w.b; m = 3; }
	if (w.r > best) { best = w.r; m = 4; }
	return m;
}

bool is_turf(int m) {
	return m == 0 || m == 1 || m == 2;
}

void fragment() {
	float scale = texels_per_meter / tex_size;
	vec2 texel = art_texel(v_world.xz, texels_per_meter);
	float n = hash(floor(texel / 2.0)) - 0.5;
	int m = pick(texel, COLOR);
	// grass overhang: bare ground just below (screen-down = +z) a turf edge sits in its
	// shadow; the turf edge itself catches a light lip
	vec2 neighbor = texel + vec2(0.0, is_turf(m) ? 3.0 : -3.0);
	int other = pick(neighbor, COLOR);
	float lip = 0.0;
	if (!is_turf(m) && is_turf(other)) { lip = -1.0; }
	else if (is_turf(m) && !is_turf(other) && other != 5) { lip = 1.0; }
	// texel-centred uv keeps the relief pixel-aligned
	vec2 uv = (texel + 0.5) / texels_per_meter * scale;
	vec2 du = vec2(1.0 / tex_size, 0.0);
	vec2 dv = vec2(0.0, 1.0 / tex_size);
	float slope = v_normal.y + n * 0.06;
	vec3 base_n = v_normal;
	vec3 tx = vec3(1.0, 0.0, 0.0);
	vec3 tz = vec3(0.0, 0.0, 1.0);
	if (slope < cliff_start) {
		m = 5;
		bool side_x = abs(v_normal.x) > abs(v_normal.z);
		// project along the dominant axis of the slope normal (no smearing on diagonal faces)
		vec3 an = abs(v_normal);
		vec2 pw = side_x ? v_world.zy : v_world.xy;
		if (an.y > max(an.x, an.z)) { pw = v_world.xz; }
		vec2 ptex = art_texel(pw, texels_per_meter);
		uv = (ptex + 0.5) / texels_per_meter * scale;
		uv.y = -uv.y;
		tx = side_x ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		tz = vec3(0.0, -1.0, 0.0);
	}
	vec4 c = mat_sample(m, uv);
	float hx = mat_sample(m, uv + du).a - mat_sample(m, uv - du).a;
	float hz = mat_sample(m, uv + dv).a - mat_sample(m, uv - dv).a;
	vec3 col = c.rgb;
	// per-texel normal from the height channel
	vec3 nrm = normalize(base_n - (tx * hx + tz * hz) * bump_strength);
	if (m == 5) {
		if (slope > cliff_start - 0.06) { col *= 0.78; }   // dark lip where cliff meets the top
	} else if (lip < 0.0) {
		col *= vec3(0.66, 0.68, 0.74);                      // shadow under the turf edge
	} else if (lip > 0.0) {
		col = mix(col, col * vec3(1.18, 1.16, 1.0), 0.8);    // sunlit turf lip
	}
	// macro variation: large soft patches, quantised so it stays pixel-art
	float mv = vnoise(v_world.xz * 0.09) * 0.65 + vnoise(v_world.xz * 0.31) * 0.35;
	mv = floor(mv * 4.0 + hash(texel) * 0.5) / 4.0 - 0.45;
	if (is_turf(m)) {
		// Warm pools of light separated by cool islands of deep grass.
		float sun = clamp(.52 + mv*1.52 + n*.22,0.,1.);
		col *= mix(vec3(.43,.62,.66), vec3(1.22,1.03,.65),sun);
	} else if (m == 4) {
		col *= vec3(1.12,1.13,1.08);
	}
	col *= 1.0 + mv * macro_strength * 2.0;
	col = mix(col, col * vec3(0.92, 1.0, 1.08), clamp(-mv, 0.0, 1.0) * 0.6);   // cooler hollows
	// baked ambient occlusion with dithered steps
	float ao = 1.0 - (1.0 - v_ao) * ao_strength;
	ao = floor(ao * 6.0 + hash(texel * 1.7)) / 6.0;
	col *= clamp(ao, 0.35, 1.0);
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	// two-band toon response keeps the pixel-art read while still showing relief
	float band = ndl < 0.12 ? ndl * 0.6 : (ndl < 0.55 ? 0.55 : 1.0) * ndl + 0.1;
	float cloud = LIGHT_IS_DIRECTIONAL ? cloud_light(v_world) : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * band * cloud / PI * 1.15;
}
