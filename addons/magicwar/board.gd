@tool
extends Control
const Layout=preload("res://battlefield/content/layout.gd")
signal selected(index:int)
signal began
signal changed
var field:=Layout.SIZE
var ground:Texture2D
var atlas:=""
var parts:Array=[]
var squads:Array=[]
var units:Dictionary
var cache:={}
var chosen:=-1
var grid:=false
var collision:=true
var ghost:=false
var camera_guide:=false
var zoom:=1.0
var pan:=Vector2.ZERO
var action:=""
var start:=Vector2.ZERO
var original:Dictionary
var moved:=false
var formation:=false

func scale_factor()->float:return maxf(0.01,minf(size.x/field.x,size.y/field.y)*zoom)
func origin()->Vector2:return (size-field*scale_factor())/2+pan
func point(p:Vector2)->Vector2:return (p-origin())/scale_factor()
func reset():
	pan=Vector2.ZERO
	zoom=1
	queue_redraw()

func marker(g:Dictionary)->Vector2:return Vector2(g.x,g.y)

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("#10171b"))
	var k:=scale_factor()
	draw_set_transform(origin(),0,Vector2.ONE*k)
	var field_rect:=Rect2(Vector2.ZERO,field)
	draw_rect(field_rect,Color("#38443c"))
	if ground:
		var pad:=(field.y*16/9-field.x)*0.5 if formation else 0.0
		draw_texture_rect(ground,field_rect.grow_individual(pad,0,pad,0),false)
	if grid:
		for x in range(0,int(field.x),50):draw_line(Vector2(x,0),Vector2(x,field.y),Color(1,1,1,0.16),1/k)
		for y in range(0,int(field.y),50):draw_line(Vector2(0,y),Vector2(field.x,y),Color(1,1,1,0.16),1/k)
	for i in parts.size():
		var p:Dictionary=parts[i]
		var tex:=Layout.art(p.get("texture",atlas),cache)
		if tex:draw_texture_rect_region(tex,Layout.rect(p.world),Layout.rect(p.source),Color(1,1,1,0.4 if i==chosen and ghost else 1.0))
	if collision:
		for p in parts:
			var r:=Layout.rect(p.footprint)
			draw_rect(r,Color(1,0.4,0.2,0.18))
			draw_rect(r,Color("#ff9766"),false,1.5/k)
	if chosen>=0 and chosen<parts.size():
		var p:Dictionary=parts[chosen]
		for prop in (["world","footprint"] if collision else ["world"]):
			var box:=Layout.rect(p[prop])
			var color:=Color("#66fff0") if prop=="world" else Color("#ffab56")
			draw_rect(box,color,false,2/k)
			draw_rect(Rect2(box.end-Vector2.ONE*6/k,Vector2.ONE*12/k),color)
	for i in squads.size():
		var g:Dictionary=squads[i]
		var center:=marker(g)
		var color:=Color("#ffe59e") if i==chosen else Color("#89f4ee")
		draw_circle(center,13/k,Color("#121b28"))
		draw_circle(center,12/k,color,false,2/k)
		draw_string(ThemeDB.fallback_font,center+Vector2(-7,5)/k,str(i+1),HORIZONTAL_ALIGNMENT_CENTER,14/k,clampi(roundi(13/k),8,100),color)
		var title:=str(units[g.unit].name)+" ×"+str(int(g.count))
		var font_size:=clampi(roundi(14/k),8,100)
		var pos:=center+Vector2(17,4)/k
		draw_string_outline(ThemeDB.fallback_font,pos,title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,4,Color.BLACK)
		draw_string(ThemeDB.fallback_font,pos,title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)
	if camera_guide and not formation:
		var edge:=Color("#ffda88")
		var shade:=Color(0.02,0.04,0.08,0.55)
		draw_rect(Rect2(0,0,1920,180),shade)
		draw_rect(Rect2(0,1260,1920,180),shade)
		draw_rect(Rect2(1920,0,680,1440),shade)
		draw_rect(Rect2(0,180,1920,1080),edge,false,2/k)
		for x in [230,2470]:draw_circle(Vector2(x,720),14,edge,false,2/k)
	draw_rect(field_rect,Color("#a4b7ba"),false,1/k)

func _gui_input(event):
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_MIDDLE:
			action="pan" if event.pressed else ""
			return
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and event.pressed:
			var fixed:=point(event.position)
			zoom=clampf(zoom*(1.2 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1/1.2),0.5,6.0)
			pan+=event.position-origin()-fixed*scale_factor()
			queue_redraw()
			return
		if event.button_index!=MOUSE_BUTTON_LEFT:return
		if not event.pressed:
			action=""
			if moved:changed.emit()
			moved=false
			return
		start=point(event.position)
		moved=false
		action=""
		if chosen>=0 and chosen<parts.size():
			for prop in (["footprint","world"] if collision else ["world"]):
				if start.distance_to(Layout.rect(parts[chosen][prop]).end)*scale_factor()<9:
					action=prop
					break
		if action=="":
			var hit:=-1
			if formation:
				var best:=23.0
				for i in squads.size():
					var distance:=start.distance_to(marker(squads[i]))*scale_factor()
					if distance<best:
						best=distance
						hit=i
			else:
				for i in parts.size():
					if Layout.rect(parts[i].world).has_point(start):hit=i
			chosen=hit
			selected.emit(hit)
			if chosen>=0:action="move"
		if chosen>=0:original=(squads if formation else parts)[chosen].duplicate(true)
		queue_redraw()
	if event is InputEventMouseMotion and action!="":
		if action=="pan":
			pan+=event.relative
			queue_redraw()
			return
		if chosen<0:return
		var delta:Vector2=(point(event.position)-start).snappedf(10.0 if grid else 1.0)
		if not moved and delta==Vector2.ZERO:return
		if not moved:began.emit()
		moved=true
		if formation:
			var dest:=(marker(original)+delta).clamp(Vector2.ZERO,field)
			squads[chosen].x=dest.x
			squads[chosen].y=dest.y
		elif action=="move":
			var f:=Layout.rect(original.footprint)
			delta=delta.clamp(-f.position,field-f.end)
			for prop in ["world","footprint"]:
				parts[chosen][prop][0]=original[prop][0]+delta.x
				parts[chosen][prop][1]=original[prop][1]+delta.y
		else:
			for axis in 2:
				parts[chosen][action][axis+2]=maxf(1,original[action][axis+2]+delta[axis])
		queue_redraw()
