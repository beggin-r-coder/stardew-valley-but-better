shader_type canvas_item;
// Villager portrait in UI: the same palette-key swap as pixel_sprite.gdshader
// (one shared body atlas, per-villager colours).
uniform vec4 npc_palette[25] : source_color;

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.r > 0.98 && c.g > 0.98 && c.b < 0.8) {
		int k = int(round((c.b * 255.0 - 4.0) / 8.0));
		c.rgb = npc_palette[clamp(k, 0, 24)].rgb;
	}
	COLOR = c;
}
