// Tilled soil patches (one MultiMesh for every plot). Pixel texture in world space
// at the global 48 texels/m; per-instance COLOR.r = wetness (0 dry .. 1 freshly
// watered) darkens and cools the soil, COLOR.g = 1 shows the "needs water" rim.
shader_type spatial;
render_mode specular_disabled;

#include "res://assets/shaders/cloud_shadows.gdshaderinc"

uniform sampler2D soil_tex : source_color, filter_nearest, repeat_enable;
uniform float tex_size = 48.0;

varying vec3 v_world;
varying flat float v_wet;
varying flat float v_thirst;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wet = COLOR.r;
	v_thirst = COLOR.g;
}

void fragment() {
	vec2 uv = v_world.xz * (48.0 / tex_size);
	vec3 c = texture(soil_tex, uv).rgb;
	c = mix(c, c * vec3(0.55, 0.5, 0.52), v_wet);
	// pixel border: 2 texels of darker furrow edge around each plot
	vec2 e = abs(UV - 0.5) * 2.0;
	float edge = step(1.0 - 4.0 / 48.0, max(e.x, e.y));
	c *= mix(1.0, 0.72, edge);
	if (v_thirst > 0.5 && edge > 0.5) {
		c = mix(c, vec3(0.86, 0.66, 0.36), 0.55);
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	float cloud = LIGHT_IS_DIRECTIONAL ? cloud_light(v_world) : 1.0;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * ndl * cloud / PI;
}
