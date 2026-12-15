// Placement preview: flat translucent tint (green = valid, red = invalid) with a
// pixel-stepped scanline shimmer so it reads as a hologram, never as real geometry.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 color : source_color = vec4(0.4, 1.0, 0.5, 0.45);

void fragment() {
	float line = step(0.5, fract(floor(FRAGCOORD.y / 3.0) * 0.5 + TIME * 0.0));
	float pulse = 0.85 + 0.15 * sin(TIME * 5.0);
	ALBEDO = color.rgb;
	ALPHA = color.a * pulse * mix(0.75, 1.0, line);
}
