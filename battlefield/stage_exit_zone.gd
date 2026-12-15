class_name StageExitZone
extends RefCounted

const DWELL:=.25
const OPEN_TIME:=.8
enum Phase { CLOSED_IDLE, OPENING, OPEN_IDLE, ENTER_REACT }
enum Destination { BATTLE, BOSS }
const DOOR:Texture2D=preload("res://art/environment/shared/exchange_door.webp")
const SEAL:Texture2D=preload("res://art/environment/shared/exchange_seal.webp")
const VORTEX:Texture2D=preload("res://art/environment/shared/exchange_door_vortex.png")
const IDLE_FRAMES:=120
const IDLE_RATE:=60.0
const IDLE_COLS:=10
const IDLE_PAD:=2
const VORTEX_SOURCE:=Rect2(22,43,52,87)
const FORWARD_FOOTPRINT:=Vector2(130,500)
const EXCHANGE_RADIUS:=67.2
const PORTAL_ASPECT:=.44
const PORTAL_ART_SCALE:=1.06
const PORTAL_INK:=Color("#d8b9fa")
const FORWARD_INK:=Color("#79e5b5")
const BOSS_INK:=Color("#ff6666")
const LABEL_RANGE:=165.0
var elapsed:=0.0
var active_index:=-1
var _forward_cache:Dictionary={}
var _portal_cache:Dictionary={}
var _label_cache:Dictionary={}
var visual_builds:=0
var use_stroke_batch:=true
var _stroke_cache:Dictionary={}
const StrokeBatch=preload("res://ui/combat/aa_stroke_batch.gd")

func reset()->void:
	elapsed=0.0
	active_index=-1

static func ellipse_contains(point:Vector2,center:Vector2,radii:Vector2)->bool:
	if radii.x<=0 or radii.y<=0 or not point.is_finite() or not center.is_finite():return false
	return ((point-center)/radii).length_squared()<=1.0

# Retain authored walkable passages; bound their dimensions, not a portal footprint.
static func compact_region(region:Rect2)->Rect2:
	var extent:=Vector2(minf(region.size.x,FORWARD_FOOTPRINT.x),minf(region.size.y,FORWARD_FOOTPRINT.y))
	return Rect2(region.get_center()-extent*.5,extent)

static func index_at(point:Vector2,zones:Array[Rect2],portal_center:=Vector2.INF,portal_radius:=0.0)->int:
	for i in zones.size():
		if zones[i].has_point(point):return i
	if ellipse_contains(point,portal_center,Vector2(portal_radius,portal_radius*PORTAL_ASPECT)):return zones.size()
	return -1

func advance(delta:float,point:Vector2,zones:Array[Rect2],portal_center:=Vector2.INF,portal_radius:=0.0)->int:
	var index:=index_at(point,zones,portal_center,portal_radius)
	if index<0:
		reset()
		return -1
	if index!=active_index:
		reset()
		active_index=index
	elapsed+=maxf(delta,0.0)
	if elapsed>=DWELL:
		reset()
		return index
	return -1

static func east(field:Rect2,center_y:float,height:float=200.0,width:float=110.0)->Rect2:
	return Rect2(field.end.x-width,center_y-height*.5,width,height).intersection(field)

static func _rim(center:Vector2,radii:Vector2)->PackedVector2Array:
	var points:=PackedVector2Array()
	for i in 65:points.append(center+Vector2.from_angle(-PI*.5+TAU*float(i)/64.0)*radii)
	return points

func forward_geometry(region:Rect2)->Dictionary:
	if _forward_cache.has(region):return _forward_cache[region]
	if _forward_cache.size()>=8:_forward_cache.clear()
	var c:=region.get_center()
	var arrows:Array[PackedVector2Array]=[]
	# Fill the whole passage; no destination emblem or reserved space.
	var start:=region.position.y+minf(13.0,region.size.y*.15)
	var bottom:=region.end.y-minf(13.0,region.size.y*.15)
	var rows:=maxi(1,ceili(maxf(0.0,bottom-start)/44.0))
	for row in rows:
		var y:=lerpf(start,bottom,(float(row)+.5)/rows)
		for i in 2:
			var p:=Vector2(c.x+(i-.5)*minf(22.0,region.size.x*.28),y)
			var dx:=minf(6.0,region.size.x*.09)
			var dy:=minf(8.0,region.size.y*.10)
			arrows.append(PackedVector2Array([p+Vector2(-dx,-dy),p+Vector2(dx,0),p+Vector2(-dx,dy)]))
	var r:=region.grow(-3.0)
	var corner:=minf(16.0,minf(r.size.x,r.size.y)*.22)
	var edges:Array[PackedVector2Array]=[
		PackedVector2Array([r.position+Vector2(0,corner),r.position,r.position+Vector2(corner,0)]),
		PackedVector2Array([Vector2(r.end.x-corner,r.position.y),Vector2(r.end.x,r.position.y),r.end,Vector2(r.end.x-corner,r.end.y)]),
		PackedVector2Array([Vector2(r.position.x+corner,r.end.y),Vector2(r.position.x,r.end.y),Vector2(r.position.x,r.end.y-corner)])]
	var g:={"bounds":region,"arrows":arrows,"edges":edges,"ground":c,"label_center":Vector2(c.x-20,region.position.y-14)}
	_forward_cache[region]=g
	visual_builds+=1
	return g

