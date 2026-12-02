shader_type canvas_item;
render_mode unshaded;

uniform float charge : hint_range(0.0, 1.0);

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float violet = smoothstep(0.045, 0.19, min(art.r, art.b) - art.g);
	float blue = smoothstep(0.04, 0.19, art.b - art.r * 0.82);
	float magic = violet * blue;
	art.rgb *= mix(vec3(1.0), mix(vec3(0.28, 0.35, 0.32), vec3(1.0), charge), magic);
	COLOR = art;
}
