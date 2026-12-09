class_name WardPlanner
extends RefCounted

const WINDUP := 0.12
const COOLDOWN := 4.0
const ARRIVAL_MARGIN := 0.12
const PLAN_INTERVAL := 0.06
const CAST_REACH := 615.0
const WALL_DEPTH := 30.0
const IMPACT_WINDOW := 0.48
const OUTER_BAND := 70.0
const INTERCEPT_OFFSETS := [36.0, 72.0, 108.0, 144.0]
const PURSUIT_FORECAST_TIME := 0.50

enum Status { READY, OUT_OF_RANGE, IN_RANGE, TOO_LATE, COVERED }

class Crossing:
	var victim: CombatTarget
	var victim_center := Vector2.ZERO
	var from: Vector2
	var to: Vector2
	var starts_at: float
	var duration: float
	var warning: VolleyWarning
	var depth := INF
	var power: float
	var damage: float

class Intercept:
	var crossing: Crossing
	var arrival: float
	var wall: BarrierSystem.Wall

class Placement:
	var points := PackedVector2Array()
	var target: CombatTarget
	var first_contact := INF
	var risk := 0.0
	var caster: BattalionBattle.Soldier
	var lane_contact := INF
	var lane_hits := 0
	var outer_hits := 0
	var too_late := false

var warnings: Array[VolleyWarning] = []
var next_plan := 0.0
var use_native_contacts := true
var stagger_safe_plans := false
var _contact_rays := PackedVector4Array()
var _contact_times := PackedFloat64Array()
var use_trajectory_cache := true
var use_native_victims := false
var use_grouped_victims := false
var use_native_score := false
var use_batch_plan := false
var native_workers := 1
var _score_paths: Array[Crossing] = []
var _score_valid := false
var _score_rays := PackedVector4Array()
var _score_times := PackedFloat64Array()
var _score_data := PackedVector4Array()
var _score_victims := PackedInt32Array()
var _score_health := PackedVector2Array()
var _score_lanes := {}

var _trajectory_cache: Array[Array] = [[],[]]
var _trajectory_cached := PackedByteArray([0,0])
var _trajectory_scope := false
var _packed_paths: Array[Crossing] = []
var _packed_valid := false

var _deferred_team := -1
var _ready_buffer: Array[BattalionBattle.Soldier] = []
var _pending_buffer: Array[BattalionBattle.Soldier] = []
var _has_ready_team := PackedByteArray([0,0])

var _defender_grid_buffer := BattleBoundsGrid.new()
var _packed_defenders: Array[CombatTarget] = []
var _defender_positions := PackedVector2Array()
var _defender_motions := PackedVector2Array()
var _defender_shapes := PackedVector4Array()
var _player := CombatTarget.new()
var _golem: CombatTarget
var _player_velocity := Vector2.ZERO

func _init() -> void:
	_player.max_hp = CombatTarget.PLAYER_STARTING_HP

var enabled := true

func watch(warning: VolleyWarning) -> void:
	if enabled and warning not in warnings:
		warnings.append(warning)

func track_projectile(team: int, origin: Vector2, velocity: Vector2, damage: float, lifetime: float, clock: float) -> void:
	if not enabled:
		return
	var warning := VolleyWarning.new(team, origin, clock, lifetime)
	warning.add_ray(origin, velocity, damage)
	warning.released = true
	watch(warning)

func observe_impacts(impacts: PackedFloat32Array, units: PackedVector4Array, clock: float, delta: float) -> void:
	if warnings.is_empty():
		return
	for index in range(0, impacts.size(), 6):
		var point := Vector2(impacts[index], impacts[index + 1])
		var axis := Vector2(impacts[index + 2], impacts[index + 3])
		var body := int(impacts[index + 5])
		var hit_warning: VolleyWarning
		var hit_index := -1
		var best := 12.0 ** 2
		for warning in warnings:
			if not warning.released or warning.expired(clock) or (body >= 0 and body < units.size() and int(units[body].x) == warning.team):
				continue
			var elapsed := maxf(0.0, clock - warning.launch_at)
			for ray_index in warning.rays.size():
				if warning.spent[ray_index] != 0:
					continue
				var ray := warning.rays[ray_index]
				var velocity := Vector2(ray.z, ray.w)
				if body >= 0 and axis.dot(velocity.normalized()) < 0.98:
					continue
				var origin := Vector2(ray.x, ray.y)
				var from := origin + velocity * maxf(0.0, elapsed - delta * 1.5)
				var to := origin + velocity * (elapsed + delta * 1.5)
				var closest := Geometry2D.get_closest_point_to_segment(point, from, to)
				var error := point.distance_squared_to(closest)
				if error < best:
					hit_warning = warning
					hit_index = ray_index
					best = error
		if hit_warning != null:
			hit_warning.spent[hit_index] = 1

func cancel(mage: BattalionBattle.Soldier) -> void:
	mage.ward_points.clear()
	mage.ward_target = null

func leave_player(battle: BattalionBattle) -> void:
	if not enabled:
		return
	_player.hp = 0.0
	for wall in battle.cover.barriers.walls:
		wall.sync_ward()
	for squad in battle.squads:
		if squad.role == BattalionBattle.Role.MAGE:
			for mage in squad.soldiers:
				if mage.ward_target != null and mage.ward_target.get_ref() == _player:
					cancel(mage)