func portal_geometry(center:Vector2,radius:float)->Dictionary:
	var key:=Vector3(center.x,center.y,radius)
	if _portal_cache.has(key):return _portal_cache[key]
	if _portal_cache.size()>=4:_portal_cache.clear()
	var width:=radius*2*PORTAL_ART_SCALE
	var size:=Vector2(width,width*float(DOOR.get_height())/DOOR.get_width())
	var bounds:=Rect2(center-size*Vector2(.5,.91),size)
	var seal_size:=Vector2(width,width*float(SEAL.get_height())/SEAL.get_width())
	var seal_bounds:=Rect2(center-seal_size*Vector2(.5,.55),seal_size)
	var scale_factor:=size/Vector2(DOOR.get_size())
	var inner:=Rect2(bounds.position+VORTEX_SOURCE.position*scale_factor,VORTEX_SOURCE.size*scale_factor)
	var g:={"outer":_rim(center,Vector2(radius,radius*PORTAL_ASPECT)),"bounds":bounds,"seal_bounds":seal_bounds,"inner":inner,"ground":center,"label_center":Vector2(center.x,bounds.position.y-12)}
	_portal_cache[key]=g
	visual_builds+=1
	return g

func _label(canvas:CanvasItem,font:Font,center:Vector2,title:String,ink:Color,alpha:float,observer:Vector2,outlined:=false,view:=Rect2())->void:
	if font==null or alpha<=0:return
	var key:Array=[font.get_instance_id(),title]
	if not _label_cache.has(key):
		if _label_cache.size()>=16:_label_cache.clear()
		_label_cache[key]=ceilf(font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x)
	var w:float=_label_cache[key]
	# Keep the nameplate away from the character's head and selection ring.
	if observer.is_finite() and Rect2(center-Vector2(w*.5+24,18),Vector2(w+48,48)).has_point(observer):
		center.y-=48
	if outlined and view.has_area() and view.size.x>w+24:
		center.x=clampf(center.x,view.position.x+w*.5+12,view.end.x-w*.5-12)
	var p:=center+Vector2(-w*.5,5)
	if outlined:
		canvas.draw_string_outline(font,p,title,HORIZONTAL_ALIGNMENT_LEFT,w+2,18,5,Color(.06,.045,.035,alpha))
	else:
		canvas.draw_string(font,p+Vector2(1,2),title,HORIZONTAL_ALIGNMENT_LEFT,w+2,18,Color(.04,.025,.045,alpha))
	canvas.draw_string(font,p,title,HORIZONTAL_ALIGNMENT_LEFT,w+2,18,Color(ink,alpha))

static func phase(ready:bool,clear_age:float,progress:=0.0)->Phase:
	if clear_age<0:return Phase.CLOSED_IDLE
	if not ready or clear_age<OPEN_TIME:return Phase.OPENING
	return Phase.ENTER_REACT if progress>0 else Phase.OPEN_IDLE

static func opening_fraction(clear_age:float,ready:bool)->float:
	return clampf(clear_age/OPEN_TIME,0.0,1.0 if ready else .94)

static func idle_frame(clock:float)->int:
	return posmod(floori(fposmod(clock,2.0)*IDLE_RATE),IDLE_FRAMES)

static func idle_region(clock:float)->Rect2:
	var frame:=idle_frame(clock)
	var size:=VORTEX_SOURCE.size
	return Rect2(Vector2(frame%IDLE_COLS,floori(float(frame)/IDLE_COLS))*(size+Vector2.ONE*IDLE_PAD*2)+Vector2.ONE*IDLE_PAD,size)

static func label_opacity(state:Phase,observer:Vector2,center:Vector2)->float:
	if state!=Phase.OPEN_IDLE and state!=Phase.ENTER_REACT:return 0.0
	return 1.0 if not observer.is_finite() else clampf((LABEL_RANGE-observer.distance_to(center))/45.0,0.0,1.0)

static func visual_visible(bounds:Rect2,view:Rect2)->bool:
	return not view.has_area() or bounds.grow(160.0).intersects(view,true)

static func destination_ink(kind:Destination)->Color:
	return BOSS_INK if kind==Destination.BOSS else FORWARD_INK

static func forward_style(state:Phase,openness:float,progress:float)->Vector3:
	var active:=1.0 if state==Phase.OPEN_IDLE or state==Phase.ENTER_REACT else smoothstep(0.0,1.0,openness)*.75 if state==Phase.OPENING else 0.0
	return Vector3(.20*active+.12*clampf(progress,0,1)*active,lerpf(.28,1.0,active),active)

