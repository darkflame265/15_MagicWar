shader_type canvas_item;
render_mode unshaded;
uniform float clock = 0.0;
uniform float age = -1.0;
uniform float power = 0.0;
uniform float casting = 0.0;
uniform float layer_mode = 0.0;
const float TAU_F = 6.2831853;

float ring(float r, float radius, float thickness) {
	return 1.0 - smoothstep(thickness, thickness + 0.006, abs(r-radius));
}
float noise_hash(float x) {
	return fract(sin(x*127.1+41.7)*43758.5453);
}
void fragment() {
	vec2 p = (UV-0.5)*2.0;
	float a = 0.0;
	vec3 ink = vec3(0.76,0.035,0.17);
	if (layer_mode < 0.5) {
		// Ground runes: narrow strokes, two counter-rotating rings and a precise pulse warning.
		float r = length(p);
		float theta = atan(p.y,p.x);
		float growth = age >= 0.0 && age < 2.5 ? mix(0.32,0.89,smoothstep(0.0,1.3,age)) : 0.37;
		float t = clock*(0.65+casting*0.65);
		float runes = step(0.78,cos(theta*18.0+t*3.0));
		float inner_runes = step(0.65,cos(theta*12.0-t*4.0));
		float outer = ring(r,growth,0.004)+ring(r,growth*0.91,0.003);
		outer += runes*step(growth*0.92,r)*(1.0-step(growth*0.99,r))*0.8;
		float inner = ring(r,growth*0.68,0.005)+inner_runes*ring(r,growth*0.77,0.015);
		float spokes = pow(max(0.0,cos(theta*6.0+t)),22.0)*step(growth*0.48,r)*(1.0-step(growth*0.70,r));
		a = clamp(outer+inner*0.75+spokes*0.45,0.0,1.0)*power*(0.55+casting*0.22);
		if (age>=1.75 && age<2.5) {
			// radius 280 world px on a 640 px quad: accurately telegraphs existing impact.
			a = max(a,ring(r,0.875,0.006)*(0.50+0.36*smoothstep(1.75,2.5,age)));
		}
		if (age>=2.5 && age<3.05) {
			float k = (age-2.5)/0.55;
			a = max(a,ring(r,mix(0.16,0.98,k),0.018)*(1.0-k)*0.92);
		}
		ink = mix(ink,vec3(1.0,0.48,0.37),clamp(outer+inner,0.0,1.0));
	} else {
		// Aura and pillar in a small local quad. No screen texture or blur.
		float r = length(p*vec2(1.0,0.83));
		float theta = atan(p.y,p.x);
		float flicker = 0.5+0.5*sin(theta*7.0+clock*5.0+sin(theta*13.0-clock*3.0));
		float edge = 0.43+0.075*flicker+casting*0.08;
		float flame = exp(-pow((r-edge)*9.0,2.0))*(0.20+0.43*flicker);
		float haze = exp(-pow((r-0.48)*5.0,2.0))*0.16;
		a = (flame+haze)*power*(0.55+0.23*sin(clock*3.0)+casting*0.2);
		ink = mix(vec3(0.14,0.015,0.055),vec3(1.0,0.08,0.24),flicker);
		// Twelve bounded GPU motes; travel upward around the silhouette.
		for (int i=0;i<12;i++) {
			float seed = float(i);
			float f = fract(clock*0.55+noise_hash(seed));
			vec2 pos = vec2((noise_hash(seed+19.0)-0.5)*1.25+sin(f*6.0+seed)*0.09,0.65-f*1.5);
			float mote = (1.0-smoothstep(0.012,0.034,length(p-pos)))*sin(f*3.14159)*power;
			a = max(a,mote*0.85);
		}
		if (age>=0.0 && age<2.5) {
			float gathering = smoothstep(0.2,1.2,age)*(1.0-smoothstep(1.3,1.65,age));
			float rays = pow(max(0.0,cos(theta*9.0-clock*5.0+r*18.0)),15.0)*exp(-r*2.6);
			a = max(a,rays*gathering*0.72);
			float burst = smoothstep(1.12,1.3,age)*(1.0-smoothstep(1.3,1.75,age));
			float pillar = exp(-pow(p.x*4.5,2.0))*(1.0-smoothstep(0.16,0.96,abs(p.y+0.08)));
			a = max(a,pillar*burst*0.88);
			ink = mix(ink,vec3(1.0,0.48,0.35),burst*0.85);
		}
		a *= 1.0-smoothstep(0.78,1.0,length(p));
	}
	COLOR = vec4(ink,clamp(a,0.0,0.95));
}
