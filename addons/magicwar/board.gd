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
var show_parts:=true
var show_squads:=true
var vertex:=-1
var key:=""
var overlay:Array=[]

func prepare(stage:String):
	key=stage
	overlay=[]
	if stage in ["forest","courtyard"]:
		var base:="res://art/environment/"+("forest_path/forest_obstacles" if stage=="forest" else "lord_gate/courtyard_obstacles")
		overlay=JSON.parse_string(FileAccess.get_file_as_string(base+".json")).parts
		for piece in overlay:piece.texture=base+".webp"
	elif stage=="approach":
		var path:="res://art/environment/lord_gate/connected_gatehouse.webp"
		var wh:=Layout.art(path,cache).get_size()
		overlay=[{"texture":path,"source":[0,0,wh.x,wh.y],"world":[1137,-233,wh.x*0.68,wh.y*0.74]}]

func draw_piece(p:Dictionary,dim:bool):
	if p.has("terrain"):return
	if p.has("block"):
		draw_rect(Layout.rect(p.world),Color(p.block))
		return
	var tex:=Layout.art(p.get("texture",atlas),cache)
	if tex:draw_texture_rect_region(tex,Layout.rect(p.world),Layout.rect(p.source),Color(1,1,1,0.4 if dim else 1.0))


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
		var pad:=(field.y*16/9-field.x)*0.5 if key in ["hall","approach"] else 0.0
		if key=="reaper":
			draw_texture_rect_region(ground,Rect2(0,0,2240,84),Rect2(0,0,2240,144))
			draw_texture_rect_region(ground,Rect2(0,84,2240,552),Rect2(0,144,2240,442))
			draw_texture_rect_region(ground,Rect2(0,636,2240,84),Rect2(0,586,2240,134))
		else:draw_texture_rect(ground,field_rect.grow_individual(pad,0,pad,0),false)
	elif key in ["bridge","camp","plain"]:
		var road:Rect2={"bridge":Rect2(0,480,2600,480),"camp":Rect2(0,470,2600,500),"plain":Rect2(360,300,1880,840)}[key]
		draw_rect(road,Color("#b3a080"))
	if show_parts:
		for part in overlay:draw_piece(part,false)
	if grid:
		for x in range(0,int(field.x),50):draw_line(Vector2(x,0),Vector2(x,field.y),Color(1,1,1,0.16),1/k)
		for y in range(0,int(field.y),50):draw_line(Vector2(0,y),Vector2(field.x,y),Color(1,1,1,0.16),1/k)
	if show_parts:
		for i in parts.size():draw_piece(parts[i],not formation and chosen==i and ghost)
		for i in parts.size():
			var p:Dictionary=parts[i]
			var focus:=not formation and i==chosen
			if collision and p.get("solid",true):
				var poly:=Layout.polygon(p)
				draw_colored_polygon(poly,Color(1,0.4,0.2,0.18))
				if focus and not p.has("anchor"):
					for pt in poly:draw_circle(pt,5/k,Color("#ffab56"))
				poly.append(poly[0])
				draw_polyline(poly,Color("#ff9766"),1.5/k)
			if focus and not p.has("terrain"):
				var box:=Layout.rect(p.world)
				draw_rect(box,Color("#66fff0"),false,2/k)
				if not p.get("locked",false):draw_rect(Rect2(box.end-Vector2.ONE*6/k,Vector2.ONE*12/k),Color("#66fff0"))
	for i in (squads.size() if show_squads else 0):
		var g:Dictionary=squads[i]
		var center:=marker(g)
		var color:=Color("#ffe59e") if formation and i==chosen else Color("#89f4ee")
		draw_circle(center,13/k,Color("#121b28"))
		draw_circle(center,12/k,color,false,2/k)
		draw_string(ThemeDB.fallback_font,center+Vector2(-7,5)/k,str(i+1),HORIZONTAL_ALIGNMENT_CENTER,14/k,clampi(roundi(13/k),8,100),color)
		var title:=str(units[g.unit].name)+" ×"+str(int(g.count))
		var font_size:=clampi(roundi(14/k),8,100)
		var pos:=center+Vector2(17,4)/k
		draw_string_outline(ThemeDB.fallback_font,pos,title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,4,Color.BLACK)
		draw_string(ThemeDB.fallback_font,pos,title,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)
	if camera_guide and field==Layout.SIZE:
		var edge:=Color("#ffda88")
		var shade:=Color(0.02,0.04,0.08,0.55)
		draw_rect(Rect2(0,0,1920,180),shade)
		draw_rect(Rect2(0,1260,1920,180),shade)
		draw_rect(Rect2(1920,0,680,1440),shade)
		draw_rect(Rect2(0,180,1920,1080),edge,false,2/k)
		for x in [230,2470]:draw_circle(Vector2(x,720),14,edge,false,2/k)
	draw_rect(field_rect,Color("#a4b7ba"),false,1/k)

