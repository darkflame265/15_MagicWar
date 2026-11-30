class_name IndividualCombat
extends RefCounted

const PLAN_INTERVAL := 0.22
const NEIGHBOR_REACH := 135.0
const FORMATION_SPACING := 49.0
const CHASE_SPEED := 238.0
const TACTICAL_RETREAT_REACH := 90.0

var active := false
var _targets: Array[Array] = [[], []]
var _fallback_player := CombatTarget.new()
var _frontline := PackedInt32Array([0, 0])

func prepare(battle: BattalionBattle, player: Vector2, player_hp: float) -> void:
	active = true
	for targets in _targets:
		targets.clear()
	_frontline.fill(0)
	for order in battle.squads:
		for unit in order.soldiers:
			if unit.can_be_targeted_by(1 - unit.team):
				_targets[unit.team].append(unit)
				if unit.field_role == BattalionBattle.Role.SHIELD and not unit.pursuit_assigned:
					_frontline[unit.team] += 1
	_fallback_player.position = player
	_fallback_player.hp = player_hp
	if player_hp > 0.0:
		_targets[0].append(battle.player_target if battle.player_target != null else _fallback_player)
	if battle.boss_target != null and battle.boss_target.can_be_targeted_by(0):
		_targets[battle.boss_target.team].append(battle.boss_target)
	if battle.spells != null and battle.spells.hp > 0.0:
		_targets[0].append(battle.spells.golem_target)

func advance(battle: BattalionBattle, order: BattalionBattle.Squad, unit: BattalionBattle.Soldier,
		delta: float, bullets: BulletField) -> void:
	if not unit.active or unit.hp <= 0.0:
		SoldierFire.cancel_mobile(unit)
		if unit.heal_patient != null:
			battle.clerics.clear_treatment(battle, unit)
		return
	if battle.clock < maxf(unit.stun_until, unit.blink_until):
		SoldierFire.cancel_mobile(unit)
		return
	var target := unit.personal_target.get_ref() as CombatTarget if unit.personal_target != null else null
	if battle.clock >= unit.personal_plan_at or (target != null and not target.can_be_targeted_by(unit.team)):
		unit.personal_plan_at = battle.clock + PLAN_INTERVAL
		target = _choose_target(battle, unit)
		unit.personal_target = weakref(target) if target != null else null
		unit.personal_goal = _plan_position(battle, unit, target)
		if unit.field_role == BattalionBattle.Role.SHIELD:
			var incoming := bullets.incoming_direction(unit.position, unit.team)
			unit.guard_threat_facing = incoming.normalized() if incoming.length_squared() >= 1.5 else Vector2.ZERO
	if unit.steering_group == battle._tick % BattalionBattle.STEERING_GROUPS:
		battle._update_steering(unit)
	var goal := unit.personal_goal if unit.personal_goal != Vector2.INF else unit.position
	var charge := battle.boss_target != null and unit.team == 0 and battle.boss_target.charge_threatens(unit.position)
	var escaping := battle.clock < unit.close_escape_until
	if unit.field_role == BattalionBattle.Role.CLERIC:
		var hazard := battle.rear_safety.threat(battle, unit.team, unit.position, unit.position)
		battle.clerics.advance_member(battle, order, unit)
		if hazard != Vector2.INF:
			goal = battle.clerics.retreat(battle, order, unit.position, hazard, unit.heal_patient)
		elif unit.heal_patient != null:
			goal = battle.clerics.channel_goal(battle, order, unit, goal, false) if unit.heal_at >= 0.0 else unit.heal_position
	elif unit.field_role == BattalionBattle.Role.SHIELD:
		if unit.guard_threat_facing != Vector2.ZERO:
			unit.guard_facing = unit.guard_threat_facing
		elif target != null:
			unit.guard_facing = unit.position.direction_to(target.position)
	elif escaping:
		if unit.personal_retreat_start == Vector2.INF:
			unit.personal_retreat_start = unit.position
		var has_room := unit.position.distance_squared_to(unit.personal_retreat_start) < TACTICAL_RETREAT_REACH ** 2
		goal = unit.close_goal if has_room or unit.close_action_blocked else unit.position
	elif battle.clock >= unit.close_escape_until + RearSafety.REJOIN_DELAY:
		unit.personal_retreat_start = Vector2.INF
	if charge:
		goal = unit.position + battle.boss_target.charge_escape(unit.position) * 160.0
		unit.close_action_blocked = true
		battle.wards.cancel(unit)
	goal = battle._within_field(goal)
	if battle.cover != null:
		goal = battle.cover.travel_step(unit.travel, unit.position, goal, battle.clock, 12.0)
	var speed := CHASE_SPEED if unit.pursuit_assigned else 145.0
	if unit.field_role == BattalionBattle.Role.CLERIC and unit.heal_following:
		speed = maxf(speed, ClericAi.HEAL_FOLLOW_SPEED)
	battle._steer_soldier(unit, goal, speed, delta, Vector2.ZERO if escaping or charge else unit.push * 2.5)
	if unit.velocity.length_squared() > 22.0 ** 2:
		unit.pursuit_heading = unit.velocity.normalized()
	if _ranged(unit) and target != null and target.can_be_targeted_by(unit.team):
		var aim := target.position
		if target == battle.player_target or target == _fallback_player:
			aim = _lead_player(battle, unit, aim)
		battle.advance_mobile_fire(order, unit, aim, _reach(unit), bullets, false)
	else:
		SoldierFire.cancel_mobile(unit)

