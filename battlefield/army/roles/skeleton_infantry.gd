class_name SkeletonInfantry
extends RefCounted

const MAX_HP := 1.0
const FALL_TIME := 0.44
const RISE_TIME := 0.40
const SPEED := 150.0
const POWER := 2.0
const HAND_REACH := 8.0
const ATTACK_INTERVAL := 1.25
const WINDUP := 0.23
const FOLLOW_THROUGH := 0.18
const PLAN_INTERVAL := 0.20
const PLAN_PHASES := 8
const APPROACH_SPACING := 31.0
const APPROACH_REUSE_RADIUS := 12.0
const CONTACT_DOT := 0.72
const LUNGE_TIME := 0.16
const MIN_FLEE_SPEED := 55.0
const INTERCEPT_LOOKAHEAD := 0.45
const INTERCEPT_SIDE_GAP := 45.0
const INTERCEPT_COHORT_REACH := 210.0
const INTERCEPT_DETOUR_LIMIT := 85.0
const SCREEN_REACH := 150.0

# Index reserved approach points separately from the units' bodies.
class ApproachGrid:
	var exact_skips := false
	var group_posts := false
	var group_builds := 0
	var group_hits := 0
	var _post_clock := -INF
	var _posts: Dictionary = {}
	var _clock := -INF
	var _indexed := {}
	var _slots := {}
	var _buckets := {}

	func prepare(battle: BattalionBattle, squad: int) -> void:
		if _clock != battle.clock:
			_clock = battle.clock
			_indexed.clear()
			_slots.clear()
			_buckets.clear()
		if _indexed.has(squad):
			return
		_indexed[squad] = true
		for ally in battle.squads[squad].soldiers:
			if ally.hp > 0.0 and ally.active and not ally.deployment_pending and ally.skeleton != null:
				reserve(_clock, ally, ally.skeleton._goal if ally.skeleton._goal.is_finite() else ally.position)

	func reserve(clock: float, unit: BattalionBattle.Soldier, point: Vector2) -> void:
		if clock != _clock or not _indexed.has(unit.squad_index):
			return
		var key := _cell(unit.squad_index, point)
		if _slots.has(unit):
			var previous: Vector3i = _slots[unit]
			if previous == key:
				if exact_skips and _buckets[key][unit] == point:
					return
				_buckets[key][unit] = point
				return
			_buckets[previous].erase(unit)
		_slots[unit] = key
		if not _buckets.has(key):
			_buckets[key] = {}
		_buckets[key][unit] = point

	# Trial: same target/radius shares a world-aligned ring. Target position is
	# part of the key so live movement never leaves stale points in a later query.
	# Occupancy and obstruction are still checked by each attacker.
	func ring(clock: float, target: CombatTarget, radius: float) -> PackedVector2Array:
		if _post_clock != clock:
			_post_clock = clock
			_posts.clear()
		var key := Vector4(target.position.x,target.position.y,radius,0.0)
		if _posts.has(key):
			group_hits += 1
			return _posts[key]
		var points := PackedVector2Array()
		for step in 8:
			points.append(target.position+Vector2.from_angle(step*TAU/8.0)*radius)
		_posts[key] = points
		group_builds += 1
		return points

	func reserved_points(unit: BattalionBattle.Soldier, allies: Array) -> PackedVector2Array:
		var result := PackedVector2Array()
		for ally: BattalionBattle.Soldier in allies:
			if ally == unit or ally.hp <= 0.0 or not ally.active or ally.deployment_pending or not _slots.has(ally):
				continue
			result.append(_buckets[_slots[ally]][ally])
		return result

	func penalty(unit: BattalionBattle.Soldier, point: Vector2) -> float:
		var low := _cell(unit.squad_index, point - Vector2.ONE * APPROACH_SPACING)
		var high := _cell(unit.squad_index, point + Vector2.ONE * APPROACH_SPACING)
		var cost := 0.0
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var cell := Vector3i(x, y, unit.squad_index)
				if not _buckets.has(cell):
					continue
				var neighbors: Dictionary = _buckets[cell]
				for ally: BattalionBattle.Soldier in neighbors:
					if ally == unit or ally.hp <= 0.0 or not ally.active or ally.deployment_pending:
						continue
					var gap := point.distance_squared_to(neighbors[ally])
					if gap < APPROACH_SPACING ** 2:
						cost += (APPROACH_SPACING - sqrt(gap)) * 3.0
		return cost

	static func _cell(squad: int, point: Vector2) -> Vector3i:
		var axis := point / (APPROACH_SPACING * 2.0)
		return Vector3i(floori(axis.x), floori(axis.y), squad)

