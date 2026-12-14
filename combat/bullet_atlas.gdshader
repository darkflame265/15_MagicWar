shader_type canvas_item;
render_mode unshaded;

varying vec2 atlas_uv;
varying vec3 bullet_tint;
varying vec2 bolt_uv;
varying float is_lightning;
varying float is_boss;
varying float is_blade;
varying float is_arrow;
uniform sampler2D blade_texture : source_color, filter_linear;
uniform bool lord_phase_two = false;

void vertex() {
	// Native instance alpha selects the sprite without changing the buffer layout.
	is_blade = (COLOR.a > 0.035 && COLOR.a < 0.09) ? 1.0 : 0.0;
	// Half-step selectors do not overlap existing tile codes or blade.
	is_arrow = ((COLOR.a > 0.92 && COLOR.a < 0.95) || (COLOR.a > 0.80 && COLOR.a < 0.83)) ? 1.0 : 0.0;
	float tile = is_arrow > 0.5 ? (COLOR.a > 0.9 ? 8.0 : 9.0) : floor((1.0 - COLOR.a) * 8.0 + 0.5);
	atlas_uv = (UV * 62.0 + vec2(1.0 + tile * 64.0, 1.0)) / vec2(640.0, 64.0);
	bullet_tint = COLOR.rgb;
	is_boss = tile >= 5.5 && is_arrow < 0.5 ? 1.0 : 0.0;
	if (is_arrow > 0.5) { VERTEX.x -= 4.62; }
	bolt_uv = UV;
	// Visual-only scaling: native collision radii remain unchanged.
	if (is_blade > 0.5) {
		VERTEX *= 1.20;
	}
	if (is_boss > 0.5 && is_blade < 0.5) {
		float scale = tile > 6.5 ? 1.45 : (COLOR.r < 0.9 ? 1.20 : 1.30);
		VERTEX *= scale;
	}
	// The native Lightning instance uses the yellow tint (1, .85, .18) on tile zero.
	is_lightning = (tile < 0.5 && COLOR.r > 0.98 && abs(COLOR.g - 0.85) < 0.02 && abs(COLOR.b - 0.18) < 0.02) ? 1.0 : 0.0;
	if (is_lightning > 0.5) {
		VERTEX = VERTEX * vec2(2.6, 3.8) - vec2(7.4, 0.0);
	}
}

void fragment() {
	if (is_blade > 0.5) {
		vec4 blade = texture(blade_texture, bolt_uv);
		float value = max(blade.r,max(blade.g,blade.b));
		blade.rgb = mix(vec3(0.733,0.804,0.863)*value,vec3(1.0),smoothstep(0.70,1.0,value)*0.70);
		COLOR = blade;
	} else if (is_arrow > 0.5) {
		COLOR = texture(TEXTURE, atlas_uv);
	} else if (is_lightning > 0.5) {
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
		if (is_boss > 0.5) {
			vec3 tint = bullet_tint;
			vec3 rim = mix(vec3(0.12, 0.035, 0.09), tint, glyph.g);
			COLOR = vec4(mix(rim, vec3(1.0), glyph.r), glyph.a);
		} else {
			COLOR = vec4(glyph.rgb * bullet_tint, glyph.a);
		}
	}
}
