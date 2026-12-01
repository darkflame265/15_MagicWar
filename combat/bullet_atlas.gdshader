shader_type canvas_item;
render_mode unshaded;

varying vec2 atlas_uv;
varying vec3 bullet_tint;
varying vec2 bolt_uv;
varying float is_lightning;

void vertex() {
	// Native instance alpha selects the sprite without changing the buffer layout.
	float tile = floor((1.0 - COLOR.a) * 8.0 + 0.5);
	atlas_uv = (UV * 62.0 + vec2(1.0 + tile * 64.0, 1.0)) / vec2(384.0, 64.0);
	bullet_tint = COLOR.rgb;
	bolt_uv = UV;
	// The native Lightning instance uses the yellow tint (1, .85, .18) on tile zero.
	is_lightning = (tile < 0.5 && COLOR.r > 0.98 && abs(COLOR.g - 0.85) < 0.02 && abs(COLOR.b - 0.18) < 0.02) ? 1.0 : 0.0;
	if (is_lightning > 0.5) {
		VERTEX = VERTEX * vec2(2.6, 3.8) - vec2(7.4, 0.0);
	}
}

void fragment() {
	if (is_lightning > 0.5) {
		float x = bolt_uv.x;
		float spine = 0.5 + 0.20 * sin(x * 25.0) * sin(x * 3.14159);
		float gap = abs(bolt_uv.y - spine);
		float core = (1.0 - smoothstep(0.045, 0.13, gap)) * smoothstep(0.06, 0.77, x);
		float halo = (1.0 - smoothstep(0.08, 0.38, gap)) * smoothstep(0.0, 0.55, x) * 0.38;
		float branch_y = 0.37 + (x - 0.18) * 0.65;
		float branch = (1.0 - smoothstep(0.025, 0.077, abs(bolt_uv.y - branch_y))) *
			smoothstep(0.14, 0.27, x) * (1.0 - smoothstep(0.49, 0.65, x)) * 0.65;
		float tip = 1.0 - smoothstep(0.94, 1.0, x);
		COLOR = vec4(mix(vec3(1.0, 0.64, 0.11), vec3(1.0, 0.98, 0.85), core),
			max(max(core, halo), branch) * tip);
	} else {
		vec4 glyph = texture(TEXTURE, atlas_uv);
		COLOR = vec4(glyph.rgb * bullet_tint, glyph.a);
	}
}
