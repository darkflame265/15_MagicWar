shader_type canvas_item;
render_mode unshaded;
uniform float strength = 0.0;
uniform float pulse = 0.0;
void fragment() {
	vec2 p = abs(UV-0.5)*2.0;
	float edge = smoothstep(0.42,1.20,length(p));
	float corners = smoothstep(0.5,1.0,max(p.x,p.y));
	float a = strength*(edge*0.09+corners*0.09)+pulse*edge*0.13;
	COLOR = vec4(mix(vec3(0.13,0.008,0.045),vec3(0.82,0.055,0.11),pulse),min(a,0.27));
}
