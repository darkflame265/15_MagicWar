class_name BattleKnight
extends RefCounted

const MAX_HP := 96.0
const HIT_RADIUS := 20.0
const MOVE_SPEED := 171.0
const SLASH_RANGE := 55.0
const SLASH_POWER := 7.2
const SLASH_WINDUP := 0.30
const SLASH_INTERVAL := 1.4
const WHIRL_RANGE := 95.0
const WHIRL_POWER := 6.8
const WHIRL_WINDUP := 0.65
const WHIRL_COOLDOWN := 8.0
const SLASH_ACTIVE := 0.12
const WHIRL_ACTIVE := 0.28
const SLASH_ARC := PI * 110.0 / 180.0
const BLADE_ROOT := 11.0
const BLADE_RADIUS := 2.0
const MAX_SWEEP_STEP := 0.042
const GUARD_CLEARANCE := 53.0
const ROUTE_INTERVAL := 0.48
const BATTLE_ROUTE_WORK_PER_TICK := 768
const WAYPOINT_TOLERANCE := 11.0
const PLAYER_PURSUIT_REACH := 260.0
const SHIELD_TARGET_PENALTY := 750.0

enum Attack { NONE, SLASH, WHIRL }

class RouteSearch:
	var terrain: FormationCover.RouteGraph
	var terrain_start := 0
	var nodes := PackedVector2Array()
	var distance := PackedFloat32Array()
	var previous := PackedInt32Array()
	var visited := PackedByteArray()
	var guards := PackedVector2Array()
	var outward := Vector2.ZERO
	var candidates: Array[CombatTarget] = []
	var hunting := false
	var source := -1
	var neighbor := 0
	var routes_ready := false
	var candidate := 0
	var approach_node := 0
	var best := INF
	var last := -1
	var attack_point := Vector2.ZERO
	var victim: CombatTarget

var route_search: RouteSearch
var dodge := KnightDodge.new()
var target: CombatTarget
var flank_path := PackedVector2Array()
var _flank_travel := FormationCover.Travel.new()
var path_index := 0
var next_plan := 0.0
var whirl_ready := 0.0
var attack_ready := 0.0
var attack := Attack.NONE
var attack_started := 0.0
var attack_resolves := 0.0
var attack_origin := Vector2.ZERO
var attack_axis := Vector2.RIGHT
var recovery_until := 0.0
var last_swing := Attack.NONE
var swing_at := -10.0
var swing_origin := Vector2.ZERO
var swing_axis := Vector2.RIGHT
var _sweep_progress := -1.0
var _hit_ids: Dictionary[int, bool] = {}
var _swing_cover: FormationCover

func emit_close_pressure(safety: RearSafety, clock: float, unit: BattalionBattle.Soldier) -> void:
	if unit.hp <= 0.0 or clock < maxf(unit.stun_until, unit.blink_until):
		return
	var origin := unit.position if attack == Attack.NONE else attack_origin
	safety.add_pressure(unit, origin, origin, WHIRL_RANGE + 60.0)
	if attack != Attack.NONE and attack_resolves - clock <= 0.20:
		var reach := WHIRL_RANGE if attack == Attack.WHIRL else SLASH_RANGE
		safety.add_pressure(unit, origin, origin, reach, true)
	if attack == Attack.NONE and clock >= recovery_until and unit.velocity.length_squared() > 25.0:
		var predicted := origin + unit.velocity * RearSafety.LOOKAHEAD
		safety.add_pressure(unit, predicted, predicted, WHIRL_RANGE + 20.0)

func interrupt() -> void:
	route_search = null
	attack = Attack.NONE

