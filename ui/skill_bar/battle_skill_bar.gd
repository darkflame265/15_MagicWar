class_name BattleSkillBar
extends RefCounted

const KEY_LABELS := ["1", "2", "3", "RMB", "Q", "E", "F"]
const SPELL_NAMES := ["Piercing Laser", "Arcane Volley", "Flame Fan", "Aegis", "Lightning", "Raise Dead", "Blink"]
const DESCRIPTIONS := [
	"Pierce lined-up enemies. Frontal shields stop the beam.",
	"Fire from a circle directly in front of you.",
	"Scorch enemies in a short, forward arc.",
	"Hold RMB to block incoming projectiles for you and nearby allies.",
	"Fire a bolt that interrupts enemy casts.",
	"Press E to raise fallen undead allies within 360 units at full health.",
	"Press to blink to the cursor on this map."
]
const COLORS := [BattleWeapons.LASER_COLOR, Color("#bda6ff"), BattleWeapons.FLAME_COLOR, Color("#83fff2"), Color("#ffe17c"), Color("#91e7d4"), Color("#be9afa")]
const SLOT := 86.0
const GAP := 9.0
const WIDTH := SLOT * 7.0 + GAP * 6.0
const FOOTPRINT := 180.0
const ORIGINAL_HUD_SCALE := 0.8
const HUD_SCALE := ORIGINAL_HUD_SCALE * 0.8
const WALL := 3
const LIGHTNING_SLOT := WALL + 1
const RESURRECTION_SLOT := WALL + 2
const BRASS := Color("#ae9162")
const ALERT := Color("#ff777b")
const MANA_INK := Color("#72ccff")
const HEALTH_INK := Color("#e88b9b")
const FRAME_INK := Color("#a58a64")
const PANEL_INK := Color("#16121fcc")
const TEXT_INK := Color("#eee5d9")
const HealthFeedback = preload("res://ui/skill_bar/health_feedback.gd")
var modern := true
# Separate reference for matched rendering tests. Adjacent slot rectangles
# never intersect, so only commands inside each slot constrain their order.
var group_disjoint_slots := true
var batch_slot_strokes:=true
# Outer slot strokes are disjoint. Keep them before their own slot's
# selection, alert, cooldown and flash; inline bases retain original order.
var batch_outer_slot_strokes:=true
var _outer_packet:Dictionary={}
var outer_packet_builds:=0
var outer_packet_hits:=0
const SlotStrokeBatch=preload("res://ui/combat/aa_stroke_batch.gd")
var reuse_key_geometry:=true
var key_geometry_builds:=0
var key_geometry_hits:=0
var _key_packet:Dictionary={}

var _cooldown_seen := PackedFloat32Array([-1,-1,-1,-1,-1,-1,-1])
var _ready_until := PackedFloat32Array([0,0,0,0,0,0,0])

func reset_feedback() -> void:
	_cooldown_seen.fill(-1)
	_ready_until.fill(0)

const ICONS := preload("res://ui/skill_bar/spell_icon_atlas.webp")

static func scale_for_percent(percent: int) -> float:
	return ORIGINAL_HUD_SCALE*float(clampi(percent,60,100))/100.0

static func screen_rect(size: Vector2, scale_value := HUD_SCALE) -> Rect2:
	var width := (WIDTH + 20.0) * scale_value
	var height := FOOTPRINT * scale_value
	return Rect2(Vector2((size.x - width) * 0.5, size.y - height), Vector2(width, height))

# Same slot rectangles as draw(), with a constant-time hit test.
# The tooltip is anchored to the slot, not the raw cursor.
static func hovered_slot(size: Vector2, cursor: Vector2) -> int:
	var row := Vector2((size.x - WIDTH) * 0.5, size.y - 112.0)
	var offset := cursor - row
	if offset.x < 0.0 or offset.x >= WIDTH or offset.y < 0.0 or offset.y >= SLOT + 18.0:
		return -1
	var index := floori(offset.x / (SLOT + GAP))
	return index if offset.x - index * (SLOT + GAP) < SLOT else -1

