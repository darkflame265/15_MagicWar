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
var use_target_grid := false
var use_native_scores := false
var use_native_army := false
var use_squad_melee := false
# Exact local group candidate sharing. The cache is valid only within a
# contiguous same-team execution block of a single simulation tick.
var use_group_ai := false
var group_fire_stagger := false
var use_group_movement := false
var movement_neighbor_skips := 0
var movement_cooldown_skips := 0
var movement_clear_queries := 0
const GROUP_CELL := 128.0
const GROUP_RADIUS := GROUP_CELL*0.7071067811865476
const GROUP_MIN_TARGETS := 128
var group_min_targets := GROUP_MIN_TARGETS
class GroupPlan:
	var witness: CombatTarget
	var source: Array
	var candidates: Array[CombatTarget] = []
class GroupIndex:
	var grid: RefCounted
	var source: Array
	var specials := PackedInt32Array()
	var max_radius := 0.0
var _group_plans := {}
var _group_indices: Array[GroupIndex] = [GroupIndex.new(),GroupIndex.new()]
var _group_team := -1
var group_builds := 0
var group_hits := 0
var group_fallbacks := 0
var group_candidates_saved := 0
var group_build_checks := 0
var group_index_entries := 0
var group_melee_checks := 0
var group_fire_offsets := 0

func begin_group_phase(team: int) -> void:
	_group_team = team
	_group_plans.clear()
	for index in _group_indices:
		index.source = []
		index.specials.clear()

func _group_key(unit: BattalionBattle.Soldier) -> Vector3i:
	# Ordinary archer/mage scoring has the same range and cost rules.
	var role := BattalionBattle.Role.RANGED if unit.field_role==BattalionBattle.Role.MAGE else unit.field_role
	return Vector3i(floori(unit.position.x/GROUP_CELL),floori(unit.position.y/GROUP_CELL),role)

func _group_eligible(battle: BattalionBattle,unit: BattalionBattle.Soldier,source: Array) -> bool:
	return use_group_ai and battle._ai_targets_valid and _group_team==unit.team and source.size()>=group_min_targets and not unit.pursuit_assigned and unit.field_role in [BattalionBattle.Role.SKELETON,BattalionBattle.Role.RANGED,BattalionBattle.Role.MAGE]

func _group_index(source: Array, melee: bool) -> GroupIndex:
	var index := _group_indices[int(melee)]
	if is_same(index.source,source):
		return index
	if index.grid==null:
		if not ClassDB.class_exists("ArmySpatialGrid"):
			return null
		index.grid=ClassDB.instantiate("ArmySpatialGrid") as RefCounted
	index.source=source
	index.specials.clear()
	index.max_radius=0.0
	var points := PackedVector2Array()
	var teams := PackedInt32Array()
	points.resize(source.size())
	teams.resize(source.size())
	for i in source.size():
		var target: CombatTarget = source[i]
		points[i]=target.position
		if target is BattalionBattle.Soldier:
			teams[i]=target.team
			index.max_radius=maxf(index.max_radius,target.hit_radius)
		else:
			# Player, golem and boss always retained in original order.
			teams[i]=-1
			index.specials.append(i)
	index.grid.rebuild(points,teams)
	group_index_entries+=source.size()
	return index