func advance(battle: BattalionBattle, player := Vector2.ZERO, player_hp := 0.0) -> void:
	if not enabled:
		return
	_trajectory_scope = true
	_packed_defenders = []
	_score_valid = false
	_trajectory_cached.fill(0)
	_trajectory_cache[0].clear()
	_trajectory_cache[1].clear()
	_packed_valid = false
	_advance_plans(battle,player,player_hp)
	_trajectory_scope = false
	_packed_defenders = []
	_score_paths = []
	_score_valid = false
	_score_lanes.clear()
	_trajectory_cache[0].clear()
	_trajectory_cache[1].clear()
	_packed_paths = []
	_packed_valid = false

func _advance_plans(battle: BattalionBattle, player: Vector2, player_hp: float) -> void:
	var clock := battle.clock
	_player.position = player
	_player.hp = player_hp
	if battle.player_target != null:
		_player.max_hp = battle.player_target.max_hp
	_player_velocity = battle._player_velocity
	_golem = battle.spells.golem_target if battle.spells != null else null
	for wall in battle.cover.barriers.walls:
		wall.sync_ward()
	_ready_buffer.clear()
	_pending_buffer.clear()
	_has_ready_team.fill(0)
	var ready := _ready_buffer
	var pending := _pending_buffer
	var planning := clock >= next_plan or _deferred_team >= 0
	for squad in battle.squads:
		if squad.role != BattalionBattle.Role.MAGE:
			continue
		for mage in squad.soldiers:
			if not mage.ward_points.is_empty():
				_advance_cast(battle, mage)
			if not mage.ward_points.is_empty():
				pending.append(mage)
			elif planning and _can_cast(mage, clock):
				mage.ward_status = Status.READY
				ready.append(mage)
				_has_ready_team[mage.team] = 1
	if not planning:
		return
	var deferred := _deferred_team
	_deferred_team = -1
	if deferred < 0:
		next_plan = clock + PLAN_INTERVAL
	for index in range(warnings.size() - 1, -1, -1):
		if warnings[index].expired(clock):
			warnings.remove_at(index)
	if ready.is_empty() or warnings.is_empty():
		return
	var teams := [0,1]
	if stagger_safe_plans and deferred >= 0:
		teams = [deferred]
	elif stagger_safe_plans and _has_ready_team[0] != 0 and _has_ready_team[1] != 0:
		# Deferring by one physics tick is allowed only for unreleased,
		# sufficiently distant launches. Released shots always plan now.
		var safe := true
		for warning in warnings:
			if warning.released or warning.launch_at <= clock+WINDUP+ARRIVAL_MARGIN+PLAN_INTERVAL:
				safe = false
				break
		if safe:
			teams = [0]
			_deferred_team = 1
	for defense_team in teams:
		if _has_ready_team[defense_team] == 0:
			continue
		var incoming := _collect_trajectories(battle, defense_team)
		if not _has_victims(incoming):
			continue
		_reserve_casts(battle, defense_team, incoming, ready, pending)

func _collect_trajectories(battle: BattalionBattle, defense_team: int) -> Array[Crossing]:
	if use_trajectory_cache and _trajectory_scope and _trajectory_cached[defense_team] != 0:
		var cached: Array[Crossing] = []
		cached.assign(_trajectory_cache[defense_team])
		return cached
	var result := _build_trajectories(battle,defense_team)
	if use_trajectory_cache and _trajectory_scope:
		_trajectory_cache[defense_team].assign(result)
		_trajectory_cached[defense_team] = 1
	return result

func _build_trajectories(battle: BattalionBattle, defense_team: int) -> Array[Crossing]:
	var threats: Array[Crossing] = []
	var targets: Array[CombatTarget] = []
	var grid: BattleBoundsGrid
	var eligible: Array[VolleyWarning] = []
	for warning in warnings:
		if warning.team == defense_team or warning.launch_at > battle.clock + WINDUP + ARRIVAL_MARGIN + PLAN_INTERVAL or warning.expired(battle.clock):
			continue
		if targets.is_empty():
			targets = _living_defenders(battle, defense_team)
			if targets.is_empty():
				break
			grid = _defender_grid(targets)
		if use_native_victims and use_grouped_victims and targets.size() >= 12:
			eligible.append(warning)
		else:
			threats.append_array(_crossings(battle,warning,targets,grid))
	if not eligible.is_empty():
		var grouped := _grouped_crossings(battle,eligible,targets,grid)
		if grouped[0]:
			threats.assign(grouped[1])
			return threats
	for warning in eligible:
		threats.append_array(_crossings(battle, warning, targets, grid))
	return threats

# Flatten all eligible warnings for a team into one immutable numeric job.
# Preserve warning/ray order and the broad-phase candidate ordering.
func _grouped_crossings(battle: BattalionBattle, eligible: Array[VolleyWarning], defenders: Array[CombatTarget], grid: BattleBoundsGrid) -> Array:
	_pack_defenders(battle,defenders)
	var rays := PackedVector4Array()
	var timing := PackedVector2Array()
	var indices := PackedInt32Array()
	var offsets := PackedInt32Array([0])
	var counts := PackedInt32Array()
	var all_indices := PackedInt32Array(range(defenders.size())) if grid == null else PackedInt32Array()
	for warning in eligible:
		var start := rays.size()
		var begins := maxf(battle.clock,warning.launch_at)
		var elapsed := begins-warning.launch_at
		var duration := minf(warning.lifetime-elapsed,0.86)
		if duration > 0.0:
			for index in warning.rays.size():
				if warning.spent[index] != 0:
					continue
				var ray := warning.rays[index]
				var velocity := Vector2(ray.z,ray.w)
				var from := Vector2(ray.x,ray.y)+velocity*elapsed
				var to := from+velocity*duration
				rays.append(Vector4(from.x,from.y,to.x,to.y))
				timing.append(Vector2(begins-battle.clock,duration))
				indices.append_array(grid.overlapping(from.min(to),from.max(to)) if grid != null else all_indices)
				offsets.append(indices.size())
		counts.append(rays.size()-start)
	var result: Array[Crossing] = []
	if rays.is_empty():
		return [true,result]
	var hits := BulletSimulation.ward_victims(rays,timing,_defender_positions,_defender_motions,_defender_shapes,indices,offsets,BattalionBattle.SHIELD_FACING_DOT,BattalionBattle.SHIELD_REDUCTION,native_workers)
	if hits.size() != rays.size()*3:
		return [false,result]
	var cursor := 0
	for i in eligible.size():
		if counts[i] > 0:
			result.append_array(_crossings(battle,eligible[i],defenders,grid,hits,cursor,counts[i]))
		cursor += counts[i]
	return [true,result]

