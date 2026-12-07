class_name IndividualCombat
extends RefCounted

const PLAN_INTERVAL := 0.22
const PLAN_PHASE_STEP := 0.025
const OBSTRUCTION_UNCHECKED := -2
const REAR_SEARCH_INTERVAL := 0.72
const REAR_FAILED_TIME := 2.0
const NEIGHBOR_REACH := 135.0
const FORMATION_SPACING := 49.0
const CHASE_SPEED := 238.0
const RETREAT_FIRE_SPEED_FACTOR := 0.70
const EXPOSED_REACH := 315.0
const FALLBACK_STEP := 145.0
const FALLBACK_REVIEW := 1.5
const FALLBACK_RESET_REACH := 400.0
const SUPPORT_REACH := 230.0
const CLERIC_ESCORT_GAP := 135.0
const MOTION_FACING_SPEED := 22.0
const FACING_STEP := PI / 4.0
const FACING_TURN_DOT := cos(FACING_STEP * 0.5 + 0.08)

var active := false
var use_target_grid := true
var target_grid := preload("res://battlefield/army/target_query_grid.gd").new()
var candidate_checks := 0
var query_count := 0
var pursue_lone_player := false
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
	var pursue := player_hp > 0.0 and _targets[0].is_empty()
	if pursue != pursue_lone_player:
		pursue_lone_player = pursue
		for order in battle.squads:
			if order.team == 1 and order.count > 0:
				if order.knight != null:
					order.knight.next_plan = battle.clock
				for unit in order.soldiers:
					unit.personal_plan_at = battle.clock
	_fallback_player.position = player
	_fallback_player.hp = player_hp
	if player_hp > 0.0:
		_targets[0].append(battle.player_target if battle.player_target != null else _fallback_player)
	if battle.boss_target != null and battle.boss_target.can_be_targeted_by(0):
		_targets[battle.boss_target.team].append(battle.boss_target)
	if battle.spells != null and battle.spells.hp > 0.0:
		_targets[0].append(battle.spells.golem_target)
	if use_target_grid and maxi(_targets[0].size(),_targets[1].size()) >= 24:
		target_grid.rebuild(_targets)
	else:
		target_grid.clear()

