shader_type spatial;
render_mode cull_disabled, specular_disabled;
#include "res://assets/shaders/world_grid.gdshaderinc"
#include "res://assets/shaders/cloud_shadows.gdshaderinc"
global uniform vec3 player_position;
global uniform float wind_time_scale;
global uniform float wind_gust;
global uniform vec2 camera_near_fade;
uniform sampler2D leaves : source_color, filter_nearest, repeat_disable;
varying vec3 world;
varying vec3 local;
varying flat float variation;
void vertex() {
	vec3 anchor = MODEL_MATRIX[3].xyz;
	variation = cloud_hash(floor(anchor.xz*4.));
	local = VERTEX;
	float t = TIME * wind_time_scale;
	float sway = sin(t*1.7+dot(anchor.xz,vec2(.3,.6)))+.37*sin(t*3.1+VERTEX.y);
	VERTEX.x += sway * (.04+.035*wind_gust) * smoothstep(.7,4.8,VERTEX.y);
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}
void fragment() {
	vec3 pc = (VIEW_MATRIX*vec4(player_position+vec3(0.,.83,0.),1.)).xyz;
	float fade = 1.;
	if (camera_near_fade.y>0.) fade = smoothstep(camera_near_fade.x,camera_near_fade.y,-VERTEX.z);
	if (VERTEX.z>pc.z+.25) {
		float d = length(VERTEX.xy - pc.xy*VERTEX.z/min(pc.z,-.01));
		fade = min(fade,smoothstep(.84,1.65,d));
	}
	if (fade<1. && fade<=fract(0.5+dot(floor(FRAGCOORD.xy),vec2(.754877,.56984)))) discard;
	vec3 col;
	if (UV2.x>.5) {
		vec4 leaf = texture(leaves,UV);
		if(leaf.a<.5) discard;
		col = leaf.rgb * UV2.y * mix(vec3(.82,.93,1.07),vec3(1.12,1.04,.88),variation);
	} else {
		vec2 px = floor(vec2(UV.x,UV.y)*ART_GRID);
		float bark = cloud_hash(vec2(px.x,floor((px.y+mod(px.x,4.)*3.)/9.)));
		col = mix(vec3(.22,.105,.139),vec3(.82,.453,.232),floor(bark*4.)/4.);
		col *= .72+.48*UV2.y;
		if (mod(px.x+floor(px.y/11.),6.)==0.) col*=.64;
		if(local.y<.23+.14*bark) col = mix(col,vec3(.126,.205,.056),.67);
	}
	ALBEDO = col;
	EMISSION = col*.07;
	ROUGHNESS = 1.;
}
void light() {
	float cloud = LIGHT_IS_DIRECTIONAL ? cloud_light(world) : 1.;
	float wrap = UV2.x>.5 ? .62 : .6;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(wrap+(1.-wrap)*dot(NORMAL,LIGHT),0.) * cloud / PI;
}