func group_candidates(battle: BattalionBattle,unit: BattalionBattle.Soldier,source: Array,melee: bool,reach: float = 0.0) -> Array:
	if not _group_eligible(battle,unit,source):
		return source
	# With firing obstructions, the safe bound is too broad to justify
	# building a ranged group index. Keep exact original target selection.
	if not melee and battle.cover!=null and not battle.cover.ruins.is_empty():
		return source
	var key := _group_key(unit)
	var plan: GroupPlan = _group_plans.get(key)
	if plan!=null and (not is_same(plan.source,source) or not plan.witness.can_be_targeted_by(unit.team)):
		_group_plans.erase(key)
		plan=null
		group_fallbacks+=1
	if plan==null:
		var index := _group_index(source,melee)
		if index==null:
			return source
		var center := (Vector2(key.x,key.y)+Vector2(0.5,0.5))*GROUP_CELL
		var witness: CombatTarget
		# A single valid ordinary target gives a rigorous upper bound.
		# Native spatial query avoids a full GDScript scan for every group.
		for radius: float in [192.0,384.0,768.0,1536.0]:
			var local: PackedInt32Array = index.grid.within(1-unit.team,center,radius)
			var best := INF
			group_build_checks+=local.size()
			for i in local:
				var other: CombatTarget = source[i]
				if not other.can_be_targeted_by(unit.team):
					continue
				var score := center.distance_squared_to(other.position)
				if score<best:
					best=score
					witness=other
			if witness!=null:
				break
		if witness==null:
			group_fallbacks+=1
			return source
		var far := center.distance_to(witness.position)+GROUP_RADIUS
		var bound: float
		if melee:
			bound=far-witness.hit_radius+index.max_radius+GROUP_RADIUS
		else:
			var reach_sq := reach*reach
			var upper := far*far
			if far>reach:
				upper+=reach_sq
			var limit_sq := upper if upper<reach_sq else maxf(reach_sq,upper-reach_sq)
			bound=sqrt(limit_sq)+GROUP_RADIUS
		var found: PackedInt32Array = index.grid.within(1-unit.team,center,bound+0.05)
		group_build_checks+=found.size()
		found.append_array(index.specials)
		found.sort()
		plan=GroupPlan.new()
		plan.witness=witness
		plan.source=source
		for i in found:
			plan.candidates.append(source[i])
		_group_plans[key]=plan
		group_builds+=1
	if plan.candidates.size()>=source.size():
		return source
	group_hits+=1
	group_candidates_saved+=source.size()-plan.candidates.size()
	return plan.candidates

static func initial_fire_offset(unit: BattalionBattle.Soldier) -> float:
	return float(posmod(unit.squad_index*7+floori(unit.squad_index/6.0)+unit.formation_index,6))/60.0
var use_squad_motion := false
var use_native_approach := false
var use_local_query_reuse := false
var _squad_targets := {}
var _squad_origins := PackedVector2Array()
var _squad_units: Array[BattalionBattle.Soldier] = []
var _enemy_points := PackedVector2Array()
var _enemy_radii := PackedFloat64Array()
var squad_batches := 0
var squad_queries := 0
var approach_batches := 0
var local_queries_skipped := 0
var squad_motion_batches := 0
var squad_motion_queries := 0
var _motion_slots: Dictionary[BattalionBattle.Soldier,int] = {}
var _motion_points := PackedVector2Array()
var _motion_eligible := PackedInt32Array()

func prepare_squad_motion(battle: BattalionBattle, order: BattalionBattle.Squad) -> void:
	_motion_slots.clear()
	var campaign := battle.use_campaign_native_motion
	if not (use_squad_motion or campaign) or _native_queries == null or (battle.boss_target != null and not campaign) or battle._collect_legion_motion or (campaign and (battle.crowd_spacing or not battle.cover.ruins.is_empty() or not battle.cover.solid_footprints.is_empty())) or (order.role != BattalionBattle.Role.SKELETON and not (campaign and order.role==BattalionBattle.Role.GIANT_SKELETON)) or order.soldiers.size() < (12 if campaign else 4):
		return
	_motion_points.resize(order.soldiers.size())
	_motion_eligible.resize(order.soldiers.size())
	for i in order.soldiers.size():
		var unit := order.soldiers[i]
		_motion_slots[unit] = i
		_motion_points[i] = unit.position
		# The original separation loop includes inactive living allies.
		_motion_eligible[i] = int(unit.hp > 0.0 and not unit.deployment_pending)
	if not _native_queries.begin_melee_motion(_motion_points,_motion_eligible):
		_motion_slots.clear()
		return
	squad_motion_batches += 1

func squad_motion_velocity(unit: BattalionBattle.Soldier, waypoint: Vector2, speed: float, delta: float, spacing: float) -> Vector2:
	if not _motion_slots.has(unit):
		return Vector2.INF
	var velocity: Vector2 = _native_queries.melee_motion_velocity(_motion_slots[unit],unit.velocity,waypoint,speed,delta,spacing)
	if velocity.is_finite():
		squad_motion_queries += 1
	return velocity

func sync_squad_motion(unit: BattalionBattle.Soldier) -> void:
	if _motion_slots.has(unit):
		var slot: int = _motion_slots[unit]
		# Keep subsequent units' separation queries at the same live positions
		# as the original sequential simulation.
		if _motion_points[slot] != unit.position or _motion_eligible[slot] != int(unit.hp > 0.0 and not unit.deployment_pending):
			_motion_points[slot] = unit.position
			_motion_eligible[slot] = int(unit.hp > 0.0 and not unit.deployment_pending)
			_native_queries.update_melee_member(slot,unit.position,_motion_eligible[slot] != 0)

