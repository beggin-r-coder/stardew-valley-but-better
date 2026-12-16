// Pixel-textured architecture (walls, roofs, bridges, ruins). World-space planar
// mapping keeps texel density identical on every face; optional player reveal
// cut-out for roofs / tall walls in front of the player.
shader_type spatial;
render_mode specular_disabled;
#include "res://assets/shaders/world_grid.gdshaderinc"

#include "res://assets/shaders/cloud_shadows.gdshaderinc"

global uniform vec3 player_position;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float texels_per_meter = 48.0;
uniform float tex_size = 96.0;
uniform bool use_uv = false;
uniform float occlusion_fade = 0.0;
uniform float occlusion_radius = 1.6;

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[x + y * 4] + 0.5) / 16.0;
}

varying vec3 v_world;
varying vec3 v_normal;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 an = abs(v_normal);
	vec2 uv;
	if (use_uv) {
		uv = UV;
	} else if (an.y > an.x && an.y > an.z) {
		uv = (art_texel(v_world.xz, texels_per_meter) + .5) / tex_size;
	} else if (an.x > an.z) {
		uv = (art_texel(vec2(v_world.z, -v_world.y), texels_per_meter) + .5) / tex_size;
	} else {
		uv = (art_texel(vec2(v_world.x, -v_world.y), texels_per_meter) + .5) / tex_size;
	}
	if (occlusion_fade > 0.5) {
		vec3 pv = (VIEW_MATRIX * vec4(player_position + vec3(0.0, 0.85, 0.0), 1.0)).xyz;
		if (VERTEX.z > pv.z + 0.6) {
			float d = length(VERTEX.xy - pv.xy) / occlusion_radius;
			if (smoothstep(0.55, 1.0, d) < bayer4(FRAGCOORD.xy)) {
				discard;
			}
		}
	}
	ALBEDO = texture(albedo_tex, uv).rgb * tint.rgb;
	ROUGHNESS = 1.0;
}


void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	float cloud = LIGHT_IS_DIRECTIONAL ? cloud_light(v_world) : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ndl * cloud / PI;
}
