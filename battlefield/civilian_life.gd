class_name CivilianLife
extends RefCounted

# A preparation activity belongs to a place, not a profession.
enum Kind { REST, TRADE, STOCK, WELL }
var kind: Kind
var participants: Array[BattalionBattle.Soldier] = []
var positions := PackedVector2Array()
var anchor := Vector2.ZERO
var active := false
var started_at := 0.0
var stopped_at := -INF
var dropped_at := Vector2.INF
var basket_dropped_at := Vector2.INF
var transferred := false
var bucket_full := false
var cycle_count := 0
var last_cycle := -1
var phase := 0.0
var conversation: PreparationConversation

func begin(type: Kind, units: Array[BattalionBattle.Soldier], point: Vector2, clock: float) -> void:
	kind = type
	participants = units.duplicate()
	positions.clear()
	for unit in participants:
		positions.append(unit.position)
	anchor = point
	active = not units.is_empty()
	started_at = clock
	if kind in [Kind.REST, Kind.TRADE] and units.size() >= 2:
		conversation = PreparationConversation.new()
		conversation.begin(units,clock)
	advance(clock,true)

func advance(clock: float, preparing: bool) -> void:
	if not active:
		return
	if not preparing:
		stop(clock)
		return
	for i in participants.size():
		var unit := participants[i]
		if not unit.active or unit.hp <= 0 or clock < maxf(unit.stun_until,unit.blink_until) or unit.position.distance_squared_to(positions[i]) > 4.0:
			stop(clock)
			return
	var period := 6.0 if kind == Kind.WELL else 5.0
	phase = fposmod(clock-started_at,period)/period
	var cycle := floori((clock-started_at)/period)
	if kind == Kind.TRADE or kind == Kind.STOCK:
		transferred = phase >= 0.72
		if transferred and last_cycle != cycle:
			last_cycle = cycle
			cycle_count += 1
	if kind == Kind.WELL:
		bucket_full = phase >= 0.52
		if bucket_full and last_cycle != cycle:
			last_cycle = cycle
			cycle_count += 1
	if conversation != null:
		conversation.advance(clock,true)
		if not conversation.active:
			stop(clock)
		return
	for unit in participants:
		unit.velocity = Vector2.ZERO
		unit.previous = unit.position
		unit.attack_direction = unit.position.direction_to(anchor)

func stop(clock: float) -> void:
	if not active:
		return
	if kind == Kind.WELL:
		dropped_at = positions[0] + Vector2(12,10)
	if kind == Kind.TRADE and positions.size() >= 2:
		basket_dropped_at = positions[1] + Vector2(10,10)
	active = false
	stopped_at = clock
	if conversation != null:
		conversation.stop(clock)

func pose(unit: BattalionBattle.Soldier) -> int:
	if not active:
		return -1
	if kind == Kind.REST and unit == participants[0]:
		return 6
	if kind == Kind.WELL:
		return 7 if phase < 0.20 else (8 if phase < 0.72 else 9)
	if kind == Kind.TRADE:
		return 7 if phase < 0.30 else (8 if phase < 0.72 else 9)
	return -1

func bucket_point() -> Vector2:
	if not active:
		return dropped_at
	if phase < 0.20:
		return positions[0]+Vector2(11,2)
	if phase < 0.52:
		return anchor+Vector2(0,lerpf(-7.0,12.0,smoothstep(0.20,0.52,phase)))
	if phase < 0.80:
		return anchor+Vector2(0,lerpf(12.0,-7.0,smoothstep(0.52,0.80,phase)))
	return anchor.lerp(positions[0]+Vector2(11,2),smoothstep(0.80,1.0,phase))


func gesture_frame() -> int:
	if not active or kind not in [Kind.TRADE,Kind.STOCK]:
		return 0
	return 0 if phase < 0.30 or phase >= 0.88 else (1 if phase < 0.72 else 2)

func goods_point() -> Vector2:
	if kind == Kind.TRADE and positions.size() >= 2:
		var hand := positions[0]+Vector2(14,-6)
		var basket := positions[1]+Vector2(10,2)
		return hand.lerp(basket,smoothstep(0.30,0.72,phase))
	var hand := positions[0]+Vector2(5,-12)
	return hand.lerp(anchor+Vector2(-10,6),smoothstep(0.30,0.72,phase))
