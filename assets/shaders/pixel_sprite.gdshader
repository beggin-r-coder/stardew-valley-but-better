// HD-2D pixel sprite shader for Sprite3D / MeshInstance3D quads.
// * nearest-neighbour sampling, alpha-scissor (opaque pipeline: correct depth, no sorting artefacts)
// * vertical stretch compensates the camera pitch so sprite texels stay square on screen
// * soft "wrap" lighting so camera-facing cards respond to sun, shadows and campfires
// * optional wind sway (weighted by height) and per-pixel occlusion cut-out:
//   when this sprite is between the camera and the player, a dithered hole
//   reveals the player (no CPU work, no fading of the whole environment)
shader_type spatial;
render_mode cull_disabled, specular_disabled, depth_draw_opaque;

#include "res://assets/shaders/cloud_shadows.gdshaderinc"

global uniform vec3 player_position;
global uniform float wind_time_scale;
global uniform float sprite_stretch;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);

uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;
uniform float light_wrap : hint_range(0.0, 1.0) = 0.55;
uniform float ambient_boost : hint_range(0.0, 1.0) = 0.0;
uniform float wind_strength = 0.0;   // metres of sway at 1 m height
uniform float wind_start = 0.3;      // height (m) where sway begins
uniform float occlusion_fade = 0.0;  // 1 = enable player reveal cut-out
uniform float occlusion_radius = 1.25;
uniform float emission_energy = 0.0; // >0 for glowing sprites (flames, lanterns)
uniform float hit_flash = 0.0;       // brief white flash on interaction
uniform bool use_instance_uv = false; // MultiMesh atlas: INSTANCE_CUSTOM = uv rect

varying vec3 v_world;

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int idx = x + y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

void vertex() {
	if (use_instance_uv) {
		UV = INSTANCE_CUSTOM.xy + UV * INSTANCE_CUSTOM.zw;
	}
	vec3 v = VERTEX;
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = max(v.y - wind_start, 0.0);
	float t = TIME * wind_time_scale;
	float sway = sin(t * 1.6 + origin.x * 0.7 + origin.z * 0.45) * 0.6 + sin(t * 2.9 + origin.x * 1.3) * 0.25;
	v.x += sway * wind_strength * h * h * 0.35;
	v.y *= sprite_stretch;
	VERTEX = v;
	NORMAL = normalize(vec3(0.0, 0.55, 1.0));
	v_world = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	if (c.a < alpha_cut) {
		discard;
	}
	if (occlusion_fade > 0.5) {
		vec3 pv = (VIEW_MATRIX * vec4(player_position + vec3(0.0, 0.85, 0.0), 1.0)).xyz;
		// in front of the player (closer to the camera) and overlapping it on screen
		if (VERTEX.z > pv.z + 0.4) {
			float d = length(VERTEX.xy - pv.xy) / occlusion_radius;
			float keep = smoothstep(0.55, 1.0, d);
			if (keep < bayer4(FRAGCOORD.xy)) {
				discard;
			}
		}
	}
	vec3 col = mix(c.rgb * tint.rgb, vec3(1.0), hit_flash);
	ALBEDO = col;
	EMISSION = col * emission_energy + col * ambient_boost * 0.25;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float w = clamp((ndl + light_wrap) / (1.0 + light_wrap), 0.0, 1.0);
	float cloud = LIGHT_IS_DIRECTIONAL ? cloud_light(v_world) : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * w * cloud / PI;
}