func finish_squad_motion() -> void:
	_motion_slots.clear()

# A single squad acts sequentially. Opposing ordinary bodies do not move from
# melee damage; bosses and summoned bodies retain the original live query.
func prepare_squad_melee(battle: BattalionBattle, order: BattalionBattle.Squad) -> void:
	_squad_targets.clear()
	if not use_squad_melee or _native_queries == null or order.role != BattalionBattle.Role.SKELETON or battle.boss_target != null:
		return
	var enemies := battle.melee_targets(1-order.team)
	if enemies.size() < 16:
		return
	for enemy in enemies:
		if not enemy is BattalionBattle.Soldier and enemy != battle.player_target:
			return
	_squad_units.clear()
	_squad_origins.clear()
	for unit in order.soldiers:
		if unit.skeleton != null and unit.active and unit.hp > 0.0 and not unit.deployment_pending and unit.skeleton.needs_target_plan(battle.clock,unit):
			_squad_units.append(unit)
			_squad_origins.append(unit.position)
	if _squad_units.size() < 2:
		return
	_enemy_points.resize(enemies.size())
	_enemy_radii.resize(enemies.size())
	for i in enemies.size():
		_enemy_points[i] = enemies[i].position
		_enemy_radii[i] = enemies[i].hit_radius
	var choices: PackedInt32Array = _native_queries.melee_targets_batch(_squad_origins,_enemy_points,_enemy_radii)
	if choices.size() != _squad_units.size():
		return
	squad_batches += 1
	squad_queries += choices.size()
	for i in choices.size():
		if choices[i] >= 0 and choices[i] < enemies.size():
			_squad_targets[_squad_units[i]] = enemies[choices[i]]

func finish_squad_melee() -> void:
	_squad_targets.clear()
	_squad_units.clear()

func squad_melee_target(unit: BattalionBattle.Soldier) -> CombatTarget:
	return _squad_targets.get(unit) as CombatTarget

func approach_scores(origin: Vector2, candidates: PackedVector2Array, reserved: PackedVector2Array, spacing: float) -> PackedFloat64Array:
	if not use_native_approach or _native_queries == null:
		return PackedFloat64Array()
	var scores: PackedFloat64Array = _native_queries.approach_scores(origin,candidates,reserved,spacing)
	if scores.size() == candidates.size():
		approach_batches += 1
	return scores
var _army: RefCounted
var _army_objects: Array[CombatTarget] = []
var _army_keys := PackedInt64Array()
var _army_points := PackedVector2Array()
var _army_motions := PackedVector2Array()
var _army_state := PackedVector4Array()
var _army_roles := PackedInt32Array()
var _army_radii := PackedFloat64Array()
var _melee_ids: Array[PackedInt64Array] = [PackedInt64Array(),PackedInt64Array()]
var _melee_sources: Array[Array] = [[],[]]


var _native_queries: RefCounted
var _score_points := PackedVector2Array()
var _score_flags := PackedInt32Array()

func _init() -> void:
	if ClassDB.class_exists("ArmySimulation"):
		_army = ClassDB.instantiate("ArmySimulation") as RefCounted
	if ClassDB.class_exists("ArmyQueries"):
		_native_queries = ClassDB.instantiate("ArmyQueries") as RefCounted

var target_grid := preload("res://battlefield/army/target_query_grid.gd").new()
var candidate_checks := 0
var query_count := 0
var pursue_lone_player := false
var _targets: Array[Array] = [[], []]
var _fallback_player := CombatTarget.new()
var _frontline := PackedInt32Array([0, 0])
var use_role_index := false
var _escort_targets: Array[Array] = [[],[]]
var _guard_targets: Array[Array] = [[],[]]


func prepare(battle: BattalionBattle, player: Vector2, player_hp: float, living: Variant = null) -> void:
	active = true
	for targets in _targets:
		targets.clear()
	_frontline.fill(0)
	for team in 2:
		_escort_targets[team].clear()
		_guard_targets[team].clear()
	if living == null:
		for order in battle.squads:
			for unit in order.soldiers:
				if unit.can_be_targeted_by(1 - unit.team):
					_index_target(unit)
	else:
		for unit: BattalionBattle.Soldier in living:
			_index_target(unit)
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
	if use_native_army and _army != null:
		_sync_native_army(battle)
	if use_target_grid and maxi(_targets[0].size(),_targets[1].size()) >= 24:
		target_grid.rebuild(_targets)
	else:
		target_grid.clear()