func _pack_defenders(battle: BattalionBattle, defenders: Array[CombatTarget]) -> void:
	_packed_defenders = defenders
	_defender_positions.resize(defenders.size())
	_defender_motions.resize(defenders.size())
	_defender_shapes.resize(defenders.size())
	for i in defenders.size():
		var defender := defenders[i]
		_defender_positions[i] = defender.position
		_defender_motions[i] = _velocity_of(defender)
		var facing := Vector2.ZERO
		var soldier := defender as BattalionBattle.Soldier
		if soldier != null:
			var squad := battle.squads[soldier.squad_index]
			if squad.role == BattalionBattle.Role.SHIELD:
				facing = soldier.guard_facing if soldier.guard_facing != Vector2.ZERO else squad.facing
		_defender_shapes[i] = Vector4(defender.hit_radius,facing.x,facing.y,0.0)

func _collect_threats(battle: BattalionBattle, team: int) -> Array[Crossing]:
	return _uncovered(_collect_trajectories(battle, team), battle.cover.barriers.walls, team, battle.clock)

func _has_victims(paths: Array[Crossing]) -> bool:
	for path in paths:
		if path.victim != null:
			return true
	return false

func _living_defenders(battle: BattalionBattle, team: int) -> Array[CombatTarget]:
	var targets: Array[CombatTarget] = []
	if _player.team == team and _player.can_be_targeted_by(1 - team):
		targets.append(_player)
	for squad in battle.squads:
		if squad.team != team or squad.count == 0:
			continue
		for soldier in squad.soldiers:
			if soldier.can_be_targeted_by(1 - team):
				targets.append(soldier)
	if _golem != null and _golem.team == team and _golem.can_be_targeted_by(1 - team):
		targets.append(_golem)
	if battle.boss_target != null and battle.boss_target.team == team and battle.boss_target.can_be_targeted_by(1 - team):
		targets.append(battle.boss_target)
	return targets

func _reserve_casts(battle: BattalionBattle, team: int, incoming: Array[Crossing], ready: Array[BattalionBattle.Soldier], pending: Array[BattalionBattle.Soldier]) -> void:
	var coverage := battle.cover.barriers.walls.duplicate()
	for mage in pending:
		if mage.team == team:
			coverage.append(_forecast_ward(mage))
	var threats := _uncovered(incoming, coverage, team, battle.clock)
	var outer_limits: Dictionary[VolleyWarning, float] = {}
	for crossing in threats:
		if crossing.victim != null:
			var limit: float = outer_limits.get(crossing.warning, INF)
			outer_limits[crossing.warning] = minf(limit, crossing.depth + OUTER_BAND)
	var deploy_at := battle.clock + WINDUP
	while true:
		var lanes: Dictionary[VolleyWarning, Array] = {}
		for crossing in threats:
			if crossing.victim != null:
				if not lanes.has(crossing.warning):
					lanes[crossing.warning] = []
				lanes[crossing.warning].append(crossing)
		if lanes.is_empty():
			for mage in ready:
				if mage.team == team:
					mage.ward_status = Status.COVERED
			break
		var best := Placement.new()
		for lane in lanes:
			var placement := _best_incoming_lane(battle, team, threats, lanes[lane], ready, deploy_at, outer_limits[lane])
			if _better_placement(placement, best):
				best = placement
		var caster := best.caster
		if caster == null:
			break
		caster.ward_points = best.points
		caster.ward_target = weakref(best.target)
		caster.ward_target_origin = best.target.position
		caster.ward_cast_at = battle.clock
		caster.ward_cast_origin = caster.position
		caster.ward_deploy_at = deploy_at
		ready.erase(caster)
		pending.append(caster)
		coverage.append(_forecast_ward(caster))
		var remaining_ready := false
		for mage in ready:
			if mage.team == team:
				remaining_ready = true
				break
		if not remaining_ready:
			break
		threats = _uncovered(incoming, coverage, team, battle.clock)

func _forecast_ward(mage: BattalionBattle.Soldier) -> BarrierSystem.Wall:
	var wall := BarrierSystem.Wall.new()
	wall.team = mage.team
	wall.hp = BarrierSystem.CURVED_WARD_HP
	wall.points = mage.ward_points
	wall.deploy_at = mage.ward_deploy_at
	wall.expires_at = wall.deploy_at + BarrierSystem.CURVED_WARD_DURATION
	var target := _target_for(mage)
	if target != null:
		wall.ward_anchor = mage.ward_target
	return wall

