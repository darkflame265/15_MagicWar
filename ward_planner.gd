class_name WardPlanner
extends RefCounted

const WINDUP := 0.30
const COOLDOWN := 4.0
const ARRIVAL_MARGIN := 0.12
const PLAN_INTERVAL := 0.10
const CAST_REACH := 615.0
const WALL_DEPTH := 30.0
const BODY_CONTACT := 17.5
const IMPACT_WINDOW := 0.48
const OUTER_BAND := 70.0
const INTERCEPT_OFFSETS := [36.0, 72.0, 108.0, 144.0]

enum Status { READY, OUT_OF_RANGE, IN_RANGE, TOO_LATE, COVERED }

class Crossing:
	var victim: CombatTarget
	var from: Vector2
	var to: Vector2
	var starts_at: float
	var duration: float
	var warning: VolleyWarning
	var depth := INF
	var bounds: Rect2
	var power: float
	var damage: float

class Intercept:
	var crossing: Crossing
	var arrival: float
	var wall: BarrierSystem.Wall

class Placement:
	var points := PackedVector2Array()
	var first_contact := INF
	var risk := 0.0
	var caster: BattalionBattle.Soldier
	var lane_contact := INF
	var lane_hits := 0
	var outer_hits := 0
	var too_late := false

var warnings: Array[VolleyWarning] = []
var next_plan := 0.0
var _player := CombatTarget.new()
var _golem := CombatTarget.new()

func _init() -> void:
	_player.max_hp = 100.0
	_golem.max_hp = BattleSpells.GOLEM_HP

func watch(warning: VolleyWarning) -> void:
	if warning not in warnings:
		warnings.append(warning)

func observe_impacts(impacts: PackedFloat32Array, units: PackedVector4Array, clock: float, delta: float) -> void:
	if warnings.is_empty():
		return
	for index in range(0, impacts.size(), 6):
		var kind := int(impacts[index + 4])
		if kind == BattleSpells.LIGHTNING_IMPACT:
			continue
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

func advance(battle: BattalionBattle, player := Vector2.ZERO, player_hp := 0.0) -> void:
	var clock := battle.clock
	_player.position = player
	_player.hp = player_hp
	_golem.hp = 0.0
	if battle.spells != null:
		_golem.position = battle.spells.point
		_golem.hp = battle.spells.hp
	var ready: Array[BattalionBattle.Soldier] = []
	var pending: Array[BattalionBattle.Soldier] = []
	var planning := clock >= next_plan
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
	if not planning:
		return
	next_plan = clock + PLAN_INTERVAL
	for index in range(warnings.size() - 1, -1, -1):
		if warnings[index].expired(clock):
			warnings.remove_at(index)
	if ready.is_empty():
		return
	for defense_team in 2:
		if not ready.any(func(mage: BattalionBattle.Soldier) -> bool: return mage.team == defense_team):
			continue
		var incoming := _collect_trajectories(battle, defense_team)
		if not _has_victims(incoming):
			continue
		_reserve_casts(battle, defense_team, incoming, ready, pending)

func _collect_trajectories(battle: BattalionBattle, defense_team: int) -> Array[Crossing]:
	var threats: Array[Crossing] = []
	var targets: Array[CombatTarget] = []
	for warning in warnings:
		if warning.team == defense_team or warning.launch_at > battle.clock + WINDUP + ARRIVAL_MARGIN + PLAN_INTERVAL or warning.expired(battle.clock):
			continue
		if targets.is_empty():
			targets = _living_defenders(battle, defense_team)
			if targets.is_empty():
				break
		threats.append_array(_crossings(battle, warning, targets))
	return threats

func _collect_threats(battle: BattalionBattle, team: int) -> Array[Crossing]:
	return _uncovered(_collect_trajectories(battle, team), battle.cover.barriers.walls, team)

func _has_victims(paths: Array[Crossing]) -> bool:
	return paths.any(func(path: Crossing) -> bool: return path.victim != null)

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
	if _golem.team == team and _golem.can_be_targeted_by(1 - team):
		targets.append(_golem)
	return targets

