// Tiny pixel particles (dust, leaves, fireflies, sparks). Uses vertex COLOR from CPUParticles3D.
// tumble > 0 squashes the card horizontally in pixel steps (a leaf flipping as it falls).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D tex : source_color, filter_nearest;
uniform float glow = 0.0;
uniform float tumble = 0.0;   // flips per second (0 = off)
void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	if (tumble > 0.0) {
		float ph = float(INSTANCE_ID) * 1.713;
		float c = cos(TIME * tumble * 6.283 + ph);
		sx *= max(floor(abs(c) * 4.0 + 0.5) / 4.0, 0.25);
	}
	// billboard keeping particle scale
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(sx, 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = t.rgb * COLOR.rgb * (1.0 + glow);
	ALPHA = t.a * COLOR.a;
}
