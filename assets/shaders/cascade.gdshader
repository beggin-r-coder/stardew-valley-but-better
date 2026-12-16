shader_type spatial;
render_mode cull_disabled, specular_disabled;
void fragment(){
	vec2 pixel = floor(UV*vec2(60.,64.));
	float stripe = fract(sin(floor(pixel.x/3.)*19.17)*317.);
	float glint = fract((pixel.y-floor(TIME*42.*(1.+stripe)))/26.+stripe);
	vec3 water = mix(vec3(.05,.27,.42),vec3(.24,.66,.76),stripe);
	if(glint<.11 || pixel.y>59.-stripe*5. || pixel.y<2.) water=vec3(.72,.95,1.);
	ALBEDO=water;
	EMISSION=water*.18;
}
