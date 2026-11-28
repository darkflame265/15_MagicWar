class_name BattleKnight
extends RefCounted

const MAX_HP := 1440.0
const MOVE_SPEED := 171.0
const SLASH_RANGE := 55.0
const SLASH_POWER := 36.0
const SLASH_WINDUP := 0.30
const SLASH_INTERVAL := 1.4
const WHIRL_RANGE := 95.0
const WHIRL_POWER := 34.0
const WHIRL_WINDUP := 0.65
const WHIRL_COOLDOWN := 8.0
const GUARD_CLEARANCE := 53.0
const ROUTE_INTERVAL := 0.48
const WAYPOINT_TOLERANCE := 11.0
const STALL_TIME := 0.40

enum Attack { NONE, SLASH, WHIRL }

var target: CombatTarget
var flank_path := PackedVector2Array()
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
var _progress_origin := Vector2.ZERO
var _progress_until := 0.0
var _blocked_waypoint := Vector2.ZERO
var _blocked_until := 0.0

func interrupt() -> void:
	attack = Attack.NONE
	_progress_until = 0.0

func advance(battle: BattalionBattle, squad: BattalionBattle.Squad, delta: float, boss: FieldBoss) -> void:
	var unit := squad.soldiers[0]
	var clock := battle.clock
	if unit.hp <= 0.0 or clock < unit.stun_until or clock < unit.blink_until:
		interrupt()
		unit.velocity = Vector2.ZERO
		return
	var hostile_boss := boss != null and boss.can_be_targeted_by(unit.team)
	if hostile_boss and boss.charge_threatens(unit.position):
		interrupt()
		next_plan = clock
		_move(battle, squad, unit.position + boss.charge_escape(unit.position) * 150.0, delta)
		return
	if attack != Attack.NONE:
		if clock >= attack_resolves:
			_release(battle, unit, boss)
		return
	if clock < recovery_until:
		return
	if target != null and (not target.can_be_targeted_by(unit.team) or (target is FieldBoss and target != boss)):
		target = null
		next_plan = clock
	var guards := _living_guards(battle, unit.team)
	var in_range := target != null and _can_slash(battle, guards, unit.position, target)
	var soldier_target := target as BattalionBattle.Soldier
	if not in_range or soldier_target == null or battle.squads[soldier_target.squad_index].role == BattalionBattle.Role.KNIGHT:
		var nearby := _exposed_target(battle, unit, guards)
		if nearby != null:
			target = nearby
			in_range = true
		elif hostile_boss and _can_slash(battle, guards, unit.position, boss):
			target = boss
			in_range = true
	if in_range:
		unit.velocity = Vector2.ZERO
		_progress_until = 0.0
		next_plan = clock
		if clock >= attack_ready:
			if clock >= whirl_ready and _cluster_size(battle, unit.team, unit.position) >= 3:
				_begin(Attack.WHIRL, unit.position, squad.facing, clock)
			else:
				_begin(Attack.SLASH, unit.position, unit.position.direction_to(target.position), clock)
		return
	if clock >= next_plan:
		next_plan = clock + ROUTE_INTERVAL
		_plan_engagement(battle, squad, unit, guards, boss)
	if target == null or path_index >= flank_path.size():
		_move(battle, squad, unit.position, delta)
		_progress_until = 0.0
		return
	var goal := flank_path[path_index]
	if _progress_until == 0.0 or unit.position.distance_squared_to(_progress_origin) >= 8.0 ** 2:
		_progress_origin = unit.position
		_progress_until = clock + STALL_TIME
	elif clock >= _progress_until:
		_blocked_waypoint = goal
		_blocked_until = clock + ROUTE_INTERVAL * 2.0
		_progress_until = 0.0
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

func _exposed_target(battle: BattalionBattle, unit: BattalionBattle.Soldier, guards: PackedVector2Array) -> BattalionBattle.Soldier:
	var best: BattalionBattle.Soldier
	var distance := SLASH_RANGE ** 2
	for squad in battle.squads:
		if squad.team == unit.team or squad.count == 0 or squad.role == BattalionBattle.Role.SHIELD or squad.role == BattalionBattle.Role.KNIGHT:
			continue
		for enemy in squad.soldiers:
			var gap := unit.position.distance_squared_to(enemy.position)
			if gap <= distance and enemy.can_be_targeted_by(unit.team) and _can_slash(battle, guards, unit.position, enemy):
				best = enemy
				distance = gap
	return best

