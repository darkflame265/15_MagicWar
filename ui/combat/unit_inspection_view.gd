extends RefCounted
const Data = preload("res://ui/combat/unit_inspection_data.gd")
const PORTRAITS = {
	BattalionBattle.Specialty.TRACKER: preload("res://art/units/troops/tracker_portrait.webp"),
	BattalionBattle.Specialty.WEAVER: preload("res://art/units/troops/weaver_portrait.webp"),
	BattalionBattle.Specialty.LANCER: preload("res://art/units/troops/lancer_portrait.webp"),
}
const Icons = preload("res://ui/upgrades/run_item_icons.gd")
const WIDTH := 420.0
const BOSS_WIDTH := 740.0
const HEADER := 92.0
const ROW := 82.0
const SECTION := 25.0
const GAP := 14.0
const PAD := 14.0

static func layout(cursor:Vector2,safe:Rect2,count:int,desired_size:=Vector2.ZERO)->Rect2:
	var desired:=desired_size if desired_size!=Vector2.ZERO else Vector2(WIDTH,HEADER+ROW*maxi(1,count)+10.0)
	var scale:=minf(1.0,minf(safe.size.x/desired.x,safe.size.y/desired.y))
	var size:=desired*maxf(0.0,scale)
	var x:=cursor.x+GAP
	if x+size.x>safe.end.x:x=cursor.x-GAP-size.x
	var y:=cursor.y-size.y-GAP
	if y<safe.position.y:y=cursor.y+GAP
	return Rect2(Vector2(x,y).clamp(safe.position,safe.end-size),size)

static func action_height(info:Dictionary,columns:=1)->float:
	var height:=0.0
	for group in Data.action_groups(info):
		height+=SECTION+ROW*ceilf(float(group.entries.size())/columns)
	return height

static func desired_size(info:Dictionary)->Vector2:
	var columns:=2 if info.get("boss",false) else 1
	return Vector2(BOSS_WIDTH if columns==2 else WIDTH,HEADER+action_height(info,columns)+PAD)

static func _line(canvas:CanvasItem,font:Font,p:Vector2,value:String,width:float,fs:int,ink:Color,align:=HORIZONTAL_ALIGNMENT_LEFT)->void:
	canvas.draw_string(font,p,value,align,maxf(1.0,width),maxi(1,fs),ink)