func advance(battle: BattalionBattle, squad: BattalionBattle.Squad, delta: float, boss: FieldBoss, bullets: BulletField = null) -> void:
	var unit := squad.soldiers[0]
	var clock := battle.clock
	if unit.hp <= 0.0 or clock < unit.stun_until or clock < unit.blink_until:
		interrupt()
		dodge.remaining = 0.0
		_flank_travel.progress_at = -INF
		unit.velocity = Vector2.ZERO
		return
	if dodge.remaining > 0.0:
		dodge.move(battle, squad, unit, delta)
		return
	if dodge.try_start(battle, unit, bullets, boss):
		interrupt()
		_sweep_progress = -1.0
		_flank_travel.progress_at = -INF
		next_plan = clock
		dodge.move(battle, squad, unit, delta)
		return
	var hostile_boss := boss != null and boss.can_be_targeted_by(unit.team)
	if hostile_boss and boss.charge_threatens(unit.position):
		interrupt()
		next_plan = clock
		_move(battle, squad, unit.position + boss.charge_escape(unit.position) * 150.0, delta)
		return
	if attack != Attack.NONE:
		if clock >= attack_resolves:
			_advance_swing(battle, unit, boss, delta)
		return
	if clock < recovery_until:
		return
	if target != null and (not target.can_be_targeted_by(unit.team) or (target is FieldBoss and target != boss)):
		target = null
		flank_path.clear()
		route_search = null
		next_plan = clock
	var guards := _living_guards(battle, unit.team)
	var in_range := target != null and _can_slash(battle, guards, unit.position, target)
	var soldier_target := target as BattalionBattle.Soldier
	if not in_range or soldier_target == null or _target_cost(battle, target) > 0.0:
		var nearby := _exposed_target(battle, unit, guards)
		var following_flank := nearby != null and _is_shield(battle, nearby) and target != null and not _is_shield(battle, target) and path_index < flank_path.size()
		if nearby != null and not following_flank:
			target = nearby
			in_range = true
		elif hostile_boss and _can_slash(battle, guards, unit.position, boss):
			target = boss
			in_range = true
	if in_range:
		route_search = null
		unit.velocity = Vector2.ZERO
		_flank_travel.progress_at = -INF
		next_plan = clock
		if clock >= attack_ready:
			if clock >= whirl_ready and _cluster_size(battle, unit.team, unit.position) >= 3:
				_begin(Attack.WHIRL, unit.position, squad.facing, clock)
			else:
				_begin(Attack.SLASH, unit.position, unit.position.direction_to(target.position), clock)
		return
	if route_search != null or clock >= next_plan:
		if route_search == null and _prefers_local_route(battle.cover, guards) and _keeps_route(battle, unit, guards):
			next_plan = clock + ROUTE_INTERVAL
		elif _plan_engagement(battle, squad, unit, guards, boss):
			next_plan = clock + ROUTE_INTERVAL
	if target == null or path_index >= flank_path.size():
		_move(battle, squad, unit.position, delta)
		_flank_travel.progress_at = -INF
		return
	var goal := flank_path[path_index]
	if not _prefers_local_route(battle.cover, guards):
		_advance_guarded_route(battle, squad, unit, goal, delta, guards)
		return
	var final_leg := path_index == flank_path.size() - 1
	var ignored_guard := target.position if final_leg and _is_shield(battle, target) else Vector2.INF
	# A final waypoint must not count as reached outside the actual engagement radius.
	var tolerance := 3.0 if final_leg else WAYPOINT_TOLERANCE
	if _flank_travel.advance(unit.position, goal, clock, tolerance):
		flank_path.clear()
		next_plan = clock
		unit.velocity = Vector2.ZERO
		return
	if not _safe_path(guards, unit.position, goal, GUARD_CLEARANCE, ignored_guard):
		unit.velocity = Vector2.ZERO
		next_plan = minf(next_plan, clock + ROUTE_INTERVAL)
		return
	if not final_leg and unit.position.distance_squared_to(goal) <= WAYPOINT_TOLERANCE ** 2:
		if _route_clear(battle, guards, unit.position, flank_path[path_index + 1],
				target.position if path_index + 1 == flank_path.size() - 1 and _is_shield(battle, target) else Vector2.INF):
			path_index += 1
		else:
			flank_path.clear()
			next_plan = clock
		return
	_move(battle, squad, goal, delta, guards)

# Keep reevaluating the shield line in battles using standalone terrain segments.
func _prefers_local_route(cover: FormationCover, guards: PackedVector2Array) -> bool:
	return guards.is_empty() or not cover.solid_footprints.is_empty()

