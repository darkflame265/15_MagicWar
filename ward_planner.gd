class_name WardPlanner
extends RefCounted

const WINDUP := 0.30
const ARRIVAL_MARGIN := 0.12
const PLAN_INTERVAL := 0.10
const CAST_REACH := 205.0
const FRONT_GUARD_REACH := 218.0
const WALL_DEPTH := 30.0
const BODY_CONTACT := 17.5
const IMPACT_WINDOW := 0.48

class Crossing:
	var victim: BattalionBattle.Soldier
	var from: Vector2
	var to: Vector2
	var starts_at: float
	var duration: float
	var source: Vector2
	var power: float
	var damage: float

class Intercept:
	var crossing: Crossing
	var arrival: float

class Placement:
	var points := PackedVector2Array()
	var first_contact := INF
	var risk := 0.0
	var reach := 0.0

var warnings: Array[VolleyWarning] = []
var next_plan := 0.0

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

func advance(battle: BattalionBattle) -> void:
	var clock := battle.clock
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
		var threats := _collect_threats(battle, defense_team)
		if threats.is_empty():
			continue
		_reserve_casts(battle, defense_team, threats, ready, pending)

func _collect_threats(battle: BattalionBattle, defense_team: int) -> Array[Crossing]:
	var threats: Array[Crossing] = []
	for warning in warnings:
		if warning.team != defense_team and warning.launch_at <= battle.clock + WINDUP + ARRIVAL_MARGIN + PLAN_INTERVAL:
			threats.append_array(_crossings(battle, warning))
	return threats

func _reserve_casts(battle: BattalionBattle, team: int, threats: Array[Crossing], ready: Array[BattalionBattle.Soldier], pending: Array[BattalionBattle.Soldier]) -> void:
	var deploy_at := battle.clock + WINDUP
	for mage in pending:
		if mage.team == team:
			_remove_intercepts(threats, mage.ward_points, mage.ward_deploy_at)
	while not threats.is_empty():
		var best := Placement.new()
		var caster: BattalionBattle.Soldier
		var checked := {}
		for crossing in threats:
			var outward := crossing.victim.position.direction_to(crossing.source)
			var key := Vector2i(crossing.victim.get_instance_id(), roundi(outward.angle() * 8.0))
			if checked.has(key):
				continue
			checked[key] = true
			var front := battle.squads[crossing.victim.squad_index].role == BattalionBattle.Role.SHIELD
			var points := _curve(crossing.victim.position, outward, 16.0 if front else 42.0)
			if _overlaps_pending(pending, team, points):
				continue
			var center := points[points.size() >> 1]
			if not BattalionBattle.FIELD.grow(-8.0).has_point(center) or not battle.cover.outside_ruins(center, center).is_equal_approx(center):
				continue
			var reach := FRONT_GUARD_REACH if front else CAST_REACH
			var closest := reach ** 2
			var candidate: BattalionBattle.Soldier
			for mage in ready:
				var distance := mage.position.distance_squared_to(center)
				if mage.team == team and distance < closest:
					closest = distance
					candidate = mage
			if candidate == null:
				continue
			var placement := _score(threats, points, deploy_at)
			if placement.first_contact <= deploy_at + ARRIVAL_MARGIN + PLAN_INTERVAL and placement.risk > best.risk:
				best = placement
				best.reach = reach
				caster = candidate
		if caster == null:
			break
		caster.ward_points = best.points
		caster.ward_reach = best.reach
		caster.ward_cast_at = battle.clock
		caster.ward_deploy_at = deploy_at
		ready.erase(caster)
		pending.append(caster)
		_remove_intercepts(threats, best.points, deploy_at)

func _can_cast(mage: BattalionBattle.Soldier, clock: float) -> bool:
	return mage.hp > 0.0 and clock >= mage.ward_ready and clock >= mage.stun_until and clock >= mage.blink_until

func _advance_cast(battle: BattalionBattle, mage: BattalionBattle.Soldier) -> void:
	var clock := battle.clock
	var center := mage.ward_points[mage.ward_points.size() >> 1]
	if not _can_cast(mage, clock) or mage.position.distance_squared_to(center) > mage.ward_reach ** 2:
		cancel(mage)
		return
	if clock < mage.ward_deploy_at:
		return
	var placement := _score(_collect_threats(battle, mage.team), mage.ward_points, clock)
	if placement.risk > 0.0:
		battle.cover.barriers.cast_curved_ward(mage.team, mage.ward_points)
		mage.ward_ready = clock + FormationCover.WARD_COOLDOWN
	cancel(mage)

func _overlaps_pending(pending: Array[BattalionBattle.Soldier], team: int, points: PackedVector2Array) -> bool:
	var center := points[points.size() >> 1]
	var chord := points[0].direction_to(points[-1])
	for mage in pending:
		if mage.team != team:
			continue
		var other := mage.ward_points
		if center.distance_squared_to(other[other.size() >> 1]) < 64.0 ** 2 and absf(chord.dot(other[0].direction_to(other[-1]))) > 0.86:
			return true
	return false