func advance(battle: BattalionBattle, order: BattalionBattle.Squad, unit: BattalionBattle.Soldier,
		delta: float, bullets: BulletField) -> void:
	if not unit.active or unit.hp <= 0.0:
		SoldierFire.cancel_mobile(unit)
		if unit.grave_target != null:
			battle.grave_priests.cancel(unit)
		if unit.heal_patient != null:
			battle.clerics.clear_treatment(battle, unit)
		return
	if battle.clock < maxf(unit.stun_until, unit.blink_until):
		SoldierFire.cancel_mobile(unit)
		if unit.grave_target != null:
			battle.grave_priests.cancel(unit)
		return
	var target := unit.personal_target.get_ref() as CombatTarget if unit.personal_target != null else null
	var ranged := _ranged(unit)
	var obstruction := OBSTRUCTION_UNCHECKED
	if battle.clock >= unit.personal_plan_at or (unit.personal_target != null and (target == null or not target.can_be_targeted_by(unit.team))):
		unit.personal_plan_at = _next_plan_time(battle.clock, unit.steering_group)
		target = _choose_target(battle, unit)
		if ranged and target != null and battle.cover != null:
			obstruction = battle.cover.firing_obstacle(unit.position, target.position)
			if obstruction >= 0:
				var alternate := _clear_ranged_target(battle, unit)
				if alternate != null:
					target = alternate
					obstruction = -1
		unit.personal_target = weakref(target) if target != null else null
		unit.personal_goal = _plan_position(battle, unit, target, obstruction)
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
		if unit.undead:
			goal = battle.grave_priests.advance_member(battle, unit, goal, hazard != Vector2.INF or charge)
		else:
			battle.clerics.advance_member(battle, order, unit)
		if hazard != Vector2.INF:
			goal = battle.clerics.retreat(battle, order, unit.position, hazard, unit.heal_patient, unit.travel.avoid_point(battle.clock))
			escaping = true
		elif unit.heal_patient != null:
			goal = battle.clerics.channel_goal(battle, order, unit, goal, false) if unit.heal_at >= 0.0 else unit.heal_position
	elif unit.field_role == BattalionBattle.Role.SHIELD:
		if unit.guard_threat_facing != Vector2.ZERO:
			unit.guard_facing = unit.guard_threat_facing
		elif target != null:
			unit.guard_facing = unit.position.direction_to(target.position)
	elif escaping:
		goal = unit.close_goal
	if charge:
		goal = unit.position + battle.boss_target.charge_escape(unit.position) * 160.0
		unit.close_action_blocked = true
		battle.wards.cancel(unit)
	if ranged and not escaping and not charge and not unit.personal_fallback.is_finite() and not unit.pursuit_assigned and not (pursue_lone_player and unit.team == 1) and target != null and target.can_be_targeted_by(unit.team):
		if unit.position.distance_squared_to(target.position) <= _reach(unit) ** 2:
			if obstruction == OBSTRUCTION_UNCHECKED:
				obstruction = battle.cover.firing_obstacle(unit.position, target.position)
			if obstruction < 0 and battle.rear_safety.threat(battle, unit.team, unit.position, unit.position) == Vector2.INF:
				goal = unit.position
	if battle.boss_army_combat and unit.team == 0 and battle.boss_target != null:
		var hazard_goal: Vector2 = battle.boss_target.pattern_field.escape_goal(unit.position,unit.hit_radius,battle.clock)
		if hazard_goal.is_finite():
			goal = hazard_goal
			escaping = true
	if unit.personal_move_bounds.has_area():
		goal = goal.clamp(unit.personal_move_bounds.position, unit.personal_move_bounds.end)
	goal = battle._within_field(goal)
	var speed := CHASE_SPEED if unit.pursuit_assigned or (pursue_lone_player and unit.team == 1) else 145.0
	if unit.field_role == BattalionBattle.Role.CLERIC and unit.heal_following:
		speed = maxf(speed, ClericAi.HEAL_FOLLOW_SPEED)
	if unit.field_role == BattalionBattle.Role.CLERIC and unit.undead and unit.grave_target != null and unit.grave_cast_at == INF:
		speed = maxf(speed, GravePriest.APPROACH_SPEED)
	if unit.field_role == BattalionBattle.Role.CLERIC and unit.undead and unit.grave_cast_at < INF:
		# Stop residual movement during the lantern windup.
		unit.velocity = Vector2.ZERO
		goal = unit.position
	var retreat_fire := not unit.pursuit_assigned and not (pursue_lone_player and unit.team == 1) \
		and not unit.close_action_blocked and unit.mobile_warning != null \
		and (escaping or unit.personal_fallback.is_finite())
	if retreat_fire:
		speed *= RETREAT_FIRE_SPEED_FACTOR
	var separation := Vector2.ZERO if escaping or charge or retreat_fire or unit.grave_cast_at < INF else unit.push * 2.5
	var waypoint := battle.navigation_target(unit, goal)
	if not escaping and not charge and (ranged or unit.field_role == BattalionBattle.Role.CLERIC) and battle.rear_safety.threat(battle, unit.team, unit.position, waypoint, false, true) != Vector2.INF:
		waypoint = unit.position
		separation = Vector2.ZERO
	if ranged and goal.is_equal_approx(unit.position) and target != null and not escaping and not charge:
		if obstruction == OBSTRUCTION_UNCHECKED:
			obstruction = battle.cover.firing_obstacle(unit.position, target.position)
		if obstruction < 0:
			separation = Vector2.ZERO
	battle._steer_toward(unit, waypoint, speed, delta, separation)
	# WAITING is a budget delay, not a failed route.
	if ranged and unit.rear_post.is_finite() and goal.is_equal_approx(unit.rear_post) and unit.position.distance_to(goal) > 24.0 and unit.travel.route_state == FormationCover.RouteState.NO_ROUTE:
		if unit.rear_no_route_since == -INF:
			unit.rear_no_route_since = battle.clock
		elif battle.clock - unit.rear_no_route_since >= 0.75:
			unit.rear_failed_post = unit.rear_post
			unit.rear_failed_until = battle.clock + REAR_FAILED_TIME
			unit.rear_post = Vector2.INF
			unit.rear_post_retry = battle.clock
			unit.personal_plan_at = battle.clock
	else:
		unit.rear_no_route_since = -INF
	if unit.velocity.length_squared() > MOTION_FACING_SPEED ** 2:
		unit.pursuit_heading = unit.velocity.normalized()
	var has_target := ranged and target != null and target.can_be_targeted_by(unit.team)
	if has_target:
		var lead := target == battle.player_target or target == _fallback_player
		battle.advance_mobile_fire(order, unit, target.attack_center(), _reach(unit), bullets, lead)
	else:
		SoldierFire.cancel_mobile(unit)
	if ranged:
		update_ranged_facing(unit, target if has_target else null, battle.clock)