var speed := SPEED
var hand_reach := HAND_REACH
var windup_time := WINDUP
var recovery_time := FOLLOW_THROUGH
var attack_interval := ATTACK_INTERVAL
var contact_dot := CONTACT_DOT
var lunge_time := LUNGE_TIME
var spacing := 34.0

var facing := Vector2.RIGHT
var swing_at := -INF
var ready_at := 0.0
var strike_until := -INF
var _target: WeakRef
var _next_plan := 0.0
var _goal := Vector2.INF
var _planned_target_position := Vector2.INF
var _route := PackedVector2Array()
var _travel := FormationCover.Travel.new()
var _lunging := false
# The native runtime may keep the numeric brain between ticks. Every
# legacy mutation invalidates its revision; native commits mirror without
# marking dirty. External pose/reset paths also mark dirty explicitly.
var native_revision := 0
var native_pose_clock := -INF
var native_pose_revision := -1

func mark_native_dirty() -> void:
	native_revision += 1
# Retained render packet; gameplay never reads these fields.
var render_packet: Array = []
var render_clock := -INF
var warrior_walk_clock := -INF
var warrior_walk_distance := 0.0
var render_facing := Vector2.ZERO
var render_moving := false
var render_swing := -INF
var render_strike := -INF
var render_formation := -1

func reset_for_resurrection(clock: float) -> void:
	warrior_walk_clock = -INF
	warrior_walk_distance = 0.0
	mark_native_dirty()
	swing_at = -INF
	ready_at = clock
	strike_until = -INF
	_target = null
	_next_plan = clock
	_goal = Vector2.INF
	_planned_target_position = Vector2.INF
	_route.clear()
	_travel = FormationCover.Travel.new()
	_lunging = false

static func emit_close_pressure(safety: RearSafety, clock: float, unit: BattalionBattle.Soldier) -> void:
	if not unit.can_be_targeted_by(1 - unit.team) or clock < maxf(unit.stun_until, unit.blink_until):
		return
	var projected := unit.position + unit.velocity * RearSafety.LOOKAHEAD
	safety.add_pressure(unit, unit.position, projected, unit.hit_radius + unit.skeleton.hand_reach + 46.0)
	if unit.skeleton.swing_at != -INF:
		var contact_reach := unit.hit_radius + unit.skeleton.hand_reach + BattalionBattle.INFANTRY_HIT_RADIUS
		safety.add_pressure(unit, unit.position, unit.position + unit.skeleton.facing * unit.skeleton.hand_reach, contact_reach, true)

func needs_target_plan(clock: float, unit: BattalionBattle.Soldier) -> bool:
	if clock < maxf(unit.stun_until,unit.blink_until) or swing_at != -INF or clock < strike_until:
		return false
	var target := _target.get_ref() as CombatTarget if _target != null else null
	return clock >= _next_plan or target == null or not target.can_be_targeted_by(unit.team)

