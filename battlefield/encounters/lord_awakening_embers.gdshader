shader_type canvas_item;
render_mode unshaded;
uniform float clock = 0.0;
uniform float strength = 0.0;
varying float ember_fade;
void vertex() {
	float seed = INSTANCE_CUSTOM.r;
	float drift = fract(clock*(0.12+INSTANCE_CUSTOM.g*0.12)+seed);
	VERTEX *= 0.85+INSTANCE_CUSTOM.b*0.3;
	VERTEX += vec2(sin(clock*0.8+seed*24.0)*21.0,-drift*86.0);
	ember_fade = sin(drift*3.14159)*strength;
}
void fragment() {
	float r = length(UV-0.5)*2.0;
	float a = (1.0-smoothstep(0.1,1.0,r))*ember_fade*0.50;
	COLOR = vec4(mix(vec3(0.76,0.03,0.16),vec3(1.0,0.64,0.39),1.0-smoothstep(0.05,0.45,r)),a);
}
