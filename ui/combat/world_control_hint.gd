extends RefCounted
# Stateless, world-space control signs. No input, timers, saves or collision.
const LightFx = preload("res://ui/combat/reaper_light.gd")
const GOLD := Color("#fade8c")
const BORDER := Color("#c1d6e5")
const DARK := Color("#101824")
const JADE := Color("#b4efdc")

static func key(canvas:CanvasItem,font:Font,center:Vector2,label:String,width:float,lit:bool,clock:float)->void:
	var color:=GOLD if lit else BORDER
	var frame:=Rect2(center-Vector2(width,28)*0.5,Vector2(width,28))
	if lit:LightFx.pool(canvas,center,Vector2(width*0.75+15,42),Color(color,0.42+0.25*sin(clock*4)))
	canvas.draw_rect(frame,DARK)
	canvas.draw_rect(frame,color,false,1.5,true)
	canvas.draw_string(font,frame.position+Vector2(0,20),label,HORIZONTAL_ALIGNMENT_CENTER,width,18,color)

static func wasd(canvas:CanvasItem,font:Font,center:Vector2,clock:float)->void:
	for i in 4:
		var offset:Vector2=[Vector2(0,-32),Vector2(-32,0),Vector2.ZERO,Vector2(32,0)][i]
		key(canvas,font,center+offset,["W","A","S","D"][i],28.0,i==3,clock)

static func mouse(canvas:CanvasItem,center:Vector2,right:bool,clock:float)->void:
	var p:=center-Vector2(0,7.5)
	var side:=1.0 if right else -1.0
	LightFx.pool(canvas,p+Vector2(side*6,-1),Vector2(31,31),Color(GOLD,0.32+0.18*sin(clock*5)))
	canvas.draw_line(p,p+Vector2(0,15),DARK,26,true)
	for y in [0.0,15.0]:canvas.draw_circle(p+Vector2(0,y),13,DARK,true,-1,true)
	# Fill the entire selected button, matching the outer quarter-circle.
	# Keep the fill opaque; only the halo above pulses.
	var button:=PackedVector2Array()
	var start_angle:=PI*1.5 if right else PI
	for i in range(11):
		button.append(p+Vector2.from_angle(start_angle+PI*0.5*i/10.0)*13.0)
	if right:
		button.append(p+Vector2(13,9))
		button.append(p+Vector2(0,9))
	else:
		button.append(p+Vector2(0,9))
		button.append(p+Vector2(-13,9))
	canvas.draw_colored_polygon(button,GOLD)
	# Stroke after the fill so the silhouette and button divisions stay crisp.
	canvas.draw_arc(p,13,PI,TAU,20,BORDER,1.7,true)
	canvas.draw_arc(p+Vector2(0,15),13,0,PI,20,BORDER,1.7,true)
	for x in [-13.0,13.0]:canvas.draw_line(p+Vector2(x,0),p+Vector2(x,15),BORDER,1.7,true)
	canvas.draw_line(p-Vector2(0,13),p+Vector2(0,9),BORDER,1.4)
	canvas.draw_line(p+Vector2(-13,9),p+Vector2(13,9),BORDER,1.4)

static func _caption(canvas:CanvasItem,font:Font,center:Vector2,label:String)->void:
	var p:=center+Vector2(-55,65)
	canvas.draw_string_outline(font,p,label,HORIZONTAL_ALIGNMENT_CENTER,110,20,4,DARK)
	canvas.draw_string(font,p,label,HORIZONTAL_ALIGNMENT_CENTER,110,20,BORDER)

static func shield(canvas:CanvasItem,font:Font,center:Vector2,clock:float)->void:
	mouse(canvas,center,true,clock)
	# Same ring-and-diamond emblem as the combat shield slot, scaled to sign size.
	var p:=center+Vector2(0,37)
	canvas.draw_circle(p,15,Color(PlayerShield.INK,0.17),true,-1,true)
	canvas.draw_arc(p,15,0,TAU,28,PlayerShield.INK,2.0,true)
	canvas.draw_colored_polygon(PackedVector2Array([p+Vector2.UP*5,p+Vector2.RIGHT*5,p+Vector2.DOWN*5,p+Vector2.LEFT*5]),PlayerShield.INK)
	_caption(canvas,font,center,"\ubc29\uc5b4")

static func dash(canvas:CanvasItem,font:Font,center:Vector2,clock:float)->void:
	key(canvas,font,center,"Shift",64,true,clock)
	var p:=center+Vector2(0,37)
	for x in [-14.0,0.0,14.0]:
		var q:=p+Vector2(x,0)
		canvas.draw_polyline(PackedVector2Array([q+Vector2(-5,-9),q+Vector2(4,0),q+Vector2(-5,9)]),JADE,2.5,true)
	_caption(canvas,font,center,"\ub300\uc2dc")