func advance(battle: BattalionBattle, unit: BattalionBattle.Soldier, delta: float) -> void:
	mark_native_dirty()
	if unit.hp <= 0.0 or not unit.active:
		return
	unit.previous = unit.position
	var clock := battle.clock
	if clock < maxf(unit.stun_until, unit.blink_until):
		interrupt_attack()
		unit.velocity = Vector2.ZERO
		return

	if battle.boss_army_combat and unit.team == 0 and battle.boss_target != null:
		var hazard_goal: Vector2 = battle.director.boss_escape(battle,unit) if battle.director.enabled else battle.boss_target.pattern_field.escape_goal(unit.position,unit.hit_radius,clock)
		if hazard_goal.is_finite():
			interrupt_attack()
			battle._steer_toward(unit,battle.navigation_target(unit,battle._within_field(hazard_goal)),speed,delta)
			return
	var target := _target.get_ref() as CombatTarget if _target != null else null
	if swing_at != -INF:
		if clock < swing_at:
			if _lunging and target != null and target.can_be_targeted_by(unit.team) and swing_at - clock > windup_time - lunge_time:
				var offset := target.position - unit.position
				if facing.dot(offset.normalized()) >= contact_dot and offset.length() > unit.hit_radius + target.hit_radius - 5.0:
					battle._steer_toward(unit, target.position, speed, delta)
					return
				_lunging = false
			_stop(battle, unit)
			return
		_stop(battle, unit)
		var impact_started: int = battle.performance.stamp() if _detailed(battle) else 0
		_resolve_swing(battle, unit, target)
		if impact_started != 0:
			battle.performance.record("detail_skeleton_impact", impact_started)
		swing_at = -INF
		_lunging = false
		strike_until = clock + recovery_time
		return
	if clock < strike_until:
		return

	if battle.director.enabled:
		target = battle.director.target_for(unit)
		_target = weakref(target) if target!=null else null
		_goal = battle.director.goal_for(battle,unit,target,_contact_reach(unit,target)) if target!=null else unit.position
	elif clock >= _next_plan or target == null or not target.can_be_targeted_by(unit.team):
		target = plan_target(battle,unit,target)
	advance_planned(battle,unit,target,delta)

# Kept as the authoritative map-aware planner; native state transitions can
# resume immediately after this exact original planning sequence.
func plan_target(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget) -> CombatTarget:
	if battle.performance == null or not battle.performance.campaign_detail:
		return _plan_target_impl(battle,unit,target)
	var started: int = battle.performance.stamp()
	var chosen := _plan_target_impl(battle,unit,target)
	battle.performance.record("campaign_skeleton_plan",started)
	return chosen

func _plan_target_impl(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget) -> CombatTarget:
	mark_native_dirty()
	var enemies := battle.melee_targets(1 - unit.team)
	var previous_target := target
	var target_started: int = battle.performance.stamp() if _detailed(battle) else 0
	var first_acquisition := _target == null and not _goal.is_finite()
	var phase_target: CombatTarget = battle.native_world.candidate(unit,true) if battle.native_world.enabled else null
	target = phase_target if phase_target != null else (battle.individual.squad_melee_target(unit) if battle.individual.use_squad_melee else null)
	if phase_target != null and battle.native_world.shadow:
		var reference := _choose_target(unit,enemies)
		battle.native_world.verify(phase_target,reference)
		target = reference
	if target == null and battle.individual.use_native_army:
		target = battle.individual.native_melee_target(unit,enemies)
	if target == null:
		if battle.individual.use_group_ai and unit.field_role==BattalionBattle.Role.SKELETON:
			var candidates: Array[CombatTarget] = battle.individual.group_candidates(battle,unit,enemies,true)
			battle.individual.group_melee_checks+=candidates.size()
			target = _choose_target(unit,candidates)
		else:
			target = _choose_target(unit, enemies)
	if target_started != 0:
		battle.performance.record("detail_skeleton_target_search",target_started)
	if target != previous_target:
		_target = weakref(target) if target != null else null
	var approach_started: int = battle.performance.stamp() if _detailed(battle) else 0
	_update_approach(battle, unit, target, previous_target, enemies, first_acquisition)
	if approach_started != 0:
		battle.performance.record("detail_skeleton_approach", approach_started)
	return target

