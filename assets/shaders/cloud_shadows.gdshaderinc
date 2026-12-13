// Drifting cloud shadows shared by terrain, sprites and structures.
// cloud_strength (global) is driven by DayNightController: 0 at night / static lighting.
global uniform float cloud_strength;

float cloud_hash(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 19.19);
	return fract(p.x * p.y);
}

float cloud_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cloud_hash(i), cloud_hash(i + vec2(1, 0)), f.x),
		mix(cloud_hash(i + vec2(0, 1)), cloud_hash(i + vec2(1, 1)), f.x), f.y);
}

// 1 = full sun, lower = under a cloud. Texel-snapped so the edge stays a pixel edge.
float cloud_light(vec3 world) {
	if (cloud_strength <= 0.001) {
		return 1.0;
	}
	vec2 p = floor(world.xz * 48.0) / 48.0;
	vec2 drift = vec2(TIME * 0.55, TIME * 0.18);
	float c = cloud_noise((p + drift) * 0.045) * 0.7 + cloud_noise((p + drift * 1.3) * 0.11) * 0.3;
	float shade = smoothstep(0.56, 0.64, c);
	return 1.0 - shade * cloud_strength;
}
