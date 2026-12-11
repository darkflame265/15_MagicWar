extends RefCounted
## Transitional, deliberately opt-in phase planner. The existing battle keeps
## authority for movement, attack timing, cover, HP and side effects. Only
## independent target choices in contiguous same-team blocks move into C++.
var enabled := false
var workers := 1
var shadow := false
var motion_enabled := false
var motion_shadow := false
var persistent_motion := false
var async_planning := false
var _pending_plan := false
var _pending_enemies: Array[CombatTarget] = []
var _dirty_slots := PackedInt32Array()
var _dirty_points := PackedVector2Array()
var _dirty_eligible := PackedInt32Array()
var motion_comparisons := 0
var motion_mismatches := 0
var motion_fallback := 0
var _motion_positions := PackedVector2Array()
var _motion_eligible := PackedInt32Array()
var _motion_velocity := PackedVector2Array()
var _motion_facing := PackedVector2Array()
var _motion_goals := PackedVector2Array()
var _motion_params := PackedVector4Array()
var _motion_travel := PackedFloat64Array()
var _world_storage: BattleWorld
var _world: BattleWorld:
	get:
		if _world_storage==null:
			_world_storage=BattleWorld.new()
		return _world_storage
var _choices: Dictionary[BattalionBattle.Soldier, CombatTarget] = {}
var _mode: Dictionary[BattalionBattle.Soldier,int] = {}
var _requests := PackedVector2Array()
var _origins := PackedVector2Array()
var _request_units: Array[BattalionBattle.Soldier] = []
var _keys := PackedInt64Array()
var _points := PackedVector2Array()
var _motions := PackedVector2Array()
var _states := PackedVector4Array()
var _roles := PackedInt32Array()
var mismatches := 0
var comparisons := 0
var fallback_count := 0
var consumed := 0

func begin_block(battle: BattalionBattle, start: int) -> void:
	_resolve_pending()
	_choices.clear()
	_mode.clear()
	if not enabled or battle.boss_target != null or battle.cover == null or not battle.cover.ruins.is_empty() or not battle.cover.solid_footprints.is_empty() or (battle.spells != null and battle.spells.hp > 0.0):
		return
	var team := battle.squads[start].team
	var enemies := battle.melee_targets(1-team)
	var personal: Array = battle.individual._targets[1-team]
	# Mixed request types may share one roster only when order/membership match.
	if enemies.size() != personal.size():
		return
	for i in enemies.size():
		if enemies[i] != personal[i]:
			return
	_requests.clear()
	_origins.clear()
	_request_units.clear()
	for index in range(start,battle.squads.size()):
		var order := battle.squads[index]
		if order.team != team:
			break
		if order.count <= 0 or order.role in [BattalionBattle.Role.KNIGHT,BattalionBattle.Role.SENTRY,BattalionBattle.Role.GIANT_SKELETON,BattalionBattle.Role.TRAVELER]:
			continue
		for unit in order.soldiers:
			if not unit.active or unit.hp <= 0.0 or unit.deployment_pending or battle.clock < maxf(unit.stun_until,unit.blink_until):
				continue
			var mode := 0
			var reach := 0.0
			if unit.skeleton != null:
				if not unit.skeleton.needs_target_plan(battle.clock,unit):
					continue
			else:
				var target := unit.personal_target.get_ref() as CombatTarget if unit.personal_target != null else null
				if battle.clock < unit.personal_plan_at and not (unit.personal_target != null and (target == null or not target.can_be_targeted_by(unit.team))):
					continue
				mode = 2 if battle.individual._ranged(unit) else 1
				reach = battle.individual._reach(unit)
			_request_units.append(unit)
			_origins.append(unit.position)
			_requests.append(Vector2(mode,reach))
	if _request_units.size() < 2 or enemies.is_empty():
		return
	var n := enemies.size()
	_keys.resize(n)
	_points.resize(n)
	_motions.resize(n)
	_states.resize(n)
	_roles.resize(n)
	for i in n:
		var enemy := enemies[i]
		var soldier := enemy as BattalionBattle.Soldier
		_keys[i] = enemy.get_instance_id()
		_points[i] = enemy.position
		_motions[i] = soldier.velocity if soldier != null else Vector2.ZERO
		_states[i] = Vector4(enemy.hit_radius,enemy.hp,int(enemy == battle.player_target) | (2 if enemy.can_be_targeted_by(team) else 0),0)
		_roles[i] = soldier.field_role if soldier != null else -1
	if not _world.sync_team(1-team,_keys,_points,_motions,_states,_roles):
		return
	if async_planning and _world.begin_plan_targets(1-team,_origins,_requests):
		_pending_enemies.assign(enemies)
		_pending_plan = true
		return
	_store_choices(_world.plan_targets(1-team,_origins,_requests,workers),enemies)

