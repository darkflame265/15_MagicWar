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
var bucket_full := false
var cycle_count := 0
var last_cycle := -1
var phase := 0.0
var conversation: PreparationConversation
const WELL_PERIOD := 7.0
var well_rect := Rect2()
var bucket_rest_point := Vector2.INF

func configure_well(rect: Rect2) -> void:
	well_rect = rect
	anchor = pulley_point()
	bucket_rest_point = bucket_point()

func pulley_point() -> Vector2:
	return well_rect.position + Vector2(131.0,116.0)/256.0*well_rect.size

func rim_point() -> Vector2:
	return well_rect.position + Vector2(131.0,170.0)/256.0*well_rect.size

func well_frame() -> int:
	if phase < 0.12:
		return 0
	if phase < 0.34:
		return 2-mini(2,int(fposmod((phase-0.12)*20.0,3.0)))
	if phase < 0.48:
		return 0
	if phase < 0.77:
		return mini(2,int(fposmod((phase-0.48)*21.0,3.0)))
	return 2 if phase < 0.92 else 0

func well_hand_points(point: Vector2) -> PackedVector2Array:
	return CivilianPose.well_hand_points(point,well_frame())

func bucket_visible() -> bool:
	return bucket_point().y < rim_point().y

func bucket_rope_end() -> Vector2:
	var p := bucket_point()
	return Vector2(p.x,minf(p.y,rim_point().y))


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
	var period := WELL_PERIOD if kind == Kind.WELL else 5.0
	phase = fposmod(clock-started_at,period)/period
	var cycle := floori((clock-started_at)/period)
	# Markets are conversation / inspection only. No simulated free-flying goods.
	if kind == Kind.WELL:
		# The bucket fills while below the rim; never changes from full to
		# empty in midair between cycles.
		if phase >= 0.48 and last_cycle != cycle:
			bucket_full = true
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
		# The worker lets go of the rope, not the suspended bucket. Leave it
		# at its current height and attached to the well.
		bucket_rest_point = bucket_point()
	if kind == Kind.TRADE and positions.size() >= 2:
		var unit := participants[1]
		var grip := SpriteSocket.world(positions[1],Vector2(76,110),CivilianPose.CELL,CivilianPose.BODY,unit.attack_direction)
		basket_dropped_at = Vector2(grip.x,positions[1].y+10.0)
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
		return -1 # Dedicated well-worker atlas is rendered separately.
	if kind == Kind.TRADE:
		return 0
	return -1

func bucket_point() -> Vector2:
	if not active:
		return bucket_rest_point
	# Fixed vertical path below the actual pulley. The attachment is the
	# center of the bucket handle, not the bucket's center.
	var depth := 0.0
	if phase >= 0.12 and phase < 0.34:
		depth = smoothstep(0.12,0.34,phase)
	elif phase >= 0.34 and phase < 0.48:
		depth = 1.0
	elif phase >= 0.48 and phase < 0.77:
		depth = 1.0-smoothstep(0.48,0.77,phase)
	var top := pulley_point() + Vector2(0,5.0)
	var bottom := rim_point() + Vector2(0,4.0)
	return top.lerp(bottom,depth)

func gesture_frame() -> int:
	# Natural idle facing the partner or the counter; no pretend handling.
	return 0