func draw_forward(canvas:CanvasItem,font:Font,region:Rect2,title:String,clock:float,progress:=0.0,boss:=false,observer:=Vector2.INF,appearance:=1.0,state:Phase=Phase.OPEN_IDLE,openness:=1.0,view:=Rect2(),kind:Destination=Destination.BATTLE)->void:
	if not visual_visible(region,view):return
	var g:=forward_geometry(region)
	var open:=state==Phase.OPEN_IDLE or state==Phase.ENTER_REACT
	var destination:=Destination.BOSS if boss else kind
	var ink:=destination_ink(destination)
	var style:=forward_style(state,openness,progress)
	var alpha:=style.y*appearance
	if style.x>0:canvas.draw_rect(region,Color(ink,style.x*appearance))
	var shift:=Vector2(minf(5.0,region.size.x*.06)*sin(clock*2.8),0) if open else Vector2.ZERO
	var batch_key: Array=[shift,ink,alpha]
	var cached: Dictionary=_stroke_cache.get(region,{}) if use_stroke_batch else {}
	var reuse: bool=not cached.is_empty() and cached.key==batch_key
	var batch= cached.batch if reuse else (StrokeBatch.new() if use_stroke_batch else null)
	if not reuse:
		_build_forward_strokes(canvas,g,ink,alpha,shift,batch)
		if batch!=null:
			if _stroke_cache.size()>=8 and not _stroke_cache.has(region):_stroke_cache.clear()
			_stroke_cache[region]={"key":batch_key,"batch":batch}
	if batch!=null:batch.draw(canvas)
	if open and progress>0:
		var end:=Vector2(region.end.x-4,lerpf(region.end.y-4,region.position.y+4,clampf(progress,0,1)))
		canvas.draw_line(region.end-Vector2(4,4),end,ink.lightened(.55),3.0,true)
	var closest:=observer.clamp(region.position,region.end) if observer.is_finite() else region.get_center()
	var near:=label_opacity(state,observer,closest)
	if near>0:_label(canvas,font,g.label_center,title,ink,near,observer,true,view)

func _build_forward_strokes(canvas:CanvasItem,g:Dictionary,ink:Color,alpha:float,shift:Vector2,batch) -> void:
	for edge in g.edges:
		if batch!=null:
			batch.stroke(edge,Color(.08,.055,.035,.78*alpha),4.5)
			batch.stroke(edge,Color(ink,alpha),2.0)
		else:
			canvas.draw_polyline(edge,Color(.08,.055,.035,.78*alpha),4.5,true)
			canvas.draw_polyline(edge,Color(ink,alpha),2.0,true)
	for arrow in g.arrows:
		var points: PackedVector2Array=arrow
		if shift!=Vector2.ZERO:
			points=PackedVector2Array()
			for v in arrow:points.append(v+shift)
		if batch!=null:
			batch.stroke(points,Color(.08,.055,.035,.85*alpha),5.0)
			batch.stroke(points,Color(ink,alpha),2.8)
		else:
			canvas.draw_polyline(points,Color(.08,.055,.035,.85*alpha),5.0,true)
			canvas.draw_polyline(points,Color(ink,alpha),2.8,true)


func draw_portal(canvas:CanvasItem,font:Font,center:Vector2,radius:float,clock:float,progress:=0.0,appearance:=1.0,observer:=Vector2.INF,state:Phase=Phase.OPEN_IDLE,openness:=1.0,view:=Rect2())->void:
	var g:=portal_geometry(center,radius)
	if not visual_visible(g.bounds,view):return
	var opened:=state==Phase.OPEN_IDLE or state==Phase.ENTER_REACT
	var f:=1.0 if opened else smoothstep(.12,.95,openness) if state==Phase.OPENING else 0.0
	var entry:=clampf(progress,0,1) if opened else 0.0
	if f<1.0:
		canvas.draw_texture_rect(SEAL,g.seal_bounds,false,Color(1,1,1,(.32+.04*sin(clock*2.1))*(1.0-f)))
	if f>0.0:
		# Fixed frame and floor contact: only the interior rotates.
		canvas.draw_texture_rect(DOOR,g.bounds,false,Color(1,1,1,f*appearance))
		canvas.draw_texture_rect_region(VORTEX,g.inner,idle_region(clock),Color(1,1,1,f*appearance),false,true)
		# A handful of small motes drift inward; no particle nodes or collisions.
		for i in 5:
			var life:=fposmod(clock*.68+float(i)/5.0,1.0)
			var angle:=clock*.75+i*TAU/5.0
			var r:=radius*(.95-.72*life)*(1-entry*.55)
			var p:=center+Vector2(cos(angle)*r,sin(angle)*r*.40-58*life)
			canvas.draw_circle(p,1.5,Color(PORTAL_INK,.52*sin(PI*life)*f))
	if entry>0:
		var rim:PackedVector2Array=g.outer
		canvas.draw_polyline(rim.slice(0,clampi(ceili(entry*64)+1,2,65)),Color(PORTAL_INK,.92),2.5,true)
	var near:=label_opacity(state,observer,center)
	if near>0:_label(canvas,font,g.label_center,"차원 교역소",PORTAL_INK,near,observer)