func _advance_guarded_route(battle: BattalionBattle, squad: BattalionBattle.Squad, unit: BattalionBattle.Soldier,
		goal: Vector2, delta: float, guards: PackedVector2Array) -> void:
	var clock := battle.clock
	if _flank_travel.advance(unit.position, goal, clock, WAYPOINT_TOLERANCE):
		next_plan = clock
		return
	if not _safe_path(guards, unit.position, goal, GUARD_CLEARANCE):
		unit.velocity = Vector2.ZERO
		next_plan = minf(next_plan, clock + 0.12)
		return
	if path_index == flank_path.size() - 1:
		if not _can_slash(battle, guards, goal, target):
			next_plan = minf(next_plan, clock + 0.12)
		_move(battle, squad, goal, delta, guards)
	elif unit.position.distance_squared_to(goal) <= WAYPOINT_TOLERANCE ** 2 and _route_clear(battle, guards, unit.position, flank_path[path_index + 1]):
		path_index += 1
	else:
		_move(battle, squad, goal, delta, guards)

func _keeps_route(battle: BattalionBattle, unit: BattalionBattle.Soldier, guards: PackedVector2Array) -> bool:
	if target == null or path_index >= flank_path.size():
		return false
	var hunting := unit.team == 1 and battle.individual.pursue_lone_player
	if not _eligible_target(battle, unit, target, hunting):
		return false
	if not _can_slash(battle, guards, flank_path[-1], target):
		return false
	var ignored := target.position if path_index == flank_path.size() - 1 and _is_shield(battle, target) else Vector2.INF
	return _route_clear(battle, guards, unit.position, flank_path[path_index], ignored)

func _exposed_target(battle: BattalionBattle, unit: BattalionBattle.Soldier, guards: PackedVector2Array) -> CombatTarget:
	var best: CombatTarget
	var score := INF
	for enemy in battle.living_targets(1 - unit.team, false):
		var gap := unit.position.distance_to(enemy.position)
		if gap > SLASH_RANGE + enemy.hit_radius + BLADE_RADIUS:
			continue
		var cost := gap + _target_cost(battle, enemy)
		if cost < score and _can_slash(battle, guards, unit.position, enemy):
			best = enemy
			score = cost
	return best

func _is_shield(battle: BattalionBattle, victim: CombatTarget) -> bool:
	var soldier := victim as BattalionBattle.Soldier
	return soldier != null and battle.squads[soldier.squad_index].role == BattalionBattle.Role.SHIELD

func _target_cost(battle: BattalionBattle, victim: CombatTarget) -> float:
	var soldier := victim as BattalionBattle.Soldier
	if soldier == null:
		return 150.0 if victim == battle.player_target else 0.0
	match battle.squads[soldier.squad_index].role:
		BattalionBattle.Role.SHIELD: return SHIELD_TARGET_PENALTY
		BattalionBattle.Role.KNIGHT: return battle.field.size.length() * 2.0
	return 0.0

func _living_guards(battle: BattalionBattle, team: int) -> PackedVector2Array:
	var guards := PackedVector2Array()
	for squad in battle.squads:
		if squad.team == team or squad.role != BattalionBattle.Role.SHIELD:
			continue
		for guard in squad.soldiers:
			if guard.hp > 0.0:
				guards.append(guard.position)
	return guards