func _living_guards(battle: BattalionBattle, team: int) -> PackedVector2Array:
	var guards := PackedVector2Array()
	for squad in battle.squads:
		if squad.team == team or squad.role != BattalionBattle.Role.SHIELD:
			continue
		for guard in squad.soldiers:
			if guard.hp > 0.0:
				guards.append(guard.position)
	return guards

func _plan_engagement(battle: BattalionBattle, order: BattalionBattle.Squad, unit: BattalionBattle.Soldier, guards: PackedVector2Array, boss: FieldBoss = null) -> void:
	target = null
	flank_path.clear()
	path_index = 0
	var outward := Vector2.LEFT if order.team == 0 else Vector2.RIGHT
	var facing := Vector2.ZERO
	for squad in battle.squads:
		if squad.team != unit.team and squad.role == BattalionBattle.Role.SHIELD and squad.count > 0:
			facing += squad.facing * squad.count
	if facing.length_squared() > 1.0:
		outward = facing.normalized()
	var nodes := _route_nodes(battle, unit.position, guards, outward)
	var distance := PackedFloat32Array()
	distance.resize(nodes.size())
	distance.fill(INF)
	distance[0] = 0.0
	var previous := PackedInt32Array()
	previous.resize(nodes.size())
	previous.fill(-1)
	var visited := PackedByteArray()
	visited.resize(nodes.size())
	for step in nodes.size():
		var nearest := -1
		var shortest := INF
		for i in nodes.size():
			if visited[i] == 0 and distance[i] < shortest:
				nearest = i
				shortest = distance[i]
		if nearest == -1:
			break
		visited[nearest] = 1
		for i in nodes.size():
			if visited[i] != 0 or (nearest == 0 and _recently_blocked(battle.clock, nodes[i])):
				continue
			var length := shortest + nodes[nearest].distance_to(nodes[i])
			if length < distance[i] and _route_clear(battle, guards, nodes[nearest], nodes[i]):
				distance[i] = length
				previous[i] = nearest
	var best := INF
	var last := -1
	var attack_point := Vector2.ZERO
	var candidates: Array[CombatTarget] = []
	if boss != null and boss.can_be_targeted_by(unit.team):
		candidates.append(boss)
	for squad in battle.squads:
		if squad.team == unit.team or squad.count == 0 or squad.role == BattalionBattle.Role.SHIELD:
			continue
		for enemy in squad.soldiers:
			if enemy.can_be_targeted_by(unit.team):
				candidates.append(enemy)
	for enemy in candidates:
		var flank := not guards.is_empty() and enemy is BattalionBattle.Soldier
		var guard := _closest_guard(guards, enemy.position) if flank else Vector2.ZERO
		if flank and (enemy.position - guard).dot(outward) > -8.0:
			continue
		var penalty := 0.0
		if enemy is BattalionBattle.Soldier and battle.squads[(enemy as BattalionBattle.Soldier).squad_index].role == BattalionBattle.Role.KNIGHT:
			penalty = BattalionBattle.FIELD.size.length()
		for i in nodes.size():
			if distance[i] + penalty >= best:
				continue
			var approach := enemy.position.move_toward(nodes[i], SLASH_RANGE - 6.0) - enemy.position
			for angle in [0.0, -0.65, 0.65]:
				var point := battle._within_field(enemy.position + approach.rotated(angle))
				if flank and (point - guard).dot(outward) > -12.0:
					continue
				if i == 0 and _recently_blocked(battle.clock, point):
					continue
				var length := distance[i] + nodes[i].distance_to(point) + penalty
				if length >= best or not _can_slash(battle, guards, point, enemy) or not _route_clear(battle, guards, nodes[i], point):
					continue
				best = length
				last = i
				attack_point = point
				target = enemy
				if angle == 0.0:
					break
		if target is FieldBoss:
			break
	if last == -1:
		return
	flank_path.append(attack_point)
	while last > 0:
		if nodes[last].distance_squared_to(flank_path[-1]) > 1.0:
			flank_path.append(nodes[last])
		last = previous[last]
	flank_path.reverse()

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
	for wall in battle.cover.ruins:
		var a := wall.points[0]
		var b := wall.points[1]
		var line := a.direction_to(b)
		var side := line.orthogonal() * 25.0
		for candidate in [a - line * 28.0 + side, a - line * 28.0 - side, b + line * 28.0 + side, b + line * 28.0 - side]:
			nodes.append(battle._within_field(candidate))
	return nodes