func _index_target(unit: BattalionBattle.Soldier) -> void:
	_targets[unit.team].append(unit)
	if use_role_index:
		if unit.field_role in [BattalionBattle.Role.SHIELD,BattalionBattle.Role.RANGED,BattalionBattle.Role.MAGE,BattalionBattle.Role.KNIGHT]:
			_escort_targets[unit.team].append(unit)
		if _ranged(unit) or unit.field_role == BattalionBattle.Role.CLERIC:
			_guard_targets[unit.team].append(unit)
	if unit.field_role == BattalionBattle.Role.SHIELD and not unit.pursuit_assigned:
		_frontline[unit.team] += 1

# One native copy per physics tick, not one packed allocation per target query.
func _sync_native_army(battle: BattalionBattle) -> void:
	var count := _targets[0].size()+_targets[1].size()
	_army_objects.resize(count)
	_army_keys.resize(count)
	_army_points.resize(count)
	_army_motions.resize(count)
	_army_state.resize(count)
	_army_roles.resize(count)
	_army_radii.resize(count)
	var slot := 0
	_melee_sources[0] = []
	_melee_sources[1] = []
	var player := battle.player_target if battle.player_target != null else _fallback_player
	var golem := battle.spells.golem_target if battle.spells != null else null
	for team in 2:
		for target: CombatTarget in _targets[team]:
			var unit := target as BattalionBattle.Soldier
			var flags := int(target == player) | (2 if target == golem else 0)
			_army_objects[slot] = target
			_army_keys[slot] = target.get_instance_id()
			_army_points[slot] = target.position
			_army_motions[slot] = unit.velocity if unit != null else Vector2.ZERO
			_army_state[slot] = Vector4(target.hp,target.max_hp,team,flags)
			_army_roles[slot] = unit.field_role if unit != null else -1
			_army_radii[slot] = target.hit_radius
			slot += 1
	_army.sync(_army_keys,_army_points,_army_motions,_army_state,_army_roles,_army_radii)

func sync_moved(target: CombatTarget) -> void:
	if use_target_grid:
		target_grid.moved(target)
	if use_native_army and _army != null:
		_army.move(target.get_instance_id(),target.position)

func native_melee_separation(unit: BattalionBattle.Soldier, allies: Array, spacing: float) -> Vector2:
	if not use_native_army or _army == null:
		return Vector2.INF
	var ids := PackedInt64Array()
	for ally: BattalionBattle.Soldier in allies:
		if ally == unit or ally.hp <= 0.0 or ally.deployment_pending:
			continue
		if not ally.active:
			return Vector2.INF
		ids.append(ally.get_instance_id())
	return _army.melee_separation(unit.position,spacing,ids)

func native_melee_target(unit: BattalionBattle.Soldier, enemies: Array[CombatTarget]) -> CombatTarget:
	if not use_native_army or _army == null or enemies.is_empty():
		return null
	var team := 1-unit.team
	if not is_same(_melee_sources[team],enemies):
		_melee_sources[team] = enemies
		var ids := PackedInt64Array()
		for enemy in enemies:
			ids.append(enemy.get_instance_id())
		_melee_ids[team] = ids
	var choice: int = _army.melee_target(unit.position,_melee_ids[team])
	return enemies[choice] if choice >= 0 and choice < enemies.size() else null