func draw(canvas: CanvasItem, font: Font, size: Vector2, cursor: Vector2, weapons: BattleWeapons, spells: BattleSpells, barriers: BarrierSystem, shield: PlayerShield, playing: bool, health: Vector2, dash_seconds: float, field_lightning := false, resurrection_available := false, retained_base := false) -> void:
	var row := Vector2((size.x - WIDTH) * 0.5, size.y - 112.0)
	var mana := barriers.mana[0]
	if not modern:
		_draw_resources(canvas, font, row, health, mana, shield.active, dash_seconds, BarrierSystem.MAX_MANA)
	var hovered := hovered_slot(size,cursor)
	var grouped:=group_disjoint_slots and modern
	var key_borders:=PackedColorArray()
	var outer_group:=grouped and retained_base and batch_slot_strokes and batch_outer_slot_strokes
	var outer_borders:=PackedColorArray()
	var deferred:Array=[]
	for i in KEY_LABELS.size():
		var frame := Rect2(row + Vector2(i * (SLOT + GAP), 0), Vector2.ONE * SLOT)
		var pointer_over := hovered == i
		var remaining := 0.0
		var duration := 1.0
		var available := resurrection_available if i == RESURRECTION_SLOT else playing
		var selected := i < WALL and i == weapons.selected
		if i == WALL:
			available = playing and mana > 0.0
		elif i < WALL:
			available = selected and playing and barriers.mana[0] >= BattleWeapons.COSTS[i]
		else:
			duration = spells.lightning_cooldown_used if i == LIGHTNING_SLOT else BattleSpells.COOLDOWNS[i - WALL]
			remaining = maxf(0.0, spells.ready[i - WALL] - barriers.clock)
		var warn: bool = (i == WALL and mana <= 0.0) or (selected and mana < BattleWeapons.COSTS[i])
		if modern and _cooldown_seen[i]>0.0 and remaining<=0.0 and available:
			_ready_until[i]=barriers.clock+0.25
		_cooldown_seen[i]=remaining
		var ready_flash:=clampf((_ready_until[i]-barriers.clock)/0.25,0.0,1.0) if modern and remaining<=0.0 and available else 0.0
		var highlight:=pointer_over or selected or (i == WALL and shield.active)
		if outer_group:
			outer_borders.append(_slot_border(i,remaining,available,warn,highlight))
			deferred.append([frame,remaining,duration,available,warn,highlight,field_lightning and i==LIGHTNING_SLOT,selected,ready_flash])
		else:
			var border:=_draw_slot(canvas,font,frame,i,remaining,duration,available,warn,highlight,field_lightning and i==LIGHTNING_SLOT,selected,ready_flash,retained_base,grouped)
			if grouped:key_borders.append(border)
	if outer_group:
		_draw_outer_packet(canvas,row,outer_borders)
		for i in deferred.size():
			var d:Array=deferred[i]
			var border:=_draw_slot(canvas,font,d[0],i,d[1],d[2],d[3],d[4],d[5],d[6],d[7],d[8],true,true,true)
			key_borders.append(border)
	if grouped:_draw_grouped_keys(canvas,font,row,key_borders)
	if hovered >= 0:
		_draw_tooltip(canvas, font, size, row + Vector2(hovered * (SLOT + GAP) + SLOT * 0.5, -10.0), hovered, weapons, field_lightning)

func _slot_border(index:int,remaining:float,available:bool,shortage:bool,hovered:bool)->Color:
	var border:Color=COLORS[index] if hovered else (FRAME_INK if modern else BRASS)
	if shortage:
		border = ALERT
	elif remaining > 0.0 or not available:
		border = border.darkened(0.28)
	return border

func _draw_outer_packet(canvas:CanvasItem,row:Vector2,borders:PackedColorArray)->void:
	if _outer_packet.is_empty() or _outer_packet.row!=row or _outer_packet.borders!=borders:
		var batch:=SlotStrokeBatch.new()
		for i in borders.size():
			batch.stroke(_bevel(Rect2(row+Vector2(i*(SLOT+GAP),0),Vector2.ONE*SLOT),9.0),borders[i],2.5)
		_outer_packet={"row":row,"borders":borders.duplicate(),"stroke":batch}
		outer_packet_builds+=1
	else:outer_packet_hits+=1
	_outer_packet.stroke.draw(canvas)