# Wrap descriptions at word boundaries. Draw at most two lines; entries are
# intentionally short enough for the narrower tooltip columns.
static func _description(canvas:CanvasItem,font:Font,p:Vector2,value:String,width:float,fs:int,step:float)->void:
	var lines:Array[String]=[]
	var line:=""
	for word in value.split(" ",false):
		var candidate:=word if line.is_empty() else line+" "+word
		if not line.is_empty() and font.get_string_size(candidate,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>width:
			lines.append(line)
			line=word
		else:line=candidate
	if not line.is_empty():lines.append(line)
	for i in mini(2,lines.size()):
		_line(canvas,font,p+Vector2(0,i*step),lines[i],width,fs,Color("#b6c2d3"))

# Same sections and action rows are used in the full codex.
static func draw_actions(canvas:CanvasItem,font:Font,origin:Vector2,width:float,info:Dictionary,scale:=1.0,columns:=1)->void:
	var y:=origin.y
	var col_width:=(width-8.0*scale*(columns-1))/columns
	for group in Data.action_groups(info):
		var accent:=Color("#c5b1ec") if group.name in [Data.SPECIAL,Data.PATTERN] else Color("#8ad5ac") if group.name==Data.PASSIVE else Color("#a4b5cd")
		_line(canvas,font,Vector2(origin.x,y+18*scale),group.name,width,roundi(16*scale),accent)
		y+=SECTION*scale
		for i in group.entries.size():
			var entry:Dictionary=group.entries[i]
			var p:=Vector2(origin.x+(i%columns)*(col_width+8*scale),y+floori(float(i)/columns)*ROW*scale)
			var b:=Rect2(p,Vector2(col_width,(ROW-5)*scale))
			canvas.draw_rect(b,Color("#242b3d") if group.name in [Data.SPECIAL,Data.PATTERN] else Color("#1c2635"))
			var icon_key:String=info.get("icon","book")
			if group.name==Data.PATTERN:icon_key="bolt"
			elif group.name==Data.PASSIVE:icon_key="shield" if icon_key=="shield" else "gem"
			elif group.name==Data.SPECIAL and icon_key in ["sword","charge","heal","raise"]:icon_key="charge"
			if not str(entry.get("icon","")).is_empty():icon_key=entry.icon
			var action_ink:=Icons.functional_accent(icon_key)
			Icons.draw(canvas,Rect2(p+Vector2(8,9)*scale,Vector2.ONE*22*scale),icon_key,action_ink)
			var pad:=10.0*scale
			var fs:=maxi(1,roundi(17*scale))
			var small:=maxi(1,roundi(15*scale))
			var right:=str(entry.timing)
			var right_width:=minf(col_width*0.46,font.get_string_size(right,HORIZONTAL_ALIGNMENT_LEFT,-1,small).x+2*scale) if not right.is_empty() else 0.0
			_line(canvas,font,p+Vector2(36*scale,22*scale),entry.name,maxf(1.0,col_width-36*scale-pad-right_width-4*scale),fs,action_ink)
			if not right.is_empty():
				_line(canvas,font,p+Vector2(col_width-pad-right_width,22*scale),right,right_width,small,accent,HORIZONTAL_ALIGNMENT_RIGHT)
			var desc_y:=41.0
			if not str(entry.metric).is_empty():
				_line(canvas,font,p+Vector2(pad,40*scale),entry.metric,col_width-2*pad,small,Color("#e7c58e"))
				desc_y=57.0
			_description(canvas,font,p+Vector2(pad,desc_y*scale),entry.description,col_width-2*pad,maxi(1,roundi(14*scale)),15*scale)
		y+=ROW*ceilf(float(group.entries.size())/columns)*scale

static func draw(canvas:CanvasItem,font:Font,cursor:Vector2,safe:Rect2,info:Dictionary,ink:Color)->void:
	if safe.size.x<=0.0 or safe.size.y<=0.0:return
	var desired:=desired_size(info)
	var frame:=layout(cursor,safe,0,desired)
	var scale:=frame.size.x/desired.x
	if scale<=0.0:return
	var p:=frame.position
	var pad:=PAD*scale
	var w:=frame.size.x-2*pad
	canvas.draw_rect(frame,Color("#101624f5"))
	canvas.draw_rect(frame,Color("#465568"),false,1.0)
	canvas.draw_rect(Rect2(p,Vector2(3*scale,frame.size.y)),ink)
	var icon_key:String=info.get("icon","book")
	var portrait:Texture2D=PORTRAITS.get(info.get("specialty",0))
	if portrait:
		canvas.draw_texture_rect(portrait,Rect2(p+Vector2(pad-4*scale,3*scale),Vector2.ONE*48*scale),false)
	else:
		Icons.draw(canvas,Rect2(p+Vector2(pad,7*scale),Vector2.ONE*40*scale),icon_key,Icons.functional_accent(icon_key))
	_line(canvas,font,p+Vector2(pad+48*scale,26*scale),info.name,w-48*scale,roundi(22*scale),ink.lightened(0.2))
	_line(canvas,font,p+Vector2(pad+48*scale,47*scale),info.faction+" · "+info.role,w-48*scale,roundi(15*scale),Color("#b6c2d3"))
	canvas.draw_line(p+Vector2(pad,55*scale),p+Vector2(frame.size.x-pad,55*scale),Color("#374453"),1.0)
	var wounded:=not is_equal_approx(float(info.hp),float(info.max_hp))
	var health:=CombatHealthView.format_amount(info.max_hp)+" HP"
	if wounded:health=CombatHealthView.format_amount(info.hp)+" / "+health
	_line(canvas,font,p+Vector2(pad,77*scale),"체력" if wounded else "최대 체력",w*0.5,roundi(17*scale),Color("#b6c2d3"))
	_line(canvas,font,p+Vector2(pad+w*0.5,77*scale),health,w*0.5,roundi(18*scale),Color.WHITE,HORIZONTAL_ALIGNMENT_RIGHT)
	draw_actions(canvas,font,p+Vector2(pad,HEADER*scale),w,info,scale,2 if info.get("boss",false) else 1)