func advance_planned(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget, delta: float) -> void:
	mark_native_dirty()
	var clock := battle.clock
	if battle.crowd_spacing and unit.steering_group == battle._tick % BattalionBattle.STEERING_GROUPS:
		var near := target!=null and unit.position.distance_squared_to(target.position)<=(_contact_reach(unit,target)+60.0)**2
		if not near or (floori(float(battle._tick)/BattalionBattle.STEERING_GROUPS)+unit.squad_index+unit.formation_index)%2==0:
			battle._update_steering(unit)
	if target == null:
		_stop(battle, unit)
		if battle.crowd_spacing and unit.push.length_squared()>1.0:
			battle._steer_toward(unit,unit.position,speed,delta,unit.push*2.0)
		return
	if _can_touch(battle, unit, target):
		var aim := unit.position.direction_to(target.position)
		var fleeing_speed := _fleeing_speed(target, aim)
		if fleeing_speed >= MIN_FLEE_SPEED:
			var closing_speed := clampf(unit.velocity.dot(aim), 0.0, speed)
			var projected_gap := unit.position.distance_to(target.position) + fleeing_speed * windup_time - closing_speed * lunge_time
			if clock < ready_at or projected_gap > _contact_reach(unit, target):
				battle._steer_toward(unit, target.position - aim * (unit.hit_radius + target.hit_radius - 6.0), speed, delta)
				return
			_lunging = true
		else:
			_stop(battle, unit)
			if battle.crowd_spacing and clock<ready_at and unit.push.length_squared()>64.0 and aim!=Vector2.ZERO:
				# Very small lateral corrections between swings only. Never
				# lose legal attack contact in order to improve spacing.
				var tangent := aim.orthogonal()
				var slide := tangent*unit.push.dot(tangent)*0.25
				var proposed := unit.position+slide*delta
				var reach := _contact_reach(unit,target)
				if proposed.distance_squared_to(target.position)<(reach-0.5)**2:
					battle._steer_toward(unit,unit.position,speed,delta,slide,false)
		if aim != Vector2.ZERO:
			facing = aim
		if clock >= ready_at:
			swing_at = clock + windup_time
			ready_at = clock + attack_interval
		return

	if battle.director.enabled:
		if not (battle.director.execution_enabled and battle.director.spacing_enabled) and unit.steering_group == battle._tick % BattalionBattle.STEERING_GROUPS:
			battle._update_steering(unit)
		var direct: Vector2 = battle.director.waypoint_for(battle,unit,_goal)
		var separation := (unit.push*2.5).limit_length(62.0)
		if battle.director.queue_move(battle,unit,direct,speed,separation):
			return
		battle._steer_toward(unit,direct,speed,delta,separation)
		if unit.velocity.length_squared()>900.0:
			facing=unit.velocity.normalized()
		return
	var route_started: int = battle.performance.stamp() if _detailed(battle) else 0
	var waypoint := _waypoint(battle, unit, clock)
	if route_started != 0:
		battle.performance.record("detail_skeleton_waypoint", route_started)
	if battle.cover.solid_footprints.is_empty() and _travel.advance(unit.position, waypoint, clock, 11.0):
		_next_plan = clock
	if battle.crowd_spacing:
		var contact := _contact_reach(unit,target)
		var gap_sq := unit.position.distance_squared_to(target.position)
		var weight := 1.0 if gap_sq>(contact+110.0)**2 else (0.7 if gap_sq>(contact+60.0)**2 else 0.3)
		var separation := (unit.push*2.5).limit_length(62.0)*weight
		if weight<1.0:
			# Keep progress along the navigation waypoint. Nearby allies
			# may bias a flank, but never cancel melee approach velocity.
			var forward := unit.position.direction_to(waypoint)
			separation -= forward*minf(0.0,separation.dot(forward))
		battle._steer_toward(unit,waypoint,speed,delta,separation,false)
		if unit.velocity.length_squared()>30.0**2:
			facing = unit.velocity.normalized()
		return
	if battle.queue_legion_approach(unit, waypoint, speed):
		return
	if battle.individual.use_squad_motion or (battle.use_campaign_native_motion and not battle.individual._motion_slots.is_empty()):
		var velocity := battle.individual.squad_motion_velocity(unit,waypoint,speed*unit.movement_factor(clock),delta,spacing)
		if velocity.is_finite():
			unit.velocity = velocity
			battle.move_unit_step(unit,delta)
			if unit.velocity.length_squared() > 30.0 ** 2:
				facing = unit.velocity.normalized()
			return
	var separation_started: int = battle.performance.stamp() if _detailed(battle) else 0
	var separation := battle.individual.native_melee_separation(unit,battle.squads[unit.squad_index].soldiers,spacing) if battle.individual.use_native_army else Vector2.INF
	if not separation.is_finite():
		separation = Vector2.ZERO
		if battle.skeleton_exact_skips:
			var origin := unit.position
			var spacing_sq := spacing*spacing
			for ally in battle.squads[unit.squad_index].soldiers:
				if ally == unit or ally.hp <= 0.0 or ally.deployment_pending:
					continue
				var offset := origin - ally.position
				var gap_sq := offset.length_squared()
				if gap_sq > 0.0 and gap_sq < spacing_sq:
					var gap := sqrt(gap_sq)
					separation += (offset / gap) * ((spacing - gap) * 5.0)
		else:
			for ally in battle.squads[unit.squad_index].soldiers:
				if ally == unit or ally.hp <= 0.0 or ally.deployment_pending:
					continue
				var offset := unit.position - ally.position
				var gap_sq := offset.length_squared()
				if gap_sq > 0.0 and gap_sq < spacing * spacing:
					var gap := sqrt(gap_sq)
					separation += (offset / gap) * ((spacing - gap) * 5.0)
	if separation_started != 0:
		battle.performance.record("detail_skeleton_separation",separation_started)
	battle._steer_toward(unit, waypoint, speed, delta, separation.limit_length(62.0))
	if unit.velocity.length_squared() > 30.0 ** 2:
		facing = unit.velocity.normalized()

