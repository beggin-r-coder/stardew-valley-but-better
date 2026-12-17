// Patch boundaries follow world pixels, independent of chunk or camera movement.
// Vary the interior of a blend without punching holes in solid material.
float coverage(float weight, float noise) {
	float w = clamp(weight, 0., 1.);
	return smoothstep(0., 1., w + noise * 4. * w * (1. - w));
}

// Small chips sunk in the trail, with a shaded lower edge. Offset each group
// within its cell to avoid rows of equally spaced marks.
vec3 trail_chips(vec3 soil, vec2 px) {
	vec2 size = vec2(16., 13.);
	vec2 cell = floor(px / size);
	float seed = cloud_hash(cell);
	vec2 p = mod(px,size) - floor(vec2(4.,4.) + vec2(7.,5.) * vec2(seed,cloud_hash(cell+3.)));
	float d = abs(p.x) + abs(p.y)*1.45;
	if (seed > .56 && d < 1.5 + seed) {
		if (p.y > 0.) return soil * .62;
		return mix(soil, vec3(.94,.74,.47), p.y < 0. ? .48 : .24);
	}
	if (seed > .7 && length(p - vec2(-3.,2.)) < 1.1) return soil * 1.24;
	return soil;
}

// Vary the texture phase smoothly over several metres. Snap only after
// displacing the sample so the detail stays crisp, including across chunks.
vec2 ground_uv(vec2 px, float density, float size) {
	vec2 p = (px + .5) / ART_GRID;
	vec2 shift = vec2(cloud_noise(p*.43),cloud_noise(p.yx*.39+19.7)) - .5;
	return (art_texel(p + shift*.84,density)+.5) / size;
}

// Sun-warmed earth has fine gravel, broad changes in moisture and a
// narrower value range than the accent stones scattered over it.
vec3 path_soil(vec3 pigment, vec2 px) {
	float warmth = cloud_noise(px/51. + 3.2);
	vec3 earth = mix(pigment,vec3(.365,.158,.064),.34);
	earth *= mix(vec3(.76,.74,.79),vec3(1.13,1.17,1.03),warmth);
	return trail_chips(earth,px);
}
