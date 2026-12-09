extends RefCounted
const Data = preload("res://ui/combat/unit_inspection_data.gd")
const WIDTH := 324.0
const HEADER := 132.0
const ROW := 24.0
const MARGIN := 6.0
const GAP := 14.0

static func layout(cursor: Vector2, safe: Rect2, count: int) -> Rect2:
	var desired := Vector2(WIDTH,HEADER+ROW*maxi(1,count)+10.0)
	var scale := minf(1.0,minf(safe.size.x/desired.x,safe.size.y/desired.y))
	var size := desired*maxf(0.0,scale)
	var x := cursor.x+GAP
	if x+size.x > safe.end.x:
		x = cursor.x-GAP-size.x
	var y := cursor.y-size.y-GAP
	if y < safe.position.y:
		y = cursor.y+GAP
	return Rect2(Vector2(x,y).clamp(safe.position,safe.end-size),size)

static func draw(canvas: CanvasItem, font: Font, cursor: Vector2, safe: Rect2, info: Dictionary, ink: Color) -> void:
	var skills: Array = info.skills
	if safe.size.x <= 0.0 or safe.size.y <= 0.0:
		return
	var frame := layout(cursor,safe,skills.size())
	var scale := frame.size.x/WIDTH
	if scale <= 0.0:
		return
	var p := frame.position
	var w := frame.size.x
	var pad := 14.0*scale
	var text_width := w-2.0*pad
	var label_font := maxi(1,roundi(16.0*scale))
	var small_font := maxi(1,roundi(15.0*scale))
	var heading_font := maxi(1,roundi(20.0*scale))
	var text_ink := Color("#d1dbe8")
	canvas.draw_rect(frame,Color("#101624f5"))
	canvas.draw_rect(frame,Color("#465568"),false,1.0)
	canvas.draw_rect(Rect2(p,Vector2(3.0*scale,frame.size.y)),ink)
	canvas.draw_string(font,p+Vector2(pad,25.0*scale),info.name,HORIZONTAL_ALIGNMENT_LEFT,text_width,heading_font,ink.lightened(0.2))
	canvas.draw_line(p+Vector2(pad,34.0*scale),p+Vector2(w-pad,34.0*scale),Color("#374453"),1.0)
	_row(canvas,font,p,w,pad,55.0*scale,"체력","%s / %s" % [CombatHealthView.format_amount(info.hp),CombatHealthView.format_amount(info.max_hp)],label_font,text_ink)
	var track := Rect2(p+Vector2(pad,63.0*scale),Vector2(text_width,6.0*scale))
	canvas.draw_rect(track,Color("#343c49"))
	canvas.draw_rect(Rect2(track.position,Vector2(track.size.x*clampf(float(info.hp)/maxf(0.001,float(info.max_hp)),0.0,1.0),track.size.y)),ink)
	_row(canvas,font,p,w,pad,90.0*scale,"공격력 (투사체)" if info.projectile else "공격력",Data.attack_label(info.attack),label_font,text_ink)
	canvas.draw_line(p+Vector2(pad,100.0*scale),p+Vector2(w-pad,100.0*scale),Color("#374453"),1.0)
	_row(canvas,font,p,w,pad,121.0*scale,"보유 스킬","쿨타임" if not skills.is_empty() else "",small_font,Color("#bcb0df"))
	if skills.is_empty():
		_row(canvas,font,p,w,pad,149.0*scale,"없음","",small_font,text_ink)
	else:
		for i in skills.size():
			var entry: Dictionary = skills[i]
			_row(canvas,font,p,w,pad,(149.0+i*ROW)*scale,entry.name,entry.cooldown,small_font,text_ink)

static func _row(canvas: CanvasItem,font: Font,p: Vector2,w: float,pad: float,y: float,left: String,right: String,font_size: int,ink: Color) -> void:
	var span := w-2.0*pad
	var right_width := minf(span*0.48,font.get_string_size(right,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x+2.0)
	canvas.draw_string(font,p+Vector2(pad,y),left,HORIZONTAL_ALIGNMENT_LEFT,maxf(1.0,span-right_width-6.0),font_size,ink)
	if not right.is_empty():
		canvas.draw_string(font,p+Vector2(pad+span-right_width,y),right,HORIZONTAL_ALIGNMENT_RIGHT,right_width,font_size,Color.WHITE)