func _score_native_army(battle: BattalionBattle, unit: BattalionBattle.Soldier, player: CombatTarget, ranged: bool, reach: float) -> Array:
	var taunting := battle.spells != null and battle.spells.taunts(unit.position)
	var ranks: PackedFloat64Array = _army.rank_targets(1-unit.team,unit.position,ranged,reach,taunting)
	var best: CombatTarget
	var best_score := INF
	var best_index := 2147483647
	var reach_sq := reach*reach
	query_count += 1
	for row in range(0,ranks.size(),3):
		var index := int(ranks[row])
		var score := ranks[row+1]
		if score > best_score:
			break
		var target := _army_objects[index]
		candidate_checks += 1
		if not target.can_be_targeted_by(unit.team):
			continue
		if ranged and ranks[row+2] < reach_sq and battle.cover != null and battle.cover.firing_obstacle(unit.position,target.position) >= 0:
			score += reach_sq
		if score < best_score or (score == best_score and index < best_index):
			best = target
			best_score = score
			best_index = index
	return [best,best_score]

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
	if battle.director.enabled:
		advance_directed(battle,order,unit,delta,bullets)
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
		var plan_started: int = battle.performance.stamp() if battle.performance!=null and battle.performance.deep_ai else 0
		unit.personal_goal = _plan_position(battle, unit, target, obstruction)
		if plan_started!=0:
			battle.performance.record("detail_individual_plan_position",plan_started)
		if unit.field_role == BattalionBattle.Role.SHIELD:
			var incoming := bullets.incoming_direction(unit.position, unit.team)
			unit.guard_threat_facing = incoming.normalized() if incoming.length_squared() >= 1.5 else Vector2.ZERO
	if unit.steering_group == battle._tick % BattalionBattle.STEERING_GROUPS:
		battle._update_steering(unit)
	var goal := unit.personal_goal if unit.personal_goal != Vector2.INF else unit.position
	var charge := battle.boss_target != null and unit.team == 0 and battle.boss_target.charge_threatens(unit.position)
	var escaping := battle.clock < unit.close_escape_until
	var local_hazard := Vector2.INF
	var local_hazard_checked := false
	if unit.field_role == BattalionBattle.Role.CLERIC:
		var hazard := battle.rear_safety.threat(battle, unit.team, unit.position, unit.position)
		local_hazard = hazard
		local_hazard_checked = true
		if unit.undead:
			goal = battle.grave_priests.advance_member(battle, unit, goal, hazard != Vector2.INF or charge)
		else:
			battle.clerics.advance_member(battle, order, unit, true, hazard)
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
			if obstruction < 0:
				if not local_hazard_checked:
					local_hazard = battle.rear_safety.threat(battle,unit.team,unit.position,unit.position)
					local_hazard_checked = true
				if local_hazard == Vector2.INF:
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
	if battle.crowd_spacing and (not unit.ward_points.is_empty() or unit.heal_at>=0.0):
		separation = Vector2.ZERO
	var move_started: int = battle.performance.stamp() if battle.performance!=null and battle.performance.deep_ai else 0
	var waypoint := battle.navigation_target(unit, goal)
	if not escaping and not charge and (ranged or unit.field_role == BattalionBattle.Role.CLERIC):
		# No threat of any kind on a point implies no imminent threat there.
		var known_clear := (use_local_query_reuse or use_group_movement) and ranged and local_hazard_checked and local_hazard == Vector2.INF and waypoint == unit.position
		if known_clear:
			local_queries_skipped += 1
			if use_group_movement:
				movement_clear_queries+=1
		if not known_clear and battle.rear_safety.threat(battle, unit.team, unit.position, waypoint, false, true) != Vector2.INF:
			waypoint = unit.position
			separation = Vector2.ZERO
	if not battle.crowd_spacing and ranged and goal.is_equal_approx(unit.position) and target != null and not escaping and not charge:
		if obstruction == OBSTRUCTION_UNCHECKED:
			obstruction = battle.cover.firing_obstacle(unit.position, target.position)
		if obstruction < 0:
			separation = Vector2.ZERO
	battle._steer_toward(unit, waypoint, speed, delta, separation)
	if move_started!=0:
		battle.performance.record("detail_individual_movement",move_started)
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
		var fire_started: int = battle.performance.stamp() if battle.performance!=null and battle.performance.deep_ai else 0
		battle.advance_mobile_fire(order, unit, target.attack_center(), _reach(unit), bullets, lead)
		if fire_started!=0:
			battle.performance.record("detail_individual_fire",fire_started)
	else:
		SoldierFire.cancel_mobile(unit)
	if ranged:
		update_ranged_facing(unit, target if has_target else null, battle.clock)