static func update_ranged_facing(unit: BattalionBattle.Soldier, target: CombatTarget, clock: float) -> void:
	var heading := Vector2.ZERO
	var acting := true
	if not unit.ward_points.is_empty():
		heading = unit.position.direction_to(unit.ward_points[unit.ward_points.size() >> 1])
	elif unit.mobile_warning != null or clock < unit.shot_flash_until:
		heading = unit.attack_direction
	else:
		acting = false
		if target != null:
			heading = unit.position.direction_to(target.position)
		if heading == Vector2.ZERO and unit.velocity.length_squared() > MOTION_FACING_SPEED ** 2:
			heading = unit.velocity.normalized()
	if heading == Vector2.ZERO:
		return
	if acting or unit.ranged_facing.dot(heading) < FACING_TURN_DOT:
		var sector_angle := roundf(heading.angle() / FACING_STEP) * FACING_STEP
		unit.ranged_facing = Vector2.from_angle(sector_angle)

func _choose_target(battle: BattalionBattle, unit: BattalionBattle.Soldier) -> CombatTarget:
	var player := battle.player_target if battle.player_target != null else _fallback_player
	if pursue_lone_player and player.can_be_targeted_by(unit.team):
		if battle.spells != null and battle.spells.taunts(unit.position):
			return battle.spells.golem_target
		return player
	if unit.pursuit_assigned and player in _targets[0] and player.can_be_targeted_by(unit.team):
		return player
	var ranged := _ranged(unit)
	var reach := _reach(unit)
	var candidates: Array = _targets[1-unit.team]
	if use_target_grid and candidates.size() >= 24:
		var radius := maxf(240.0,reach)
		var local := target_grid.within(1-unit.team,unit.position,radius)
		var nearby_result := _score_targets(battle,unit,player,ranged,reach,local)
		if nearby_result[0] != null and float(nearby_result[1]) < 0.55*radius*radius:
			return nearby_result[0]
	var result := _score_targets(battle,unit,player,ranged,reach,candidates)
	return result[0]

func _score_targets(battle: BattalionBattle, unit: BattalionBattle.Soldier, player: CombatTarget, ranged: bool, reach: float, candidates: Array) -> Array:
	var best: CombatTarget
	var best_score := INF
	query_count += 1
	candidate_checks += candidates.size()
	for enemy: CombatTarget in candidates:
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
		# Obstruction and range can only add to the cost of this candidate.
		if score >= best_score:
			continue
		if ranged and gap < reach ** 2 and battle.cover != null and battle.cover.firing_obstacle(unit.position, enemy.position) >= 0:
			score += reach ** 2
		if ranged and gap > reach ** 2:
			score += reach ** 2
		if score < best_score:
			best = enemy
			best_score = score
	return [best,best_score]

# Align periodic reviews to each soldier's phase, even after a shared event
# made several units replan together. Losing a target still triggers an immediate review.
static func _next_plan_time(now: float, group: int) -> float:
	var phase := group * PLAN_PHASE_STEP
	var cycle := roundf((now + PLAN_INTERVAL - phase) / PLAN_INTERVAL)
	return phase + cycle * PLAN_INTERVAL

func _plan_position(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget, obstruction := OBSTRUCTION_UNCHECKED) -> Vector2:
	if target == null:
		return unit.position
	var hunting := pursue_lone_player and unit.team == 1
	if unit.field_role == BattalionBattle.Role.CLERIC:
		return _cleric_escort(unit, target.position)
	var gap := unit.position.distance_to(target.position)
	var forward := unit.position.direction_to(target.position)
	if forward == Vector2.ZERO:
		return unit.position
	var reach := _reach(unit)
	var desired := unit.position
	if unit.field_role == BattalionBattle.Role.SHIELD:
		return _guard_post(battle, unit, forward, gap)
	elif _ranged(unit):
		if not hunting and not unit.pursuit_assigned and _frontline[unit.team] == 0:
			var fallback := _exposed_post(battle, unit, target.position, gap)
			if fallback.is_finite():
				return fallback
		else:
			unit.personal_fallback = Vector2.INF
			unit.personal_fallback_until = -INF
		var spacing := reach * 0.66
		if gap > reach * 0.90 or ((hunting or unit.pursuit_assigned) and gap < 270.0):
			desired += forward * clampf(gap - spacing, -105.0, 105.0)
		if battle.cover != null:
			var wall := battle.cover.firing_obstacle(unit.position, target.position) if obstruction == OBSTRUCTION_UNCHECKED else obstruction
			if wall >= 0:
				if unit.rear_blocked_since == -INF:
					unit.rear_blocked_since = battle.clock
				var post := _firing_post(battle, unit, target, wall)
				if post.is_finite():
					return post
			else:
				unit.rear_blocked_since = -INF
				unit.rear_post = Vector2.INF
				unit.rear_post_retry = -INF

	var nearest := _neighbor_goal(battle, unit, forward)
	if nearest != Vector2.INF and desired.distance_squared_to(unit.position) < 70.0 ** 2:
		desired += (nearest - unit.position).limit_length(44.0) * 0.65
	return desired

