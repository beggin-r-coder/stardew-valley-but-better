shader_type spatial;
render_mode specular_disabled;
#include "res://assets/shaders/world_grid.gdshaderinc"
#include "res://assets/shaders/cloud_shadows.gdshaderinc"
#include "res://assets/shaders/ground_detail.gdshaderinc"
#include "res://assets/shaders/season.gdshaderinc"
uniform sampler2D grass : source_color, filter_nearest, repeat_enable;
uniform sampler2D dirt_path : source_color, filter_nearest, repeat_enable;
uniform sampler2D riverbank : source_color, filter_nearest, repeat_enable;
varying vec3 world;
float grain(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.1031,.1030,.0973));
	a += dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
varying vec3 slope;
uniform sampler2D cliff_rock : source_color, filter_nearest, repeat_enable;
uniform sampler2D forest_floor : source_color, filter_nearest, repeat_enable;
// The authored clearing ends at gate_z. Near it the frontier borrows the
// clearing's woodland floor and toon light, then hands over to its own look
// through a continuous, noise-shaped band instead of a straight line.
uniform float gate_z = 38.;
uniform float fringe_depth = 34.;
varying float fringe;
void vertex() {
	world = VERTEX;
	slope = NORMAL;
	fringe = 1. - smoothstep(0., fringe_depth, VERTEX.z - gate_z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(grain(i),grain(i+vec2(1,0)),f.x),mix(grain(i+vec2(0,1)),grain(i+vec2(1,1)),f.x),f.y);
}
// The clearing terrain's palette: sun-dappled turf, forest litter and bare
// soil in broad patches. Mirrors terrain.gdshader closely enough to meet it.
vec3 clearing_floor(vec2 px, vec2 uv, float depth) {
	vec2 pos = (px+.5)/ART_GRID;
	float n = grain(px)-.5;
	float patches = vnoise(pos*2.3)-.5;
	float mv = vnoise(pos*.1)*.56 + vnoise(pos*.35)*.44 - .5;
	float sun = clamp(.55 + mv*1.35 + patches*.25 + n*.12,0.,1.);
	vec3 green = mix(vec3(.43,.62,.66),vec3(1.22,1.03,.65),sun);
	// Litter and soil thin out with distance from the clearing. Their edges
	// break up per art pixel the way the clearing's splat edges do.
	float rough = (patches*.72 + (grain(floor(px/3.))-.5)*.43 + n*.42)*.4;
	float litter = vnoise(pos*.42+7.1)*.7 + vnoise(pos*1.3)*.3 + rough;
	float soil = vnoise(pos*.55+31.4)*.6 + vnoise(pos*1.9+3.)*.4 + rough;
	vec3 col = texture(grass,uv).rgb*green;
	if (litter > .72 - depth*.42) col = texture(forest_floor,uv).rgb*green;
	if (soil > .9 - depth*.2) col = path_soil(texture(dirt_path,uv).rgb,px);
	return col*(1.+mv*.18);
}
float patch(vec2 xy) {
	vec2 uv = smoothstep(vec2(0.),vec2(1.),fract(xy));
	vec2 p = floor(xy);
	return mix(mix(grain(p),grain(p+vec2(1,0)),uv.x),
		mix(grain(p+vec2(0,1)),grain(p+vec2(1,1)),uv.x),uv.y);
}
void fragment() {
	vec2 px = art_texel(world.xz, 48.);
	vec2 uv = ground_uv(floor(px*.5),48.,128.);
	vec2 tile = floor(px/3.);
	float n = grain(tile);
	float broad = patch(tile/39.);
	float meadow = patch(tile/13.)*.43 + broad*.57;
	float wobble = (patch(tile/5.)-.5)*.49 + (n-.5)*.26;
	vec3 turf = texture(grass,uv).rgb;
	float lightness = dot(turf,vec3(.3,.6,.1));
	float tone = floor(meadow*5.+n*.43)/5.;
	vec3 col = COLOR.rgb * (.27+lightness*1.57);
	col *= mix(vec3(.53,.76,.94),vec3(1.27,1.15,.95),tone);
	// Short groups of blades let meadow colour show through worn soil.
	vec2 sprig = floor(px/vec2(17.,13.));
	float seed = grain(sprig);
	vec2 d = mod(px,vec2(17.,13.))-vec2(6.+floor(seed*5.),5.+floor(grain(sprig+3.)*4.));
	if(seed>.63 && abs(d.x)<5. && abs(d.y)<4.) {
		if(d.y>=1. && d.y<=2.) col *= .64;
		if((abs(d.x+3.)<1.5 && d.y>=-1. && d.y<2.) || (abs(d.x)<1.5 && d.y<1.) || (d.x>=2. && d.y==-1.))
			col *= vec3(1.42,1.25,.92);
	}
	if (fringe > 0.) {
		// Keep both ends pure. Noise only bends the middle of the transition.
		vec2 apx = floor(world.xz*ART_GRID);
		float bend = (vnoise(apx/ART_GRID*.21)-.5)*.62 + (broad-.5)*.3;
		float front = smoothstep(0.,1.,fringe + bend*fringe*(1.-fringe));
		col = mix(col,clearing_floor(apx,uv,front),front);
		// The clearing's floor is shaded by its baked canopy occlusion.
		col *= 1. - .12*fringe;
	}
	float road = coverage(UV.x,wobble*.65);
	if (road>0.) {
		vec3 path = path_soil(texture(dirt_path,uv).rgb,floor(px*.5))*(.88+.23*tone);
		if (UV.y<5. && world.y>-.18) {
			path = vec3(.44,.22,.105)*(.75+grain(vec2(floor(px.x/18.),1.))*.4);
			if(mod(px.x,18.)<2.) path *= .45;
			else if(mod(px.x,18.)<4.) path *= 1.32;
			if(abs(fract(px.y/10.)-.5)<.12) path*=.9;
		}
		col = mix(col,path,road);
	}
	float shore = 1.-smoothstep(-.16,.12,world.y-wobble*.32);
	if (shore>0.) {
		vec3 sand = texture(riverbank,uv).rgb * mix(vec3(.57,.76,.83),vec3(1.),smoothstep(-.22,.02,world.y));
		col = mix(col,sand,shore);
	}
	float cliff = 1.-smoothstep(.71,.89,slope.y-wobble*.15);
	if (cliff>0.) {
		vec2 ux = (art_texel(vec2(world.z,-world.y),48.)+.5)/128.;
		vec2 uz = (art_texel(vec2(world.x,-world.y),48.)+.5)/128.;
		float side = smoothstep(-.23,.23,abs(slope.x)-abs(slope.z));
		vec3 rock = mix(texture(cliff_rock,uz).rgb,texture(cliff_rock,ux).rgb,side);
		col = mix(col,rock,cliff);
	}
	col = season_ground(col, season_green(col), slope.y, px);
	ALBEDO = col*(.94+.09*grain(px));
	ROUGHNESS = 1.;
}
void light() {
	float cloud = LIGHT_IS_DIRECTIONAL ? cloud_light(world) : 1.;
	float ndl = max(dot(NORMAL,LIGHT),0.);
	// The clearing's two-band toon response, faded out with the fringe.
	float band = ndl < 0.12 ? ndl * 0.6 : (ndl < 0.55 ? 0.55 : 1.0) * ndl + 0.1;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * mix(ndl, band*1.15, fringe) * cloud / PI;
}