# Returns true when the current plan request has completed.
func _plan_engagement(battle: BattalionBattle, order: BattalionBattle.Squad, unit: BattalionBattle.Soldier,
		guards: PackedVector2Array, boss: FieldBoss = null) -> bool:
	if route_search == null:
		var search := RouteSearch.new()
		search.guards = guards
		search.outward = _flank_outward(battle, order)
		search.hunting = unit.team == 1 and battle.individual.pursue_lone_player
		search.candidates = battle.living_targets(1 - unit.team, false)
		if boss != null and boss.can_be_targeted_by(unit.team):
			search.candidates.push_front(boss)
		var only_protected := true
		var has_candidate := false
		for enemy in search.candidates:
			if not _eligible_target(battle, unit, enemy, search.hunting):
				continue
			has_candidate = true
			if enemy is FieldBoss or _target_cost(battle, enemy) < SHIELD_TARGET_PENALTY:
				only_protected = false
			_consider_approach(battle, search, unit.position, 0, 0.0, enemy)
			if search.victim is FieldBoss:
				break
		if search.victim != null and _prefers_local_route(battle.cover, guards) \
				and (only_protected or _target_cost(battle, search.victim) < SHIELD_TARGET_PENALTY):
			_accept_route(search.victim, PackedVector2Array([search.attack_point]))
			return true
		if not has_candidate:
			return true
		search.terrain = battle.cover.flank_route_graph(battle.field.grow(-24.0))
		search.nodes = _route_nodes(battle, unit.position, guards, search.outward)
		search.terrain_start = search.nodes.size()
		search.nodes.append_array(search.terrain.points)
		search.distance.resize(search.nodes.size())
		search.distance.fill(INF)
		search.distance[0] = 0.0
		search.previous.resize(search.nodes.size())
		search.previous.fill(-1)
		search.visited.resize(search.nodes.size())
		search.victim = null
		search.best = INF
		search.last = -1
		route_search = search

	var search := route_search
	var share := maxi(1, floori(float(BATTLE_ROUTE_WORK_PER_TICK) / maxi(1, battle.knights.size())))
	var budget := _expand_routes(battle, search, share)
	if not search.routes_ready or not _score_routes(battle, unit, search, budget):
		return false
	route_search = null
	if search.victim == null or not _eligible_target(battle, unit, search.victim, search.hunting):
		return true
	var path := PackedVector2Array([search.attack_point])
	var last := search.last
	while last > 0:
		if search.nodes[last].distance_squared_to(path[-1]) > 1.0:
			path.append(search.nodes[last])
		last = search.previous[last]
	path.reverse()
	var ignored := search.victim.position if _is_shield(battle, search.victim) and path.size() == 1 else Vector2.INF
	if _can_slash(battle, guards, path[-1], search.victim) and _route_clear(battle, guards, unit.position, path[0], ignored):
		_accept_route(search.victim, path)
	return true

func _accept_route(victim: CombatTarget, path: PackedVector2Array) -> void:
	target = victim
	flank_path = path
	path_index = 0

func _flank_outward(battle: BattalionBattle, order: BattalionBattle.Squad) -> Vector2:
	var facing := Vector2.ZERO
	for squad in battle.squads:
		if squad.team != order.team and squad.role == BattalionBattle.Role.SHIELD and squad.count > 0:
			facing += squad.facing * squad.count
	if facing.length_squared() > 1.0:
		return facing.normalized()
	return Vector2.LEFT if order.team == 0 else Vector2.RIGHT

func _eligible_target(battle: BattalionBattle, unit: BattalionBattle.Soldier, enemy: CombatTarget, hunting: bool) -> bool:
	if not enemy.can_be_targeted_by(unit.team):
		return false
	if enemy == battle.player_target and not hunting and unit.position.distance_squared_to(enemy.position) > PLAYER_PURSUIT_REACH ** 2:
		return false
	return not (hunting and battle.spells != null and enemy == battle.spells.golem_target and not battle.spells.taunts(unit.position))

func _expand_routes(battle: BattalionBattle, search: RouteSearch, budget: int) -> int:
	var cover := battle.cover
	var count := search.nodes.size()
	while budget > 0 and not search.routes_ready:
		if search.source == -1:
			var shortest := INF
			for i in count:
				if search.visited[i] == 0 and search.distance[i] < shortest:
					search.source = i
					shortest = search.distance[i]
			if search.source == -1:
				search.routes_ready = true
				break
			search.visited[search.source] = 1
			search.neighbor = 0
		var from := search.source
		var to := search.neighbor
		search.neighbor += 1
		if search.neighbor == count:
			search.source = -1
		budget -= 1
		if search.visited[to] != 0 or (from == 0 and _flank_travel.avoids(search.nodes[to], battle.clock)):
			continue
		var length := search.distance[from] + search.nodes[from].distance_to(search.nodes[to])
		if length >= search.distance[to]:
			continue
		var clear: bool
		if not cover.solid_footprints.is_empty() and from >= search.terrain_start and to >= search.terrain_start:
			clear = _safe_path(search.guards, search.nodes[from], search.nodes[to], GUARD_CLEARANCE) \
				and cover.static_route_link(search.terrain, from - search.terrain_start, to - search.terrain_start, FormationCover.BODY_CLEARANCE - 1.0)
		else:
			clear = _route_clear(battle, search.guards, search.nodes[from], search.nodes[to])
		if clear:
			search.distance[to] = length
			search.previous[to] = from
	return budget

