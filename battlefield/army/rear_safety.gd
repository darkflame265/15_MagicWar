class_name RearSafety
extends RefCounted

const LOOKAHEAD := 0.30
const REJOIN_DELAY := 0.35
const RETREAT_STEP := 110.0
const RETREAT_ANGLES := [0.0, -0.65, 0.65, -1.35, 1.35]
const EDGE_RETREAT_ANGLES := [0.0, -0.65, 0.65, -1.35, 1.35, -1.85, 1.85, -2.35, 2.35, PI]
const EDGE_CLEARANCE := 130.0
const PLAYER_REACH := 150.0
const PLAYER_HALF_WIDTH := 42.0
const PLAYER_PRESSURE_TIME := 0.16

# Each source publishes its own attack geometry. Only nearby rear units react.
class Pressure:
	var source: CombatTarget
	var start: Vector2
	var end: Vector2
	var radius: float
	var imminent: bool

var reuse_point_queries := false
var use_group_pressure_clear := false
var group_clear_skips := 0
var _point_cache: Array[Dictionary] = [{}, {}]
var _point_revision := -1
var use_native_pressure := false
var _native_queries: RefCounted
var _pressure_starts := PackedVector2Array()
var _pressure_ends := PackedVector2Array()
var _pressure_params := PackedVector2Array()

func _init() -> void:
	if ClassDB.class_exists("ArmyQueries"):
		_native_queries = ClassDB.instantiate("ArmyQueries") as RefCounted

var _emitters: Array[Callable] = []
var _areas: Array[Pressure] = []
var _pressure_pool: Array[Pressure] = []
var _pressure_grids: Array[BattleBoundsGrid] = [BattleBoundsGrid.new(), BattleBoundsGrid.new()]
var _sample_at := -INF
var _player_press_until := -INF
var _player_attack_origin := Vector2.ZERO
var _player_attack_end := Vector2.ZERO

func register(emitter: Callable) -> void:
	_emitters.append(emitter)
	_sample_at = -INF

func add_pressure(source: CombatTarget, start: Vector2, end: Vector2, radius: float, imminent := false) -> void:
	var index := _areas.size()
	if index == _pressure_pool.size():
		_pressure_pool.append(Pressure.new())
	var area := _pressure_pool[index]
	area.source = source
	area.start = start
	area.end = end
	area.radius = radius
	area.imminent = imminent
	var margin := Vector2.ONE * radius
	_pressure_grids[source.team].insert(_areas.size(), start.min(end) - margin, start.max(end) + margin)
	_areas.append(area)
	if reuse_point_queries and (not _point_cache[0].is_empty() or not _point_cache[1].is_empty()):
		_clear_point_queries()

func note_player_attack(origin: Vector2, aim: Vector2, clock: float) -> void:
	var direction := origin.direction_to(aim)
	if direction == Vector2.ZERO:
		return
	_player_attack_origin = origin
	_player_attack_end = origin + direction * PLAYER_REACH
	_player_press_until = clock + PLAYER_PRESSURE_TIME
	_sample_at = -INF

func _sample(battle: BattalionBattle) -> void:
	if _sample_at == battle.clock:
		return
	_sample_at = battle.clock
	if reuse_point_queries:
		_clear_point_queries()
	_areas.clear()
	for grid in _pressure_grids:
		grid.clear()
	for emitter in _emitters:
		emitter.call(self, battle.clock)
	if battle.spells != null:
		battle.spells.emit_close_pressure(self)
	if battle.player_target != null and battle.clock < _player_press_until:
		add_pressure(battle.player_target, _player_attack_origin, _player_attack_end, PLAYER_HALF_WIDTH)
	# Clear retained object references for slots not used this tick.
	for i in range(_areas.size(), _pressure_pool.size()):
		_pressure_pool[i].source = null

func _clear_point_queries() -> void:
	_point_cache[0].clear()
	_point_cache[1].clear()
	_point_revision = CombatTarget.targetability_revision

# Pressure geometry is a per-tick snapshot. Live target eligibility can still
# change during the tick, so deaths, revivals and team changes expire results.
func _point_query(team: int, position: Vector2) -> Vector4:
	if _point_revision != CombatTarget.targetability_revision:
		_clear_point_queries()
	var cache := _point_cache[team]
	if cache.has(position):
		return cache[position]
	var closest := Vector2.INF
	var closest_imminent := Vector2.INF
	var best := INF
	var best_imminent := INF
	for index in _pressure_grids[1 - team].at(position):
		var area := _areas[index]
		if not area.source.can_be_targeted_by(team):
			continue
		var point := _closest_on_segment(position, area.start, area.end)
		var distance := position.distance_squared_to(point)
		var radius_sq := area.radius * area.radius
		if distance >= radius_sq:
			continue
		var urgency := distance / radius_sq
		if urgency < best:
			closest = point
			best = urgency
		if area.imminent and urgency < best_imminent:
			closest_imminent = point
			best_imminent = urgency
	var result := Vector4(closest.x, closest.y, closest_imminent.x, closest_imminent.y)
	cache[position] = result
	return result

