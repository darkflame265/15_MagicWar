extends RefCounted
const DURATION := 2.5
static func draw(canvas: CanvasItem, point: Vector2, elapsed: float) -> void:
	var t := clampf(elapsed/DURATION,0.0,1.0)
	var ink := Color("#e76baf")
	var radius := 70.0+210.0*smoothstep(0.0,1.0,t)
	canvas.draw_circle(point,radius,Color(ink,0.08),true,-1,true)
	for ring in 3:
		canvas.draw_arc(point,radius*(0.55+ring*0.21),elapsed*(ring+1),elapsed*(ring+1)+TAU*0.92,64,Color(ink,0.65),2.5,true)
	for i in 12:
		var axis := Vector2.from_angle(TAU*i/12.0-elapsed*1.8)
		canvas.draw_line(point+axis*radius,point+axis*(radius*0.75),Color("#ffe0a4",0.75),2.0,true)
	var flash := maxf(0.0,1.0-absf(elapsed-1.3)/0.23)
	canvas.draw_circle(point-Vector2(0,50),90.0*flash,Color("#fff1dc",0.8*flash),true,-1,true)