func _score_routes(battle: BattalionBattle, unit: BattalionBattle.Soldier, search: RouteSearch, budget: int) -> bool:
	while budget > 0 and search.candidate < search.candidates.size():
		var enemy := search.candidates[search.candidate]
		var node := search.approach_node
		budget -= 1
		if _eligible_target(battle, unit, enemy, search.hunting):
			_consider_approach(battle, search, search.nodes[node], node, search.distance[node], enemy)
		search.approach_node += 1
		if search.approach_node == search.nodes.size():
			if search.victim is FieldBoss:
				return true
			search.candidate += 1
			search.approach_node = 0
	return search.candidate == search.candidates.size()

func _consider_approach(battle: BattalionBattle, search: RouteSearch, origin: Vector2, node: int,
		distance: float, enemy: CombatTarget) -> void:
	var cost := distance + _target_cost(battle, enemy)
	if cost >= search.best:
		return
	var shield := _is_shield(battle, enemy)
	var flank := not search.guards.is_empty() and enemy is BattalionBattle.Soldier and not shield
	var guard := _closest_guard(search.guards, enemy.position) if flank else Vector2.ZERO
	if flank and (enemy.position - guard).dot(search.outward) > -8.0:
		return
	var stand_off := SLASH_RANGE - (1.0 if shield else 6.0)
	var approach := enemy.position.move_toward(origin, stand_off) - enemy.position
	for angle in [0.0, -0.65, 0.65]:
		var point := battle._within_field(enemy.position + approach.rotated(angle))
		if flank and (point - guard).dot(search.outward) > -12.0:
			continue
		if node == 0 and _flank_travel.avoids(point, battle.clock):
			continue
		var length := cost + origin.distance_to(point)
		if length >= search.best or not _can_slash(battle, search.guards, point, enemy) \
				or not _route_clear(battle, search.guards, origin, point, enemy.position if shield and not battle.cover.solid_footprints.is_empty() else Vector2.INF):
			continue
		search.best = length
		search.last = node
		search.attack_point = point
		search.victim = enemy
		if angle == 0.0:
			break

func _closest_guard(guards: PackedVector2Array, point: Vector2) -> Vector2:
	var closest := Vector2.ZERO
	var best := INF
	for guard in guards:
		var distance := point.distance_squared_to(guard)
		if distance < best:
			best = distance
			closest = guard
	return closest

func _route_nodes(battle: BattalionBattle, origin: Vector2, guards: PackedVector2Array, outward: Vector2) -> PackedVector2Array:
	var nodes := PackedVector2Array([origin])
	if not guards.is_empty():
		var side := outward.orthogonal()
		var low := Vector2(INF, INF)
		var high := Vector2(-INF, -INF)
		for guard in guards:
			var projection := Vector2(guard.dot(outward), guard.dot(side))
			low = low.min(projection)
			high = high.max(projection)
		var gap := GUARD_CLEARANCE + 14.0
		for lateral in [low.y - gap, high.y + gap]:
			nodes.append(battle._within_field(outward * (high.x + gap) + side * float(lateral)))
			nodes.append(battle._within_field(outward * (low.x - gap) + side * float(lateral)))
	return nodes

func _route_clear(battle: BattalionBattle, guards: PackedVector2Array, from: Vector2, to: Vector2, ignored := Vector2.INF) -> bool:
	if not _safe_path(guards, from, to, GUARD_CLEARANCE, ignored):
		return false
	if battle.cover.solid_footprints.is_empty():
		return battle.cover.walk_target(from, to).is_equal_approx(to)
	return battle.cover.clear_travel(from, to, FormationCover.BODY_CLEARANCE - 1.0)

func _can_slash(battle: BattalionBattle, guards: PackedVector2Array, from: Vector2, enemy: CombatTarget) -> bool:
	var ignored := enemy.position if _is_shield(battle, enemy) else Vector2.INF
	return _in_reach(battle, from, enemy, SLASH_RANGE) and _safe_path(guards, from, enemy.position, 26.0, ignored)

func _safe_path(guards: PackedVector2Array, from: Vector2, to: Vector2, clearance: float, ignored := Vector2.INF) -> bool:
	for guard in guards:
		if guard == ignored:
			ignored = Vector2.INF
			continue
		var near := Geometry2D.get_closest_point_to_segment(guard, from, to)
		if near.distance_squared_to(guard) >= clearance ** 2:
			continue
		if from.distance_squared_to(guard) < clearance ** 2 and (to - from).dot(from - guard) > 0.0:
			continue
		return false
	return true

