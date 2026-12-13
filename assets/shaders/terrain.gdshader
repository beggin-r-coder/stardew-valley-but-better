// Pixel-art terrain: texel-snapped hard splat transitions (no blurry blends),
// slope-driven cliff rock with planar projection, all nearest-sampled at 48 texels/m.
// Vertex COLOR: r = dirt path, g = forest floor, b = riverbank sand, a = lush grass.
shader_type spatial;
render_mode specular_disabled;

uniform sampler2D grass_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D lush_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D forest_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D dirt_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_nearest, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_nearest, repeat_enable;
uniform float texels_per_meter = 48.0;
uniform float tex_size = 128.0;
uniform float cliff_start = 0.62;   // normal.y below this -> rock
uniform float edge_noise = 0.38;

varying vec3 v_world;
varying vec3 v_normal;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float scale = texels_per_meter / tex_size;
	vec2 uv = v_world.xz * scale;
	// snap the blend decision to the texel grid so borders are crisp pixel edges
	vec2 texel = floor(v_world.xz * texels_per_meter);
	float n = hash(texel * 0.25 + floor(texel / 4.0)) - 0.5;
	float n2 = hash(floor(texel / 3.0)) - 0.5;
	vec4 w = COLOR + vec4(n, n2, -n, n2 * 0.7) * edge_noise;
	vec3 col = texture(grass_tex, uv).rgb;
	float best = 0.42;
	if (w.a > best) { best = w.a; col = texture(lush_tex, uv).rgb; }
	if (w.g > best) { best = w.g; col = texture(forest_tex, uv).rgb; }
	if (w.b > best) { best = w.b; col = texture(sand_tex, uv).rgb; }
	if (w.r > best) { best = w.r; col = texture(dirt_tex, uv).rgb; }
	float slope = v_normal.y + n * 0.06;
	if (slope < cliff_start) {
		vec2 puv = abs(v_normal.x) > abs(v_normal.z) ? v_world.zy : v_world.xy;
		col = texture(rock_tex, puv * scale).rgb;
		// darker rim where cliff meets the top surface
		if (slope > cliff_start - 0.06) { col *= 0.82; }
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
