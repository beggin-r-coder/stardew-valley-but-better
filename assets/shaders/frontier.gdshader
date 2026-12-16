shader_type spatial;
render_mode specular_disabled;
#include "res://assets/shaders/cloud_shadows.gdshaderinc"
uniform sampler2D grass : source_color, filter_nearest, repeat_enable;
uniform sampler2D dirt_path : source_color, filter_nearest, repeat_enable;
uniform sampler2D riverbank : source_color, filter_nearest, repeat_enable;
varying vec3 world;
float grain(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.1031,.1030,.0973));
	a += dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
void vertex() { world = VERTEX; }
void fragment() {
	vec2 px = floor(world.xz*48.);
	vec2 uv = (px+.5)/128.;
	float wobble = grain(floor(px/4.))*.34+grain(floor(px/19.))*.4-.37;
	vec3 turf = texture(grass,uv).rgb;
	float lightness = dot(turf,vec3(.3,.6,.1));
	vec3 col = COLOR.rgb * (.36+lightness*1.7);
	if (world.y<-.1+wobble*.3) col = texture(riverbank,uv).rgb;
	if (UV.x+wobble>.51) {
		col = texture(dirt_path,uv).rgb;
		if (UV.y<5. && world.y>-.18) {
			col = vec3(.44,.22,.105)*(.75+grain(vec2(floor(px.x/18.),1.))*.4);
			if(mod(px.x,18.)<2.) col *= .45;
			if(abs(fract(px.y/10.)-.5)<.12) col*=.9;
		}
	}
	ALBEDO = col*(.87+.19*grain(floor(px/31.))+.06*grain(px));
	ROUGHNESS = 1.;
}
void light() {
	float cloud = LIGHT_IS_DIRECTIONAL ? cloud_light(world) : 1.;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(dot(NORMAL,LIGHT),0.) * cloud / PI;
}