func _draw_slot(canvas: CanvasItem, font: Font, frame: Rect2, index: int, remaining: float, duration: float, available: bool, shortage: bool, hovered: bool, field_lightning: bool, selected: bool, ready_flash: float, retained_base: bool, defer_key:=false,defer_outer:=false) -> Color:
	var border:=_slot_border(index,remaining,available,shortage,hovered)
	var outer:=PackedVector2Array()
	if not defer_outer or ready_flash>0.0:outer=_bevel(frame,9.0)
	if not retained_base:
		_draw_slot_base(canvas,frame,index,available and remaining<=0.0,field_lightning)
	if not defer_outer:canvas.draw_polyline(outer,border,2.5,true)
	var inner := frame.grow(-5.0)
	canvas.draw_rect(inner, Color(border, 0.63), false, 1.0)
	if modern and selected:
		canvas.draw_line(frame.position+Vector2(12,2),frame.position+Vector2(SLOT-12,2),border,3.0)
		canvas.draw_rect(Rect2(frame.position+Vector2(12,frame.size.y-7),Vector2(SLOT-24,3)),border)
	if modern and ready_flash>0.0:
		canvas.draw_polyline(outer,Color("#fff0bd",ready_flash*0.85),3.0,true)
	if modern and shortage:
		canvas.draw_string(font,frame.position+Vector2(5,16),"!",HORIZONTAL_ALIGNMENT_LEFT,-1,17,ALERT)
	if remaining > 0.0:
		_draw_cooldown(canvas, font, frame.get_center(), remaining, duration)
	if not defer_key:
		var key:=_key_rect(frame,index)
		var key_plate:=_bevel(key,4.0)
		canvas.draw_colored_polygon(key_plate.slice(0,-1),Color("#0d1019"))
		canvas.draw_polyline(key_plate,border,1.4,true)
		_draw_key_label(canvas,font,key,index)
	return border

func _key_rect(frame: Rect2,index: int) -> Rect2:
	var width:=41.0 if index==WALL else 28.0
	return Rect2(frame.get_center().x-width*.5,frame.end.y-9,width,24.0)

func _draw_key_label(canvas: CanvasItem,font: Font,key: Rect2,index: int) -> void:
	canvas.draw_string(font,key.position+Vector2(0,17),KEY_LABELS[index],HORIZONTAL_ALIGNMENT_CENTER,key.size.x,15,Color("#f4ead4"))

# Use the original polygon triangulation and vertex positions. These are
# un-antialiased fills; outlines retain the existing AA polyline API.
func _draw_polygon_batch(canvas: CanvasItem,polygons: Array[PackedVector2Array],inks: PackedColorArray) -> void:
	var vertices:=PackedVector2Array()
	var indices:=PackedInt32Array()
	var colors:=PackedColorArray()
	for i in polygons.size():
		var polygon:=polygons[i]
		var triangles:=Geometry2D.triangulate_polygon(polygon)
		var offset:=vertices.size()
		vertices.append_array(polygon)
		for v in polygon:colors.append(inks[i])
		for index in triangles:indices.append(offset+index)
	if not indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),indices,vertices,colors)

# The layout and colors are exact draw arguments. Keep one packet only;
# resize, hover/selection/shortage changes rebuild it, never quantize.
func _draw_grouped_keys(canvas: CanvasItem,font: Font,row: Vector2,borders: PackedColorArray) -> void:
	var reusable:=reuse_key_geometry and batch_slot_strokes
	var same:bool=reusable and not _key_packet.is_empty() and _key_packet.row==row and _key_packet.borders==borders
	if not same:
		var plates: Array[PackedVector2Array]=[]
		var polygons: Array[PackedVector2Array]=[]
		var inks:=PackedColorArray()
		var keys: Array[Rect2]=[]
		for i in KEY_LABELS.size():
			var frame:=Rect2(row+Vector2(i*(SLOT+GAP),0),Vector2.ONE*SLOT)
			var key:=_key_rect(frame,i)
			keys.append(key)
			var plate:=_bevel(key,4.0)
			plates.append(plate)
			polygons.append(plate.slice(0,-1))
			inks.append(Color("#0d1019"))
		if reusable:
			var fill_vertices:=PackedVector2Array()
			var fill_indices:=PackedInt32Array()
			var fill_colors:=PackedColorArray()
			var batch:=SlotStrokeBatch.new()
			for i in plates.size():
				var polygon:=polygons[i]
				var offset:=fill_vertices.size()
				fill_vertices.append_array(polygon)
				for v in polygon:fill_colors.append(inks[i])
				for index in Geometry2D.triangulate_polygon(polygon):fill_indices.append(offset+index)
				batch.stroke(plates[i],borders[i],1.4)
			_key_packet={"row":row,"borders":borders.duplicate(),"keys":keys,"vertices":fill_vertices,"indices":fill_indices,"colors":fill_colors,"stroke":batch}
			key_geometry_builds+=1
		else:
			_draw_polygon_batch(canvas,polygons,inks)
			if batch_slot_strokes:
				var batch:=SlotStrokeBatch.new()
				for i in plates.size():batch.stroke(plates[i],borders[i],1.4)
				batch.draw(canvas)
			else:
				for i in plates.size():canvas.draw_polyline(plates[i],borders[i],1.4,true)
			for i in keys.size():_draw_key_label(canvas,font,keys[i],i)
			return
	else:key_geometry_hits+=1
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),_key_packet.indices,_key_packet.vertices,_key_packet.colors)
	_key_packet.stroke.draw(canvas)
	for i in _key_packet.keys.size():_draw_key_label(canvas,font,_key_packet.keys[i],i)

