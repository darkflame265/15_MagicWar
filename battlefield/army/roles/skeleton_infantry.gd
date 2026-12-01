class_name SkeletonInfantry
extends RefCounted

const MAX_HP := 80.0
const FALL_TIME := 0.44
const RISE_TIME := 0.40
const SPEED := 150.0
const POWER := 10.0
const HAND_REACH := 8.0
const ATTACK_INTERVAL := 1.25
const WINDUP := 0.23
const FOLLOW_THROUGH := 0.18
const PLAN_INTERVAL := 0.20
const CONTACT_DOT := 0.72

var facing := Vector2.RIGHT
var rise_until := -INF
var swing_at := -INF
var ready_at := 0.0
var strike_until := -INF
var _target: WeakRef
var _next_plan := 0.0
var _goal := Vector2.INF
var _travel := FormationCover.Travel.new()

static func emit_close_pressure(safety: RearSafety, clock: float, unit: BattalionBattle.Soldier) -> void:
	if not unit.can_be_targeted_by(1 - unit.team) or clock < maxf(unit.stun_until, unit.blink_until):
		return
	var projected := unit.position + unit.velocity * RearSafety.LOOKAHEAD
	safety.add_pressure(unit, unit.position, projected, unit.hit_radius + HAND_REACH + 46.0)
	if unit.skeleton.swing_at != -INF:
		var contact_reach := unit.hit_radius + HAND_REACH + BattalionBattle.INFANTRY_HIT_RADIUS
		safety.add_pressure(unit, unit.position, unit.position + unit.skeleton.facing * HAND_REACH, contact_reach, true)

func advance(battle: BattalionBattle, unit: BattalionBattle.Soldier, delta: float) -> void:
	if unit.hp <= 0.0 or not unit.active:
		return
	unit.previous = unit.position
	var clock := battle.clock
	if clock < maxf(unit.stun_until, unit.blink_until):
		swing_at = -INF
		strike_until = -INF
		unit.velocity = Vector2.ZERO
		return

	var target := _target.get_ref() as CombatTarget if _target != null else null
	if swing_at != -INF:
		_stop(unit)
		if clock < swing_at:
			return
		if target != null and target.can_be_targeted_by(unit.team):
			var axis := unit.position.direction_to(target.position)
			if axis == Vector2.ZERO:
				axis = facing
			if facing.dot(axis) >= CONTACT_DOT and _can_touch(battle, unit, target):
				var point := target.position - axis * target.hit_radius
				var blocked := BattleMelee.is_guarding(battle, target, axis)
				BattleMelee.apply_contact(battle, unit, target, POWER, point, axis, blocked)
		swing_at = -INF
		strike_until = clock + FOLLOW_THROUGH
		return
	if clock < strike_until:
		return

	if clock >= _next_plan or target == null or not target.can_be_targeted_by(unit.team):
		target = _choose_target(battle, unit)
		_target = weakref(target) if target != null else null
		_goal = _approach(battle, unit, target) if target != null else Vector2.INF
		_next_plan = clock + PLAN_INTERVAL
	if target == null:
		_stop(unit)
		return
	if _can_touch(battle, unit, target):
		_stop(unit)
		var aim := unit.position.direction_to(target.position)
		if aim != Vector2.ZERO:
			facing = aim
		if clock >= ready_at:
			swing_at = clock + WINDUP
			ready_at = clock + ATTACK_INTERVAL
		return

	var waypoint := battle.cover.walk_target(unit.position, _goal, _travel.avoid_point(clock))
	if _travel.advance(unit.position, waypoint, clock, 11.0):
		_next_plan = clock
	var separation := Vector2.ZERO
	for ally in battle.squads[unit.squad_index].soldiers:
		if ally == unit or ally.hp <= 0.0:
			continue
		var gap := unit.position.distance_to(ally.position)
		if gap > 0.0 and gap < 34.0:
			separation += ally.position.direction_to(unit.position) * ((34.0 - gap) * 5.0)
	battle._steer_soldier(unit, waypoint, SPEED, delta, separation.limit_length(62.0))
	if unit.velocity.length_squared() > 30.0 ** 2:
		facing = unit.velocity.normalized()

func _choose_target(battle: BattalionBattle, unit: BattalionBattle.Soldier) -> CombatTarget:
	var best: CombatTarget
	var distance := INF
	for target in battle.living_targets(1 - unit.team):
		var gap := unit.position.distance_to(target.position) - target.hit_radius
		if gap < distance:
			distance = gap
			best = target
	return best

func _approach(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget) -> Vector2:
	var radius := unit.hit_radius + target.hit_radius + HAND_REACH * 0.5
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
	return best if best_score < INF else battle._within_field(target.position + outward * radius)

func _can_touch(battle: BattalionBattle, attacker: CombatTarget, target: CombatTarget) -> bool:
	var reach := attacker.hit_radius + target.hit_radius + HAND_REACH
	return attacker.position.distance_squared_to(target.position) <= reach * reach and not battle.cover.screened(attacker.position, target.position, target.team)

func _stop(unit: BattalionBattle.Soldier) -> void:
	unit.velocity = Vector2.ZERO
	_goal = unit.position