func _route_clear(battle: BattalionBattle, guards: PackedVector2Array, from: Vector2, to: Vector2) -> bool:
	return _safe_path(guards, from, to, GUARD_CLEARANCE) and battle.cover.walk_target(from, to).is_equal_approx(to)

func _recently_blocked(clock: float, point: Vector2) -> bool:
	return clock < _blocked_until and point.distance_squared_to(_blocked_waypoint) <= 22.0 ** 2

func _can_slash(battle: BattalionBattle, guards: PackedVector2Array, from: Vector2, enemy: CombatTarget) -> bool:
	return _in_reach(battle, from, enemy, SLASH_RANGE) and _safe_path(guards, from, enemy.position, 26.0)

func _safe_path(guards: PackedVector2Array, from: Vector2, to: Vector2, clearance: float) -> bool:
	for guard in guards:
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
		if squad.team == team or squad.count == 0 or squad.center.distance_squared_to(point) > 245.0 ** 2:
			continue
		for enemy in squad.soldiers:
			if enemy.can_be_targeted_by(team) and _in_reach(battle, point, enemy, WHIRL_RANGE):
				total += 1
	return total

func _in_reach(battle: BattalionBattle, origin: Vector2, victim: CombatTarget, reach: float) -> bool:
	return origin.distance_squared_to(victim.position) <= reach ** 2 and battle.cover.firing_obstacle(origin, victim.position) == -1

func _begin(kind: Attack, point: Vector2, axis: Vector2, clock: float) -> void:
	attack = kind
	attack_origin = point
	attack_axis = axis if axis != Vector2.ZERO else Vector2.RIGHT
	attack_started = clock
	attack_resolves = clock + (WHIRL_WINDUP if kind == Attack.WHIRL else SLASH_WINDUP)
	attack_ready = clock + SLASH_INTERVAL

func _release(battle: BattalionBattle, unit: BattalionBattle.Soldier, boss: FieldBoss) -> void:
	if attack == Attack.WHIRL:
		for squad in battle.squads:
			if squad.team == unit.team or squad.count == 0:
				continue
			for enemy in squad.soldiers:
				if enemy.can_be_targeted_by(unit.team) and _in_reach(battle, attack_origin, enemy, WHIRL_RANGE):
					_hit(battle, unit, enemy, WHIRL_POWER)
		if boss != null and boss.can_be_targeted_by(unit.team) and _in_reach(battle, attack_origin, boss, WHIRL_RANGE):
			_hit(battle, unit, boss, WHIRL_POWER)
		whirl_ready = battle.clock + WHIRL_COOLDOWN
	else:
		if target != null and target.can_be_targeted_by(unit.team) and (not target is FieldBoss or target == boss) and _in_reach(battle, attack_origin, target, SLASH_RANGE):
			var toward := attack_origin.direction_to(target.position)
			if toward == Vector2.ZERO or attack_axis.dot(toward) >= 0.25:
				_hit(battle, unit, target, SLASH_POWER)
	last_swing = attack
	swing_origin = attack_origin
	swing_axis = attack_axis
	swing_at = battle.clock
	recovery_until = battle.clock + (0.52 if attack == Attack.WHIRL else 0.22)
	interrupt()