func _lead_player(battle: BattalionBattle, unit: BattalionBattle.Soldier, aim: Vector2) -> Vector2:
	var mage := unit.field_role == BattalionBattle.Role.MAGE
	var delay := BattalionBattle.windup(unit.field_role) if unit.mobile_warning == null else maxf(0.0, unit.mobile_warning.launch_at - battle.clock)
	return AimPrediction.intercept(unit.position, aim, battle._player_velocity, SoldierFire.speed(mage, unit.pursuit_assigned),
		delay, SoldierFire.lifetime(mage, unit.pursuit_assigned), 0.0, BattalionBattle.FIELD.grow(-CombatTarget.DEFAULT_HIT_RADIUS))

func _choose_target(battle: BattalionBattle, unit: BattalionBattle.Soldier) -> CombatTarget:
	var player := battle.player_target if battle.player_target != null else _fallback_player
	if unit.pursuit_assigned and player in _targets[0] and player.can_be_targeted_by(unit.team):
		return player
	var best: CombatTarget
	var best_score := INF
	var ranged := _ranged(unit)
	var reach := _reach(unit)
	for enemy: CombatTarget in _targets[1 - unit.team]:
		if not enemy.can_be_targeted_by(unit.team):
			continue
		var gap := unit.position.distance_squared_to(enemy.position)
		var score := gap
		if battle.spells != null and enemy == battle.spells.golem_target and battle.spells.taunts(unit.position):
			score *= 0.55
		if enemy == player:
			if gap > (540.0 if ranged else 220.0) ** 2:
				continue
			score += 120.0 ** 2
		if ranged and gap < reach ** 2 and battle.cover != null and battle.cover.firing_obstacle(unit.position, enemy.position) >= 0:
			score += reach ** 2
		if ranged and gap > reach ** 2:
			score += reach ** 2
		if score < best_score:
			best = enemy
			best_score = score
	return best

func _plan_position(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget) -> Vector2:
	if target == null:
		return unit.position
	var gap := unit.position.distance_to(target.position)
	var forward := unit.position.direction_to(target.position)
	if forward == Vector2.ZERO:
		return unit.position
	var reach := _reach(unit)
	var desired := unit.position
	var nearest := _neighbor_goal(battle, unit, forward)
	if unit.field_role == BattalionBattle.Role.SHIELD:
		var spacing := 200.0 if unit.pursuit_assigned else (155.0 if _frontline[1 - unit.team] > 0 else 290.0)
		desired += forward * clampf(gap - spacing, -100.0, 105.0)
	elif _ranged(unit):
		if not unit.pursuit_assigned and _frontline[unit.team] == 0:
			if gap < 315.0 and unit.personal_fallback == Vector2.INF:
				unit.personal_fallback = battle._within_field(unit.position - forward * 145.0)
			if unit.personal_fallback != Vector2.INF:
				return unit.personal_fallback
		else:
			unit.personal_fallback = Vector2.INF
		var spacing := reach * 0.66
		if gap > reach * 0.90 or gap < 270.0:
			desired += forward * clampf(gap - spacing, -105.0, 105.0)
		if battle.cover != null and gap < reach + 100.0:
			var wall := battle.cover.firing_obstacle(unit.position, target.position)
			if wall >= 0:
				return _firing_post(battle, unit, target, wall)
	if nearest != Vector2.INF and desired.distance_squared_to(unit.position) < 70.0 ** 2:
		desired += (nearest - unit.position).limit_length(44.0) * 0.65
	return desired