# Only the icon's availability/cooldown state affects its dimming, not
# the timer value. One compact signature controls the retained base layer.
func base_signature(weapons: BattleWeapons,spells: BattleSpells,barriers: BarrierSystem,playing: bool,field_lightning: bool,resurrection_available: bool) -> int:
	var signature:=128 if field_lightning else 0
	for i in KEY_LABELS.size():
		var bright:=resurrection_available if i==RESURRECTION_SLOT else playing
		if i==WALL:
			bright=playing and barriers.mana[0]>0.0
		elif i<WALL:
			bright=playing and i==weapons.selected and barriers.mana[0]>=BattleWeapons.COSTS[i]
		else:
			bright=bright and spells.ready[i-WALL]<=barriers.clock
		if bright:
			signature|=1<<i
	return signature

# At the existing 60 Hz HUD refresh boundary, skip only visually static
# overlay commands. Any active timer, pending expiry flash, or flash tail
# continues to draw at the original cadence (including its final clear).
# The empty key always means "redraw"; no time or position quantization.
func static_overlay_key(size:Vector2,hovered:int,weapons:BattleWeapons,spells:BattleSpells,barriers:BarrierSystem,shield:PlayerShield,playing:bool,field_lightning:bool,resurrection_available:bool) -> Array:
	for i in range(WALL+1,KEY_LABELS.size()):
		if spells.ready[i-WALL]>barriers.clock or _cooldown_seen[i]>0.0 or _ready_until[i]>barriers.clock:
			return []
	# Hover tooltip depends on evolution/rank; shortage and selection are
	# discrete thresholds. No mana amount is drawn in this retained layer.
	var mana:=barriers.mana[0]
	var selected:=int(weapons.selected)
	var shortage:bool=selected>=0 and selected<WALL and mana<BattleWeapons.COSTS[selected]
	return [size,hovered,selected,playing,shield.active,field_lightning,resurrection_available,mana<=0.0,shortage,weapons.growth.evolution,weapons.volley.rank]

func draw_retained_bases(canvas: CanvasItem,size: Vector2,signature: int) -> void:
	var row:=Vector2((size.x-WIDTH)*0.5,size.y-112.0)
	if group_disjoint_slots and modern:
		var polygons: Array[PackedVector2Array]=[]
		var inks:=PackedColorArray()
		for i in KEY_LABELS.size():
			var frame:=Rect2(row+Vector2(i*(SLOT+GAP),0),Vector2.ONE*SLOT)
			polygons.append(_bevel(Rect2(frame.position+Vector2(0,4),frame.size),10.0).slice(0,-1))
			inks.append(Color("#080a11d9"))
			polygons.append(_bevel(frame,9.0).slice(0,-1))
			inks.append(Color("#201a2a"))
		_draw_polygon_batch(canvas,polygons,inks)
		for i in KEY_LABELS.size():
			var frame:=Rect2(row+Vector2(i*(SLOT+GAP),0),Vector2.ONE*SLOT)
			_draw_slot_icon(canvas,frame,i,(signature&(1<<i))!=0,(signature&128)!=0 and i==LIGHTNING_SLOT)
	else:
		for i in KEY_LABELS.size():
			var frame:=Rect2(row+Vector2(i*(SLOT+GAP),0),Vector2.ONE*SLOT)
			_draw_slot_base(canvas,frame,i,(signature&(1<<i))!=0,(signature&128)!=0 and i==LIGHTNING_SLOT)