func _hit(battle: BattalionBattle, unit: BattalionBattle.Soldier, target_hit: CombatTarget, power: float) -> void:
	var damage := power * unit.support.attack_multiplier(battle.clock)
	if target_hit is FieldBoss:
		target_hit.hp = maxf(0.0, target_hit.hp - damage * BattalionBattle.ALLIED_BOSS_DAMAGE)
		return
	var enemy := target_hit as BattalionBattle.Soldier
	var squad := battle.squads[enemy.squad_index]
	var direction := attack_origin.direction_to(enemy.position)
	var guarded := squad.role == BattalionBattle.Role.SHIELD and enemy.guard_facing.dot(-direction) > 0.58
	damage *= 0.18 if guarded else 1.0
	enemy.hp = maxf(0.0, enemy.hp - enemy.support.remaining_damage(damage, battle.clock))
	battle._mark_hit(enemy, direction, guarded, CombatEffects.now())

func _move(battle: BattalionBattle, squad: BattalionBattle.Squad, goal: Vector2, delta: float, guards := PackedVector2Array()) -> void:
	var unit := squad.soldiers[0]
	var destination := battle.cover.walk_target(unit.position, battle._within_field(goal))
	var motion := BattleSteering.seek(unit.position, destination, MOVE_SPEED, 12.0)
	unit.velocity = BattleSteering.accelerate(unit.velocity, motion, 1000.0, delta)
	var next := unit.position + unit.velocity * delta
	next = battle._within_field(battle.cover.outside_ruins(next, unit.position))
	if _safe_path(guards, unit.position, next, GUARD_CLEARANCE):
		unit.position = next
	else:
		unit.velocity = Vector2.ZERO
	squad.center = unit.position
	if unit.velocity.length_squared() > 25.0:
		squad.facing = unit.velocity.normalized()
		squad.side = squad.facing.orthogonal()

func draw(canvas: CanvasItem, point: Vector2, unit: BattalionBattle.Soldier, heading: Vector2, color: Color, clock: float) -> void:
	var forward := attack_axis if attack != Attack.NONE else heading
	var side := forward.orthogonal()
	if attack != Attack.NONE:
		var fill := clampf((clock - attack_started) / (attack_resolves - attack_started), 0.0, 1.0)
		var reach := WHIRL_RANGE if attack == Attack.WHIRL else SLASH_RANGE
		if attack == Attack.WHIRL:
			canvas.draw_circle(attack_origin, reach, Color(color, 0.13), true, -1.0, true)
			canvas.draw_arc(attack_origin, reach, 0.0, TAU, 52, Color(color, 0.55), 2.0, true)
			canvas.draw_arc(attack_origin, reach, -PI * 0.5, -PI * 0.5 + TAU * fill, 48, Color.WHITE, 3.0, true)
		else:
			canvas.draw_arc(attack_origin, reach, forward.angle() - 0.85, forward.angle() + 0.85, 16, Color(color, 0.38 + fill * 0.58), 3.0, true)
	var age := clock - swing_at
	if age < 0.24:
		var fade := 1.0 - age / 0.24
		var angle := swing_axis.angle()
		var arc_start := angle - 0.95
		var arc_end := angle + 0.95
		var radius := SLASH_RANGE
		if last_swing == Attack.WHIRL:
			arc_end = arc_start + TAU
			radius = WHIRL_RANGE
		canvas.draw_arc(swing_origin, radius * (0.77 + age), arc_start, arc_end, 48, Color(color, fade), 7.0 * fade, true)
		canvas.draw_arc(swing_origin, radius * (0.77 + age), arc_start, arc_end, 48, Color(Color.WHITE, fade), 2.0, true)
	var armor := PackedVector2Array([point + forward * 19, point + side * 14, point - forward * 15, point - side * 14])
	canvas.draw_colored_polygon(armor, color.darkened(0.35))
	armor.append(armor[0])
	canvas.draw_polyline(armor, Color("#f8dc99"), 2.6, true)
	canvas.draw_circle(point + forward * 3.0, 6.5, Color("#f7ecd4"), true, -1.0, true)
	var grip := point + side * 16 + forward * 8.0
	canvas.draw_line(grip - forward * 6, grip + forward * 24, Color("#fff2c9"), 4.0, true)
	canvas.draw_line(grip - side * 5, grip + side * 5, Color("#ffc86c"), 3.0, true)
	canvas.draw_line(point + Vector2(-19, -25), point + Vector2(19, -25), Color("#172333"), 4)
	canvas.draw_line(point + Vector2(-19, -25), point + Vector2(-19 + 38 * unit.hp / unit.max_hp, -25), color, 3)
