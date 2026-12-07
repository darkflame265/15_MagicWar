class_name ArtifactDrop
extends RefCounted

const REACH := 125.0
const APPEAR_DELAY := 1.2
var point := Vector2.ZERO
var appeared_at := 0.0
var active := false
var is_item := false
var absorbed_at := -INF
var absorbed_id := -1

func spawn(at: Vector2, clock: float) -> void:
	point = at
	is_item = false
	appeared_at = clock + APPEAR_DELAY
	active = true
	absorbed_id = -1

func ready(clock: float) -> bool:
	return active and clock >= appeared_at

func can_interact(player: Vector2, clock: float) -> bool:
	return ready(clock) and player.distance_squared_to(point) <= REACH*REACH

func collect(id: int, clock: float) -> void:
	active = false
	absorbed_id = id
	absorbed_at = clock

func reset() -> void:
	active = false
	absorbed_id = -1

func draw_world(canvas: CanvasItem, font: Font, player: Vector2, clock: float) -> void:
	if ready(clock):
		var age := clock-appeared_at
		var alpha := smoothstep(0.0,0.4,age)
		var center := point+Vector2(0,-48+sin(age*2.5)*7)
		var ink := Color("#cf9dff")
		canvas.draw_colored_polygon(PackedVector2Array([point+Vector2(-38,0),point+Vector2(38,0),point+Vector2(13,-190),point+Vector2(-13,-190)]),Color(0.78,0.55,1.0,0.09*alpha))
		canvas.draw_arc(point,42,0,TAU,48,Color(0.95,0.78,0.48,0.75*alpha),2.0,true)
		canvas.draw_arc(point,32,age,age+PI*1.5,32,Color(ink,alpha),2.0,true)
		UpgradeArt.halo(canvas,center,58,Color(ink,0.45*alpha))
		var polygon := PackedVector2Array([center+Vector2(0,-29),center+Vector2(20,-5),center+Vector2(0,28),center+Vector2(-20,-5)])
		canvas.draw_colored_polygon(polygon,Color("#a379e7",alpha))
		canvas.draw_polyline(PackedVector2Array([polygon[0],polygon[1],polygon[2],polygon[3],polygon[0]]),Color("#f4d8ff",alpha),2.0,true)
		var label := ("[G] 아이템 획득" if is_item else "[G] 유물 획득") if can_interact(player,clock) else "영혼 결정체"
		var width := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x
		var anchor := point+Vector2(-width*0.5,-98)
		canvas.draw_rect(Rect2(anchor-Vector2(10,24),Vector2(width+20,34)),Color("#101021df"))
		canvas.draw_string(font,anchor,label,HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("#ffe4ac"))
	elif absorbed_id >= 0:
		var t := clampf((clock-absorbed_at)/0.8,0.0,1.0)
		if t >= 1.0:
			return
		var ink: Color = ItemCatalog.COLORS[ItemCatalog.RARITY[absorbed_id]] if is_item else ArtifactInventory.COLORS[absorbed_id]
		var center := point.lerp(player,smoothstep(0.0,1.0,t))+Vector2(0,-45)
		UpgradeArt.halo(canvas,center,65*(1.0-t)+15,Color(ink,1.0-t))
		var texture := ItemCatalog.icon(absorbed_id) if is_item else ArtifactInventory.icon(absorbed_id)
		if texture != null:
			canvas.draw_texture_rect(texture,Rect2(center-Vector2.ONE*32,Vector2.ONE*64),false,Color(1,1,1,1.0-t))
