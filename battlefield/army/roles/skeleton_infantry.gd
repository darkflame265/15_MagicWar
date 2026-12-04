class_name SkeletonInfantry
extends RefCounted

const MAX_HP := 1.2
const FALL_TIME := 0.44
const RISE_TIME := 0.40
const SPEED := 150.0
const POWER := 2.0
const HAND_REACH := 8.0
const ATTACK_INTERVAL := 1.25
const WINDUP := 0.23
const FOLLOW_THROUGH := 0.18
const PLAN_INTERVAL := 0.20
const CONTACT_DOT := 0.72
const LUNGE_TIME := 0.16
const MIN_FLEE_SPEED := 55.0
const INTERCEPT_LOOKAHEAD := 0.45
const INTERCEPT_SIDE_GAP := 45.0
const INTERCEPT_COHORT_REACH := 210.0
const INTERCEPT_DETOUR_LIMIT := 85.0
const SCREEN_REACH := 150.0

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
var _route := PackedVector2Array()
var _travel := FormationCover.Travel.new()
var _lunging := false

static func emit_close_pressure(safety: RearSafety, clock: float, unit: BattalionBattle.Soldier) -> void:
	if not unit.can_be_targeted_by(1 - unit.team) or clock < maxf(unit.stun_until, unit.blink_until):
		return
	var projected := unit.position + unit.velocity * RearSafety.LOOKAHEAD
	safety.add_pressure(unit, unit.position, projected, unit.hit_radius + unit.skeleton.hand_reach + 46.0)
	if unit.skeleton.swing_at != -INF:
		var contact_reach := unit.hit_radius + unit.skeleton.hand_reach + BattalionBattle.INFANTRY_HIT_RADIUS
		safety.add_pressure(unit, unit.position, unit.position + unit.skeleton.facing * unit.skeleton.hand_reach, contact_reach, true)

func advance(battle: BattalionBattle, unit: BattalionBattle.Soldier, delta: float) -> void:
	if unit.hp <= 0.0 or not unit.active:
		return
	unit.previous = unit.position
	var clock := battle.clock
	if clock < maxf(unit.stun_until, unit.blink_until):
		interrupt_attack()
		unit.velocity = Vector2.ZERO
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
			_stop(unit)
			return
		_stop(unit)
		_resolve_swing(battle, unit, target)
		swing_at = -INF
		_lunging = false
		strike_until = clock + recovery_time
		return
	if clock < strike_until:
		return

	if clock >= _next_plan or target == null or not target.can_be_targeted_by(unit.team):
		var enemies := battle.living_targets(1 - unit.team)
		target = _choose_target(unit, enemies)
		_target = weakref(target) if target != null else null
		_goal = _approach(battle, unit, target, enemies) if target != null else Vector2.INF
		_next_plan = clock + PLAN_INTERVAL
	if target == null:
		_stop(unit)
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
			_stop(unit)
		if aim != Vector2.ZERO:
			facing = aim
		if clock >= ready_at:
			swing_at = clock + windup_time
			ready_at = clock + attack_interval
		return

	var waypoint := _waypoint(battle, unit, clock)
	if battle.cover.solid_footprints.is_empty() and _travel.advance(unit.position, waypoint, clock, 11.0):
		_next_plan = clock
	var separation := Vector2.ZERO
	for ally in battle.squads[unit.squad_index].soldiers:
		if ally == unit or ally.hp <= 0.0 or ally.deployment_pending:
			continue
		var gap := unit.position.distance_to(ally.position)
		if gap > 0.0 and gap < spacing:
			separation += ally.position.direction_to(unit.position) * ((spacing - gap) * 5.0)
	battle._steer_toward(unit, waypoint, speed, delta, separation.limit_length(62.0))
	if unit.velocity.length_squared() > 30.0 ** 2:
		facing = unit.velocity.normalized()

func interrupt_attack() -> void:
	swing_at = -INF
	strike_until = -INF
	_lunging = false

func _waypoint(battle: BattalionBattle, unit: BattalionBattle.Soldier, clock: float) -> Vector2:
	if battle.cover.solid_footprints.is_empty() and not _travel.avoid_point(clock).is_finite():
		return battle.navigation_target(unit, battle.cover.walk_target(unit.position, _goal))
	return battle.navigation_target(unit, _goal)

func _resolve_swing(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget) -> void:
	_strike_in_reach(battle, unit, target, POWER + unit.army_rank * float(ArmyFormation.UPGRADE_STEP[ArmyFormation.WEAK]))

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
	var best := unit.position
	var best_score := INF
	for step in 8:
		var candidate := target.position + outward.rotated(step * TAU / 8.0) * radius
		if not battle._within_field(candidate).is_equal_approx(candidate) or battle.cover.screened(candidate, target.position, target.team):
			continue
		var score := unit.position.distance_to(candidate)
		for ally in battle.squads[unit.squad_index].soldiers:
			if ally != unit and ally.hp > 0.0:
				var occupied := ally.skeleton._goal if ally.skeleton._goal.is_finite() else ally.position
				score += maxf(0.0, 31.0 - candidate.distance_to(occupied)) * 3.0
		if score < best_score:
			best_score = score
			best = candidate
	var direct := best if best_score < INF else battle._within_field(target.position + outward * radius)
	var cutoff := _intercept(battle, unit, target as BattalionBattle.Soldier, direct, enemies)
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
	var reach := _contact_reach(attacker, target)
	return attacker.position.distance_squared_to(target.position) <= reach * reach and not battle.cover.screened(attacker.position, target.position, target.team)

func _stop(unit: BattalionBattle.Soldier) -> void:
	unit.velocity = Vector2.ZERO
	_goal = unit.position
