extends RefCounted
## Indexed by LordMage.Spell; presentation palette only.
const COLORS := [Color("#60a5fa"),Color("#ff284d"),Color("#ff9638"),Color("#ffe486"),Color("#b38aff"),Color("#bae5f5"),Color("#f5f2ff"),Color("#43c9b1")]

static func color_for(pattern: int) -> Color:
	return COLORS[pattern] if pattern>=0 and pattern<COLORS.size() else Color("#d5b27b")

static func draw(canvas: CanvasItem, p: Vector2, now: float, pattern: int, ink: Color, energy: float, phase: int) -> void:
	var count := 14 if phase==2 else 7
	var radius := 29.0 if phase==2 else 24.0
	var speed := 1.4 if phase==2 else 1.0
	var tint := Color(ink,clampf(energy*0.72,0.0,0.9))
	for i in count:
		var a := float(i)*TAU/count+now*0.65*speed
		var t := fposmod(now*0.8*speed+float(i)/count,1.0)
		var q := p+Vector2.from_angle(a)*radius
		match pattern:
			0:
				q = p+Vector2(-radius+2.0*radius*t,-radius+float(i%3)*4.0)
				canvas.draw_line(q-Vector2(4,0),q,tint,1.2,true)
			1:
				q = p+Vector2.from_angle(a)*lerpf(radius+8.0,10.0,t)
				canvas.draw_line(q+Vector2.from_angle(a)*4.0,q,tint,1.3,true)
			2:
				if i<2:
					canvas.draw_arc(p,12.0+radius*t,0,TAU,32,Color(ink,energy*(1.0-t)*0.65),1.2,true)
			3:
				q = p+Vector2((float(i%3)-1.0)*4.0,-8.0-radius*t)
				canvas.draw_line(q,q+Vector2(0,6),tint,1.5,true)
			4:
				q = p+Vector2(cos(a)*radius*0.8,-8.0-radius*t)
				canvas.draw_line(q,q+Vector2(0,4),tint,1.0,true)
			5:
				var axis := Vector2.from_angle(a)
				canvas.draw_line(q-axis*4,q+axis*5,tint,1.8,true)
				canvas.draw_line(q-axis*2-axis.orthogonal()*2,q-axis*2+axis.orthogonal()*2,tint,1.0,true)
			6:
				if i==0:
					canvas.draw_line(p+Vector2(-radius,-14),p+Vector2(radius,-14),tint,1.5,true)
					canvas.draw_line(p+Vector2(0,-14-radius*0.6),p+Vector2(0,-14+radius*0.6),tint,1.5,true)
			7:
				if i<2:
					var r := radius*(0.7+0.3*t)
					canvas.draw_rect(Rect2(p-Vector2.ONE*r,Vector2.ONE*r*2),Color(ink,energy*(1.0-t)*0.45),false,1.0)
		if pattern in [0,1,4]:
			canvas.draw_circle(q,1.4,tint)