# Command execution keeps the authoritative shot/treatment/collision paths.
func advance_directed(battle: BattalionBattle, order: BattalionBattle.Squad, unit: BattalionBattle.Soldier, delta: float, bullets: BulletField) -> void:
	var target: CombatTarget = battle.director.target_for(unit)
	# Honor established pursuit and taunt gameplay without a private target scan.
	if unit.team==1 and battle.spells!=null and battle.spells.taunts(unit.position):
		target=battle.spells.golem_target
	elif unit.team==1 and (unit.pursuit_assigned or pursue_lone_player) and battle.player_target!=null and battle.player_target.can_be_targeted_by(unit.team):
		target=battle.player_target
	unit.personal_target=weakref(target) if target!=null else null
	var ranged := _ranged(unit)
	var goal: Vector2 = battle.director.goal_for(battle,unit,target,_reach(unit))
	var speed := 145.0
	var escaping := false
	if unit.field_role==BattalionBattle.Role.CLERIC:
		var hazard := battle.rear_safety.threat(battle,unit.team,unit.position,unit.position)
		if unit.undead:
			goal=battle.grave_priests.advance_member(battle,unit,goal,hazard.is_finite())
		else:
			battle.clerics.advance_member(battle,order,unit,true,hazard)
			if unit.heal_patient!=null:
				if unit.heal_at<0.0 and unit.heal_position!=Vector2.ZERO:
					goal=unit.heal_position
				else:
					goal=unit.heal_patient.position.move_toward(unit.position,ClericAi.HEAL_FOLLOW_STOP) if unit.position.distance_to(unit.heal_patient.position)>ClericAi.HEAL_FOLLOW_START else unit.position
		if hazard.is_finite():
			goal=unit.position+hazard.direction_to(unit.position)*150.0
			escaping=true
		if unit.grave_target!=null or unit.heal_patient!=null:
			speed=ClericAi.HEAL_FOLLOW_SPEED
	elif unit.field_role==BattalionBattle.Role.SHIELD:
		if unit.guard_threat_facing!=Vector2.ZERO:
			unit.guard_facing=unit.guard_threat_facing
		elif target!=null:
			unit.guard_facing=unit.position.direction_to(target.position)
	elif ranged and battle.clock<unit.close_escape_until:
		goal=unit.close_goal
		escaping=true
	if battle.boss_target!=null and unit.team==0:
		if battle.boss_target.charge_threatens(unit.position):
			goal=unit.position+battle.boss_target.charge_escape(unit.position)*160.0
			escaping=true
		if battle.boss_army_combat:
			var hazard_goal: Vector2=battle.director.boss_escape(battle,unit)
			if hazard_goal.is_finite():
				goal=hazard_goal
				escaping=true
	if unit.grave_cast_at<INF and not escaping:
		unit.velocity=Vector2.ZERO
		goal=unit.position
	if unit.personal_move_bounds.has_area():
		goal=goal.clamp(unit.personal_move_bounds.position,unit.personal_move_bounds.end)
	if not (battle.director.execution_enabled and battle.director.spacing_enabled) and unit.steering_group==battle._tick%BattalionBattle.STEERING_GROUPS:
		battle._update_steering(unit)
	if battle.director.resident_enabled and not escaping and unit.field_role==BattalionBattle.Role.CLERIC and goal==unit.position and unit.velocity==Vector2.ZERO and battle.director._terrain_empty and battle.field.grow(-maxf(24.0,unit.movement_clearance)).has_point(unit.position):
		unit.personal_goal=goal
		battle.director.idle_skips+=1
		return
	var waypoint: Vector2=battle.navigation_target(unit,battle._within_field(goal)) if escaping else battle.director.waypoint_for(battle,unit,battle._within_field(goal))
	var separation:=Vector2.ZERO if escaping or goal==unit.position or unit.grave_cast_at<INF else unit.push*2.5
	unit.personal_goal=goal
	# Support casting and emergency movement remain synchronous. Ordinary
	# movement and subsequent ranged release share one authoritative phase.
	var idle_support: bool=battle.director.resident_enabled and unit.field_role==BattalionBattle.Role.CLERIC and unit.heal_patient==null and unit.grave_target==null and unit.grave_cast_at==INF
	if not escaping and (unit.field_role!=BattalionBattle.Role.CLERIC or idle_support) and battle.director.queue_move(battle,unit,waypoint,speed,separation):
		if ranged:
			battle.director.queue_fire(unit,target,_reach(unit))
		return
	battle._steer_toward(unit,waypoint,speed,delta,separation)
	if ranged:
		if target!=null and not escaping:
			battle.advance_mobile_fire(order,unit,target.attack_center(),_reach(unit),bullets,target==battle.player_target)
		else:
			SoldierFire.cancel_mobile(unit)
		update_ranged_facing(unit,target,battle.clock)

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
	if battle.performance == null or not battle.performance.campaign_detail:
		return _choose_target_impl(battle,unit)
	var started: int = battle.performance.stamp()
	var target := _choose_target_impl(battle,unit)
	battle.performance.record("campaign_target_search",started)
	return target