func _detailed(battle: BattalionBattle) -> bool:
	return battle.performance != null and battle.performance.deep_ai

func interrupt_attack() -> void:
	mark_native_dirty()
	swing_at = -INF
	strike_until = -INF
	_lunging = false

func _update_approach(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget,
		previous_target: CombatTarget, enemies: Array[CombatTarget], first_acquisition: bool) -> void:
	_next_plan = battle.clock + PLAN_INTERVAL
	if target == null:
		_planned_target_position = Vector2.INF
		return
	# A stationary target already in legal reach needs no new travel post.
	# Keep the normal target-selection cadence and attack timing; only skip
	# expensive approach planning that the contact branch would discard.
	if (battle.crowd_spacing or (battle.individual.use_group_ai and unit.field_role==BattalionBattle.Role.SKELETON and target==previous_target)) and _fleeing_speed(target,unit.position.direction_to(target.position))<MIN_FLEE_SPEED and _can_touch(battle,unit,target):
		var phase_time := float((unit.formation_index+unit.squad_index)%PLAN_PHASES)*PLAN_INTERVAL/PLAN_PHASES
		_next_plan = (floorf((battle.clock-phase_time+0.00001)/PLAN_INTERVAL)+1.0)*PLAN_INTERVAL+phase_time
		_goal = unit.position
		_planned_target_position = target.position
		if unit.crowd_post.is_finite():
			if battle._crowd_posts.get(unit.crowd_post_key)==unit and unit.position.distance_squared_to(unit.crowd_post)<=24.0**2 and unit.crowd_post.distance_squared_to(target.position)<=_contact_reach(unit,target)**2:
				unit.crowd_post_until = battle.clock+BattalionBattle.CROWD_POST_LEASE
			else:
				battle._release_crowd_post(unit)
		battle.skeleton_approaches.reserve(battle.clock,unit,_goal)
		return
	var rear_target := target as BattalionBattle.Soldier
	var chasing_rear := rear_target != null and rear_target.field_role in [
		BattalionBattle.Role.RANGED, BattalionBattle.Role.MAGE, BattalionBattle.Role.CLERIC,
	]
	if unit.field_role != BattalionBattle.Role.SKELETON or chasing_rear:
		if battle.distribute_plans:
			var phase_time := float((unit.formation_index+unit.squad_index)%PLAN_PHASES)*PLAN_INTERVAL/PLAN_PHASES
			_next_plan = (floorf((battle.clock-phase_time+0.00001)/PLAN_INTERVAL)+1.0)*PLAN_INTERVAL+phase_time
		_goal = _approach(battle, unit, target, enemies)
		_planned_target_position = target.position
		battle.skeleton_approaches.reserve(battle.clock, unit, _goal)
		return
	var phase := (unit.formation_index + unit.squad_index) % PLAN_PHASES
	if first_acquisition and phase > 0 and unit.position.distance_squared_to(target.position) > 180.0 ** 2:
		var offset := target.position.direction_to(unit.position) * _contact_reach(unit, target)
		_goal = battle._within_field(target.position + offset)
		_next_plan = battle.clock + phase / 120.0
	else:
		var phase_time := float(phase) * PLAN_INTERVAL / PLAN_PHASES
		_next_plan = (floorf((battle.clock - phase_time + 0.00001) / PLAN_INTERVAL) + 1.0) * PLAN_INTERVAL + phase_time
		if target != previous_target or not _can_reuse_approach(battle, unit, target):
			_goal = _approach(battle, unit, target, enemies)
			_planned_target_position = target.position
	battle.skeleton_approaches.reserve(battle.clock, unit, _goal)

