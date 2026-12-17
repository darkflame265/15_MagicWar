extends RefCounted
# Shared telegraphed hazards. World coordinates are locked at warning creation.
enum Shape { CIRCLE, LINE }
const BeamVisual = preload("res://combat/beam_visual.gd")
const WARNING := preload("res://art/units/bosses/effects/judgment_warning_ivory.webp")
const PILLAR := preload("res://art/units/bosses/effects/judgment_pillar_ivory.webp")
const BURST := preload("res://art/units/bosses/effects/judgment_burst_ivory.webp")
const CROSS_VISUAL_LIFE := 0.50
const CROSS_FADE_START := 0.30
const CROSS_BLOCK_FX_LIFE := 0.25
var shield_blocks := 0
var hazards: Array[Dictionary] = []
var fired_hazards: Array[Dictionary] = []
var reuse_cross_pairs:=true
var _cross_dirty:=true
var _cross_pairs: Array[Array]=[]
var cross_rebuilds:=0

# The first matching vertical in authored order wins, including the original
# tolerance and degenerate line behavior. Rebuild only on topology changes.
func cross_pairs() -> Array[Array]:
	if not reuse_cross_pairs or _cross_dirty:
		_cross_pairs.clear()
		for horizontal in hazards:
			if horizontal.shape!=Shape.LINE or absf(horizontal.a.y-horizontal.b.y)>0.01:continue
			for vertical in hazards:
				if vertical.shape!=Shape.LINE or absf(vertical.a.x-vertical.b.x)>0.01 or absf(vertical.start-horizontal.start)>0.001:continue
				_cross_pairs.append([Vector2(vertical.a.x,horizontal.a.y),vertical])
				break
		_cross_dirty=false
		cross_rebuilds+=1
	return _cross_pairs

func clear() -> void:
	_cross_dirty=true
	_cross_pairs.clear()
	hazards.clear()
	fired_hazards.clear()
	shield_blocks=0
func add_circle(center: Vector2, radius: float, now: float, warning: float, damage: float, ink: Color) -> void:
	_cross_dirty=true
	hazards.append({"shape":Shape.CIRCLE,"a":center,"b":center,"radius":radius,"start":now,"fire":now+warning,"end":now+warning+0.22,"damage":damage,"ink":ink,"resolved":false})
func add_line(a: Vector2,b: Vector2,radius: float,now: float,warning: float,damage: float,ink: Color) -> void:
	_cross_dirty=true
	hazards.append({"shape":Shape.LINE,"a":a,"b":b,"radius":radius,"start":now,"fire":now+warning,"end":now+warning+CROSS_VISUAL_LIFE,"damage":damage,"ink":ink,"resolved":false})
func beam_threat(point: Vector2, radius: float, now: float) -> bool:
	return beam_threat_cost(point,radius,now)>0.0

func beam_threat_cost(point: Vector2, radius: float, now: float) -> float:
	var cost:=0.0
	for h in hazards:
		if h.shape==Shape.LINE and not h.resolved and now+0.08>=float(h.fire) and now<float(h.end):
			if PlayerShield.beam_contact(h.a,h.b,point,radius,h.radius)<INF:
				cost=maxf(cost,float(h.damage))
	return cost