func _best_incoming_lane(battle: BattalionBattle, team: int, threats: Array[Crossing], lane: Array, ready: Array[BattalionBattle.Soldier], deploy_at: float, outer_limit: float) -> Placement:
	if use_batch_plan:
		return _best_incoming_lane_batch(battle,team,threats,lane,ready,deploy_at,outer_limit)
	var best := Placement.new()
	var checked := {}
	for outside_first in [true, false]:
		for crossing: Crossing in lane:
			if (crossing.depth <= outer_limit) != outside_first:
				continue
			var outward := crossing.to.direction_to(crossing.from)
			if outward == Vector2.ZERO:
				continue
			var key := Vector2i(crossing.victim.get_instance_id(), roundi(outward.angle() * 8.0))
			if checked.has(key):
				continue
			checked[key] = true
			var target := crossing.victim
			var side := outward.orthogonal()
			var offset_on_target := (crossing.to - crossing.victim_center).dot(side)
			var intercept_base := target.position + side * clampf(offset_on_target, -28.0, 28.0)
			var direct := _curve(target.position, outward)
			var options: Array[PackedVector2Array] = [direct]
			if _nearest_caster(ready, team, direct[direct.size() >> 1]) == null:
				for offset in INTERCEPT_OFFSETS:
					options.append(_curve(intercept_base, outward, 42.0 + offset))
			else:
				# A forward wall can be too early to intercept once a projectile is
				# inside the wider arc. Fit the close placement to the actual impact line.
				var close_gap := maxf(8.0, target.hit_radius + 10.0 - WALL_DEPTH)
				options.append(_curve(intercept_base, outward, close_gap))
			for points in options:
				var center := points[points.size() >> 1] + _velocity_of(target) * (deploy_at - battle.clock)
				if not battle.field.grow(-8.0).has_point(center) or not battle.cover.outside_ruins(center, center).is_equal_approx(center):
					continue
				var caster := _nearest_caster(ready, team, center)
				if caster == null:
					continue
				var placement := _score(threats, points, deploy_at, battle.clock, target, crossing.warning, outer_limit)
				if placement.too_late and placement.lane_hits == 0:
					for mage in ready:
						if mage.team == team and mage.position.distance_squared_to(center) < CAST_REACH ** 2:
							mage.ward_status = Status.TOO_LATE
				if placement.lane_contact > deploy_at + IMPACT_WINDOW:
					continue
				if not _better_placement(placement, best):
					continue
				best = placement
				best.caster = caster
				best.target = target
		if best.outer_hits > 0:
			break
	return best

func _best_incoming_lane_batch(battle: BattalionBattle, team: int, threats: Array[Crossing], lane: Array, ready: Array[BattalionBattle.Soldier], deploy_at: float, outer_limit: float) -> Placement:
	var best := Placement.new()
	var checked := {}
	for outside_first in [true, false]:
		var candidate_curves: Array[PackedVector2Array] = []
		var candidate_targets: Array[CombatTarget] = []
		var candidate_casters: Array[BattalionBattle.Soldier] = []
		var candidate_centers := PackedVector2Array()
		var status_events: Array[Vector2] = []
		var event_offsets := PackedInt32Array()
		var geometry := PackedVector4Array()
		var targets: Array[CombatTarget] = []
		var team_mages: Array[BattalionBattle.Soldier] = []
		var caster_points := PackedVector2Array()
		for mage in ready:
			if mage.team == team:
				team_mages.append(mage)
				caster_points.append(mage.position)
		for crossing: Crossing in lane:
			if (crossing.depth <= outer_limit) != outside_first:
				continue
			var outward := crossing.to.direction_to(crossing.from)
			if outward == Vector2.ZERO:
				continue
			var key := Vector2i(crossing.victim.get_instance_id(),roundi(outward.angle()*8.0))
			if checked.has(key):
				continue
			checked[key] = true
			var target := crossing.victim
			var side := outward.orthogonal()
			var base := target.position + side*clampf((crossing.to-crossing.victim_center).dot(side),-28.0,28.0)
			var motion := _velocity_of(target)
			geometry.append(Vector4(target.position.x,target.position.y,outward.x,outward.y))
			geometry.append(Vector4(base.x,base.y,0,0))
			geometry.append(Vector4(motion.x,motion.y,0,0))
			geometry.append(Vector4(target.hit_radius,0,0,0))
			targets.append(target)
		var options := BulletSimulation.ward_options(geometry,caster_points,BarrierSystem.WARD_HALF_SPAN,WALL_DEPTH,CAST_REACH,deploy_at-battle.clock)
		var owners: PackedInt32Array = options["owners"]
		var centers: PackedVector2Array = options["centers"]
		var casters: PackedInt32Array = options["casters"]
		var all_curves: PackedVector2Array = options["curves"]
		var direct_events: PackedVector2Array = options["events"]
		var direct_offsets: PackedInt32Array = options["event_ends"]
		var direct_cursor := 0
		for i in owners.size():
			while direct_cursor < direct_offsets[i]:
				status_events.append(direct_events[direct_cursor])
				direct_cursor += 1
			var center := centers[i]
			if not battle.field.grow(-8.0).has_point(center) or not battle.cover.outside_ruins(center,center).is_equal_approx(center):
				continue
			status_events.append(center)
			if casters[i] < 0:
				continue
			candidate_curves.append(all_curves.slice(i*9,i*9+9))
			candidate_targets.append(targets[owners[i]])
			candidate_casters.append(team_mages[casters[i]])
			candidate_centers.append(center)
			event_offsets.append(status_events.size())
		var scores := PackedFloat64Array()
		if use_batch_plan and not candidate_curves.is_empty() and threats.size() >= 4:
			if not _score_valid or not is_same(_score_paths,threats):
				_pack_score_paths(threats)
			var curves := PackedVector2Array()
			var motions := PackedVector2Array()
			for i in candidate_curves.size():
				curves.append_array(candidate_curves[i])
				motions.append(_velocity_of(candidate_targets[i]))
			var warning: VolleyWarning = lane[0].warning
			scores = BulletSimulation.ward_score_batch(_score_rays,_score_times,_score_data,_score_victims,_score_health,curves,motions,deploy_at,battle.clock,FormationCover.SHOT_CLEARANCE,BarrierSystem.CURVED_WARD_HP,IMPACT_WINDOW,int(_score_lanes.get(warning,-1)),outer_limit,native_workers)
		var event_cursor := 0
		for i in candidate_curves.size():
			while event_cursor < event_offsets[i]:
				_nearest_caster(ready,team,status_events[event_cursor])
				event_cursor += 1
			var points := candidate_curves[i]
			var target := candidate_targets[i]
			var caster := candidate_casters[i]
			var center := candidate_centers[i]
			var placement: Placement
			var j := i*7
			if scores.size() == candidate_curves.size()*7 and scores[j] > 0.0:
				placement = Placement.new()
				placement.points = points
				placement.risk = scores[j+1]
				placement.first_contact = scores[j+2]
				placement.lane_contact = scores[j+3]
				placement.lane_hits = int(scores[j+4])
				placement.outer_hits = int(scores[j+5])
				placement.too_late = scores[j+6] > 0.0
			else:
				placement = _score(threats,points,deploy_at,battle.clock,target,lane[0].warning,outer_limit)
			if placement.too_late and placement.lane_hits == 0:
				for mage in ready:
					if mage.team == team and mage.position.distance_squared_to(center) < CAST_REACH ** 2:
						mage.ward_status = Status.TOO_LATE
			if placement.lane_contact > deploy_at + IMPACT_WINDOW:
				continue
			if not _better_placement(placement, best):
				continue
			best = placement
			best.caster = caster
			best.target = target
		while event_cursor < status_events.size():
			_nearest_caster(ready,team,status_events[event_cursor])
			event_cursor += 1
		if best.outer_hits > 0:
			break
	return best