func _reserve_casts(battle: BattalionBattle, team: int, incoming: Array[Crossing], ready: Array[BattalionBattle.Soldier], pending: Array[BattalionBattle.Soldier]) -> void:
	var coverage := battle.cover.barriers.walls.duplicate()
	for mage in pending:
		if mage.team == team:
			coverage.append(_forecast_ward(mage))
	var threats := _uncovered(incoming, coverage, team)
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
		caster.ward_cast_at = battle.clock
		caster.ward_cast_origin = caster.position
		caster.ward_deploy_at = deploy_at
		ready.erase(caster)
		pending.append(caster)
		coverage.append(_forecast_ward(caster))
		if not ready.any(func(mage: BattalionBattle.Soldier) -> bool: return mage.team == team):
			break
		threats = _uncovered(incoming, coverage, team)

func _forecast_ward(mage: BattalionBattle.Soldier) -> BarrierSystem.Wall:
	var wall := BarrierSystem.Wall.new()
	wall.team = mage.team
	wall.hp = BarrierSystem.CURVED_WARD_HP
	wall.points = mage.ward_points
	wall.deploy_at = mage.ward_deploy_at
	wall.expires_at = wall.deploy_at + BarrierSystem.CURVED_WARD_DURATION
	return wall

func _best_incoming_lane(battle: BattalionBattle, team: int, threats: Array[Crossing], lane: Array, ready: Array[BattalionBattle.Soldier], deploy_at: float, outer_limit: float) -> Placement:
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
			var direct := _curve(crossing.victim.position, outward)
			var options: Array[PackedVector2Array] = [direct]
			if _nearest_caster(ready, team, direct[direct.size() >> 1]) == null:
				for offset in INTERCEPT_OFFSETS:
					options.append(_curve(crossing.to, outward, 42.0 + offset))
			for points in options:
				var center := points[points.size() >> 1]
				if not BattalionBattle.FIELD.grow(-8.0).has_point(center) or not battle.cover.outside_ruins(center, center).is_equal_approx(center):
					continue
				var caster := _nearest_caster(ready, team, center)
				if caster == null:
					continue
				var placement := _score(threats, points, deploy_at, crossing.warning, outer_limit)
				if placement.too_late and placement.lane_hits == 0:
					for mage in ready:
						if mage.team == team and mage.position.distance_squared_to(center) < CAST_REACH ** 2:
							mage.ward_status = Status.TOO_LATE
				if placement.lane_contact > deploy_at + ARRIVAL_MARGIN + PLAN_INTERVAL:
					continue
				if not _better_placement(placement, best):
					continue
				best = placement
				best.caster = caster
		if best.outer_hits > 0:
			break
	return best

func _better_placement(candidate: Placement, current: Placement) -> bool:
	if (candidate.outer_hits > 0) != (current.outer_hits > 0):
		return candidate.outer_hits > 0
	return candidate.risk > current.risk

func _nearest_caster(ready: Array[BattalionBattle.Soldier], team: int, point: Vector2) -> BattalionBattle.Soldier:
	var nearest: BattalionBattle.Soldier
	var closest := CAST_REACH ** 2
	for mage in ready:
		var distance := mage.position.distance_squared_to(point)
		if mage.team != team:
			continue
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
	return mage.hp > 0.0 and clock >= mage.ward_ready and clock >= mage.stun_until and clock >= mage.blink_until

func _advance_cast(battle: BattalionBattle, mage: BattalionBattle.Soldier) -> void:
	var clock := battle.clock
	var center := mage.ward_points[mage.ward_points.size() >> 1]
	if not _can_cast(mage, clock) or mage.position.distance_squared_to(center) >= CAST_REACH ** 2:
		cancel(mage)
		return
	if clock < mage.ward_deploy_at:
		return
	var placement := _score(_collect_threats(battle, mage.team), mage.ward_points, clock)
	if placement.risk > 0.0:
		battle.cover.barriers.cast_curved_ward(mage.team, mage.ward_points, mage.ward_cast_origin)
		mage.ward_ready = clock + COOLDOWN
	cancel(mage)

func _curve(target: Vector2, outward: Vector2, gap: float = 42.0) -> PackedVector2Array:
	var side := outward.orthogonal()
	var points := PackedVector2Array()
	for index in 9:
		var t := index / 4.0 - 1.0
		points.append(target + side * (BarrierSystem.WARD_HALF_SPAN * t) + outward * (gap + WALL_DEPTH * (1.0 - t * t)))
	return points

