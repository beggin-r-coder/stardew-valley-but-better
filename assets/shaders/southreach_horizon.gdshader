// A distant skyline behind the streamed terrain. Static world X keeps the
// trees rooted while the player moves. DayNight supplies the current haze.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_never;
uniform vec4 haze : source_color = vec4(.6,.73,.8,1.);
varying vec2 pos;

void vertex() {
	pos = (MODEL_MATRIX*vec4(VERTEX,1.)).xy;
}
float tree_line(float x) {
	float id = floor(x);
	float n = fract(sin(id*15.42)*886.36);
	float flank = abs(fract(x)-.5);
	return (.8+n*1.6)*max(0.,1.-flank*2.6);
}
void fragment() {
	vec2 p = floor(pos*6.)/6.;
	float x = p.x;
	float far_line = 10. + 3.*sin(x*.105) + 1.8*sin(x*.27) + .65*cos(x*.56);
	float middle = 5.+2.5*cos(x*.146)-1.1*sin(x*.32)+tree_line(x*.88);
	float near_line = 1.3+1.35*sin(x*.123)+tree_line(x*.52)*1.7;
	vec3 c = haze.rgb;
	if (p.y < far_line) c *= vec3(.75,.83,.98);
	if (p.y < far_line-1.2+sin(x*.53)) c *= vec3(.88,.95,1.);
	if (p.y < middle) c = haze.rgb*vec3(.42,.65,.79);
	if (p.y < near_line) c = haze.rgb*vec3(.28,.51,.56);
	ALBEDO = mix(c,haze.rgb,.48+.21*smoothstep(4.,17.,p.y));
}
