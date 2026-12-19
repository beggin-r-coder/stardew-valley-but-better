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
#include "res://assets/shaders/season.gdshaderinc"

global uniform vec3 player_position;
global uniform float wind_time_scale;
global uniform float wind_gust;
global uniform float sprite_stretch;
global uniform vec2 camera_near_fade;  // view depth (m) where occluding props start / finish dissolving

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);

uniform int climate = -1;
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;
uniform float light_wrap : hint_range(0.0, 1.0) = 0.55;
uniform float ambient_boost : hint_range(0.0, 1.0) = 0.0;
uniform float wind_strength = 0.0;   // metres of sway at 1 m height
uniform float wind_start = 0.3;      // height (m) where sway begins
uniform float occlusion_fade = 0.0;  // 1 = enable player reveal cut-out
uniform float occlusion_radius = 1.25;
uniform float emission_energy = 0.0; // >0 for glowing sprites (flames, lanterns)
uniform float hit_flash = 0.0;       // brief white flash on interaction
uniform float sway_px = 0.0;         // pixel-art trees: crown lean in texels (columns shift, quad stays put)
uniform float sway_flutter = 0.6;    // per-band leaf shimmer (texels) on top of the lean
uniform bool use_instance_uv = false; // MultiMesh atlas: INSTANCE_CUSTOM = uv rect
// MultiMesh vegetation: per-instance COLOR overrides the look so one material (and one
// draw call per chunk) serves trees, bushes and rocks alike:
// r = sway_px / 2, g = wind_strength * 10, b = occlusion cut-out (0/1), a = tint
uniform bool use_instance_params = false;
// Player weapon palette swap: weapon pixels in the character atlas are key colours
// (R=255, G=0, B=4+8k for palette index k). 0-4 head/blade tones, 5 head outline,
// 6-10 haft tones, 11 haft outline. Lets one atlas show every sword / axe / pickaxe.
uniform bool use_weapon_palette = false;
uniform vec4 weapon_palette[12] : source_color;
// Villager palette swap (tools/art/npc_gen.py): body atlases are drawn with key
// colours R=255, G=255, B=4+8k; k = material*5 + tone (skin, hair, shirt, trousers,
// accent). One atlas serves every villager wearing the same body.
uniform bool use_npc_palette = false;
/// Foliage sprites (trees, bushes) follow the seasons; see season.gdshaderinc.
uniform bool seasonal = false;
uniform vec4 npc_palette[25] : source_color;

varying vec3 v_world;
varying flat float v_lean;
varying flat float v_phase;
varying vec2 v_luv;
varying flat float v_sway;
varying flat float v_occl;
varying flat float v_tint;

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int idx = x + y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

