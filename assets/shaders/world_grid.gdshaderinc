// World metres -> centres of the same pixel cells on every surface.
// Texture repeat and the size of a physical pixel are independent.
const float ART_GRID = 24.0;
vec2 art_texel(vec2 p, float density) {
	return floor((floor(p * ART_GRID) + .5) * (density / ART_GRID));
}