func _better_placement(candidate: Placement, current: Placement) -> bool:
	if (candidate.outer_hits > 0) != (current.outer_hits > 0):
		return candidate.outer_hits > 0
	if not is_equal_approx(candidate.risk, current.risk):
		return candidate.risk > current.risk
	return candidate.risk > 0.0 and candidate.first_contact < current.first_contact

func _nearest_caster_readonly(ready: Array[BattalionBattle.Soldier], team: int, point: Vector2) -> BattalionBattle.Soldier:
	var nearest: BattalionBattle.Soldier
	var closest := CAST_REACH ** 2
	for mage in ready:
		if mage.team != team:
			continue
		var distance := mage.position.distance_squared_to(point)
		if distance < closest:
			closest = distance
			nearest = mage
	return nearest

func _nearest_caster(ready: Array[BattalionBattle.Soldier], team: int, point: Vector2) -> BattalionBattle.Soldier:
	var nearest: BattalionBattle.Soldier
	var closest := CAST_REACH ** 2
	for mage in ready:
		if mage.team != team:
			continue
		var distance := mage.position.distance_squared_to(point)
		if distance < closest:
			closest = distance
			nearest = mage
		if distance < CAST_REACH ** 2:
			if mage.ward_status < Status.IN_RANGE:
				mage.ward_status = Status.IN_RANGE
		elif mage.ward_status == Status.READY:
			mage.ward_status = Status.OUT_OF_RANGE
	return nearest

func _can_cast(mage: BattalionBattle.Soldier, clock: float) -> bool:
	return mage.hp > 0.0 and clock >= mage.ward_ready and clock >= mage.stun_until and clock >= mage.blink_until and not mage.close_action_blocked

func _advance_cast(battle: BattalionBattle, mage: BattalionBattle.Soldier) -> void:
	var clock := battle.clock
	var target := _target_for(mage)
	if target == null:
		cancel(mage)
		return
	var movement := target.position - mage.ward_target_origin
	if movement != Vector2.ZERO:
		for index in mage.ward_points.size():
			mage.ward_points[index] += movement
		mage.ward_target_origin = target.position
	var center := mage.ward_points[mage.ward_points.size() >> 1]
	if not _can_cast(mage, clock) or mage.position.distance_squared_to(center) >= CAST_REACH ** 2:
		cancel(mage)
		return
	if clock < mage.ward_deploy_at:
		return
	var placement := _score(_collect_threats(battle, mage.team), mage.ward_points, clock, clock, target)
	if placement.risk > 0.0:
		mage.ward_cast_origin = mage.position
		battle.cover.barriers.cast_curved_ward(mage.team, mage.ward_points, mage.ward_cast_origin, target, mage.team == 0 and mage.undead)
		mage.ward_ready = clock + COOLDOWN
	cancel(mage)

func _target_for(mage: BattalionBattle.Soldier) -> CombatTarget:
	var target := mage.ward_target.get_ref() as CombatTarget if mage.ward_target != null else null
	return target if target != null and target.can_be_targeted_by(1 - mage.team) else null

func _velocity_of(target: CombatTarget) -> Vector2:
	if target == _player:
		return _player_velocity
	var soldier := target as BattalionBattle.Soldier
	return soldier.velocity if soldier != null else Vector2.ZERO

func _curve(target: Vector2, outward: Vector2, gap: float = 42.0) -> PackedVector2Array:
	var side := outward.orthogonal()
	var points := PackedVector2Array()
	for index in 9:
		var t := index / 4.0 - 1.0
		points.append(target + side * (BarrierSystem.WARD_HALF_SPAN * t) + outward * (gap + WALL_DEPTH * (1.0 - t * t)))
	return points