func _guard_post(battle: BattalionBattle, unit: BattalionBattle.Soldier, forward: Vector2, gap: float) -> Vector2:
	if unit.pursuit_assigned:
		return unit.position + forward * clampf(gap - 200.0, -100.0, 105.0)
	var protected_unit: BattalionBattle.Soldier
	var nearest := SUPPORT_REACH ** 2
	var candidates: Array = target_grid.within(unit.team,unit.position,SUPPORT_REACH) if use_target_grid and _targets[unit.team].size() >= 24 else _targets[unit.team]
	for ally in candidates:
		if not ally is BattalionBattle.Soldier or not (_ranged(ally) or ally.field_role == BattalionBattle.Role.CLERIC):
			continue
		var offset: Vector2 = ally.position - unit.position
		if offset.dot(forward) <= 0.0 and offset.length_squared() < nearest:
			protected_unit = ally
			nearest = offset.length_squared()
	var spacing := 155.0 if _frontline[1 - unit.team] > 0 else 290.0
	var advance := clampf(gap - spacing, 0.0, 105.0)
	if protected_unit != null and gap < spacing:
		# Keep the guard between the threat and its ally when their gap gives room.
		advance = maxf(gap - spacing, minf(0.0, (protected_unit.position - unit.position).dot(forward) + 70.0))
	var post := unit.position + forward * advance
	var neighbor := _neighbor_goal(battle, unit, forward)
	if neighbor.is_finite() and absf(advance) < 70.0:
		var side := forward.orthogonal()
		post += side * clampf((neighbor - unit.position).dot(side) * 0.65, -28.0, 28.0)
	return post

func _exposed_post(battle: BattalionBattle, unit: BattalionBattle.Soldier, hazard: Vector2, gap: float) -> Vector2:
	if unit.personal_fallback.is_finite():
		if battle.clock < unit.personal_fallback_until and unit.position.distance_squared_to(unit.personal_fallback) > 18.0 ** 2 and not unit.travel.avoids(unit.personal_fallback, battle.clock):
			return unit.personal_fallback
		unit.personal_fallback = Vector2.INF
	if gap >= FALLBACK_RESET_REACH:
		unit.personal_fallback_until = -INF
	if unit.personal_fallback_until == -INF and gap < EXPOSED_REACH:
		unit.personal_fallback_until = battle.clock + FALLBACK_REVIEW
		var order := battle.squads[unit.squad_index]
		var post := battle.rear_safety.retreat(battle, order, unit.position, hazard, Callable(), unit.travel.avoid_point(battle.clock), FALLBACK_STEP)
		if post != unit.position:
			unit.personal_fallback = post
	return unit.personal_fallback

func _cleric_escort(unit: BattalionBattle.Soldier, threat: Vector2) -> Vector2:
	var escort: BattalionBattle.Soldier
	var closest := INF
	for ally in _targets[unit.team]:
		if not ally is BattalionBattle.Soldier or ally.field_role not in [BattalionBattle.Role.SHIELD, BattalionBattle.Role.RANGED, BattalionBattle.Role.MAGE, BattalionBattle.Role.KNIGHT]:
			continue
		if ally.hp <= 0.0 or not ally.active:
			continue
		var gap := unit.position.distance_squared_to(ally.position)
		if gap < closest:
			escort = ally
			closest = gap
	if escort == null:
		return unit.position
	var post := escort.position + threat.direction_to(escort.position) * CLERIC_ESCORT_GAP
	return unit.position if unit.position.distance_squared_to(post) < 28.0 ** 2 else post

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

