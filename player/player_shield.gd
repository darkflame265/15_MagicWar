class_name PlayerShield
extends RefCounted

const RADIUS := 96.0
const DRAIN_PER_SECOND := 12.0
const INK := Color("#83fff2")
const RIPPLE_LIFE := 0.25
const MAX_RIPPLES := 12
const MAX_PURGE_EFFECTS := 20
const PURGE_LIFE := 0.28
const RAISE_TIME := 0.18
const RELEASE_TIME := 0.12
const RELEASE_GRACE := 0.04
const SHATTER_TIME := 0.28

var enhanced := false
var ink := INK
var radius := RADIUS
var active := false
var automatic := false
var _auto_hold_remaining := 0.0
var _release_grace_remaining := 0.0
var _release_grace_tick := false
var _ripples: Array[Vector3] = []
var _purges: Array[Vector4] = []
var _raised_at := -INF
var _released_at := -INF
var _shattered_at := -INF
var _shatter_center := Vector2.ZERO
var _shatter_direction := Vector2.UP

func press(mana: float) -> void:
	if active and automatic and mana>0.0:
		automatic=false
		_auto_hold_remaining=0.0
		return
	if active or mana <= 0.0:
		return
	clear_release_grace()
	active = true
	_raised_at = CombatEffects.now()
	_ripples.clear()

# Manual input alone gets grace; forced release and boss use keep their
# immediate shutdown behavior. The visual fade still begins on key-up.
func release(manual := false) -> void:
	if automatic:
		manual=false
	automatic=false
	_auto_hold_remaining=0.0
	if active:
		active = false
		_released_at = CombatEffects.now()
		if manual:
			_release_grace_remaining = RELEASE_GRACE
			_release_grace_tick = false
	if not manual:
		clear_release_grace()

# Native automatic state is presentation-only here; manual input wins.
func sync_automatic(raised: bool, mana: float, center: Vector2) -> void:
	if not automatic and is_protecting():
		return
	if raised:
		if not active:
			press(maxf(mana,0.001))
		automatic=true
		if mana<=0.0:deplete(center)
	elif automatic:
		release()

# The authored duel already owns a native BulletSimulation. Consume its
# threat query without duplicating projectile collision or manual upkeep.
func tick_duel_automatic(threat: bool, barriers: BarrierSystem, delta: float, center: Vector2, minimum_cost:=3.0) -> void:
	if not automatic and is_protecting():
		return
	_auto_hold_remaining=maxf(0.0,_auto_hold_remaining-delta)
	if threat and barriers.mana[0]>=minimum_cost+DRAIN_PER_SECOND*delta:
		_auto_hold_remaining=maxf(_auto_hold_remaining,7.0/60.0 if not automatic else 5.0/60.0)
	var raised:=_auto_hold_remaining>0.0 and barriers.mana[0]>=DRAIN_PER_SECOND*delta
	sync_automatic(raised,barriers.mana[0],center)
	if automatic:
		drain(barriers,delta,center)
	else:
		barriers.mana[0]=minf(BarrierSystem.MAX_MANA,barriers.mana[0]+14.0*delta)

func clear_release_grace() -> void:
	_release_grace_remaining = 0.0
	_release_grace_tick = false

func is_protecting() -> bool:
	return active or _release_grace_tick or _release_grace_remaining > 0.0

# Existing native shield collision is whole-tick; round the last partial
# interval up to one physics tick and charge normal upkeep for that tick.
func begin_protection_tick(delta: float) -> void:
	_release_grace_tick = not active and _release_grace_remaining > 0.000001
	_release_grace_remaining = maxf(0.0,_release_grace_remaining-delta)

func deplete(center: Vector2) -> void:
	if not is_protecting():
		return
	release()
	_released_at = CombatEffects.now()
	_shattered_at = _released_at
	_shatter_center = center
	_shatter_direction = Vector2.UP
	if not _ripples.is_empty():
		var last := _ripples[-1]
		_shatter_direction = Vector2(last.x, last.y)