func _draw_slot_base(canvas: CanvasItem,frame: Rect2,index: int,bright: bool,field_lightning: bool) -> void:
	var outer:=_bevel(frame,9.0)
	canvas.draw_colored_polygon(_bevel(Rect2(frame.position+Vector2(0,4),frame.size),10.0).slice(0,-1),Color("#080a11d9"))
	canvas.draw_colored_polygon(outer.slice(0,-1),Color("#201a2a") if modern else Color("#18151b"))
	_draw_slot_icon(canvas,frame,index,bright,field_lightning)

func _draw_slot_icon(canvas: CanvasItem,frame: Rect2,index: int,bright: bool,field_lightning: bool) -> void:
	var inner:=frame.grow(-5.0)
	var dim:=1.0 if bright else 0.58
	if field_lightning:
		LightningFx.draw_emblem(canvas,inner.get_center(),inner.size.x*0.32,dim)
	else:
		draw_icon(canvas,inner,index,dim)

static func draw_icon(canvas: CanvasItem, frame: Rect2, index: int, dim := 1.0) -> void:
	if index == RESURRECTION_SLOT:
		ResurrectionFx.draw_emblem(canvas, frame.get_center(), frame.size.x * 0.36, dim)
	elif index < WALL:
		_draw_weapon_icon(canvas, frame, index, dim)
	elif index == WALL:
		var center := frame.get_center()
		var ink := Color(PlayerShield.INK, dim)
		canvas.draw_rect(frame, Color("#131a2a"))
		canvas.draw_circle(center, 25.0, Color(ink, dim * 0.17), true, -1.0, true)
		canvas.draw_arc(center, 25.0, 0.0, TAU, 36, ink, 2.4, true)
		canvas.draw_colored_polygon(PackedVector2Array([center + Vector2.UP * 7, center + Vector2.RIGHT * 7, center + Vector2.DOWN * 7, center + Vector2.LEFT * 7]), ink)
	else:
		var cell := ICONS.get_size() / 3.0
		var source := Rect2(Vector2(index % 3, floori(index / 3.0)) * cell, cell).grow(-3.0)
		canvas.draw_texture_rect_region(ICONS, frame, source, Color(dim, dim, dim))

static func _draw_weapon_icon(canvas: CanvasItem, frame: Rect2, index: int, dim: float) -> void:
	var center := frame.get_center()
	var ink := Color(COLORS[index], dim)
	canvas.draw_rect(frame, Color("#131a2a"))
	canvas.draw_circle(center, 29.0, Color(ink, 0.16 * dim), true, -1.0, true)
	match index:
		BattleWeapons.Weapon.LASER:
			var from := center + Vector2(-24, 19)
			var to := center + Vector2(24, -19)
			canvas.draw_line(from, to, Color(ink, 0.45 * dim), 12.0, true)
			canvas.draw_line(from, to, ink, 3.0, true)
			for fraction in [0.32, 0.63]:
				canvas.draw_circle(from.lerp(to, fraction), 7, ink, false, 1.5, true)
		BattleWeapons.Weapon.VOLLEY:
			var target := center + Vector2(23, -6)
			for y in [-20, 0, 20]:
				var start := center + Vector2(-22, y)
				canvas.draw_circle(start, 6, ink, false, 1.4, true)
				canvas.draw_line(start.lerp(target, 0.27), start.lerp(target, 0.85), ink, 2.5, true)
			canvas.draw_circle(target, 4, ink, true, -1.0, true)
		BattleWeapons.Weapon.FLAME:
			var mouth := center + Vector2(-20, 17)
			for angle in [-0.9, -0.48, -0.06]:
				var axis := Vector2.from_angle(angle)
				var tip := mouth + axis * 46.0
				var side := axis.orthogonal() * 5.0
				canvas.draw_colored_polygon(PackedVector2Array([mouth, mouth.lerp(tip, 0.63) + side, tip, mouth.lerp(tip, 0.63) - side]), ink)