func advance(now: float, player: Vector2, radius: float, guard: PlayerShield=null, barriers: BarrierSystem=null) -> float:
	fired_hazards.clear()
	shield_blocks=0
	var damage := 0.0
	for h in hazards:
		var due: bool=now>=float(h.fire)+(BeamVisual.EXTENSION if h.shape==Shape.LINE else 0.0) and not h.resolved
		# The original single damaging pulse resolves at 0.05s. Retain its
		# actual geometry afterwards as a harmless afterimage, not a new hit.
		if h.shape==Shape.LINE and now>=float(h.fire) and not h.resolved:
			h.live_end=h.b
			h.blocked=false
			if guard!=null and barriers!=null and guard.is_protecting():
				var t:=PlayerShield.beam_contact(h.a,h.b,player,guard.radius,h.radius)
				if t<INF:
					var tip: Vector2=h.a.lerp(h.b,t)
					var accepted:=true
					if due:
						var left:=guard.absorb_beam(barriers.mana[0],float(h.damage),player,tip,h.a.direction_to(h.b))
						barriers.mana[0]=maxf(0.0,left)
						accepted=left>=0.0
						if accepted:
							shield_blocks+=1
							h.block_at=now
							h.block_center=player
							h.block_radius=guard.radius
							h.block_ink=guard.ink
					if accepted:
						h.live_end=tip
						h.blocked=true
		if due:
			h.resolved = true
			fired_hazards.append(h)
			var nearest: Vector2 = h.a if h.shape == Shape.CIRCLE else Geometry2D.get_closest_point_to_segment(player,h.a,h.get("live_end",h.b))
			if not _behind_guard(h,player) and player.distance_to(nearest) <= h.radius + radius:
				damage += h.damage
	for i in range(hazards.size()-1,-1,-1):
		if now >= hazards[i].end:
			hazards.remove_at(i)
			_cross_dirty=true
	return damage
static func _behind_guard(h: Dictionary, point: Vector2) -> bool:
	return h.get("blocked",false) and (h.a.is_equal_approx(h.live_end) or (point-h.live_end).dot(h.b-h.a)>0.0)

func damage_at(point: Vector2, radius: float) -> float:
	var amount := 0.0
	for h in fired_hazards:
		var nearest: Vector2 = h.a if h.shape == Shape.CIRCLE else Geometry2D.get_closest_point_to_segment(point,h.a,h.get("live_end",h.b))
		if not _behind_guard(h,point) and point.distance_to(nearest) <= h.radius + radius:
			amount += h.damage
	return amount

func escape_goal(point: Vector2, radius: float, now: float) -> Vector2:
	for h in hazards:
		if now >= h.fire:
			continue
		var nearest: Vector2 = h.a if h.shape == Shape.CIRCLE else Geometry2D.get_closest_point_to_segment(point,h.a,h.b)
		if point.distance_to(nearest) <= h.radius + radius + 12.0:
			var away := nearest.direction_to(point)
			if away == Vector2.ZERO:
				away = Vector2.RIGHT if h.shape == Shape.CIRCLE else h.a.direction_to(h.b).orthogonal()
			return nearest + away * (h.radius + radius + 24.0)
	return Vector2.INF

static func cross_opacity(age: float) -> float:
	# Bright original pulse; dimmer, clearly non-damaging retained trace.
	return (1.0-0.35*smoothstep(BeamVisual.EXTENSION,0.15,age))*(1.0-smoothstep(CROSS_FADE_START,CROSS_VISUAL_LIFE,age))

static func _draw_block_flash(canvas: CanvasItem,h: Dictionary,now: float,beam_radius: float) -> void:
	var age:=now-float(h.block_at)
	if age<0.0 or age>=CROSS_BLOCK_FX_LIFE:return
	var progress:=age/CROSS_BLOCK_FX_LIFE
	var strength:=1.0-smoothstep(0.0,1.0,progress)
	var tip: Vector2=h.live_end
	var center: Vector2=h.block_center
	var radius: float=h.block_radius
	var ink: Color=h.block_ink
	var outward:=center.direction_to(tip)
	if outward.is_zero_approx():outward=h.b.direction_to(h.a)
	var angle:=outward.angle()
	var size:=clampf(beam_radius*0.62,14.0,24.0)
	canvas.draw_circle(tip,size*(1.2+progress*0.5),Color(ink,0.22*strength),true,-1,true)
	canvas.draw_circle(tip,size*0.48,Color(Color.WHITE,0.90*strength),true,-1,true)
	canvas.draw_arc(tip,size*(0.55+progress*0.7),0.0,TAU,20,Color(ink,0.85*strength),2.0,true)
	# Energy travels along the actual shield surface and back into the incoming ray.
	var sweep:=0.20+progress*0.55
	canvas.draw_arc(center,radius,angle-sweep,angle+sweep,24,Color(ink,0.95*strength),3.0,true)
	canvas.draw_arc(center,radius+3.0+progress*9.0,angle-sweep,angle+sweep,24,Color(ink,0.48*strength),1.5,true)
	for i in 8:
		var lane:=(float(i)/7.0-0.5)*PI*1.15
		var axis:=outward.rotated(lane)
		var distance:=size*(0.55+progress*(1.0+float(i%3)*0.35))
		canvas.draw_line(tip+axis*distance,tip+axis*(distance+5.0+4.0*strength),Color(ink.lerp(Color.WHITE,0.5),strength),1.5,true)

