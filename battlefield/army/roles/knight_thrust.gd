extends RefCounted
## Direction is locked before launch; the swept movement segment is the attack.
const MIN_RANGE := 120.0
const MAX_RANGE := 300.0
const WINDUP := 0.60
const LOCK_TIME := 0.15
const SPEED := 1200.0
const REACH := 360.0
const HALF_WIDTH := 35.0
const POWER := 10.0
const RECOVERY := 0.35
const COOLDOWN := 4.0
const TARGET_REVIEW := 0.12
const SKIN := 0.5

var ready_at := 0.0
var review_at := -INF
var target: CombatTarget
var origin := Vector2.ZERO
var axis := Vector2.RIGHT
var endpoint := Vector2.ZERO
var resolves := 0.0
var remaining := 0.0
var launched := false
var locked := false
var active := false
var hit_ids: Dictionary[int,bool] = {}
var recovery_until := -INF

static func stop_point(battle: BattalionBattle, unit: BattalionBattle.Soldier, from: Vector2, direction: Vector2, reach: float) -> Vector2:
	var distance := reach
	var area := battle.field.grow(-maxf(24.0,unit.movement_clearance))
	if direction.x > 0.00001:
		distance = minf(distance,(area.end.x-from.x)/direction.x)
	elif direction.x < -0.00001:
		distance = minf(distance,(area.position.x-from.x)/direction.x)
	if direction.y > 0.00001:
		distance = minf(distance,(area.end.y-from.y)/direction.y)
	elif direction.y < -0.00001:
		distance = minf(distance,(area.position.y-from.y)/direction.y)
	var destination := from+direction*maxf(0.0,distance)
	if battle.cover == null or battle.cover.clear_travel(from,destination,unit.movement_clearance):
		return destination
	# The predicate checks the entire prefix, so this also catches thin walls.
	var low := 0.0
	var high := maxf(0.0,distance)
	for i in 12:
		var mid := (low+high)*0.5
		if battle.cover.clear_travel(from,from+direction*mid,unit.movement_clearance):
			low = mid
		else:
			high = mid
	return from+direction*maxf(0.0,low-SKIN)

func begin(battle: BattalionBattle, unit: BattalionBattle.Soldier, victim: CombatTarget) -> void:
	active = true
	launched = false
	locked = false
	target = victim
	origin = unit.position
	axis = origin.direction_to(victim.position)
	resolves = battle.clock+WINDUP
	remaining = REACH
	hit_ids.clear()
	endpoint = stop_point(battle,unit,origin,axis,REACH)
	recovery_until = -INF

func cancel(clock: float) -> void:
	if launched and active:
		recovery_until = maxf(recovery_until,clock+RECOVERY)
	active = false
	launched = false
	locked = false
	remaining = 0.0
	target = null

func advance(battle: BattalionBattle, squad: BattalionBattle.Squad, delta: float, boss: FieldBoss) -> bool:
	var unit := squad.soldiers[0]
	var clock := battle.clock
	unit.velocity = Vector2.ZERO
	if not active:
		return false
	if not launched:
		if not locked:
			if target == null or not target.can_be_targeted_by(unit.team) or (target is FieldBoss and target != boss):
				cancel(clock)
				return false
			var direction := unit.position.direction_to(target.position)
			if direction != Vector2.ZERO:
				axis = direction
			endpoint = stop_point(battle,unit,unit.position,axis,REACH)
			locked = clock>=resolves-LOCK_TIME
		squad.facing = axis
		squad.side = axis.orthogonal()
		if clock<resolves:
			return true
		# A vanished target cancels even in the locked part of the windup.
		if target == null or not target.can_be_targeted_by(unit.team) or (target is FieldBoss and target != boss):
			cancel(clock)
			return false
		launched = true
		ready_at = clock+COOLDOWN
		remaining = minf(REACH,unit.position.distance_to(endpoint))
	# Integrate only the part of this tick after release.
	var step_time := minf(maxf(delta,0.0),maxf(0.0,clock-resolves))
	var from := unit.position
	var step := minf(remaining,SPEED*step_time)
	if remaining<=0.001:
		cancel(clock)
		return false
	if step<=0.0:
		return true
	var to := stop_point(battle,unit,from,axis,step)
	var guard_fraction := 1.0
	var contacts: Array[Dictionary] = []
	# Candidates come from the existing unit grid; special targets are included separately.
	for victim in battle.knight_segment_targets(unit.team,from,to,HALF_WIDTH,boss):
		if not victim.can_be_targeted_by(unit.team):
			continue
		var key := victim.get_instance_id()
		if hit_ids.has(key):
			continue
		var center := victim.position
		var touch := BulletSimulation.body_contact(from,to,center,HALF_WIDTH+victim.hit_radius)
		if touch==INF:
			continue
		var point := from.lerp(to,touch)
		if battle.cover != null and battle.cover.firing_obstacle(point,center)>=0:
			continue
		var guarding := BattleMelee.is_guarding(battle,victim,axis)
		contacts.append({"victim":victim,"touch":touch,"guarded":guarding})
		if guarding:
			guard_fraction = minf(guard_fraction,touch)
	# Do not hit anything behind the first frontal shield, regardless of grid iteration order.
	var stopped_by_guard := false
	for contact in contacts:
		if float(contact.touch)>guard_fraction+0.000001:
			continue
		var victim: CombatTarget = contact.victim
		if not victim.can_be_targeted_by(unit.team):
			continue
		hit_ids[victim.get_instance_id()] = true
		BattleMelee.apply_contact(battle,unit,victim,POWER,from.lerp(to,float(contact.touch)),axis,bool(contact.guarded))
		stopped_by_guard = stopped_by_guard or bool(contact.guarded)
	var destination := from.lerp(to,guard_fraction)
	if stopped_by_guard:
		destination = from+axis*maxf(0.0,from.distance_to(destination)-SKIN)
	unit.position = destination
	unit.velocity = (destination-from)/maxf(delta,0.000001)
	squad.center = destination
	squad.facing = axis
	squad.side = axis.orthogonal()
	remaining -= from.distance_to(destination)
	if stopped_by_guard or from.distance_to(to)<step-0.01 or remaining<=0.001:
		cancel(clock)
		unit.velocity = Vector2.ZERO
		return false
	return true