func _draw_cooldown(canvas: CanvasItem, font: Font, center: Vector2, remaining: float, duration: float) -> void:
	var share := clampf(remaining / duration, 0.0, 1.0)
	var end := -PI * 0.5 + TAU * share
	var fill := PackedVector2Array([center])
	var steps := maxi(2, ceili(share * 32.0))
	for i in range(steps + 1):
		var angle := lerpf(-PI * 0.5, end, float(i) / steps)
		fill.append(center + Vector2.from_angle(angle) * 35.0)
	if share >= 0.9999:
		canvas.draw_circle(center, 35.0, Color("#070910cb"), true, -1.0, true)
	else:
		canvas.draw_colored_polygon(fill, Color("#070910cb"))
	canvas.draw_arc(center, 35.0, -PI * 0.5, end, steps, Color("#f8deb580"), 1.1, true)
	var label := str(ceili(remaining)) if remaining >= 1.0 else "%.1f" % remaining
	var offset := center + Vector2(-38, 8)
	canvas.draw_string_outline(font, offset, label, HORIZONTAL_ALIGNMENT_CENTER, 76, 26, 5, Color("#080912"))
	canvas.draw_string(font, offset, label, HORIZONTAL_ALIGNMENT_CENTER, 76, 26, Color("#fff4e5"))

# Static, retained backdrop: only redrawn on viewport/layout change.
func draw_backdrop(canvas: CanvasItem, size: Vector2) -> void:
	var row:=Vector2((size.x-WIDTH)*0.5,size.y-112.0)
	var frame:=Rect2(row-Vector2(10,66),Vector2(WIDTH+20,178))
	var shape:=_bevel(frame,12.0)
	canvas.draw_colored_polygon(shape.slice(0,-1),PANEL_INK)
	canvas.draw_polyline(shape,Color(FRAME_INK,0.65),1.0,true)

# Independently retained resource layer. No slot/icon redraw for HP feedback.
func draw_live_resources(canvas: CanvasItem,font: Font,size: Vector2,feedback: HealthFeedback,mana: float,shielding: bool,dash_seconds: float) -> void:
	var row:=Vector2((size.x-WIDTH)*0.5,size.y-112.0)
	var gap:=16.0
	var width:=(WIDTH-gap)*0.5
	var hp_color:=feedback.ink()
	var gem:=row+Vector2(19,-32)
	var crystal:=PackedVector2Array([gem+Vector2(0,-20),gem+Vector2(13,-4),gem+Vector2(8,12),gem+Vector2(0,20),gem+Vector2(-8,12),gem+Vector2(-13,-4)])
	canvas.draw_colored_polygon(crystal,Color("#2c2138"))
	canvas.draw_polyline(PackedVector2Array([crystal[0],crystal[1],crystal[2],crystal[3],crystal[4],crystal[5],crystal[0]]),FRAME_INK,1.4,true)
	canvas.draw_colored_polygon(PackedVector2Array([gem+Vector2(0,-15),gem+Vector2(9,-3),gem+Vector2(0,15),gem+Vector2(-9,-3)]),hp_color)
	canvas.draw_line(gem+Vector2(0,-15),gem+Vector2(0,15),Color("#f6e4ff",0.55),1.2)
	var hp_width:=width-40.0
	var hp_pos:=row+Vector2(40,-32)
	var mp_pos:=row+Vector2(width+gap,-32)
	_resource_frame(canvas,font,hp_pos,hp_width,"HP", "%s / %s" % [CombatHealthView.format_amount(feedback.hp),CombatHealthView.format_amount(feedback.maximum)],hp_color)
	var track:=Rect2(hp_pos+Vector2(0,4)+feedback.shake_offset(),Vector2(hp_width,15))
	canvas.draw_rect(track.grow(2),Color("#0c0912"))
	canvas.draw_rect(track,Color("#362433"))
	canvas.draw_rect(Rect2(track.position,Vector2(track.size.x*feedback.trail/maxf(1.0,feedback.maximum),15)),Color("#dfb881"))
	canvas.draw_rect(Rect2(track.position,Vector2(track.size.x*feedback.ratio(),15)),hp_color)
	var healing:=feedback.heal_light()
	if healing>0.0 and feedback.hp>feedback.heal_from:
		var from:=track.position.x+hp_width*feedback.heal_from/feedback.maximum
		canvas.draw_rect(Rect2(from,track.position.y,hp_width*(feedback.hp-feedback.heal_from)/feedback.maximum,15),Color("#b8f4d7",healing))
	for mark in [0.25,0.5,0.75]:
		var x:=track.position.x+hp_width*float(mark)
		canvas.draw_line(Vector2(x,track.position.y),Vector2(x,track.end.y),Color("#130e19",0.75),1.0)
	if feedback.hit_light()>0.0 and feedback.ratio()>0.0:
		var x:=track.position.x+hp_width*feedback.ratio()
		canvas.draw_line(Vector2(x,track.position.y),Vector2(x,track.end.y),Color("#fff1d7",feedback.hit_light()),2.0)
	canvas.draw_rect(track.grow(1),Color(hp_color,0.6+feedback.warning()*0.4),false,1.5)
	if feedback.hp>0.0 and feedback.ratio()<=0.2:
		canvas.draw_string(font,hp_pos+Vector2(0,-16),"LOW HP",HORIZONTAL_ALIGNMENT_LEFT,-1,13,Color("#ff909b"))
	var mp_color:=PlayerShield.INK if shielding else (ALERT if mana<=0.0 else MANA_INK)
	_resource_frame(canvas,font,mp_pos,width,"MP", "%d / %d" % [floori(mana),BarrierSystem.MAX_MANA],mp_color)
	var mp_track:=Rect2(mp_pos+Vector2(0,4),Vector2(width,15))
	canvas.draw_rect(mp_track.grow(2),Color("#0c0912"))
	canvas.draw_rect(mp_track,Color("#1c2b43"))
	canvas.draw_rect(Rect2(mp_track.position,Vector2(width*clampf(mana/BarrierSystem.MAX_MANA,0.0,1.0),15)),mp_color)
	canvas.draw_rect(mp_track.grow(1),Color(mp_color,0.9 if shielding else 0.55),false,1.5)
	if shielding:
		canvas.draw_string(font,mp_pos+Vector2(0,-16),"AEGIS ACTIVE",HORIZONTAL_ALIGNMENT_LEFT,-1,13,mp_color)
	elif mana<=0.0:
		canvas.draw_string(font,mp_pos+Vector2(0,-16),"NO MANA",HORIZONTAL_ALIGNMENT_LEFT,-1,13,ALERT)
	if dash_seconds>0.0:
		canvas.draw_string(font,mp_pos+Vector2(0,-16),"SHIFT %.1fs" % dash_seconds,HORIZONTAL_ALIGNMENT_RIGHT,width,13,TEXT_INK)