func _curve(target: Vector2, outward: Vector2, gap: float = 42.0) -> PackedVector2Array:
	var side := outward.orthogonal()
	var points := PackedVector2Array()
	for index in 9:
		var t := index / 4.0 - 1.0
		points.append(target + side * (BarrierSystem.WARD_HALF_SPAN * t) + outward * (gap + WALL_DEPTH * (1.0 - t * t)))
	return points

func _intercepts(threats: Array[Crossing], points: PackedVector2Array, deploy_at: float) -> Array[Intercept]:
	var hits: Array[Intercept] = []
	for crossing in threats:
		var contact := _contact(crossing.from, crossing.to, points)
		if contact == INF:
			continue
		var arrives := crossing.starts_at + crossing.duration * contact
		if arrives < deploy_at or arrives >= deploy_at + IMPACT_WINDOW:
			continue
		var hit := Intercept.new()
		hit.crossing = crossing
		hit.arrival = arrives
		hits.append(hit)
	hits.sort_custom(func(a: Intercept, b: Intercept) -> bool: return a.arrival < b.arrival)
	return hits

func _remove_intercepts(threats: Array[Crossing], points: PackedVector2Array, deploy_at: float) -> void:
	var hp := BarrierSystem.CURVED_WARD_HP
	for hit in _intercepts(threats, points, deploy_at):
		threats.erase(hit.crossing)
		hp -= hit.crossing.power
		if hp <= 0.0:
			break

func _score(threats: Array[Crossing], points: PackedVector2Array, deploy_at: float) -> Placement:
	var placement := Placement.new()
	placement.points = points
	var blocked_damage := {}
	var hp := BarrierSystem.CURVED_WARD_HP
	for hit in _intercepts(threats, points, deploy_at):
		var crossing := hit.crossing
		placement.first_contact = minf(placement.first_contact, hit.arrival)
		blocked_damage[crossing.victim] = float(blocked_damage.get(crossing.victim, 0.0)) + crossing.damage
		hp -= crossing.power
		if hp <= 0.0:
			break
	for victim: BattalionBattle.Soldier in blocked_damage:
		var damage: float = blocked_damage[victim]
		var urgency := 1.0 - victim.hp / victim.max_hp
		placement.risk += damage * (1.0 + urgency)
	# Earlier danger breaks ties without excluding a low-damage threat.
	if placement.risk > 0.0:
		var lead := placement.first_contact - deploy_at
		placement.risk *= 1.0 + 0.30 * clampf(1.0 - lead / IMPACT_WINDOW, 0.0, 1.0)
	return placement

func _crossings(battle: BattalionBattle, warning: VolleyWarning) -> Array[Crossing]:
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
		var victim: BattalionBattle.Soldier
		var damage := warning.damage[index]
		for squad in battle.squads:
			if squad.team == warning.team or squad.count == 0:
				continue
			for soldier in squad.soldiers:
				if soldier.hp <= 0.0:
					continue
				var center := soldier.position
				if center.x < minf(from.x, to.x) - 28 or center.x > maxf(from.x, to.x) + 28 or center.y < minf(from.y, to.y) - 28 or center.y > maxf(from.y, to.y) + 28:
					continue
				var contact := BulletSimulation.screen_contact(from, to, center, center, BODY_CONTACT)
				var reduction := 1.0
				if squad.role == BattalionBattle.Role.SHIELD:
					var facing := soldier.guard_facing if soldier.guard_facing != Vector2.ZERO else squad.facing
					contact = minf(contact, BulletSimulation.shield_contact(from, to, center, facing))
					if -velocity.normalized().dot(facing) > 0.58:
						reduction = 0.18
				if contact < cheapest:
					cheapest = contact
					victim = soldier
					damage = warning.damage[index] * reduction
		if victim == null:
			continue
		var impact := from.lerp(to, cheapest)
		var travel_time := duration * cheapest
		if _blocked_before(battle.cover.barriers, warning.team, origin, impact, warning.launch_at, elapsed + travel_time):
			continue
		var crossing := Crossing.new()
		crossing.victim = victim
		crossing.from = from
		crossing.to = impact
		crossing.starts_at = begins
		crossing.duration = travel_time
		crossing.source = warning.source
		crossing.power = warning.damage[index]
		crossing.damage = damage
		targets.append(crossing)
	return targets

func _blocked_before(barriers: BarrierSystem, attacker_team: int, from: Vector2, to: Vector2, starts_at: float, interval: float) -> bool:
	for wall in barriers.walls:
		if wall.team == attacker_team or wall.hp <= 0.0:
			continue
		var contact := _contact(from, to, wall.points)
		if contact < INF:
			var arrival := starts_at + interval * contact
			if wall.deploy_at <= arrival and wall.expires_at > arrival:
				return true
	return false

func _contact(from: Vector2, to: Vector2, points: PackedVector2Array) -> float:
	var first := INF
	for index in range(1, points.size()):
		first = minf(first, BulletSimulation.screen_contact(from, to, points[index - 1], points[index], FormationCover.SHOT_CLEARANCE))
	return first