func draw(canvas: CanvasItem, now: float, awakened := false) -> void:
	for h in hazards:
		var fired: bool = now >= h.fire
		var ink: Color = h.ink
		var r: float = h.radius
		var a: Vector2 = h.a
		var b: Vector2 = h.b
		var progress := clampf((now-float(h.start))/maxf(0.01,float(h.fire)-float(h.start)),0,1)
		if h.shape == Shape.CIRCLE:
			canvas.draw_circle(a,r,Color(ink,0.42 if fired else 0.10),true,-1,true)
			canvas.draw_arc(a,r,0,TAU,48,Color(ink,0.95),2,true)
			if not fired:
				canvas.draw_arc(a,r*progress,0,TAU,48,Color(ink,0.7),2,true)
			else:
				canvas.draw_arc(a,r*0.75,0,TAU,48,Color.WHITE,3,true)
		else:
			if fired:
				var age := now-float(h.fire)
				var tip := a.lerp(b,clampf(age/BeamVisual.EXTENSION,0,1))
				var live_end: Vector2=h.get("live_end",b)
				var blocked: bool=h.get("blocked",false) and a.distance_squared_to(tip)>=a.distance_squared_to(live_end)
				if blocked:tip=live_end
				var fade := cross_opacity(age)
				BeamVisual.draw_boss(canvas,a,tip,r*2*sqrt(fade),age,fade,blocked,awakened,ink)
				if blocked and h.has("block_at"):
					_draw_block_flash(canvas,h,now,r)
				continue
			canvas.draw_line(a,b,Color(ink,0.10),r*2,true)
			var direction := a.direction_to(b)
			var length := a.distance_to(b)
			var center := (a+b)*0.5
			canvas.draw_set_transform(center,direction.angle(),Vector2.ONE)
			var source := Rect2(Vector2(0,WARNING.get_height()*0.44),Vector2(WARNING.get_width(),WARNING.get_height()*0.12))
			canvas.draw_texture_rect_region(WARNING,Rect2(-length*0.5,-r,length,r*2),source,Color(ink,0.9 if fired else 0.55))
			canvas.draw_set_transform(Vector2.ZERO)
			canvas.draw_line(a,b,Color(ink,0.9),2,true)
			if fired:
				canvas.draw_line(a,b,Color.WHITE,5,true)
			else:
				var side := a.direction_to(b).orthogonal()*r
				canvas.draw_line(a+side,b+side,ink,1.5,true)
				canvas.draw_line(a-side,b-side,ink,1.5,true)

	# Geometry pairing is invariant until hazards are added or expire.
	for pair in cross_pairs():
		var center: Vector2=pair[0]
		var vertical: Dictionary=pair[1]
		var firing: bool = now>=vertical.fire
		var fade := 1.0 if not firing else clampf(1.0-(now-float(vertical.fire))/0.5,0,1)
		# Do not leave a false impact marker beyond the actual clipped ray.
		if firing and _behind_guard(vertical,center):continue
		canvas.draw_texture_rect(WARNING,Rect2(center-Vector2(58,58),Vector2(116,116)),false,Color(1,1,1,0.72*fade))
		if firing:
			canvas.draw_texture_rect(PILLAR,Rect2(center-Vector2(47,112),Vector2(94,124)),false,Color(1,1,1,fade))
			canvas.draw_texture_rect(BURST,Rect2(center-Vector2(68,60),Vector2(136,120)),false,Color(1,1,1,fade))
