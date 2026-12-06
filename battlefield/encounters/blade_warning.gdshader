shader_type canvas_item;
render_mode unshaded;
uniform bool awakened = false;
uniform int mode = 0;
varying vec4 data;
void vertex() {
	data = INSTANCE_CUSTOM;
}
void fragment() {
	if (mode==1) {
		// One instanced quad per aim line, with visible locked direction.
		float edge = 1.0-smoothstep(0.18,0.5,abs(UV.y-0.5));
		float dash = mix(step(0.38,fract(UV.x*12.0)),1.0,data.r);
		vec3 ink = vec3(0.733,0.804,0.863);
		COLOR = vec4(mix(ink,vec3(1.0,0.96,0.89),data.r*0.6),edge*dash*mix(0.48,0.95,data.r));
	} else {
		vec4 texel = texture(TEXTURE,UV);
		float v = max(texel.r,max(texel.g,texel.b));
		texel.rgb = mix(vec3(0.733,0.804,0.863)*v,vec3(1.0),smoothstep(0.70,1.0,v)*0.70);
		if (mode==0) {
			texel.rgb = mix(texel.rgb,vec3(1.0),data.r*0.20);
			texel.a *= mix(0.85,1.0,data.g);
		} else {
			texel.a *= data.g*0.85;
		}
		COLOR = texel;
	}
}