func _intercepts(paths: Array[Crossing], points: PackedVector2Array, deploy_at: float, expires_at: float, now: float, velocity := Vector2.ZERO) -> Array[Intercept]:
	if use_native_contacts and paths.size() >= 4 and points.size() >= 2:
		if not _packed_valid or not is_same(_packed_paths,paths):
			_packed_paths = paths
			_packed_valid = true
			_contact_rays.resize(paths.size())
			_contact_times.resize(paths.size()*2)
			for i in paths.size():
				var path := paths[i]
				_contact_rays[i] = Vector4(path.from.x,path.from.y,path.to.x,path.to.y)
				_contact_times[i*2] = path.starts_at
				_contact_times[i*2+1] = path.duration
		var arrivals := BulletSimulation.ward_contacts(_contact_rays,_contact_times,points,deploy_at,expires_at,now,velocity,FormationCover.SHOT_CLEARANCE)
		var batch_hits: Array[Intercept] = []
		for i in arrivals.size():
			if arrivals[i] >= expires_at:
				continue
			var hit := Intercept.new()
			hit.crossing = paths[i]
			hit.arrival = arrivals[i]
			batch_hits.append(hit)
		return batch_hits
	var hits: Array[Intercept] = []
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	bounds = bounds.grow(FormationCover.SHOT_CLEARANCE)
	for crossing in paths:
		var begins := maxf(crossing.starts_at, deploy_at)
		var ends := minf(crossing.starts_at + crossing.duration, expires_at)
		if begins >= ends:
			continue
		var split := now + PURSUIT_FORECAST_TIME
		var arrives := INF
		if velocity != Vector2.ZERO and begins < split and split < ends:
			arrives = _ward_contact(crossing, points, bounds, begins, split, now, velocity)
			begins = split
		if arrives == INF:
			arrives = _ward_contact(crossing, points, bounds, begins, ends, now, velocity)
		if arrives >= expires_at:
			continue
		var hit := Intercept.new()
		hit.crossing = crossing
		hit.arrival = arrives
		hits.append(hit)
	return hits

func _ward_contact(crossing: Crossing, points: PackedVector2Array, bounds: Rect2, begins: float, ends: float, now: float, velocity: Vector2) -> float:
	var from := crossing.from.lerp(crossing.to, (begins - crossing.starts_at) / crossing.duration)
	var to := crossing.from.lerp(crossing.to, (ends - crossing.starts_at) / crossing.duration)
	from -= velocity * clampf(begins - now, 0.0, PURSUIT_FORECAST_TIME)
	to -= velocity * clampf(ends - now, 0.0, PURSUIT_FORECAST_TIME)
	if not bounds.intersects(Rect2(from.min(to), (to - from).abs()), true):
		return INF
	var contact := _contact(from, to, points)
	return lerpf(begins, ends, contact) if contact < INF else INF

func _uncovered(paths: Array[Crossing], walls: Array[BarrierSystem.Wall], team: int, now: float) -> Array[Crossing]:
	if use_batch_plan and paths.size() >= 4:
		var packed := _uncovered_native(paths,walls,team,now)
		if packed[0]:
			var result: Array[Crossing] = []
			result.assign(packed[1])
			return result
	var contacts: Array[Intercept] = []
	var remaining_hp: Dictionary[BarrierSystem.Wall, float] = {}
	for wall in walls:
		if wall.team == 1 - team or wall.hp <= 0.0:
			continue
		var target := wall.ward_anchor.get_ref() as CombatTarget if wall.ward_anchor != null else null
		var hits := _intercepts(paths, wall.points, wall.deploy_at, wall.expires_at, now, _velocity_of(target))
		if hits.is_empty():
			continue
		remaining_hp[wall] = wall.hp
		for hit in hits:
			hit.wall = wall
		contacts.append_array(hits)
	if contacts.is_empty():
		return paths
	contacts.sort_custom(func(a: Intercept, b: Intercept) -> bool: return a.arrival < b.arrival)
	var blocked := {}
	for hit in contacts:
		if blocked.has(hit.crossing) or remaining_hp[hit.wall] <= 0.0:
			continue
		blocked[hit.crossing] = true
		remaining_hp[hit.wall] = CombatTarget.health_after_hit(remaining_hp[hit.wall], hit.crossing.power)
	var remaining: Array[Crossing] = []
	for path in paths:
		if not blocked.has(path):
			remaining.append(path)
	return remaining

# A single native coverage pass replaces per-wall Intercept allocation.
func _uncovered_native(paths: Array[Crossing], walls: Array[BarrierSystem.Wall], team: int, now: float) -> Array:
	var points := PackedVector2Array()
	var offsets := PackedInt32Array([0])
	var wall_times := PackedFloat64Array()
	var motions := PackedVector2Array()
	for wall in walls:
		if wall.team == 1-team or wall.hp <= 0.0:
			continue
		if wall.points.size() < 2:
			return [false,[]]
		var target := wall.ward_anchor.get_ref() as CombatTarget if wall.ward_anchor != null else null
		points.append_array(wall.points)
		offsets.append(points.size())
		wall_times.append(wall.deploy_at)
		wall_times.append(wall.expires_at)
		wall_times.append(wall.hp)
		motions.append(_velocity_of(target))
	if motions.is_empty():
		return [true,paths]
	if not _score_valid or not is_same(_score_paths,paths):
		_pack_score_paths(paths)
	var powers := PackedFloat64Array()
	for crossing in paths:
		powers.append(crossing.power)
	var blocked := BulletSimulation.ward_uncovered(_score_rays,_score_times,powers,points,offsets,wall_times,motions,now,FormationCover.SHOT_CLEARANCE)
	if blocked.size() != paths.size()+1:
		return [false,[]]
	var remaining: Array[Crossing] = []
	for i in paths.size():
		if blocked[i+1] == 0:
			remaining.append(paths[i])
	return [true,remaining]