func _cluster_size(battle: BattalionBattle, team: int, point: Vector2) -> int:
	var total := 0
	for squad in battle.squads:
		if squad.team == team or squad.count == 0:
			continue
		for enemy in squad.soldiers:
			if enemy.can_be_targeted_by(team) and _in_reach(battle, point, enemy, WHIRL_RANGE):
				total += 1
	return total

func _in_reach(battle: BattalionBattle, origin: Vector2, victim: CombatTarget, reach: float) -> bool:
	return origin.distance_squared_to(victim.position) <= (reach + victim.hit_radius + BLADE_RADIUS) ** 2 and battle.cover.firing_obstacle(origin, victim.position) == -1

func _begin(kind: Attack, point: Vector2, axis: Vector2, clock: float) -> void:
	attack = kind
	attack_origin = point
	attack_axis = axis if axis != Vector2.ZERO else Vector2.RIGHT
	attack_started = clock
	attack_resolves = clock + (WHIRL_WINDUP if kind == Attack.WHIRL else SLASH_WINDUP)
	attack_ready = clock + SLASH_INTERVAL
	_sweep_progress = -1.0
	_hit_ids.clear()

func swing_end() -> float:
	return attack_resolves + _active_time(attack)

func _active_time(kind: Attack) -> float:
	return WHIRL_ACTIVE if kind == Attack.WHIRL else SLASH_ACTIVE

func _swing_reach(kind: Attack) -> float:
	return WHIRL_RANGE if kind == Attack.WHIRL else SLASH_RANGE

func _blade_angle(kind: Attack, axis: Vector2, progress: float) -> float:
	var arc := TAU if kind == Attack.WHIRL else SLASH_ARC
	return axis.angle() - (PI * 0.5 if kind == Attack.WHIRL else arc * 0.5) + arc * progress

func _blade_tip(origin: Vector2, direction: Vector2, reach: float) -> Vector2:
	var tip := origin + direction * reach
	return _swing_cover.clip_weapon(origin, tip, BLADE_RADIUS) if _swing_cover != null else tip

func _advance_swing(battle: BattalionBattle, unit: BattalionBattle.Soldier, boss: FieldBoss, delta: float) -> void:
	_swing_cover = battle.cover
	var span := _active_time(attack)
	var progress := clampf((battle.clock - attack_resolves) / span, 0.0, 1.0)
	if battle.clock + 0.000001 >= swing_end():
		progress = 1.0
	if _sweep_progress < 0.0:
		last_swing = attack
		swing_at = attack_resolves
		swing_origin = attack_origin
		swing_axis = attack_axis
		if attack == Attack.WHIRL:
			whirl_ready = swing_at + WHIRL_COOLDOWN
	var range_px := _swing_reach(attack)
	if attack == Attack.WHIRL or _hit_ids.is_empty():
		var victims := battle.living_targets(1 - unit.team, false)
		if boss != null and boss.can_be_targeted_by(unit.team):
			victims.append(boss)
		var from_progress := maxf(0.0, _sweep_progress)
		var angle_span := (TAU if attack == Attack.WHIRL else SLASH_ARC) * (progress - from_progress)
		var steps := maxi(1, ceili(angle_span / MAX_SWEEP_STEP))
		for step in range(0 if _sweep_progress < 0.0 else 1, steps + 1):
			var phase := lerpf(from_progress, progress, float(step) / steps)
			var fraction := clampf(1.0 - (battle.clock - (attack_resolves + span * phase)) / delta, 0.0, 1.0) if delta > 0.0 else 1.0
			var direction := Vector2.from_angle(_blade_angle(attack, attack_axis, phase))
			_test_blade(battle, unit, victims, direction, range_px, fraction)
			if attack == Attack.SLASH and not _hit_ids.is_empty():
				break
	_sweep_progress = progress
	if progress >= 1.0:
		recovery_until = swing_end() + (0.52 if attack == Attack.WHIRL else 0.22)
		interrupt()