func _resource_frame(canvas: CanvasItem,font: Font,pos: Vector2,width: float,label: String,amount: String,ink: Color) -> void:
	canvas.draw_string(font,pos,label,HORIZONTAL_ALIGNMENT_LEFT,-1,16,ink)
	canvas.draw_string(font,pos,amount,HORIZONTAL_ALIGNMENT_RIGHT,width,17,TEXT_INK)

func _draw_resources(canvas: CanvasItem, font: Font, row: Vector2, health: Vector2, mana: float,
		shielding: bool, dash_seconds: float, max_mana := BarrierSystem.MAX_MANA) -> void:
	var gap := 16.0
	var width := (WIDTH - gap) * 0.5
	var dash_hint := "SHIFT %.1fs" % dash_seconds if dash_seconds > 0.0 else ""
	var health_color := ALERT if health.x < health.y * 0.25 else HEALTH_INK
	_draw_resource(canvas, font, row, width, "HP", health, health_color, dash_hint)
	var mana_color := PlayerShield.INK if shielding else (ALERT if mana <= 0.0 else MANA_INK)
	var mana_hint := "SHIELD ACTIVE" if shielding else ""
	_draw_resource(canvas, font, row + Vector2(width + gap, 0.0), width, "MANA", Vector2(mana, max_mana), mana_color, mana_hint)