func reset() -> void:
	automatic=false
	_auto_hold_remaining=0.0
	clear_release_grace()
	active = false
	_raised_at = -INF
	_released_at = -INF
	_shattered_at = -INF
	_ripples.clear()
	_purges.clear()

func drain(barriers: BarrierSystem, delta: float, center: Vector2) -> void:
	if not is_protecting():
		return
	barriers.mana[0] = maxf(0.0, barriers.mana[0] - DRAIN_PER_SECOND * delta)
	if barriers.mana[0] <= 0.0:
		deplete(center)

func record_impact(outward: Vector2, now: float) -> void:
	if not active and now - _shattered_at < 0.05:
		_shatter_direction = outward
	if _ripples.size() >= MAX_RIPPLES:
		_ripples.pop_front()
	_ripples.append(Vector3(outward.x, outward.y, now))

func record_purge(point: Vector2, outward: Vector2, now: float) -> void:
	# Keep world-space positions fixed even when the player moves or releases.
	for i in range(_purges.size() - 1, -1, -1):
		if now - _purges[i].w >= PURGE_LIFE:
			_purges.remove_at(i)
	if _purges.size() >= MAX_PURGE_EFFECTS:
		return
	_purges.append(Vector4(point.x, point.y, outward.angle(), now))

# Beam traces use the same forward segment for collision and presentation.
# Prefer the actual ring intersection; a wide grazing ray still contacts it.
static func beam_contact(from: Vector2, to: Vector2, center: Vector2, ring: float, half_width: float) -> float:
	var v:=to-from
	var offset:=from-center
	var a:=v.length_squared()
	if a<=0.000001:return INF
	for reach: float in [ring,ring+half_width]:
		var c:=offset.length_squared()-reach*reach
		if c<=0.0:return 0.0
		var b:=offset.dot(v)
		var disc:=b*b-a*c
		if disc<0.0:continue
		var t:=(-b-sqrt(disc))/a
		if t>=0.0 and t<=1.0:return t
	return INF

# A beam pulse costs its full damage, not the projectile 1..3 clamp.
# Return -1 when insufficient; an exactly paid final pulse is absorbed.
func absorb_beam(mana: float, damage: float, center: Vector2, tip: Vector2, axis: Vector2) -> float:
	var outward:=center.direction_to(tip)
	if outward.is_zero_approx():outward=-axis
	var now:=CombatEffects.now()
	if mana+0.000001<damage:
		record_impact(outward,now)
		deplete(center)
		return -1.0
	if center.distance_squared_to(tip)<radius*radius-0.01:
		record_purge(tip,outward,now)
	else:record_impact(outward,now)
	var remaining:=maxf(0.0,mana-damage)
	if remaining<=0.0:deplete(center)
	return remaining

func protects(center: Vector2, point: Vector2) -> bool:
	return is_protecting() and center.distance_squared_to(point) <= radius ** 2

func base_fade(now: float) -> float:
	return 1.0 if active else maxf(0.0, 1.0 - (now - _released_at) / RELEASE_TIME)

func has_visual_effects(now: float) -> bool:
	if active and now-_raised_at<RAISE_TIME:return true
	for ripple in _ripples:
		if now-ripple.z<RIPPLE_LIFE:return true
	for effect in _purges:
		if now>=effect.w and now-effect.w<PURGE_LIFE:return true
	return now-_shattered_at<SHATTER_TIME

func draw(canvas: CanvasItem, center: Vector2, now: float) -> void:
	draw_base(canvas,center,base_fade(now))
	draw_effects(canvas,center,now)

func draw_base(canvas: CanvasItem, center: Vector2, fade: float) -> void:
	if fade > 0.0:
		canvas.draw_circle(center, radius, Color(ink, (0.065 if enhanced else 0.045) * fade), true, -1.0, true)
		canvas.draw_arc(center, radius, 0.0, TAU, 64, Color(ink, (0.35 if enhanced else 0.15) * fade), 12.0 if enhanced else 7.0, true)
		canvas.draw_arc(center, radius, 0.0, TAU, 64, Color(ink, (1.0 if enhanced else 0.84) * fade), 3.5 if enhanced else 2.2, true)
		if enhanced:
			canvas.draw_arc(center, radius, 0.0, TAU, 64, Color(ink.lerp(Color.WHITE,0.85),fade),1.1,true)
