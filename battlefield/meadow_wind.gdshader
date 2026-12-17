shader_type canvas_item;
uniform vec4 weather; // time, camera-independent gust centre, strength, dash
uniform vec2 traveller;
uniform float struck_at = -10.0;
uniform int fabric = 0; // grass, canopy, pennant
varying vec2 local_uv;
varying vec4 tint;
varying float breeze;

void vertex(){
	float dx = (VERTEX.x-weather.y)/230.0;
	breeze = 0.16 + 0.16*sin(weather.x*2.3-VERTEX.x*0.009)
		+ weather.z*max(0.0,1.0-dx*dx);
	if(fabric==0){
		vec2 away=VERTEX-traveller;
		float brush=(1.0-smoothstep(12.0,54.0+weather.w*26.0,length(away)));
		float tip=1.0-UV.y;
		VERTEX.x+=tip*(breeze*4.0+sin(VERTEX.x*0.12+weather.x*3.0)*0.55
			+clamp(away.x/16.0,-1.0,1.0)*brush*(5.0+weather.w*7.0));
		VERTEX.y+=tip*brush*(4.0+weather.w*6.0);
	}
	float age=weather.x-struck_at;
	if(fabric!=0 && age>=0.0 && age<0.45){
		breeze+=sin(age*42.0)*1.4*(1.0-age/0.45);
	}
	local_uv=UV;
	tint=COLOR;
}

void fragment(){
	vec2 p=local_uv;
	vec2 uv=UV;
	if(fabric==1){
		// Top seam and both tying posts are pinned.
		float edge=p.y-p.x*0.21;
		float mask=smoothstep(0.06,0.23,edge)*(1.0-smoothstep(0.31,0.35,edge))
			*smoothstep(0.15,0.34,p.x)*(1.0-smoothstep(0.56,0.72,p.x));
		uv.y+=mask*breeze*(0.027+0.014*sin(14.0*p.x-weather.x*4.0));
	}else if(fabric==2){
		p=p*vec2(3.0,2.0)-vec2(1.0,0.0);
		float mask=smoothstep(0.32,0.49,p.y)*(1.0-smoothstep(0.53,0.59,p.y))
			*smoothstep(0.50,0.55,p.x)*(1.0-smoothstep(0.62,0.66,p.x));
		uv.y+=mask*breeze*0.012*sin(weather.x*5.0-25.0*p.x);
	}
	if(fabric==3){
		float panel=fract(p.x*16.0);
		float hem=smoothstep(0.38,0.85,p.y)*smoothstep(0.15,0.23,panel)*(1.0-smoothstep(0.77,0.85,panel));
		uv.x-=hem*breeze*0.002;
		uv.y+=hem*breeze*0.030*sin(panel*12.0-weather.x*4.0);
	}else if(fabric==4){
		uv.x=clamp(p.x-breeze*0.022*(1.0-p.y)*sin(p.x*26.0+weather.x*3.0),0.0,1.0);
	}
	if(fabric!=0){
		COLOR=texture(TEXTURE,uv)*tint;
	}
}
