// Small pixel health bar that always faces the camera. One quad, per-instance fill.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, blend_mix;

instance uniform float fill = 1.0;
instance uniform float alpha = 1.0;

void vertex() {
	// spherical billboard keeping the model scale
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 px = floor(UV * vec2(24.0, 4.0));
	bool border = px.y < 1.0 || px.y > 2.0 || px.x < 1.0 || px.x > 22.0;
	float fx = (px.x - 1.0) / 22.0;
	vec3 c = vec3(0.08, 0.05, 0.04);
	if (!border) {
		c = fx < fill ? mix(vec3(0.86, 0.22, 0.18), vec3(1.0, 0.52, 0.36), step(px.y, 1.5)) : vec3(0.27, 0.13, 0.11);
	}
	ALBEDO = c;
	ALPHA = alpha;
}