# Build one immutable packed scoring input per threat set during a planning pass.
func _pack_score_paths(threats: Array[Crossing]) -> void:
	_score_paths = threats
	_score_valid = true
	_score_rays.resize(threats.size())
	_score_times.resize(threats.size()*2)
	_score_data.resize(threats.size())
	_score_victims.resize(threats.size())
	_score_health.clear()
	_score_lanes.clear()
	var ids := {}
	for i in threats.size():
		var crossing := threats[i]
		var v := -1
		if crossing.victim != null:
			if not ids.has(crossing.victim):
				ids[crossing.victim] = _score_health.size()
				_score_health.append(Vector2(crossing.victim.hp,crossing.victim.max_hp))
			v = ids[crossing.victim]
		if not _score_lanes.has(crossing.warning):
			_score_lanes[crossing.warning] = _score_lanes.size()
		_score_rays[i] = Vector4(crossing.from.x,crossing.from.y,crossing.to.x,crossing.to.y)
		_score_times[i*2] = crossing.starts_at
		_score_times[i*2+1] = crossing.duration
		_score_data[i] = Vector4(crossing.power,crossing.damage,crossing.depth,float(_score_lanes[crossing.warning]))
		_score_victims[i] = v

func _score(threats: Array[Crossing], points: PackedVector2Array, deploy_at: float, now: float, target: CombatTarget, lane: VolleyWarning = null, outer_limit := 0.0) -> Placement:
	var placement := Placement.new()
	placement.points = points
	if use_native_score and _trajectory_scope and threats.size() >= 4:
		if not _score_valid or not is_same(_score_paths,threats):
			_pack_score_paths(threats)
		var result := BulletSimulation.ward_score(_score_rays,_score_times,_score_data,_score_victims,_score_health,points,deploy_at,now,_velocity_of(target),FormationCover.SHOT_CLEARANCE,BarrierSystem.CURVED_WARD_HP,IMPACT_WINDOW,int(_score_lanes.get(lane,-1)),outer_limit)
		if result.size() == 6:
			placement.risk = result[0]
			placement.first_contact = result[1]
			placement.lane_contact = result[2]
			placement.lane_hits = int(result[3])
			placement.outer_hits = int(result[4])
			placement.too_late = result[5] > 0.0
			return placement
	var blocked_damage := {}
	var hp := BarrierSystem.CURVED_WARD_HP
	var hits := _intercepts(threats, points, -INF, deploy_at + IMPACT_WINDOW, now, _velocity_of(target))
	hits.sort_custom(func(a: Intercept, b: Intercept) -> bool: return a.arrival < b.arrival)
	for hit in hits:
		var crossing := hit.crossing
		if hit.arrival < deploy_at:
			placement.too_late = placement.too_late or (crossing.victim != null and crossing.warning == lane)
			continue
		if crossing.victim != null:
			placement.first_contact = minf(placement.first_contact, hit.arrival)
			blocked_damage[crossing.victim] = float(blocked_damage.get(crossing.victim, 0.0)) + crossing.damage
			if crossing.warning == lane:
				placement.lane_contact = minf(placement.lane_contact, hit.arrival)
				placement.lane_hits += 1
				if crossing.depth <= outer_limit:
					placement.outer_hits += 1
		hp = CombatTarget.health_after_hit(hp, crossing.power)
		if hp <= 0.0:
			break
	for victim: CombatTarget in blocked_damage:
		var damage := minf(blocked_damage[victim], victim.hp)
		var urgency := 1.0 - victim.hp / victim.max_hp
		placement.risk += damage * (1.0 + urgency)
	if placement.risk > 0.0:
		var lead := placement.first_contact - deploy_at
		placement.risk *= 1.0 + 0.30 * clampf(1.0 - lead / IMPACT_WINDOW, 0.0, 1.0)
	return placement

func _defender_grid(defenders: Array[CombatTarget]) -> BattleBoundsGrid:
	if defenders.size() < 12:
		return null
	var grid := _defender_grid_buffer
	grid.clear()
	for index in defenders.size():
		var defender := defenders[index]
		var predicted := defender.position + _velocity_of(defender) * PURSUIT_FORECAST_TIME
		# Match the body and shield bounds in _defender_contact.
		var margin := Vector2.ONE * maxf(32.0, defender.hit_radius)
		grid.insert(index, defender.position.min(predicted) - margin, defender.position.max(predicted) + margin)
	return grid