func _can_reuse_approach(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget) -> bool:
	if battle.crowd_spacing and unit.crowd_post.is_finite():
		if not unit.crowd_post.is_equal_approx(_goal) or battle._crowd_posts.get(unit.crowd_post_key)!=unit:
			return false
		unit.crowd_post_until = battle.clock+BattalionBattle.CROWD_POST_LEASE
	# An unreserved fallback is just as reusable as an original approach.
	return _planned_target_position.distance_squared_to(target.position) <= APPROACH_REUSE_RADIUS ** 2 \
		and _goal.distance_squared_to(target.position) <= _contact_reach(unit, target) ** 2 \
		and not _goal.is_equal_approx(unit.position) \
		and not _travel.avoids(_goal, battle.clock) and not unit.travel.avoids(_goal, battle.clock) \
		and unit.travel.route_state != FormationCover.RouteState.NO_ROUTE \
		and _fleeing_speed(target, unit.position.direction_to(target.position)) < MIN_FLEE_SPEED \
		and not battle.cover.screened(_goal, target.position, target.team)

func _waypoint(battle: BattalionBattle, unit: BattalionBattle.Soldier, clock: float) -> Vector2:
	# walk_target returns its goal unconditionally when there are no ruins.
	# Still call the authoritative navigation step, including bounds and route state.
	if battle.skeleton_exact_skips and battle.cover.ruins.is_empty():
		return battle.navigation_target(unit,_goal)
	if battle.cover.solid_footprints.is_empty() and not _travel.avoid_point(clock).is_finite():
		return battle.navigation_target(unit, battle.cover.walk_target(unit.position, _goal))
	return battle.navigation_target(unit, _goal)

static func strike_power(unit: BattalionBattle.Soldier) -> float:
	var sword := unit.field_role == BattalionBattle.Role.WARRIOR or not unit.undead
	return (BattalionBattle.WARRIOR_POWER if sword else POWER) + unit.army_rank * float(ArmyFormation.UPGRADE_STEP[ArmyFormation.WEAK])

func _resolve_swing(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget) -> void:
	_strike_in_reach(battle, unit, target, strike_power(unit))

