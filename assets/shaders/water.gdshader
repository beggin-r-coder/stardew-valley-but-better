// Stylised pixel water (opaque, mobile friendly).
// COLOR.r = depth factor (0 bank .. 1 centre), UV.x = flow distance along the river.
shader_type spatial;
render_mode specular_disabled, cull_disabled;

uniform vec4 shallow : source_color = vec4(0.36, 0.62, 0.60, 1.0);
uniform vec4 deep : source_color = vec4(0.13, 0.30, 0.38, 1.0);
uniform vec4 foam : source_color = vec4(0.86, 0.93, 0.88, 1.0);
uniform vec4 sparkle : source_color = vec4(1.0, 0.98, 0.86, 1.0);
uniform float flow_speed = 0.55;
uniform float texels_per_meter = 24.0;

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
	vec2 px = floor(v_world.xz * texels_per_meter) / texels_per_meter; // pixel-snap
	float t = TIME * flow_speed;
	vec2 flow = vec2(UV.x - t, UV.y);
	float d = COLOR.r;
	vec3 col = mix(shallow.rgb, deep.rgb, smoothstep(0.15, 0.85, d));
	float r1 = vnoise(vec2(flow.x * 2.2, px.x * 0.0 + UV.y * 6.0) + px * 0.9);
	float band = step(0.72, vnoise(vec2(flow.x * 3.0, UV.y * 9.0)) );
	col = mix(col, shallow.rgb * 1.15, band * 0.45);
	float edge = 1.0 - smoothstep(0.0, 0.22, d);
	float f = step(0.5, edge + (vnoise(px * 3.0 + vec2(t * 1.3, 0.0)) - 0.5) * 0.6);
	col = mix(col, foam.rgb, f * 0.85);
	float sp = step(0.93, vnoise(px * 5.0 + vec2(-t * 2.0, t)) ) * step(0.35, d);
	col = mix(col, sparkle.rgb, sp * 0.8);
	ALBEDO = col;
	ROUGHNESS = 0.35;
	SPECULAR = 0.3;
}