func _test_blade(battle: BattalionBattle, unit: BattalionBattle.Soldier, victims: Array[CombatTarget],
		direction: Vector2, reach: float, fraction: float) -> void:
	var root := attack_origin + direction * BLADE_ROOT
	var tip := _blade_tip(attack_origin, direction, reach)
	if attack_origin.distance_squared_to(tip) <= BLADE_ROOT ** 2:
		return
	var first: CombatTarget
	var first_guarded := false
	var closest := INF
	var shield_stop := INF
	var contacts: Dictionary[CombatTarget, Vector2] = {}
	for enemy in victims:
		if not enemy.can_be_targeted_by(unit.team):
			continue
		var center := enemy.position
		var soldier := enemy as BattalionBattle.Soldier
		if soldier != null and soldier.previous != Vector2.ZERO:
			center = soldier.previous.lerp(center, fraction)
		if attack_origin.distance_squared_to(center) > (reach + enemy.hit_radius + BLADE_RADIUS) ** 2:
			continue
		var touch := BulletSimulation.body_contact(root, tip, center, enemy.hit_radius + BLADE_RADIUS)
		if touch == INF:
			continue
		# A body whose hit circle overlaps the wall still needs an open path to the blade.
		if _swing_cover != null and _swing_cover.firing_obstacle(attack_origin, center) >= 0:
			continue
		var guarded := BattleMelee.is_guarding(battle, enemy, attack_origin.direction_to(center))
		if attack == Attack.SLASH:
			if touch < closest:
				first = enemy
				first_guarded = guarded
				closest = touch
		else:
			contacts[enemy] = Vector2(touch, 1.0 if guarded else 0.0)
			if guarded:
				shield_stop = minf(shield_stop, touch)
	if first != null:
		_land_hit(battle, unit, first, SLASH_POWER, root.lerp(tip, closest), direction, first_guarded)
	for enemy: CombatTarget in contacts:
		var detail: Vector2 = contacts[enemy]
		if detail.x <= shield_stop and not _hit_ids.has(enemy.get_instance_id()):
			_land_hit(battle, unit, enemy, WHIRL_POWER, root.lerp(tip, detail.x), direction, detail.y > 0.0)

func _land_hit(battle: BattalionBattle, unit: BattalionBattle.Soldier, enemy: CombatTarget,
		power: float, contact: Vector2, direction: Vector2, guarded: bool) -> void:
	_hit_ids[enemy.get_instance_id()] = true
	BattleMelee.apply_contact(battle, unit, enemy, power, contact, direction, guarded)

func _move(battle: BattalionBattle, squad: BattalionBattle.Squad, goal: Vector2, delta: float, guards := PackedVector2Array()) -> void:
	var unit := squad.soldiers[0]
	var destination := battle.navigation_target(unit, goal)
	var motion := BattleSteering.seek(unit.position, destination, MOVE_SPEED, 12.0)
	unit.velocity = BattleSteering.accelerate(unit.velocity, motion, 1000.0, delta)
	var origin := unit.position
	battle.move_unit_step(unit, delta)
	if not _safe_path(guards, origin, unit.position, GUARD_CLEARANCE):
		unit.position = origin
		unit.velocity = Vector2.ZERO
	squad.center = unit.position
	if unit.velocity.length_squared() > 25.0:
		squad.facing = unit.velocity.normalized()
		squad.side = squad.facing.orthogonal()