func _clear_ranged_target(battle: BattalionBattle, unit: BattalionBattle.Soldier) -> CombatTarget:
	var best: CombatTarget
	var best_gap := _reach(unit) ** 2
	var candidates: Array = target_grid.within(1-unit.team,unit.position,_reach(unit)) if use_target_grid and _targets[1-unit.team].size() >= 24 else _targets[1-unit.team]
	for enemy: CombatTarget in candidates:
		if not enemy.can_be_targeted_by(unit.team):
			continue
		var gap := unit.position.distance_squared_to(enemy.position)
		if gap <= best_gap and battle.cover.firing_obstacle(unit.position, enemy.position) < 0:
			best = enemy
			best_gap = gap
	return best

func _firing_post(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget, wall: int) -> Vector2:
	var origin := unit.position
	var now := battle.clock
	var age := maxf(0.0, now - unit.rear_blocked_since)
	var reach := _reach(unit)
	var clearance := unit.movement_clearance + 3.0
	var area := battle.field.grow(-maxf(24.0, clearance))
	if unit.personal_move_bounds.has_area():
		area = area.intersection(unit.personal_move_bounds)
	if not area.has_area():
		return Vector2.INF
	var cached := unit.rear_post
	if cached.is_finite() and unit.rear_post_target == target.get_instance_id() and origin.distance_to(cached) > 16.0 and not unit.travel.avoids(cached, now) and area.has_point(cached):
		if cached.distance_to(target.position) <= reach and battle.cover.firing_obstacle(cached, target.position) < 0 and battle.rear_safety.threat(battle, unit.team, cached, cached) == Vector2.INF:
			return cached
		# A fallback approach post can be kept until the next scheduled search.
		if now < unit.rear_post_retry and age >= 2.5:
			return cached
	if now < unit.rear_post_retry:
		return Vector2.INF
	unit.rear_post_retry = now + REAR_SEARCH_INTERVAL + float(unit.steering_group % 4) * 0.035
	unit.rear_post = Vector2.INF
	var limit := 112.0 if age < 0.5 else (240.0 if age < 1.5 else 480.0)
	if age >= 2.5:
		limit = battle.field.size.length()
	var best := Vector2.INF
	var score := INF
	for candidate in battle.cover.expanded_firing_positions(origin, target.position, wall, limit, clearance, area, reach):
		var point := candidate.clamp(area.position + Vector2.ONE, area.end - Vector2.ONE)
		var distance := origin.distance_to(point)
		if distance > limit or distance < 8.0 or unit.travel.avoids(point, now):
			continue
		if now < unit.rear_failed_until and point.distance_squared_to(unit.rear_failed_post) < 32.0 ** 2:
			continue
		if point.distance_to(target.position) > reach or battle.cover.firing_obstacle(point, target.position) >= 0:
			continue
		if not battle.cover.outside_ruins(point, point, clearance).is_equal_approx(point):
			continue
		if battle.rear_safety.threat(battle, unit.team, point, point) != Vector2.INF:
			continue
		var direct := battle.cover.clear_travel(origin, point, unit.movement_clearance)
		if direct and battle.rear_safety.threat(battle, unit.team, origin, point) != Vector2.INF:
			continue
		var cost := distance * (1.0 if direct else 1.35)
		if cost < score:
			best = point
			score = cost
	if not best.is_finite() and age >= 2.5:
		# No firing post yet: advance to a safe, reachable navigation corner.
		for point in battle.cover.expanded_firing_positions(origin, target.position, wall, limit, clearance, area, reach):
			if not area.has_point(point) or origin.distance_to(point) < 32.0 or unit.travel.avoids(point, now):
				continue
			if now < unit.rear_failed_until and point.distance_squared_to(unit.rear_failed_post) < 32.0 ** 2:
				continue
			if not battle.cover.clear_travel(origin, point, unit.movement_clearance) or not battle.cover.outside_ruins(point, point, clearance).is_equal_approx(point):
				continue
			if battle.rear_safety.threat(battle, unit.team, origin, point) != Vector2.INF:
				continue
			var cost := point.distance_to(target.position) + origin.distance_to(point) * 0.25
			if cost < score:
				score = cost
				best = point
	unit.rear_post = best
	unit.rear_post_target = target.get_instance_id()
	return best

func _ranged(unit: BattalionBattle.Soldier) -> bool:
	return unit.field_role == BattalionBattle.Role.RANGED or unit.field_role == BattalionBattle.Role.MAGE

func _reach(unit: BattalionBattle.Soldier) -> float:
	if unit.pursuit_assigned:
		return PursuitDetachment.MAGE_FIRE_REACH if unit.field_role == BattalionBattle.Role.MAGE else PursuitDetachment.ARCHER_FIRE_REACH
	return BattalionBattle.RANGED_ATTACK_REACH