func threat(battle: BattalionBattle, team: int, from: Vector2, to: Vector2,
		escaping := false, imminent_only := false, allow_partial_exit := false) -> Vector2:
	var ai_profile = battle.performance
	var ai_started: int = ai_profile.ai_stamp() if ai_profile != null and ai_profile.deep_ai else 0
	_sample(battle)
	# Share the existing pressure broadphase's negative result across all
	# units in a cell; live or newly added pressure still uses exact tests.
	if use_group_pressure_clear:
		var bounds := _pressure_grids[1-team]
		if bounds.is_empty() or (from==to and not bounds.has_candidates(from)):
			group_clear_skips+=1
			var ai_result: Vector2 = Vector2.INF
			if ai_started != 0:
				ai_profile.ai_record("defense_threat",ai_started)
			return ai_result
	if reuse_point_queries and not use_native_pressure and from == to and not escaping:
		var pressure := _point_query(team, from)
		var ai_result: Vector2 = Vector2(pressure.z, pressure.w) if imminent_only else Vector2(pressure.x, pressure.y)
		if ai_started != 0:
			ai_profile.ai_record("defense_threat",ai_started)
		return ai_result
	var closest := Vector2.INF
	var best := INF
	var grid := _pressure_grids[1 - team]
	var candidates := grid.at(from) if from == to else grid.overlapping(from.min(to), from.max(to))
	if use_native_pressure and _native_queries != null and candidates.size() >= 4:
		_pack_pressure(candidates,team)
		var result: Vector2 = _native_queries.path_pressure(from,to,_pressure_starts,_pressure_ends,_pressure_params,escaping,imminent_only,allow_partial_exit)
		var ai_result: Vector2 = result
		if ai_started != 0:
			ai_profile.ai_record("defense_threat",ai_started)
		return ai_result
	for index in candidates:
		var area := _areas[index]
		if (imminent_only and not area.imminent) or not area.source.can_be_targeted_by(team):
			continue
		var point := _closest_on_segment(from, area.start, area.end)
		if escaping and _leaves_area(from, to, area, point, allow_partial_exit):
			continue
		var distance := _path_distance_squared(from, to, area, point)
		if distance >= area.radius ** 2:
			continue
		var urgency := from.distance_squared_to(point) / (area.radius ** 2)
		if urgency < best:
			best = urgency
			closest = point
	var ai_result: Vector2 = closest
	if ai_started != 0:
		ai_profile.ai_record("defense_threat",ai_started)
	return ai_result

# x/y are the nearest threat point and z indicates whether any attack is imminent.

func point_threats(battle: BattalionBattle, team: int, position: Vector2) -> Vector3:
	_sample(battle)
	if use_group_pressure_clear and not _pressure_grids[1-team].has_candidates(position):
		group_clear_skips+=1
		return Vector3(INF,INF,0.0)
	if reuse_point_queries and not use_native_pressure:
		var pressure := _point_query(team, position)
		return Vector3(pressure.x, pressure.y, float(pressure.z != INF))
	var closest := Vector2.INF
	var best := INF
	var imminent := false
	var candidates := _pressure_grids[1-team].at(position)
	if use_native_pressure and _native_queries != null and candidates.size() >= 4:
		_pack_pressure(candidates,team)
		var pressure: Vector3 = _native_queries.point_pressure(position,_pressure_starts,_pressure_ends,_pressure_params)
		return pressure
	for index in candidates:
		var area := _areas[index]
		if not area.source.can_be_targeted_by(team):
			continue
		var point := _closest_on_segment(position, area.start, area.end)
		var radius_squared := area.radius * area.radius
		var distance := position.distance_squared_to(point)
		if distance >= radius_squared:
			continue
		imminent = imminent or area.imminent
		var urgency := distance / radius_squared
		if urgency < best:
			best = urgency
			closest = point
	return Vector3(closest.x, closest.y, float(imminent))

func _pack_pressure(candidates: PackedInt32Array, team: int) -> void:
	_pressure_starts.clear()
	_pressure_ends.clear()
	_pressure_params.clear()
	for index in candidates:
		var area := _areas[index]
		if not area.source.can_be_targeted_by(team):
			continue
		_pressure_starts.append(area.start)
		_pressure_ends.append(area.end)
		_pressure_params.append(Vector2(area.radius,float(area.imminent)))

func can_keep_retreat(battle: BattalionBattle, soldier: BattalionBattle.Soldier, previous_hazard: Vector2) -> bool:
	var origin := soldier.position
	var goal := soldier.close_goal
	var hazard := soldier.close_hazard
	if not goal.is_finite() or not previous_hazard.is_finite() or hazard.distance_squared_to(previous_hazard) > 26.0 ** 2:
		return false
	if origin.distance_squared_to(goal) < 18.0 ** 2 or soldier.travel.avoids(goal, battle.clock):
		return false
	if goal.distance_to(hazard) <= origin.distance_to(hazard) + 8.0:
		return false
	return battle.cover.clear_travel(origin, goal, soldier.movement_clearance) \
		and threat(battle, soldier.team, origin, goal, true) == Vector2.INF

