// Soft-edged pixel blob shadow anchoring sprites to the ground.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 color : source_color = vec4(0.08, 0.06, 0.08, 0.38);
uniform float steps = 3.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p);
	float a = 1.0 - smoothstep(0.45, 1.0, d);
	a = floor(a * steps + 0.5) / steps;
	ALBEDO = color.rgb;
	ALPHA = a * color.a;
}
