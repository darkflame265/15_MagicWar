shader_type canvas_item;
render_mode unshaded;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform bool awakened = false;
void fragment() {
	// Cached mask: red = outer orb, green = bright core, blue = inward line.
	vec3 mask = texture(TEXTURE, UV).rgb;
	float outer = mask.r * mix(0.35, 0.85, progress);
	float core = mask.g;
	float line = mask.b * 0.6;
	float alpha = core + outer * (1.0 - core) + line * (1.0 - core) * (1.0 - outer);
	vec3 rgb = vec3(1.0, 0.94, 0.88) * core
		+ vec3(1.0, 0.090, 0.235) * outer * (1.0 - core)
		+ vec3(1.0, 0.30, 0.40) * line * (1.0 - core) * (1.0 - outer);
	if (awakened) {
		rgb = mix(rgb,vec3(1.0,0.19,0.32)*alpha,0.22*(1.0-core));
		vec2 tip = vec2((UV.x-0.785714)*42.0,(UV.y-0.5)*18.0);
		float rune = (1.0-smoothstep(0.25,0.70,abs(length(tip)-8.0)))*step(-0.15,cos(atan(tip.y,tip.x)*4.0));
		float glow = rune*(0.25+progress*0.32);
		rgb += vec3(1.0,0.23,0.32)*glow*(1.0-alpha);
		alpha += glow*(1.0-alpha);
	}
	COLOR = vec4(rgb / max(alpha, 0.00001), alpha);
}
