// Player-built pieces (walls, roofs, furniture). Same world-space pixel mapping and
// lighting as structure.gdshader, plus:
//  * instance uniform `highlight` (demolish / move / repair targeting)
//  * indoor cut-away: when the player is inside a building (global build_cut.w > 0)
//    roofs (cut_mode 2) vanish and walls on the camera side (cut_mode 1) are cut
//    above head height, with an ordered dither so the edge stays pixel-crisp.
shader_type spatial;
render_mode specular_disabled;
#include "res://assets/shaders/world_grid.gdshaderinc"

#include "res://assets/shaders/cloud_shadows.gdshaderinc"

global uniform vec4 build_cut;      // xyz = player feet, w = 1 while indoors
global uniform vec2 build_cut_fwd;  // camera forward on the ground plane

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float texels_per_meter = 48.0;
uniform bool worn_lane = false;
uniform float tex_size = 96.0;
instance uniform vec4 highlight = vec4(0.0);
instance uniform float cut_mode = 0.0;

varying vec3 v_world;
varying vec3 v_normal;

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[x + y * 4] + 0.5) / 16.0;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (worn_lane) {
		vec2 edge = UV2 - abs(UV);
		vec2 pixel = floor(v_world.xz * ART_GRID);
		float wear = (cloud_noise(pixel / 11.) - .5) * .32
			+ (cloud_hash(floor(pixel / 3.)) - .5) * .21
			+ (cloud_hash(pixel) - .5) * .11;
		if (min(edge.x, edge.y) < wear) discard;
	}
	if (build_cut.w > 0.5 && cut_mode > 0.5) {
		vec2 d = v_world.xz - build_cut.xz;
		float r = length(d);
		if (r < 9.0) {
			float keep = 1.0;
			if (cut_mode > 1.5) {
				keep = smoothstep(7.0, 9.0, r);
			} else if (dot(d, build_cut_fwd) < 0.4 && v_world.y > build_cut.y + 1.05) {
				keep = smoothstep(6.5, 9.0, r);
			}
			if (keep < bayer4(FRAGCOORD.xy)) {
				discard;
			}
		}
	}
	vec3 an = abs(v_normal);
	vec2 uv;
	if (an.y > an.x && an.y > an.z) {
		uv = (art_texel(v_world.xz, texels_per_meter) + .5) / tex_size;
	} else if (an.x > an.z) {
		uv = (art_texel(vec2(v_world.z, -v_world.y), texels_per_meter) + .5) / tex_size;
	} else {
		uv = (art_texel(vec2(v_world.x, -v_world.y), texels_per_meter) + .5) / tex_size;
	}
	vec3 c = texture(albedo_tex, uv).rgb * tint.rgb;
	ALBEDO = mix(c, highlight.rgb, highlight.a);
	EMISSION = highlight.rgb * highlight.a * 0.35;
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	float cloud = LIGHT_IS_DIRECTIONAL ? cloud_light(v_world) : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ndl * cloud / PI;
}