func retreat(battle: BattalionBattle, squad: BattalionBattle.Squad, origin: Vector2, hazard: Vector2,
		keeps_link := Callable(), avoid := Vector2.INF, step := RETREAT_STEP) -> Vector2:
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		return retreat_ai_impl(battle, squad, origin, hazard, keeps_link, avoid, step)
	var started: int = profile.ai_stamp()
	var result: Vector2 = retreat_ai_impl(battle, squad, origin, hazard, keeps_link, avoid, step)
	profile.ai_record("defense_retreat",started)
	return result

func retreat_ai_impl(battle: BattalionBattle, squad: BattalionBattle.Squad, origin: Vector2, hazard: Vector2,
		keeps_link := Callable(), avoid := Vector2.INF, step := RETREAT_STEP) -> Vector2:
	var away := hazard.direction_to(origin)
	if away == Vector2.ZERO:
		away = -squad.facing
	var best := origin
	var best_score := -INF
	var connected := origin
	var connected_score := -INF
	var start_gap := origin.distance_to(hazard)
	var edge_distance := _edge_distance(battle.field, origin)
	var near_edge := battle.individual.active and edge_distance < EDGE_CLEARANCE
	var shelter := Vector2.ZERO if battle.individual.active else squad.shelter
	if not battle.individual.active and shelter == Vector2.ZERO and squad.escort >= 0:
		var escort := battle.squads[squad.escort]
		if escort.count > 0:
			shelter = escort.center - escort.facing * squad.rear_depth
	var angles := EDGE_RETREAT_ANGLES if near_edge else RETREAT_ANGLES
	for angle: float in angles:
		var waypoint := battle._within_field(origin + away.rotated(angle) * step)
		if battle.cover != null:
			waypoint = battle._within_field(battle.cover.walk_target(origin, waypoint, avoid))
		var gain := waypoint.distance_to(hazard) - start_gap
		if gain <= 1.0 or waypoint.distance_squared_to(avoid) <= 22.0 ** 2:
			continue
		var score := gain
		if threat(battle, squad.team, origin, waypoint, true) != Vector2.INF:
			if not near_edge or threat(battle, squad.team, origin, waypoint, true, false, true) != Vector2.INF:
				continue
			# Going around a pursuer can require a brief step across its approach area.
			score -= 18.0
		if near_edge:
			score += (minf(EDGE_CLEARANCE, _edge_distance(battle.field, waypoint)) - edge_distance) * 1.20
		if shelter != Vector2.ZERO:
			score -= waypoint.distance_to(shelter) * 0.3
		if battle.cover != null:
			var screened := battle.individual.screened(battle, squad.team, waypoint, hazard) if battle.individual.active else battle._is_screened(squad, waypoint, hazard)
			if screened:
				score += 15.0
		if score > best_score:
			best = waypoint
			best_score = score
		if keeps_link.is_valid() and gain >= 20.0 and score > connected_score and keeps_link.call(waypoint):
			connected = waypoint
			connected_score = score
	return connected if connected_score > -INF and connected_score >= best_score - 35.0 else best

func _edge_distance(field: Rect2, point: Vector2) -> float:
	var before := point - field.position
	var after := field.end - point
	return minf(minf(before.x, before.y), minf(after.x, after.y))

func _leaves_area(from: Vector2, to: Vector2, area: Pressure, nearest: Vector2, allow_partial_exit: bool) -> bool:
	var distance := from.distance_squared_to(nearest)
	if distance >= area.radius ** 2:
		return false
	var end_gap := to.distance_squared_to(_closest_on_segment(to, area.start, area.end))
	if allow_partial_exit and not area.imminent and end_gap >= area.radius ** 2:
		return true
	# Distance to a segment is convex. An outward step cannot enter it again.
	return end_gap > distance and (to - from).dot(from - nearest) >= 0.0

func _path_distance_squared(from: Vector2, to: Vector2, area: Pressure, nearest: Vector2) -> float:
	var distance := from.distance_squared_to(nearest)
	if from == to:
		return distance
	distance = minf(distance, to.distance_squared_to(_closest_on_segment(to, area.start, area.end)))
	distance = minf(distance, area.start.distance_squared_to(_closest_on_segment(area.start, from, to)))
	if area.start != area.end:
		if Geometry2D.segment_intersects_segment(from, to, area.start, area.end) != null:
			return 0.0
		distance = minf(distance, area.end.distance_squared_to(_closest_on_segment(area.end, from, to)))
	return distance

func _closest_on_segment(point: Vector2, start: Vector2, end: Vector2) -> Vector2:
	return start if start == end else Geometry2D.get_closest_point_to_segment(point, start, end)