func _crossings(battle: BattalionBattle, warning: VolleyWarning, defenders: Array[CombatTarget],
		grid: BattleBoundsGrid = null, precomputed := PackedFloat64Array(), hit_offset := 0, hit_count := -1) -> Array[Crossing]:
	var clock := battle.clock
	var targets: Array[Crossing] = []
	if warning.expired(clock):
		return targets
	var begins := maxf(clock, warning.launch_at)
	var elapsed := begins - warning.launch_at
	# Limit prediction to the portion that can arrive within the next short cast window.
	var duration := minf(warning.lifetime - elapsed, 0.86)
	if duration <= 0.0:
		return targets
	var all_indices := PackedInt32Array(range(defenders.size())) if grid == null else PackedInt32Array()
	var native_hits := precomputed
	var native_ray_count := hit_count if not precomputed.is_empty() else 0
	if precomputed.is_empty() and use_native_victims and defenders.size() >= 12:
		# Defenders are unchanged while collecting a team's warnings in one pass.
		# Outside that scope, always repack for callers such as standalone tests.
		if not _trajectory_scope or not is_same(_packed_defenders,defenders):
			_pack_defenders(battle,defenders)
		var rays := PackedVector4Array()
		var timing := PackedVector2Array()
		var indices := PackedInt32Array()
		var offsets := PackedInt32Array([0])
		for index in warning.rays.size():
			if warning.spent[index] != 0:
				continue
			var ray := warning.rays[index]
			var velocity := Vector2(ray.z,ray.w)
			var from := Vector2(ray.x,ray.y)+velocity*elapsed
			var to := from+velocity*duration
			rays.append(Vector4(from.x,from.y,to.x,to.y))
			timing.append(Vector2(begins-clock,duration))
			native_ray_count += 1
			indices.append_array(grid.overlapping(from.min(to),from.max(to)) if grid != null else all_indices)
			offsets.append(indices.size())
		native_hits = BulletSimulation.ward_victims(rays,timing,_defender_positions,_defender_motions,_defender_shapes,indices,offsets,BattalionBattle.SHIELD_FACING_DOT,BattalionBattle.SHIELD_REDUCTION,native_workers)
	var native_cursor := hit_offset
	var native_valid := native_ray_count > 0 and hit_offset >= 0 and native_hits.size() >= (hit_offset+native_ray_count)*3
	for index in warning.rays.size():
		if warning.spent[index] != 0:
			continue
		var ray := warning.rays[index]
		var velocity := Vector2(ray.z, ray.w)
		var incoming_direction := -velocity.normalized()
		var origin := Vector2(ray.x, ray.y)
		var from := origin + velocity * elapsed
		var to := from + velocity * duration
		var cheapest := INF
		var victim: CombatTarget
		var victim_center := Vector2.ZERO
		var damage := warning.damage[index]
		if native_valid and native_cursor < hit_offset+native_ray_count:
			var hit_index := int(native_hits[native_cursor*3])
			cheapest = native_hits[native_cursor*3+1]
			if hit_index >= 0:
				victim = defenders[hit_index]
				var motion := _velocity_of(victim)
				victim_center = victim.position
				if motion.length_squared() > 1.0:
					victim_center += motion * minf(PURSUIT_FORECAST_TIME,begins-clock+duration*cheapest)
				damage *= native_hits[native_cursor*3+2]
			native_cursor += 1
		else:
			var candidates := grid.overlapping(from.min(to), from.max(to)) if grid != null else all_indices
			for candidate: int in candidates:
				var defender := defenders[candidate]
				var soldier := defender as BattalionBattle.Soldier
				var reduction := 1.0
				var facing := Vector2.ZERO
				if soldier != null:
					var squad := battle.squads[soldier.squad_index]
					if squad.role == BattalionBattle.Role.SHIELD:
						facing = soldier.guard_facing if soldier.guard_facing != Vector2.ZERO else squad.facing
						if incoming_direction.dot(facing) > BattalionBattle.SHIELD_FACING_DOT:
							reduction = 1.0 - BattalionBattle.SHIELD_REDUCTION
				var contact := INF
				var motion := _velocity_of(defender)
				var moving := motion.length_squared() > 1.0
				if moving:
					contact = _moving_contact(from, to, defender, facing, motion, begins - clock, duration)
				else:
					contact = _defender_contact(from, to, defender.position, defender.hit_radius, facing)
				if contact < cheapest:
					cheapest = contact
					victim = defender
					victim_center = defender.position
					if moving:
						victim_center += motion * minf(PURSUIT_FORECAST_TIME, begins - clock + duration * contact)
					damage = warning.damage[index] * reduction
		var crossing := Crossing.new()
		crossing.victim = victim
		crossing.victim_center = victim_center
		crossing.from = from
		crossing.to = from.lerp(to, cheapest) if victim != null else to
		crossing.starts_at = begins
		crossing.duration = duration * cheapest if victim != null else duration
		crossing.warning = warning
		if victim != null:
			crossing.depth = warning.source.distance_to(crossing.to)
		crossing.power = warning.damage[index]
		crossing.damage = damage
		targets.append(crossing)
	return targets

func _moving_contact(from: Vector2, to: Vector2, defender: CombatTarget, facing: Vector2, velocity: Vector2, delay: float, duration: float) -> float:
	var lead := minf(delay, PURSUIT_FORECAST_TIME)
	var center := defender.position + velocity * lead
	var moving_for := minf(duration, PURSUIT_FORECAST_TIME - lead)
	var fraction := moving_for / duration
	var split := from.lerp(to, fraction)
	if moving_for > 0.0:
		var displacement := velocity * moving_for
		var hit := _defender_contact(from, split - displacement, center, defender.hit_radius, facing)
		if hit < INF:
			return hit * fraction
		center += displacement
	if fraction < 1.0:
		var hit := _defender_contact(split, to, center, defender.hit_radius, facing)
		if hit < INF:
			return lerpf(fraction, 1.0, hit)
	return INF

func _defender_contact(from: Vector2, to: Vector2, center: Vector2, radius: float, facing: Vector2) -> float:
	var margin := Vector2.ONE * maxf(32.0, radius)
	var low := from.min(to) - margin
	var high := from.max(to) + margin
	if center.x < low.x or center.x > high.x or center.y < low.y or center.y > high.y:
		return INF
	var contact := BulletSimulation.body_contact(from, to, center, radius)
	if facing != Vector2.ZERO:
		contact = minf(contact, BulletSimulation.shield_contact(from, to, center, facing))
	return contact

func _contact(from: Vector2, to: Vector2, points: PackedVector2Array) -> float:
	if use_native_contacts:
		return BulletSimulation.polyline_contact(from,to,points,FormationCover.SHOT_CLEARANCE)
	var first := INF
	for index in range(1, points.size()):
		first = minf(first, BulletSimulation.screen_contact(from, to, points[index - 1], points[index], FormationCover.SHOT_CLEARANCE))
	return first
