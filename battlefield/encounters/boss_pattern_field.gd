extends RefCounted
# Shared telegraphed hazards. World coordinates are locked at warning creation.
enum Shape { CIRCLE, LINE }
const BeamVisual = preload("res://combat/beam_visual.gd")
const WARNING := preload("res://art/units/bosses/effects/judgment_warning_ivory.webp")
const PILLAR := preload("res://art/units/bosses/effects/judgment_pillar_ivory.webp")
const BURST := preload("res://art/units/bosses/effects/judgment_burst_ivory.webp")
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
func add_circle(center: Vector2, radius: float, now: float, warning: float, damage: float, ink: Color) -> void:
	_cross_dirty=true
	hazards.append({"shape":Shape.CIRCLE,"a":center,"b":center,"radius":radius,"start":now,"fire":now+warning,"end":now+warning+0.22,"damage":damage,"ink":ink,"resolved":false})
func add_line(a: Vector2,b: Vector2,radius: float,now: float,warning: float,damage: float,ink: Color) -> void:
	_cross_dirty=true
	hazards.append({"shape":Shape.LINE,"a":a,"b":b,"radius":radius,"start":now,"fire":now+warning,"end":now+warning+0.28,"damage":damage,"ink":ink,"resolved":false})
func advance(now: float, player: Vector2, radius: float) -> float:
	fired_hazards.clear()
	var damage := 0.0
	for h in hazards:
		if now >= float(h.fire)+(BeamVisual.EXTENSION if h.shape == Shape.LINE else 0.0) and not h.resolved:
			h.resolved = true
			fired_hazards.append(h)
			var nearest: Vector2 = h.a if h.shape == Shape.CIRCLE else Geometry2D.get_closest_point_to_segment(player,h.a,h.b)
			if player.distance_to(nearest) <= h.radius + radius:
				damage += h.damage
	for i in range(hazards.size()-1,-1,-1):
		if now >= hazards[i].end:
			hazards.remove_at(i)
			_cross_dirty=true
	return damage
func damage_at(point: Vector2, radius: float) -> float:
	var amount := 0.0
	for h in fired_hazards:
		var nearest: Vector2 = h.a if h.shape == Shape.CIRCLE else Geometry2D.get_closest_point_to_segment(point,h.a,h.b)
		if point.distance_to(nearest) <= h.radius + radius:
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
				var fade := 1.0-smoothstep(0.16,0.28,age)
				BeamVisual.draw_boss(canvas,a,tip,r*2*fade,age,fade,false,awakened,ink)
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
		canvas.draw_texture_rect(WARNING,Rect2(center-Vector2(58,58),Vector2(116,116)),false,Color(1,1,1,0.72*fade))
		if firing:
			canvas.draw_texture_rect(PILLAR,Rect2(center-Vector2(47,112),Vector2(94,124)),false,Color(1,1,1,fade))
			canvas.draw_texture_rect(BURST,Rect2(center-Vector2(68,60),Vector2(136,120)),false,Color(1,1,1,fade))