func _choose_target_impl(battle: BattalionBattle, unit: BattalionBattle.Soldier) -> CombatTarget:
	var player := battle.player_target if battle.player_target != null else _fallback_player
	if pursue_lone_player and player.can_be_targeted_by(unit.team):
		if battle.spells != null and battle.spells.taunts(unit.position):
			return battle.spells.golem_target
		return player
	if unit.pursuit_assigned and player in _targets[0] and player.can_be_targeted_by(unit.team):
		return player
	var ranged := _ranged(unit)
	var reach := _reach(unit)
	if use_native_army and _army != null and _army.size() == _army_objects.size() and not _army_objects.is_empty():
		return _score_native_army(battle,unit,player,ranged,reach)[0]
	var candidates: Array = _targets[1-unit.team]
	if battle.native_world.enabled:
		var phase_target: CombatTarget = battle.native_world.candidate(unit,false)
		if phase_target != null:
			if battle.native_world.shadow:
				var reference := _score_targets(battle,unit,player,ranged,reach,candidates)
				battle.native_world.verify(phase_target,reference[0])
				return reference[0]
			query_count += 1
			return phase_target
	if use_target_grid and candidates.size() >= 24:
		var radius := maxf(240.0,reach)
		var local := target_grid.within(1-unit.team,unit.position,radius)
		var nearby_result := _score_targets(battle,unit,player,ranged,reach,local)
		if nearby_result[0] != null and float(nearby_result[1]) < 0.55*radius*radius:
			return nearby_result[0]
	var shared := group_candidates(battle,unit,candidates,false,reach) if use_group_ai and ranged else candidates
	var result := _score_targets(battle,unit,player,ranged,reach,shared)
	return result[0]

func _score_targets(battle: BattalionBattle, unit: BattalionBattle.Soldier, player: CombatTarget, ranged: bool, reach: float, candidates: Array) -> Array:
	var best: CombatTarget
	var best_score := INF
	query_count += 1
	candidate_checks += candidates.size()
	if use_native_scores and _native_queries != null and candidates.size() >= 8:
		return _score_targets_native(battle,unit,player,ranged,reach,candidates)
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

# Preserve original candidate order and exact live obstruction rules.
func _score_targets_native(battle: BattalionBattle, unit: BattalionBattle.Soldier, player: CombatTarget, ranged: bool, reach: float, candidates: Array) -> Array:
	_score_points.resize(candidates.size())
	_score_flags.resize(candidates.size())
	var taunting := battle.spells != null and battle.spells.taunts(unit.position)
	for index in candidates.size():
		var enemy: CombatTarget = candidates[index]
		_score_points[index] = enemy.position
		var flags := 0 if enemy.can_be_targeted_by(unit.team) else 4
		if enemy == player:
			flags |= 1
		if taunting and enemy == battle.spells.golem_target:
			flags |= 2
		_score_flags[index] = flags
	var scores: PackedFloat64Array = _native_queries.target_scores(unit.position,_score_points,_score_flags,ranged,reach)
	var best: CombatTarget
	var best_score := INF
	var reach_sq := reach*reach
	for index in candidates.size():
		var score := scores[index*2]
		if score < 0.0 or score >= best_score:
			continue
		var enemy: CombatTarget = candidates[index]
		if ranged and scores[index*2+1] < reach_sq and battle.cover != null and battle.cover.firing_obstacle(unit.position,enemy.position) >= 0:
			score += reach_sq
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

	# Replace the nearest-neighbor follow goal with a bounded reservation for
	# normal clear ranged fire. Existing retreat/cover posts return above.
	if battle.crowd_spacing and _ranged(unit) and not unit.personal_fallback.is_finite() and not unit.rear_post.is_finite():
		return battle.reserve_ranged_post(unit,desired,target,forward,reach)
	# The original result was discarded beyond 70 px; don't scan the grid.
	if use_group_movement and desired.distance_squared_to(unit.position)>=70.0**2:
		movement_neighbor_skips+=1
		return desired
	var nearest := _neighbor_goal(battle, unit, forward)
	if nearest != Vector2.INF and desired.distance_squared_to(unit.position) < 70.0 ** 2:
		desired += (nearest - unit.position).limit_length(44.0) * 0.65
	return desired

func _guard_post(battle: BattalionBattle, unit: BattalionBattle.Soldier, forward: Vector2, gap: float) -> Vector2:
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		return _guard_post_ai_impl(battle, unit, forward, gap)
	var started: int = profile.ai_stamp()
	var result: Vector2 = _guard_post_ai_impl(battle, unit, forward, gap)
	profile.ai_record("defense_guard_post",started)
	return result