func _neighbor_goal(battle: BattalionBattle, unit: BattalionBattle.Soldier, forward: Vector2) -> Vector2:
	var ally: BattalionBattle.Soldier
	var guard: BattalionBattle.Soldier
	var ally_gap := NEIGHBOR_REACH ** 2
	var guard_gap := 225.0 ** 2
	var cell := battle._cell(unit.position)
	for y in range(-2, 3):
		for x in range(-2, 3):
			var key := cell + Vector2i(x, y)
			if not battle._grid.has(key):
				continue
			var nearby: Array = battle._grid[key]
			for other: BattalionBattle.Soldier in nearby:
				if other.team != unit.team or other == unit or other.hp <= 0.0:
					continue
				var gap := unit.position.distance_squared_to(other.previous)
				if other.field_role == unit.field_role and gap < ally_gap:
					ally = other
					ally_gap = gap
				if unit.field_role != BattalionBattle.Role.SHIELD and other.field_role == BattalionBattle.Role.SHIELD and gap < guard_gap:
					var behind := other.previous - forward * 70.0
					if (unit.position - other.previous).dot(forward) < 24.0 and unit.position.distance_squared_to(behind) < guard_gap:
						guard = other
						guard_gap = gap
	if guard != null:
		var lateral := clampf((unit.position - guard.previous).dot(forward.orthogonal()), -55.0, 55.0)
		return guard.previous - forward * 70.0 + forward.orthogonal() * lateral
	if ally == null:
		return Vector2.INF
	var side := forward.orthogonal()
	var offset := unit.position - ally.previous
	# Stable side choice also separates units whose centers happen to overlap.
	var direction := signf(offset.dot(side))
	if direction == 0.0:
		direction = -1.0 if unit.get_instance_id() < ally.get_instance_id() else 1.0
	var weight := 0.30 if unit.field_role == BattalionBattle.Role.CLERIC else 1.0
	return unit.position.lerp(ally.previous + side * direction * FORMATION_SPACING, weight)

func settle_position(battle: BattalionBattle, unit: BattalionBattle.Soldier) -> Vector2:
	var facing := unit.guard_facing if unit.guard_facing != Vector2.ZERO else (Vector2.RIGHT if unit.team == 0 else Vector2.LEFT)
	var post := _neighbor_goal(battle, unit, facing)
	return unit.position if post == Vector2.INF else post

func screened(battle: BattalionBattle, team: int, point: Vector2, source: Vector2) -> bool:
	if battle.cover.screened(source, point, team):
		return true
	var cell := battle._cell(point)
	for y in range(-2, 3):
		for x in range(-2, 3):
			var key := cell + Vector2i(x, y)
			if not battle._grid.has(key):
				continue
			var nearby: Array = battle._grid[key]
			for guard: BattalionBattle.Soldier in nearby:
				if guard.team == team and guard.field_role == BattalionBattle.Role.SHIELD and guard.hp > 0.0:
					if FormationCover.faces_shot(guard.position, guard.guard_facing, source, point):
						return true
	return false

func _firing_post(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget, wall: int) -> Vector2:
	var best := unit.position
	var score := INF
	for candidate in battle.cover.firing_positions(unit.position, unit.position, target.position, wall):
		var point := battle._within_field(candidate)
		var distance := unit.position.distance_to(point)
		if distance > BattalionBattle.REAR_REPOSITION_REACH or unit.travel.avoids(point, battle.clock):
			continue
		if point.distance_to(target.position) > _reach(unit) or battle.cover.firing_obstacle(point, target.position) >= 0:
			continue
		if not battle.cover.outside_ruins(point, point).is_equal_approx(point):
			continue
		var step := battle.cover.walk_target(unit.position, point, unit.travel.avoid_point(battle.clock))
		if battle.rear_safety.threat(battle, unit.team, unit.position, step) != Vector2.INF:
			continue
		var cost := unit.position.distance_to(step) + step.distance_to(point)
		if cost < score:
			best = point
			score = cost
	return best

func _ranged(unit: BattalionBattle.Soldier) -> bool:
	return unit.field_role == BattalionBattle.Role.RANGED or unit.field_role == BattalionBattle.Role.MAGE

func _reach(unit: BattalionBattle.Soldier) -> float:
	if unit.pursuit_assigned:
		return PursuitDetachment.MAGE_FIRE_REACH if unit.field_role == BattalionBattle.Role.MAGE else PursuitDetachment.ARCHER_FIRE_REACH
	return BattalionBattle.RANGED_ATTACK_REACH