func _store_choices(choices: PackedInt32Array, enemies: Array[CombatTarget]) -> void:
	if choices.size() != _request_units.size():
		return
	for i in choices.size():
		if choices[i] >= 0 and choices[i] < enemies.size():
			var unit := _request_units[i]
			_choices[unit] = enemies[choices[i]]
			_mode[unit] = int(_requests[i].x)

func _resolve_pending() -> void:
	if not _pending_plan:
		return
	_pending_plan = false
	_store_choices(_world.finish_plan_targets(),_pending_enemies)
	_pending_enemies.clear()

func candidate(unit: BattalionBattle.Soldier, melee: bool) -> CombatTarget:
	_resolve_pending()
	if not enabled or not _choices.has(unit):
		return null
	var target := _choices[unit]
	if (_mode[unit] == 0) != melee or (not melee and not target.can_be_targeted_by(unit.team)):
		fallback_count += 1
		return null
	consumed += 1
	return target

func verify(candidate_target: CombatTarget, reference: CombatTarget) -> void:
	comparisons += 1
	if candidate_target != reference:
		mismatches += 1

func end_tick() -> void:
	_resolve_pending()
	_choices.clear()
	_mode.clear()
	_request_units.clear()

# The actual native movement phase covers ordinary pursuit between plan
# deadlines. Contact, attacks, replanning, obstacles and special units still
# execute their original gameplay code in the original sequence.
func _can_step(battle: BattalionBattle, unit: BattalionBattle.Soldier) -> bool:
	if unit.hp <= 0.0 or not unit.active or unit.deployment_pending or unit.skeleton == null:
		return false
	var brain := unit.skeleton
	var clock := battle.clock
	if clock < maxf(unit.stun_until,unit.blink_until) or brain.swing_at != -INF or clock < brain.strike_until or clock >= brain._next_plan or not brain._goal.is_finite():
		return false
	var target := brain._target.get_ref() as CombatTarget if brain._target != null else null
	if target == null or not target.can_be_targeted_by(unit.team):
		return false
	var reach := unit.hit_radius+target.hit_radius+brain.hand_reach
	return unit.position.distance_squared_to(target.position) > reach*reach

func advance_squad(battle: BattalionBattle, order: BattalionBattle.Squad, delta: float) -> bool:
	if not motion_enabled or order.role != BattalionBattle.Role.SKELETON or battle.boss_target != null or battle._collect_legion_motion or battle.individual.use_native_army or battle.individual.use_target_grid or battle.individual.use_squad_motion or not battle.cover.ruins.is_empty() or not battle.cover.solid_footprints.is_empty():
		return false
	if persistent_motion:
		_pack_motion_roster(order)
		if not _world.begin_motion_squad(_motion_positions,_motion_eligible):
			return false
		_dirty_slots.clear()
		_dirty_points.clear()
		_dirty_eligible.clear()
	var i := 0
	while i < order.soldiers.size():
		var unit := order.soldiers[i]
		var end := i
		while end < order.soldiers.size() and _can_step(battle,order.soldiers[end]):
			end += 1
		if end-i >= 2 and _step_run(battle,order,i,end,delta):
			i = end
			continue
		if not unit.deployment_pending and unit.skeleton != null:
			var before := unit.position
			var eligible := unit.hp > 0.0 and not unit.deployment_pending
			unit.skeleton.advance(battle,unit,delta)
			motion_fallback += 1
			if persistent_motion and (before != unit.position or eligible != (unit.hp > 0.0 and not unit.deployment_pending)):
				_queue_motion_patch(i,unit)
		i += 1
	return true

func _queue_motion_patch(index: int, unit: BattalionBattle.Soldier) -> void:
	_dirty_slots.append(index)
	_dirty_points.append(unit.position)
	_dirty_eligible.append(int(unit.hp > 0.0 and not unit.deployment_pending))

func _pack_motion_roster(order: BattalionBattle.Squad) -> void:
	var n := order.soldiers.size()
	_motion_positions.resize(n)
	_motion_eligible.resize(n)
	for i in n:
		var unit := order.soldiers[i]
		_motion_positions[i] = unit.position
		_motion_eligible[i] = int(unit.hp > 0.0 and not unit.deployment_pending)

