shader_type canvas_item;
render_mode unshaded;

varying vec2 atlas_uv;
varying vec3 bullet_tint;

void vertex() {
	// Native instance alpha selects the sprite without changing the buffer layout.
	float tile = COLOR.a < 0.75 ? 1.0 : 0.0;
	atlas_uv = (UV * 62.0 + vec2(1.0 + tile * 64.0, 1.0)) / vec2(128.0, 64.0);
	bullet_tint = COLOR.rgb;
}

void fragment() {
	vec4 glyph = texture(TEXTURE, atlas_uv);
	COLOR = vec4(glyph.rgb * bullet_tint, glyph.a);
}
