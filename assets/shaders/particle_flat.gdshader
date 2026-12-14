// Ground/water-aligned pixel particles (ripple rings, splash marks). The mesh is a
// horizontal quad (QuadMesh FACE_Y), so rings lie on the water surface and squash
// with the camera pitch like everything else on the ground. Unshaded, no depth write.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D tex : source_color, filter_nearest;
uniform float glow = 0.0;
void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = t.rgb * COLOR.rgb * (1.0 + glow);
	ALPHA = t.a * COLOR.a;
}