func _guard_post_ai_impl(battle: BattalionBattle, unit: BattalionBattle.Soldier, forward: Vector2, gap: float) -> Vector2:
	if unit.pursuit_assigned:
		return unit.position + forward * clampf(gap - 200.0, -100.0, 105.0)
	var protected_unit: BattalionBattle.Soldier
	var nearest := SUPPORT_REACH ** 2
	var candidates: Array = target_grid.within(unit.team,unit.position,SUPPORT_REACH) if use_target_grid and _targets[unit.team].size() >= 24 else (_guard_targets[unit.team] if use_role_index else _targets[unit.team])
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
	# The neighbor result cannot influence a guard moving 70px or more.
	var neighbor := Vector2.INF if use_group_movement and absf(advance)>=70.0 else _neighbor_goal(battle, unit, forward)
	if neighbor.is_finite() and absf(advance) < 70.0:
		var side := forward.orthogonal()
		post += side * clampf((neighbor - unit.position).dot(side) * 0.65, -28.0, 28.0)
	return post

func _exposed_post(battle: BattalionBattle, unit: BattalionBattle.Soldier, hazard: Vector2, gap: float) -> Vector2:
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		return _exposed_post_ai_impl(battle, unit, hazard, gap)
	var started: int = profile.ai_stamp()
	var result: Vector2 = _exposed_post_ai_impl(battle, unit, hazard, gap)
	profile.ai_record("defense_fallback_post",started)
	return result

func _exposed_post_ai_impl(battle: BattalionBattle, unit: BattalionBattle.Soldier, hazard: Vector2, gap: float) -> Vector2:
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
	var candidates: Array = _escort_targets[unit.team] if use_role_index else _targets[unit.team]
	for ally in candidates:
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
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		return _neighbor_goal_ai_impl(battle, unit, forward)
	var started: int = profile.ai_stamp()
	var result: Vector2 = _neighbor_goal_ai_impl(battle, unit, forward)
	profile.ai_record("movement_neighbor_goal",started)
	return result

func _neighbor_goal_ai_impl(battle: BattalionBattle, unit: BattalionBattle.Soldier, forward: Vector2) -> Vector2:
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
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		return _clear_ranged_target_ai_impl(battle, unit)
	var started: int = profile.ai_stamp()
	var result: CombatTarget = _clear_ranged_target_ai_impl(battle, unit)
	profile.ai_record("attack_alternate_target",started)
	return result

func _clear_ranged_target_ai_impl(battle: BattalionBattle, unit: BattalionBattle.Soldier) -> CombatTarget:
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
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		return _firing_post_ai_impl(battle, unit, target, wall)
	var started: int = profile.ai_stamp()
	var result: Vector2 = _firing_post_ai_impl(battle, unit, target, wall)
	profile.ai_record("movement_firing_post",started)
	return result

func _firing_post_ai_impl(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget, wall: int) -> Vector2:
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
	if not battle.claim_firing_post_search():
		# Retry on the next physics tick. Never mark a deferred search as a failed route.
		unit.personal_plan_at = now
		return Vector2.INF
	unit.rear_post_retry = now + REAR_SEARCH_INTERVAL + float(unit.steering_group % 4) * 0.035
	unit.rear_post = Vector2.INF
	var limit := 112.0 if age < 0.5 else (240.0 if age < 1.5 else 480.0)
	if age >= 2.5:
		limit = battle.field.size.length()
	var best := Vector2.INF
	var score := INF
	# Both passes use identical terrain candidates; generate once.
	var positions := battle.cover.expanded_firing_positions(origin, target.position, wall, limit, clearance, area, reach)
	for candidate in positions:
		var point := candidate.clamp(area.position + Vector2.ONE, area.end - Vector2.ONE)
		var distance := origin.distance_to(point)
		# Final cost is >= distance; strict tie policy is unchanged.
		if use_group_movement and distance >= score:
			continue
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
		for point in positions:
			if not area.has_point(point) or origin.distance_to(point) < 32.0 or unit.travel.avoids(point, now):
				continue
			if now < unit.rear_failed_until and point.distance_squared_to(unit.rear_failed_post) < 32.0 ** 2:
				continue
			var cost := point.distance_to(target.position) + origin.distance_to(point) * 0.25
			if use_group_movement and cost >= score:
				continue
			if not battle.cover.clear_travel(origin, point, unit.movement_clearance) or not battle.cover.outside_ruins(point, point, clearance).is_equal_approx(point):
				continue
			if battle.rear_safety.threat(battle, unit.team, origin, point) != Vector2.INF:
				continue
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