func _intercepts(paths: Array[Crossing], points: PackedVector2Array, deploy_at: float, expires_at: float) -> Array[Intercept]:
	var hits: Array[Intercept] = []
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	bounds = bounds.grow(FormationCover.SHOT_CLEARANCE)
	for crossing in paths:
		if not bounds.intersects(crossing.bounds, true):
			continue
		var contact := _contact(crossing.from, crossing.to, points)
		if contact == INF:
			continue
		var arrives := crossing.starts_at + crossing.duration * contact
		if arrives < deploy_at or arrives >= expires_at:
			continue
		var hit := Intercept.new()
		hit.crossing = crossing
		hit.arrival = arrives
		hits.append(hit)
	return hits

func _uncovered(paths: Array[Crossing], walls: Array[BarrierSystem.Wall], team: int) -> Array[Crossing]:
	var contacts: Array[Intercept] = []
	var remaining_hp: Dictionary[BarrierSystem.Wall, float] = {}
	for wall in walls:
		if wall.team == 1 - team or wall.hp <= 0.0:
			continue
		var hits := _intercepts(paths, wall.points, wall.deploy_at, wall.expires_at)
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
		remaining_hp[hit.wall] -= hit.crossing.power
	var remaining: Array[Crossing] = []
	for path in paths:
		if not blocked.has(path):
			remaining.append(path)
	return remaining

func _score(threats: Array[Crossing], points: PackedVector2Array, deploy_at: float, lane: VolleyWarning = null, outer_limit := 0.0) -> Placement:
	var placement := Placement.new()
	placement.points = points
	var blocked_damage := {}
	var hp := BarrierSystem.CURVED_WARD_HP
	var hits := _intercepts(threats, points, -INF, deploy_at + IMPACT_WINDOW)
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
		hp -= crossing.power
		if hp <= 0.0:
			break
	for victim: CombatTarget in blocked_damage:
		var damage: float = blocked_damage[victim]
		var urgency := 1.0 - victim.hp / victim.max_hp
		placement.risk += damage * (1.0 + urgency)
	if placement.risk > 0.0:
		var lead := placement.first_contact - deploy_at
		placement.risk *= 1.0 + 0.30 * clampf(1.0 - lead / IMPACT_WINDOW, 0.0, 1.0)
	return placement

func _crossings(battle: BattalionBattle, warning: VolleyWarning, defenders: Array[CombatTarget]) -> Array[Crossing]:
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
	for index in warning.rays.size():
		if warning.spent[index] != 0:
			continue
		var ray := warning.rays[index]
		var velocity := Vector2(ray.z, ray.w)
		var origin := Vector2(ray.x, ray.y)
		var from := origin + velocity * elapsed
		var to := from + velocity * duration
		var cheapest := INF
		var victim: CombatTarget
		var damage := warning.damage[index]
		var low := from.min(to) - Vector2.ONE * 32.0
		var high := from.max(to) + Vector2.ONE * 32.0
		for defender in defenders:
			var center := defender.position
			if center.x < low.x or center.x > high.x or center.y < low.y or center.y > high.y:
				continue
			var contact := BulletSimulation.screen_contact(from, to, center, center, BODY_CONTACT)
			var reduction := 1.0
			var soldier := defender as BattalionBattle.Soldier
			if soldier != null:
				var squad := battle.squads[soldier.squad_index]
				if squad.role == BattalionBattle.Role.SHIELD:
					var facing := soldier.guard_facing if soldier.guard_facing != Vector2.ZERO else squad.facing
					contact = minf(contact, BulletSimulation.shield_contact(from, to, center, facing))
					if -velocity.normalized().dot(facing) > BattalionBattle.SHIELD_FACING_DOT:
						reduction = 1.0 - BattalionBattle.SHIELD_REDUCTION
			if contact < cheapest:
				cheapest = contact
				victim = defender
				damage = warning.damage[index] * reduction
		var crossing := Crossing.new()
		crossing.victim = victim
		crossing.from = from
		crossing.to = from.lerp(to, cheapest) if victim != null else to
		crossing.bounds = Rect2(from.min(crossing.to), (crossing.to - from).abs())
		crossing.starts_at = begins
		crossing.duration = duration * cheapest if victim != null else duration
		crossing.warning = warning
		if victim != null:
			crossing.depth = warning.source.distance_to(crossing.to)
		crossing.power = warning.damage[index]
		crossing.damage = damage
		targets.append(crossing)
	return targets

func _contact(from: Vector2, to: Vector2, points: PackedVector2Array) -> float:
	var first := INF
	for index in range(1, points.size()):
		first = minf(first, BulletSimulation.screen_contact(from, to, points[index - 1], points[index], FormationCover.SHOT_CLEARANCE))
	return first