func draw(canvas: CanvasItem, point: Vector2, heading: Vector2, color: Color, clock: float, unit: BattalionBattle.Soldier, hit: float) -> void:
	var pose := KnightPose.Pose.IDLE
	var rotation := 0.0
	var forward := heading
	var sword_axis := heading.rotated(0.42)
	var tip := point + sword_axis * 45.0
	var hand := point + sword_axis * BLADE_ROOT
	if attack != Attack.NONE:
		pose = KnightPose.Pose.BRACE
		var phase := clampf((clock - attack_resolves) / _active_time(attack), 0.0, 1.0)
		var start_angle := _blade_angle(attack, attack_axis, 0.0)
		if clock < attack_resolves:
			var windup := smoothstep(attack_started, attack_resolves, clock)
			sword_axis = Vector2.from_angle(lerp_angle(attack_axis.angle() + 0.42, start_angle, windup))
			hand = point + sword_axis * BLADE_ROOT
			tip = hand + sword_axis * lerpf(33.0, 42.0, windup)
			if attack == Attack.WHIRL:
				canvas.draw_arc(attack_origin, WHIRL_RANGE, start_angle, start_angle + TAU, 40, Color(color, 0.14 + windup * 0.22), 1.5, true)
		else:
			sword_axis = Vector2.from_angle(_blade_angle(attack, attack_axis, phase))
			hand = attack_origin + sword_axis * BLADE_ROOT
			tip = _blade_tip(attack_origin, sword_axis, _swing_reach(attack))
		forward = sword_axis if attack == Attack.WHIRL else attack_axis.lerp(sword_axis, 0.56).normalized()
		if clock >= attack_resolves:
			rotation = sin(phase * PI) * 0.18 * sword_axis.x
	elif _sweep_progress >= 0.0 and clock < recovery_until:
		var duration := 0.52 if last_swing == Attack.WHIRL else 0.22
		var blend := smoothstep(recovery_until - duration, recovery_until, clock)
		if blend < 0.55:
			pose = KnightPose.Pose.BRACE
			rotation = 0.11 * swing_axis.x * (1.0 - blend)
		var finish := _blade_angle(last_swing, swing_axis, _sweep_progress)
		sword_axis = Vector2.from_angle(lerp_angle(finish, heading.angle() + 0.42, blend))
		hand = point + sword_axis * BLADE_ROOT
		tip = _blade_tip(point, sword_axis, lerpf(_swing_reach(last_swing), 45.0, blend))
		forward = swing_axis.lerp(heading, blend).normalized()
	var trail_phase := _sweep_progress
	if attack != Attack.NONE and clock >= attack_resolves:
		trail_phase = clampf((clock - attack_resolves) / _active_time(attack), 0.0, 1.0)
	if trail_phase > 0.0:
		_draw_sword_trail(canvas, color, clock, trail_phase)
	if dodge.remaining > 0.0 or (attack == Attack.NONE and clock - dodge.started_at < 0.14):
		pose = KnightPose.Pose.EVADE
		forward = dodge.axis
		sword_axis = forward.rotated(0.62)
		hand = point + sword_axis * BLADE_ROOT
		tip = hand + sword_axis * 34.0
		rotation = forward.x * 0.15
	elif pose == KnightPose.Pose.IDLE and unit.velocity.length_squared() > 35.0 ** 2:
		pose = KnightPose.Pose.STEP if sin(clock * 17.0) >= 0.0 else KnightPose.Pose.IDLE
		rotation = sin(clock * 17.0) * 0.033
	KnightPose.draw_dodge(canvas, point, dodge, unit.team, clock)
	KnightPose.draw_body(canvas, point, forward, pose, unit.team, rotation, hit)
	hand = KnightPose.grip_point(point, forward, pose, rotation)
	if not hand.is_equal_approx(tip):
		sword_axis = hand.direction_to(tip)
	var crossguard := sword_axis.orthogonal()
	canvas.draw_line(hand - sword_axis * 6.0, hand + sword_axis * 3.0, Color("#7c4f3f"), 4.5, true)
	if (tip - hand).dot(sword_axis) > 0.0:
		var blade := PackedVector2Array([hand - crossguard * 2.0, hand + crossguard * 2.0,
			tip - sword_axis * 5.0 + crossguard * 1.5, tip, tip - sword_axis * 5.0 - crossguard * 1.5])
		canvas.draw_colored_polygon(blade, Color("#e1e6ef"))
		canvas.draw_line(hand, tip, Color("#fff9e6"), 1.8, true)
	canvas.draw_line(hand - crossguard * 5.0, hand + crossguard * 5.0, Color("#ffc86c"), 2.5, true)
	KnightPose.draw_cooldown(canvas, point, dodge, clock)

func _draw_sword_trail(canvas: CanvasItem, color: Color, clock: float, phase: float) -> void:
	var duration := _active_time(last_swing)
	var fade := 1.0 - clampf((clock - swing_at - duration) / 0.13, 0.0, 1.0)
	if fade <= 0.0:
		return
	var start := maxf(0.0, phase - (0.30 if last_swing == Attack.WHIRL else 0.50))
	var previous := Vector2.INF
	for index in 15:
		var strength := float(index) / 14.0
		var angle := _blade_angle(last_swing, swing_axis, lerpf(start, phase, strength))
		var point := _blade_tip(swing_origin, Vector2.from_angle(angle), _swing_reach(last_swing))
		if previous != Vector2.INF and previous.distance_squared_to(point) < 22.0 ** 2:
			canvas.draw_line(previous, point, Color(color.lightened(0.52), fade * strength * 0.66), 4.5, true)
		previous = point
