shader_type canvas_item;
render_mode unshaded;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	// Cached mask: red = outer orb, green = bright core, blue = inward line.
	vec3 mask = texture(TEXTURE, UV).rgb;
	float outer = mask.r * mix(0.35, 0.85, progress);
	float core = mask.g;
	float line = mask.b * 0.6;
	float alpha = core + outer * (1.0 - core) + line * (1.0 - core) * (1.0 - outer);
	vec3 rgb = vec3(1.0, 0.94, 0.88) * core
		+ vec3(1.0, 0.396, 0.49) * outer * (1.0 - core)
		+ vec3(1.0, 0.604, 0.616) * line * (1.0 - core) * (1.0 - outer);
	COLOR = vec4(rgb / max(alpha, 0.00001), alpha);
}