# Transparent atlas padding must not steal clicks from a smaller prop below it.
func hits(p:Dictionary,where:Vector2)->bool:
	var frame:=Layout.rect(p.world)
	if not frame.has_point(where):return false
	if p.has("block"):return true
	var tex:=Layout.art(p.get("texture",atlas),cache)
	if not tex:return false
	var src:=Layout.rect(p.source)
	var pixel:=src.position+(where-frame.position)*src.size/frame.size
	if not cache.has(tex):
		var img:=tex.get_image()
		if not img:return true
		if img.is_compressed() and img.decompress()!=OK:return true
		var alpha:=BitMap.new()
		alpha.create_from_image_alpha(img,0.18)
		cache[tex]=alpha
	return cache[tex].get_bit(int(pixel.x),int(pixel.y))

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
		if show_parts and not formation and chosen>=0 and chosen<parts.size():
			var p:Dictionary=parts[chosen]
			if collision and p.get("solid",true) and not p.has("anchor"):
				var poly:=Layout.polygon(p)
				for j in poly.size():
					if start.distance_to(poly[j])*scale_factor()<7:
						vertex=j
						action="vertex"
						break
			if action=="" and not p.get("locked",false) and not p.has("terrain") and start.distance_to(Layout.rect(p.world).end)*scale_factor()<9:
				action="world"
		if action=="":
			var hit:=-1
			var best:=18.0
			if show_squads:
				for i in squads.size():
					var distance:=start.distance_to(marker(squads[i]))*scale_factor()
					if distance<best:
						best=distance
						hit=i
			formation=hit>=0
			if not formation and show_parts:
				for i in parts.size():
					if parts[i].has("terrain"):
						if collision and Geometry2D.is_point_in_polygon(start,Layout.polygon(parts[i])):hit=i
					elif hits(parts[i],start):hit=i
			chosen=hit
			selected.emit(hit)
			if chosen>=0 and (formation or not (parts[chosen].get("locked",false) or parts[chosen].has("terrain"))):action="move"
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
		elif action=="vertex":
			var poly:=Layout.polygon(original)
			poly[vertex]=(poly[vertex]+delta).clamp(Vector2.ZERO,field)
			var box:=Layout.rect(original.footprint).expand(poly[vertex])
			var shape:=[]
			for pt in poly:
				var uv:=(pt-box.position)/box.size
				shape.append([uv.x,uv.y])
			if Layout.valid_shape(shape):
				parts[chosen].footprint=[box.position.x,box.position.y,box.size.x,box.size.y]
				parts[chosen].shape=shape
				parts[chosen].contact="manual"
		else:
			var frame:=Layout.rect(original.world)
			if action=="move":
				var poly:=Layout.polygon(original)
				var bounds:=Rect2(poly[0],Vector2.ZERO)
				for pt in poly:bounds=bounds.expand(pt)
				frame.position+=delta.clamp(-bounds.position,field-bounds.end)
			else:frame.size=(frame.size+delta).max(Vector2.ONE)
			Layout.resize(parts[chosen],[frame.position.x,frame.position.y,frame.size.x,frame.size.y])
		queue_redraw()