func _strike_in_reach(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget, damage: float) -> void:
	if target == null or not target.can_be_targeted_by(unit.team):
		return
	var axis := unit.position.direction_to(target.position)
	if axis == Vector2.ZERO:
		axis = facing
	if facing.dot(axis) < contact_dot or not _can_touch(battle, unit, target):
		return
	var point := target.position - axis * target.hit_radius
	BattleMelee.apply_contact(battle, unit, target, damage, point, axis, BattleMelee.is_guarding(battle, target, axis))

func _choose_target(unit: BattalionBattle.Soldier, enemies: Array[CombatTarget]) -> CombatTarget:
	var best: CombatTarget
	var distance := INF
	for target in enemies:
		var gap := unit.position.distance_to(target.position) - target.hit_radius
		if gap < distance:
			distance = gap
			best = target
	return best

func _approach(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget, enemies: Array[CombatTarget]) -> Vector2:
	var radius := unit.hit_radius + target.hit_radius + hand_reach * 0.5
	var outward := target.position.direction_to(unit.position)
	if outward == Vector2.ZERO:
		outward = -facing
	if battle.crowd_spacing and _fleeing_speed(target,-outward)<MIN_FLEE_SPEED:
		var reserved := battle.reserve_melee_post(unit,target,outward,radius)
		if reserved.is_finite():
			return reserved
	var candidate_started: int = battle.performance.stamp() if _detailed(battle) else 0
	var best := unit.position
	var best_score := INF
	var occupancy := battle.skeleton_approaches
	var prepared := false
	var scores := PackedFloat64Array()
	var candidates := PackedVector2Array()
	var shared_ring := occupancy.group_posts and unit.field_role==BattalionBattle.Role.SKELETON and target is BattalionBattle.Soldier and not battle.individual.use_native_approach
	var first_slot := 0
	if shared_ring:
		candidates = occupancy.ring(battle.clock,target,radius)
		first_slot = posmod(roundi(outward.angle()*8.0/TAU),8)
	if battle.individual.use_native_approach:
		for step in 8:
			candidates.append(target.position+outward.rotated(step*TAU/8.0)*radius)
		occupancy.prepare(battle,unit.squad_index)
		prepared = true
		scores = battle.individual.approach_scores(unit.position,candidates,occupancy.reserved_points(unit,battle.squads[unit.squad_index].soldiers),APPROACH_SPACING)
	var interior := false
	if battle.skeleton_exact_skips:
		# Strict margin avoids numerical edge/tie changes.
		interior = battle.field.grow(-(24.0+radius+0.01)).has_point(target.position)
	for step in 8:
		var candidate := candidates[(first_slot+step)%8] if shared_ring else (candidates[step] if candidates.size() == 8 else target.position + outward.rotated(step * TAU / 8.0) * radius)
		var score := unit.position.distance_to(candidate)
		if score >= best_score or (not interior and not battle._within_field(candidate).is_equal_approx(candidate)):
			continue
		if battle.individual.use_native_approach and battle.cover.screened(candidate, target.position, target.team):
			continue
		if not prepared:
			occupancy.prepare(battle, unit.squad_index)
			prepared = true
		if scores.size() == 8:
			if absf(scores[step]-best_score) > 0.0001:
				score = scores[step]
			else:
				# Resolve numerical near-ties with the original traversal order.
				best_score = unit.position.distance_to(best)+occupancy.penalty(unit,best)
				score += occupancy.penalty(unit,candidate)
		else:
			score += occupancy.penalty(unit, candidate)
		# Reservations only add cost. Skip the wall sweep for any candidate
		# that cannot improve the current approach.
		if score < best_score and (battle.individual.use_native_approach or not battle.cover.screened(candidate, target.position, target.team)):
			best_score = score
			best = candidate
	var direct := best if best_score < INF else battle._within_field(target.position + outward * radius)
	if candidate_started != 0:
		battle.performance.record("detail_skeleton_approach_candidates",candidate_started)
	var intercept_started: int = battle.performance.stamp() if _detailed(battle) else 0
	var cutoff := _intercept(battle, unit, target as BattalionBattle.Soldier, direct, enemies)
	if intercept_started != 0:
		battle.performance.record("detail_skeleton_intercept",intercept_started)
	return cutoff if cutoff.is_finite() else direct

