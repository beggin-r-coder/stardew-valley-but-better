shader_type spatial;
render_mode specular_disabled;
#include "res://assets/shaders/world_grid.gdshaderinc"
#include "res://assets/shaders/cloud_shadows.gdshaderinc"

global uniform vec3 player_position;
global uniform vec4 build_cut;
global uniform vec2 build_cut_fwd;
instance uniform vec4 highlight = vec4(0.);
instance uniform float cut_mode = 0.;
varying vec3 world;

// The mesh carries metres along each face in UV and the surface type in UV2.
// Quantize before generating the pattern, so the ink moves with the house.
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}
float noise_at(vec2 p) {
	vec3 a = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	a += dot(a,a.yzx+33.33);
	return fract((a.x+a.y)*a.z);
}
void fragment() {
	vec2 d = world.xz-build_cut.xz;
	float r = length(d);
	if (cut_mode>0.5 && build_cut.w>0.5 && r<9. &&
		(cut_mode>1.5 || (dot(d,build_cut_fwd)<.4 && world.y>build_cut.y+1.05))) {
		if (smoothstep(6.5,9.,r)<noise_at(floor(FRAGCOORD.xy))) discard;
	}
	if (cut_mode<.5 && world.z>player_position.z+.15) {
		vec3 pc = (VIEW_MATRIX*vec4(player_position+vec3(0.,.95,0.),1.)).xyz;
		float dist = length((VERTEX.xy - pc.xy*VERTEX.z/pc.z)*vec2(1.,.78));
		if (dist < 1.45 && noise_at(floor(FRAGCOORD.xy))>smoothstep(.85,1.45,dist)) discard;
	}
	vec2 p = floor(UV*ART_GRID);
	float n = noise_at(p);
	int style = int(UV2.x+.5);
	vec3 base = COLOR.rgb;
	float shade = 1.;
	if (style==1) { // staggered ceramic scales with clipped corners
		float row = floor(p.y/8.);
		float x = p.x+mod(row,2.)*6.;
		float edge = abs(mod(x,12.)-5.5);
		float y = mod(p.y,8.);
		float level = noise_at(vec2(floor(x/12.),row));
		shade = .74+floor(level*5.)*.091 + .06*n;
		// Gather lichen in irregular patches near the lower tile courses.
		vec2 patch_px = floor(world.xz*ART_GRID);
		float moss = cloud_noise(patch_px/19.) + .18*n;
		if (moss>.88 && UV.y > UV2.y*.48 && NORMAL.y>0.)
			base = mix(base,vec3(.24,.38,.082),.52);
		if (y==0. || edge>5. || (y>=6. && edge>10.-y)) shade *= .38;
		else if (y==1. || (edge>4. && y<5.)) shade *= .74;
		else if (y==6. && edge<4. && n>.15) shade *= 1.32;
		else if (y==7.) shade *= .85;
	} else if (style==2) { // thatch
		float y = mod(p.y+floor(noise_at(vec2(p.x,0.))*3.),11.);
		shade = .73 + .48*noise_at(vec2(p.x,floor(p.y/11.))) + .1*n;
		if (y<2.) shade*=.56;
		else if (y==9.) shade*=1.23;
	} else if (style==3) { // split timber
		shade = .82+.31*noise_at(floor(p/vec2(11.,1.)))+.09*n;
		if (min(UV.y,UV2.y-UV.y)<.045) shade *= .58;
		else if (UV.y<.085) shade *= 1.32;
	} else if (style==4) { // warm panes and lamps
		shade = .66+.48*floor(fract(UV.y/max(.01,UV2.y))*4.)/3.;
		if (mod(p.x+p.y,14.)<2.) shade+=.19;
	} else if (style==5) { // uneven masonry
		vec2 u = vec2(p.x+floor(p.y/6.)*7.,p.y);
		shade = .74+.42*noise_at(floor(u/vec2(13.,6.)))+.12*n;
		if (n<.08) shade *= .75;
		if (mod(u.x,13.)==0. || mod(u.y,6.)==0.) shade *= .47;
		else if (mod(u.y,6.)==1.) shade *= 1.18;
	} else {
		shade = .92+.1*noise_at(floor(p/4.))+.04*n;
	}
	vec3 c = base*shade;
	ALBEDO = mix(c,highlight.rgb,highlight.a);
	EMISSION = c*(style==4 ? 1.05 : .045)+highlight.rgb*highlight.a*.35;
	ROUGHNESS = 1.;
}
void light() {
	float cloud = LIGHT_IS_DIRECTIONAL ? cloud_light(world) : 1.;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * max(dot(NORMAL,LIGHT)*.84+.16,0.) * cloud / PI;
}