func _draw_resource(canvas: CanvasItem, font: Font, position: Vector2, width: float, label: String,
		values: Vector2, ink: Color, hint: String) -> void:
	var track := Rect2(position + Vector2(0.0, -15.0), Vector2(width, 8.0))
	var fill := clampf(values.x / maxf(1.0, values.y), 0.0, 1.0)
	canvas.draw_rect(track.grow(2.0), Color("#080c16e8"))
	canvas.draw_rect(Rect2(track.position, Vector2(track.size.x * fill, track.size.y)), ink)
	canvas.draw_rect(track.grow(1.0), Color(ink, 0.67), false, 1.0)
	var baseline := position + Vector2(0.0, -22.0)
	var text := Color("#e4ecfb")
	canvas.draw_string_outline(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 3, Color("#0b1120"))
	canvas.draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, text)
	var amount := "%d / %d" % [floori(values.x), roundi(values.y)]
	if label == "HP":
		amount = "%s / %s" % [CombatHealthView.format_amount(values.x), CombatHealthView.format_amount(values.y)]
	canvas.draw_string_outline(font, baseline, amount, HORIZONTAL_ALIGNMENT_RIGHT, width, 15, 3, Color("#0b1120"))
	canvas.draw_string(font, baseline, amount, HORIZONTAL_ALIGNMENT_RIGHT, width, 15, text)
	if not hint.is_empty():
		canvas.draw_string_outline(font, baseline, hint, HORIZONTAL_ALIGNMENT_CENTER, width, 15, 3, Color("#0b1120"))
		canvas.draw_string(font, baseline, hint, HORIZONTAL_ALIGNMENT_CENTER, width, 15, ink)

func _draw_tooltip(canvas: CanvasItem, font: Font, viewport: Vector2, anchor: Vector2, index: int, weapons: BattleWeapons, field_lightning: bool) -> void:
	var detail: String = DESCRIPTIONS[index]
	var title: String = SPELL_NAMES[index]
	var extra := ""
	if index < WALL:
		var evolution := weapons.growth.evolution
		extra = "%d MP per shot" % BattleWeapons.COSTS[index]
		if evolution >= BattleGrowth.FIRST_EVOLUTION and floori((evolution - BattleGrowth.FIRST_EVOLUTION) * 0.5) == index:
			title = BattleGrowth.TITLES[evolution]
			detail = BattleGrowth.DETAILS[evolution]
		if index == BattleWeapons.Weapon.VOLLEY and weapons.volley.rank > 0:
			detail = ["", "Fire from two circles at once.", "Fire from four circles at once.", "Fire rapidly from circles around you.", "Open circles behind you that fire in staggered bursts."][weapons.volley.rank]
	elif index == LIGHTNING_SLOT and field_lightning:
		title = "Lightning Field"
		detail = "Hold Q to aim. Release to stun enemies inside the ring."
		extra = "%.1fs stun  /  %.0fs cooldown" % [BattleSpells.FIELD_STUN, BattleSpells.FIELD_COOLDOWN]
	elif index == WALL:
		extra = "%d MP/s plus 1–3 MP per blocked shot. Mana recovery pauses." % PlayerShield.DRAIN_PER_SECOND
	elif index == RESURRECTION_SLOT:
		extra = "Map-wide / No unit limit / %.0fs cooldown" % BattleSpells.COOLDOWNS[2]
	elif index == 6:
		extra = "Holding to trigger slow motion uses %d MP." % BarrierSystem.FOCUS_COST
	var width := maxf(font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, font.get_string_size(extra, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x) + 32.0
	var height := 68.0 if extra.is_empty() else 90.0
	var left := clampf(anchor.x - width * 0.5, 10.0, viewport.x - width - 10.0)
	var box := Rect2(Vector2(left, anchor.y - height - 51.0), Vector2(width, height))
	canvas.draw_rect(Rect2(box.position + Vector2(0, 4), box.size), Color("#080a12b8"))
	canvas.draw_rect(box, Color("#1c1726fa") if modern else Color("#111827fa"))
	canvas.draw_rect(box, BRASS, false, 1.4)
	canvas.draw_string(font, box.position + Vector2(16, 27), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 21, COLORS[index])
	canvas.draw_string(font, box.position + Vector2(16, 52), detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#e7ecf4"))
	if not extra.is_empty():
		canvas.draw_string(font, box.position + Vector2(16, 74), extra, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#afc9e4"))

func _bevel(rect: Rect2, cut: float) -> PackedVector2Array:
	var a := rect.position
	var b := rect.end
	return PackedVector2Array([a + Vector2(cut, 0), Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut),
		b - Vector2(0, cut), b - Vector2(cut, 0), Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut),
		a + Vector2(0, cut), a + Vector2(cut, 0)])