func draw_effects(canvas: CanvasItem, center: Vector2, now: float) -> void:
	if active:
		_draw_raise(canvas, center, now - _raised_at)
	if BarrierCastFx.use_native_impact_commands and not _ripples.is_empty():
		BarrierCastFx._cache_hexagons()
		if BarrierCastFx.impact_meshes_available():
			BarrierCastFx._cache_impact_meshes()
			BulletSimulation.draw_shield_impact_meshes(canvas,canvas.get_canvas_item(),_ripples,center,radius,now,RIPPLE_LIFE,ink,enhanced,BarrierCastFx._hexagon,BarrierCastFx._hex_edge,BarrierCastFx.SHIELD_RIPPLE_CELLS,BarrierCastFx._impact_fill_mesh.get_rid(),BarrierCastFx._impact_rim_mesh.get_rid())
		else:
			BulletSimulation.draw_shield_impacts(canvas,canvas.get_canvas_item(),_ripples,center,radius,now,RIPPLE_LIFE,ink,enhanced,BarrierCastFx._hexagon,BarrierCastFx._hex_edge,BarrierCastFx.SHIELD_RIPPLE_CELLS)
	else:
		draw_impact_reference(canvas,center,now)
	for effect in _purges:
		var age := (now - effect.w) / PURGE_LIFE
		if age >= 0.0 and age < 1.0:
			BarrierCastFx.draw_purge_cell(canvas, Vector2(effect.x, effect.y), effect.z, age, ink)
	var shatter_age := (now - _shattered_at) / SHATTER_TIME
	if shatter_age < 1.0:
		_draw_shatter(canvas, shatter_age)

# Script reference accepts either a real CanvasItem or a fixture command sink.
# The enabled native path never calls this function.
func draw_impact_reference(canvas, center: Vector2, now: float) -> void:
	var impact_ink:=ink.lerp(Color.WHITE,0.4) if enhanced else ink
	for ripple in _ripples:
		var age := (now - ripple.z) / RIPPLE_LIFE
		if age >= 1.0:
			continue
		var normal := Vector2(ripple.x, ripple.y)
		BarrierCastFx.draw_impact_cells(canvas, center + normal * radius, normal, age, impact_ink)
		if enhanced:
			var angle:=normal.angle()
			canvas.draw_arc(center, radius, angle-0.12,angle+0.12,8,Color(Color.WHITE,(1.0-age)*0.8),4.0,true)

func _draw_raise(canvas: CanvasItem, center: Vector2, elapsed: float) -> void:
	if elapsed >= RAISE_TIME:
		return
	var progress := elapsed / RAISE_TIME
	var tint:=Color(ink.lerp(Color.WHITE, 0.7), (1.0 - progress) * 0.9)
	for index in 4:
		var outward := Vector2.from_angle(PI / 4.0 + index * PI / 2.0 + progress * 0.24)
		var point := center + outward * radius
		var cross := outward.orthogonal() * 3.5
		var tip := outward * 5.0
		var diamond := PackedVector2Array([point - tip, point + cross, point + tip, point - cross])
		canvas.draw_colored_polygon(diamond, tint)

func _draw_shatter(canvas: CanvasItem, age: float) -> void:
	var point := _shatter_center + _shatter_direction * (radius - 8.0)
	var across := _shatter_direction.orthogonal()
	for index in 5:
		var lane := index - 2.0
		var path := _shatter_direction.rotated(lane * 0.37)
		var shard := point + across * lane * 5.0 + path * age * (42.0 + absf(lane) * 7.0)
		BarrierCastFx.draw_shatter_cell(canvas, shard, path.angle() + age * lane, 0.47 - age * 0.21, ink, 1.0 - age)

static func draw_protected(canvas: CanvasItem, point: Vector2) -> void:
	canvas.draw_arc(point, 23.0, 0.15, PI - 0.15, 14, Color(INK, 0.75), 2.0, true)
