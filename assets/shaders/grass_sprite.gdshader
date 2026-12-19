// Interactive pixel-art grass for MultiMesh decor (one draw call per 16 m chunk).
//
// The quad never deforms. Instead each fragment samples the sprite with a
// horizontal offset that grows with height (a bend), rounded to whole texels,
// so blades lean like hand-animated pixel art and never blur or shear.
//
//  * wind: a gust wave rolls across the field + per-tuft flutter
//  * player: blades near the player's feet part to either side and flatten
//  * trail: the last few footprints (grass_trail_0..3: x, z, age s, strength)
//    release with a damped spring, so trampled grass scatters and settles
//
// Per instance: INSTANCE_CUSTOM = atlas rect of the sprite, COLOR = tint (rgb)
// and a random phase in a (0..1); a >= 2 marks a rigid sprite (pebbles) that
// neither sways nor parts. The quad is wider than the sprite by `pad_px` texels
// each side so bent blades have room.
shader_type spatial;
render_mode cull_disabled, specular_disabled, depth_draw_opaque;

#include "res://assets/shaders/cloud_shadows.gdshaderinc"
#include "res://assets/shaders/season.gdshaderinc"

global uniform vec3 player_position;
global uniform float wind_time_scale;
global uniform float wind_gust;      // 0..1 gust event (WindSystem)
global uniform float sprite_stretch;
// tilled farmland (FarmManager): 1 texel per metre over farm_mask_rect (x, z, w, d);
// blades rooted on a tilled cell are collapsed so the soil stays visible
global uniform sampler2D farm_mask : filter_nearest, repeat_disable;
global uniform vec4 farm_mask_rect;
global uniform vec4 grass_trail_0;
global uniform vec4 grass_trail_1;
global uniform vec4 grass_trail_2;
global uniform vec4 grass_trail_3;

uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_disable;
uniform float pad_px = 8.0;
uniform float alpha_cut : hint_range(0.0, 1.0) = 0.5;
uniform float light_wrap : hint_range(0.0, 1.0) = 0.7;
uniform float wind_px = 1.6;          // lean of the tallest row at full gust (texels)
uniform float push_px = 7.0;          // lean when the player stands right beside a blade
uniform float push_radius = 0.95;     // metres
uniform float flatten = 0.4;          // how much trampled grass shrinks (0..1)

varying vec3 v_world;
varying flat vec4 v_rect;
varying flat vec3 v_base;
varying flat float v_wind;
varying flat float v_flip;
varying flat vec3 v_tint;
varying flat float v_bendable;

void vertex() {
	v_rect = INSTANCE_CUSTOM;
	v_tint = COLOR.rgb;
	v_bendable = COLOR.a >= 1.5 ? 0.0 : 1.0;
	v_base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_flip = sign(MODEL_MATRIX[0].x);
	float t = TIME * wind_time_scale;
	float phase = fract(COLOR.a) * 6.2831;
	// gust front travelling across the meadow + a quicker per-tuft flutter
	float wave = sin(dot(v_base.xz, vec2(0.21, 0.09)) - t * 1.35) * 0.5 + 0.5;
	float gust = wave * wave;
	float flutter = sin(t * 3.7 + phase) * 0.28 + sin(t * 6.1 + phase * 1.7) * 0.12;
	v_wind = wind_px * (0.25 + gust + flutter) * (1.0 + wind_gust * 1.1) + wind_gust * wind_px * 0.8;
	vec3 v = VERTEX;
	v.y *= sprite_stretch;
	if (farm_mask_rect.z > 0.0) {
		vec2 fuv = (v_base.xz - farm_mask_rect.xy) / farm_mask_rect.zw;
		if (fuv.x > 0.0 && fuv.y > 0.0 && fuv.x < 1.0 && fuv.y < 1.0 && textureLod(farm_mask, fuv, 0.0).r > 0.5) {
			v = vec3(0.0);
		}
	}
	VERTEX = v;
	NORMAL = normalize(vec3(0.0, 0.55, 1.0));
	v_world = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
}

// lean (texels, screen-right positive) and flattening caused by one footprint
vec2 footprint(vec4 tr, float col_x) {
	vec2 d = vec2(col_x - tr.x, v_base.z - tr.y);
	float fall = 1.0 - smoothstep(0.1, push_radius * 1.1, length(d));
	if (fall <= 0.0 || tr.w <= 0.0) {
		return vec2(0.0);
	}
	float age = tr.z;
	float spring = exp(-age * 2.4) * cos(age * 9.0);     // springs back past upright, settles
	float side = d.x >= 0.0 ? 1.0 : -1.0;
	return vec2(side * fall * tr.w * push_px * 0.85 * spring, fall * tr.w * exp(-age * 3.0) * flatten * 0.6);
}

void fragment() {
	vec2 atlas = vec2(textureSize(albedo_tex, 0));
	vec2 sz = max(floor(v_rect.zw * atlas + 0.5), vec2(1.0));   // sprite size in texels
	float W = sz.x + 2.0 * pad_px;
	float px = floor(UV.x * W) - pad_px;          // texel column (sprite space)
	float py = floor((1.0 - UV.y) * sz.y);         // texel row from the ground up
	float hf = (py + 0.5) / sz.y;

	// --- player: part around the feet, flatten underneath
	float col_x = v_world.x;
	vec2 dp = vec2(col_x - player_position.x, v_base.z - player_position.z);
	float near = 1.0 - smoothstep(0.15, push_radius, length(dp));
	float side = dp.x >= 0.0 ? 1.0 : -1.0;
	float bend = v_wind + side * near * push_px;
	float squash = near * flatten;
	// --- recent footprints spring back
	vec2 f0 = footprint(grass_trail_0, col_x);
	vec2 f1 = footprint(grass_trail_1, col_x);
	vec2 f2 = footprint(grass_trail_2, col_x);
	vec2 f3 = footprint(grass_trail_3, col_x);
	bend += f0.x + f1.x + f2.x + f3.x;
	squash = clamp(squash + f0.y + f1.y + f2.y + f3.y, 0.0, 0.6);
	bend = clamp(bend, -push_px * 1.3, push_px * 1.3) * v_flip * v_bendable;
	squash *= v_bendable;

	// flattened grass is drawn shorter: row py samples a higher source row
	float sy = floor(py / (1.0 - squash));
	float shift = floor(bend * pow(hf, 1.7) + 0.5);
	float sx = px - shift;
	if (sx < 0.0 || sx >= sz.x || sy >= sz.y) {
		discard;
	}
	vec2 uv = v_rect.xy + vec2((sx + 0.5) / sz.x, (sz.y - sy - 0.5) / sz.y) * v_rect.zw;
	vec4 c = texture(albedo_tex, uv);
	if (c.a < alpha_cut) {
		discard;
	}
	// frost settles on the blade tips
	ALBEDO = season_ground(c.rgb * v_tint, 1., hf, vec2(px, py) + floor(v_base.xz * 7.));
	// mirrored instances show their back face: keep one lighting normal for all
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 0.55, 1.0, 0.0)).xyz);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float w = clamp((ndl + light_wrap) / (1.0 + light_wrap), 0.0, 1.0);
	float cloud = LIGHT_IS_DIRECTIONAL ? cloud_light(v_world) : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * w * cloud / PI;
}