func _intercept(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: BattalionBattle.Soldier,
		direct: Vector2, enemies: Array[CombatTarget]) -> Vector2:
	if target == null or target.field_role not in [BattalionBattle.Role.RANGED, BattalionBattle.Role.MAGE, BattalionBattle.Role.CLERIC] \
		or target.velocity.length_squared() < MIN_FLEE_SPEED ** 2:
		return Vector2.INF
	var heading := target.velocity.normalized()
	var rank := 0
	var gap := unit.position.distance_squared_to(target.position)
	var squad := battle.squads[unit.squad_index]
	for ally in squad.soldiers:
		if ally == unit or not ally.active or ally.hp <= 0.0 or ally.skeleton == null or ally.skeleton._target == null \
			or ally.skeleton._target.get_ref() != target or ally.position.distance_squared_to(unit.position) > INTERCEPT_COHORT_REACH ** 2:
			continue
		var ally_gap := ally.position.distance_squared_to(target.position)
		if (ally_gap < gap or (is_equal_approx(ally_gap, gap) and ally.formation_index < unit.formation_index)) \
			and _fleeing_speed(target, ally.position.direction_to(target.position)) >= MIN_FLEE_SPEED:
			rank += 1
	if rank == 0:
		return Vector2.INF
	for guard in enemies:
		if guard is BattalionBattle.Soldier and guard.field_role in [BattalionBattle.Role.SHIELD, BattalionBattle.Role.KNIGHT] \
			and guard.position.distance_squared_to(target.position) <= SCREEN_REACH ** 2 \
			and (guard.position - target.position).dot(heading) <= 0.0:
			return Vector2.INF
	var side := heading.orthogonal()
	var ahead := target.position + target.velocity * INTERCEPT_LOOKAHEAD
	var preferred_side := -1.0 if rank % 2 == 0 else 1.0
	var best := Vector2.INF
	var best_score := INF
	for direction: float in [preferred_side, -preferred_side]:
		var candidate := ahead + side * direction * INTERCEPT_SIDE_GAP
		if not battle._within_field(candidate).is_equal_approx(candidate) or _travel.avoids(candidate, battle.clock) \
			or not battle.cover.walk_target(unit.position, candidate).is_equal_approx(candidate):
			continue
		var distance := unit.position.distance_to(candidate)
		if distance > unit.position.distance_to(direct) + INTERCEPT_DETOUR_LIMIT:
			continue
		var score := distance - (20.0 if direction == preferred_side else 0.0)
		if score < best_score:
			best = candidate
			best_score = score
	return best

func _fleeing_speed(target: CombatTarget, direction: Vector2) -> float:
	var soldier := target as BattalionBattle.Soldier
	return soldier.velocity.dot(direction) if soldier != null else 0.0

func _contact_reach(attacker: CombatTarget, target: CombatTarget) -> float:
	return attacker.hit_radius + target.hit_radius + hand_reach

func _can_touch(battle: BattalionBattle, attacker: CombatTarget, target: CombatTarget) -> bool:
	var ai_profile = battle.performance
	var ai_started: int = ai_profile.ai_stamp() if ai_profile != null and ai_profile.deep_ai else 0
	var reach := _contact_reach(attacker, target)
	var ai_result: bool = attacker.position.distance_squared_to(target.position) <= reach * reach and not battle.cover.screened(attacker.position, target.position, target.team)
	if ai_started != 0:
		ai_profile.ai_record("attack_melee_contact",ai_started)
	return ai_result

func _stop(battle: BattalionBattle, unit: BattalionBattle.Soldier) -> void:
	var started: int = battle.performance.stamp() if _detailed(battle) else 0
	unit.velocity = Vector2.ZERO
	_goal = unit.position
	_planned_target_position = Vector2.INF
	battle.skeleton_approaches.reserve(battle.clock, unit, _goal)
	if started != 0:
		battle.performance.record("detail_skeleton_stop_reserve",started)