void vertex() {
	v_luv = UV;
	float wind_k = wind_strength;
	v_sway = sway_px;
	v_occl = occlusion_fade;
	v_tint = 1.0;
	if (use_instance_params) {
		v_sway = COLOR.r * 2.0;
		wind_k = COLOR.g * 0.1;
		v_occl = COLOR.b;
		v_tint = COLOR.a;
	}
	if (use_instance_uv) {
		UV = INSTANCE_CUSTOM.xy + UV * INSTANCE_CUSTOM.zw;
	}
	vec3 v = VERTEX;
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = max(v.y - wind_start, 0.0);
	float t = TIME * wind_time_scale;
	float sway = sin(t * 1.6 + origin.x * 0.7 + origin.z * 0.45) * 0.6 + sin(t * 2.9 + origin.x * 1.3) * 0.25;
	v.x += sway * wind_k * h * h * 0.35;
	// same gust front as grass_sprite.gdshader so trees and meadow move together
	float wave = sin(dot(origin.xz, vec2(0.21, 0.09)) - t * 1.35) * 0.5 + 0.5;
	v_phase = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.283;
	float flutter = sin(t * 3.7 + v_phase) * 0.28 + sin(t * 6.1 + v_phase * 1.7) * 0.12;
	v_lean = v_sway * ((0.2 + wave * wave + flutter) * (1.0 + wind_gust * 0.9) + wind_gust * 0.9);
	v.y *= sprite_stretch;
	VERTEX = v;
	NORMAL = normalize(vec3(0.0, 0.55, 1.0));
	v_world = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV;
	if (v_sway > 0.0) {
		// shift whole texel columns: the crown leans, the trunk base stays planted, pixels stay crisp
		vec2 ts = vec2(textureSize(albedo_tex, 0));
		float row = floor(uv.y * ts.y);
		float hf = clamp(1.0 - v_luv.y * 1.25, 0.0, 1.0);
		float band = floor(row / 7.0);
		float shimmer = sin(TIME * wind_time_scale * 4.3 + band * 1.9 + v_phase) * sway_flutter * hf;
		uv.x -= round(v_lean * hf * hf + shimmer) / ts.x;
	}
	vec4 c = texture(albedo_tex, uv);
	if (c.a < alpha_cut) {
		discard;
	}
	if (v_occl > 0.5 && camera_near_fade.y > 0.0) {
		// big props right in front of the lens (perspective makes them huge) dissolve
		// with an ordered dither, which the near depth-of-field blur turns into a veil
		float keep_near = smoothstep(camera_near_fade.x, camera_near_fade.y, -VERTEX.z);
		if (keep_near < bayer4(FRAGCOORD.xy)) {
			discard;
		}
	}
	if (v_occl > 0.5) {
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
	if (use_weapon_palette && c.r > 0.98 && c.g < 0.02 && c.b < 0.4) {
		int k = int(round((c.b * 255.0 - 4.0) / 8.0));
		c.rgb = weapon_palette[clamp(k, 0, 11)].rgb;
	}
	if (use_npc_palette && c.r > 0.98 && c.g > 0.98 && c.b < 0.8) {
		int k = int(round((c.b * 255.0 - 4.0) / 8.0));
		c.rgb = npc_palette[clamp(k, 0, 24)].rgb;
	}
	vec3 col = mix(c.rgb * tint.rgb * v_tint, vec3(1.0), hit_flash);
	if (climate >= 0 && col.g > col.r * 1.05) {
		float l = dot(col,vec3(.28,.58,.14));
		if (climate == 2) {
			col = mix(vec3(.035,.11,.17),vec3(.68,.86,1.),smoothstep(.04,.44,l));
			if (l > .24) col = vec3(.88,.96,1.);
		}
		if (climate == 1) col *= vec3(1.6,1.05,.64);
		if (climate == 4) col *= vec3(.54,.84,1.27);
		if (climate == 6) col = vec3(l*1.42,l*.78,l*1.92);
	}
	// Leaf clusters live on the moving texels, never in screen space.
	if (v_occl>.5 && v_sway>0. && c.g>c.r*1.04 && c.g>.12) {
		vec2 px = floor(uv * vec2(textureSize(albedo_tex,0)));
		vec2 block = floor(px / vec2(6.,5.));
		float seed = fract(dot(fract(block*vec2(.1031,.0973)+v_phase),block.yx+19.19));
		vec2 leaf = mod(px,vec2(6.,5.));
		leaf.x = abs(leaf.x - floor(1.+seed*3.));
		if (seed>.38 && leaf.x<2. && leaf.y==2.) col *= vec3(.55,.67,.83);
		if (seed>.46 && leaf.x<1.5 && leaf.y==1.) col *= vec3(1.55,1.32,1.12);
		if (seed>.77 && leaf.x<.6 && leaf.y==0.) col = mix(col,vec3(1.,.89,.52),.36);
		col *= mix(vec3(1.09,1.03,.94),vec3(.65,.81,.98),smoothstep(.2,.85,v_luv.y));
	}
	if (seasonal) {
		vec2 tex = floor(uv * vec2(textureSize(albedo_tex,0)));
		col = season_apply(col, season_green(col), season_lit(col), tex + floor(v_phase * 97.));
	}
	ALBEDO = col;
	EMISSION = col * emission_energy + col * ambient_boost * 0.25;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float w = clamp((ndl + light_wrap) / (1.0 + light_wrap), 0.0, 1.0);
	float cloud = LIGHT_IS_DIRECTIONAL ? cloud_light(v_world) : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * w * cloud / PI;
}