func _step_run(battle: BattalionBattle, order: BattalionBattle.Squad, first: int, end: int, delta: float) -> bool:
	var count := end-first
	if persistent_motion:
		if not _dirty_slots.is_empty():
			if not _world.patch_motion_squad(_dirty_slots,_dirty_points,_dirty_eligible):
				return false
			_dirty_slots.clear()
			_dirty_points.clear()
			_dirty_eligible.clear()
	else:
		_pack_motion_roster(order)
	_motion_velocity.resize(count)
	_motion_facing.resize(count)
	_motion_goals.resize(count)
	_motion_params.resize(count)
	_motion_travel.resize(count*7)
	for i in count:
		var unit := order.soldiers[first+i]
		var brain := unit.skeleton
		var travel := brain._travel
		_motion_velocity[i] = unit.velocity
		_motion_facing[i] = brain.facing
		_motion_goals[i] = brain._goal
		_motion_params[i] = Vector4(brain.speed*unit.movement_factor(battle.clock),brain.spacing,unit.movement_clearance,0.0)
		_motion_travel[i*7] = travel.waypoint.x
		_motion_travel[i*7+1] = travel.waypoint.y
		_motion_travel[i*7+2] = travel.blocked.x
		_motion_travel[i*7+3] = travel.blocked.y
		_motion_travel[i*7+4] = travel.best_gap
		_motion_travel[i*7+5] = travel.progress_at
		_motion_travel[i*7+6] = travel.retry_at
	var packet: Array
	if persistent_motion:
		packet = _world.step_open_run_cached(_motion_velocity,_motion_facing,_motion_goals,_motion_params,_motion_travel,first,battle.field,delta,battle.clock)
	else:
		packet = _world.step_open_run(_motion_positions,_motion_eligible,_motion_velocity,_motion_facing,_motion_goals,_motion_params,_motion_travel,first,battle.field,delta,battle.clock)
	if packet.size() != 6 or packet[0].size() != count or packet[1].size() != count or packet[2].size() != count or packet[3].size() != count or packet[4].size() != count*7 or packet[5].size() != count:
		if persistent_motion:
			_pack_motion_roster(order)
			_world.begin_motion_squad(_motion_positions,_motion_eligible)
		return false
	for i in count:
		var point: Vector2 = packet[0][i]
		var velocity: Vector2 = packet[1][i]
		if not point.is_finite() or not velocity.is_finite():
			if persistent_motion:
				_pack_motion_roster(order)
				_world.begin_motion_squad(_motion_positions,_motion_eligible)
			return false
	for i in count:
		var unit := order.soldiers[first+i]
		var brain := unit.skeleton
		var point: Vector2 = packet[0][i]
		var velocity: Vector2 = packet[1][i]
		var facing: Vector2 = packet[2][i]
		var waypoint: Vector2 = packet[3][i]
		var state: PackedFloat64Array = packet[4]
		var flags: int = packet[5][i]
		if motion_shadow:
			unit.skeleton.advance(battle,unit,delta)
			motion_comparisons += 1
			var tracker := brain._travel
			var same := unit.position.is_equal_approx(point) and unit.velocity.is_equal_approx(velocity) and brain.facing.is_equal_approx(facing)
			same = same and _same_number(tracker.waypoint.x,state[i*7]) and _same_number(tracker.waypoint.y,state[i*7+1]) and _same_number(tracker.blocked.x,state[i*7+2]) and _same_number(tracker.blocked.y,state[i*7+3])
			same = same and _same_number(tracker.best_gap,state[i*7+4]) and _same_number(tracker.progress_at,state[i*7+5]) and _same_number(tracker.retry_at,state[i*7+6])
			if (flags & 1) != 0:
				same = same and unit.travel.next_step.is_equal_approx(waypoint) and unit.travel.route_state == FormationCover.RouteState.DIRECT
			if (flags & 4) != 0:
				same = same and brain._next_plan == battle.clock
			if not same:
				motion_mismatches += 1
			if persistent_motion:
				_queue_motion_patch(first+i,unit)
			continue
		unit.previous = unit.position
		unit.position = point
		unit.velocity = velocity
		brain.facing = facing
		var travel := brain._travel
		travel.waypoint = Vector2(state[i*7],state[i*7+1])
		travel.blocked = Vector2(state[i*7+2],state[i*7+3])
		travel.best_gap = state[i*7+4]
		travel.progress_at = state[i*7+5]
		travel.retry_at = state[i*7+6]
		if (flags & 1) != 0:
			unit.travel.destination = waypoint
			unit.travel.checked_at = battle.clock
			unit.travel.path.clear()
			unit.travel.search = null
			unit.travel.progress_at = -INF
			unit.travel.record_step(waypoint,FormationCover.RouteState.DIRECT)
		if (flags & 2) != 0:
			unit.travel.contact = point
			unit.travel.contact_at = battle.clock
		if (flags & 4) != 0:
			brain._next_plan = battle.clock
	return true

static func _same_number(a: float, b: float) -> bool:
	return a == b or (is_finite(a) and is_finite(b) and is_equal_approx(a,b))

func statistics() -> Dictionary:
	var result := _world.statistics()
	result["consumed"] = consumed
	result["fallback"] = fallback_count
	result["shadow_comparisons"] = comparisons
	result["shadow_mismatches"] = mismatches
	result["motion_comparisons"] = motion_comparisons
	result["motion_mismatches"] = motion_mismatches
	result["motion_fallback"] = motion_fallback
	return result
