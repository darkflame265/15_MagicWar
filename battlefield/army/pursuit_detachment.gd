class_name PursuitDetachment
extends RefCounted

const SHARE := 0.50
const GUARD_REACH := 200.0
const GUARD_MIN_REACH := 175.0
const GUARD_MAX_REACH := 225.0
const SECOND_LINE_REACH := 240.0
const GUARD_ARRIVAL_RADIUS := 60.0
const JOIN_REACH := 30.0
const ARCHER_NOTICE_REACH := 1040.0
const MAGE_NOTICE_REACH := 1000.0
const ARCHER_FIRE_REACH := 840.0
const MAGE_FIRE_REACH := 780.0
const ARCHER_AIM_KEEP_REACH := 960.0
const MAGE_AIM_KEEP_REACH := 900.0
const RELEASE_TIME := 0.12
const RELEASE_SPEED_FACTOR := 0.30
const SPEED := 320.0

# Fill nine shield, eighteen archer, two mage and one cleric seat per group of thirty.
const ROLE_ORDER := [0, 1, 1, 2, 1, 0, 1, 3, 1, 0, 1, 2, 1, 0, 1, 1, 0, 1,
	0, 1, 1, 0, 1, 1, 0, 1, 1, 0, 1, 1]
const MAIN_MINIMUM := [10, 12, 2, 2]

class Member:
	var unit: BattalionBattle.Soldier
	var order: BattalionBattle.Squad
	var joining := true
	var seat := 0
	var warning: VolleyWarning
	var shooters: Array[BattalionBattle.Soldier] = []
	var plan := SoldierFire.AimPlan.new()
	var next_aim := 0.0
	var next_post_check := 0.0
	var firing_post := Vector2.INF
	var firing_guard: Member

var members: Dictionary[BattalionBattle.Soldier, Member] = {}
var _last_total := -1
var anchor := Vector2.ZERO
var _guards: Array[Member] = []
var _lead_guard: Member
var _facing := Vector2.LEFT

func sync_individual(battle: BattalionBattle) -> void:
	var changed := battle.counts.y != _last_total
	for unit in members.keys():
		if not unit.can_be_targeted_by(0):
			_remove(unit)
			changed = true
	if not changed:
		return
	_last_total = battle.counts.y
	var wanted := PackedInt32Array([0, 0, 0, 0])
	for rank in floori(_last_total * SHARE):
		wanted[ROLE_ORDER[rank % ROLE_ORDER.size()]] += 1
	var available: Array[Array] = [[], [], [], []]
	for roster in battle.squads:
		for unit in roster.soldiers:
			if unit.can_be_targeted_by(0) and unit.field_role < available.size():
				available[unit.field_role].append(unit)
	for role in wanted.size():
		var quota := mini(wanted[role], maxi(0, available[role].size() - MAIN_MINIMUM[role]))
		for unit in members.keys():
			if unit.field_role != role:
				continue
			if quota > 0:
				quota -= 1
			else:
				_remove(unit)
		var candidates: Array = available[role].filter(func(unit: BattalionBattle.Soldier) -> bool: return not members.has(unit))
		for index in quota:
			var slot := floori((index + 0.5) * candidates.size() / quota)
			var unit: BattalionBattle.Soldier = candidates[slot]
			var member := Member.new()
			member.unit = unit
			member.order = battle.squads[unit.squad_index]
			unit.pursuit_assigned = true
			unit.personal_plan_at = battle.clock
			SoldierFire.cancel_mobile(unit)
			members[unit] = member

func sync(battle: BattalionBattle, player: Vector2) -> void:
	var changed := battle.counts.y != _last_total
	for unit in members.keys():
		if unit.hp <= 0.0 or not unit.active:
			_remove(unit)
			changed = true
	if not changed:
		return
	_last_total = battle.counts.y
	var quota := floori(_last_total * SHARE)
	var wanted := PackedInt32Array([0, 0, 0, 0])
	for rank in quota:
		wanted[ROLE_ORDER[rank % ROLE_ORDER.size()]] += 1
	var assigned := PackedInt32Array([0, 0, 0, 0])
	var main := PackedInt32Array([0, 0, 0, 0])
	var origins: Dictionary[BattalionBattle.Squad, int] = {}
	for order in battle.squads:
		if order.team != 1 or order.role >= MAIN_MINIMUM.size():
			continue
		var in_main := 0
		for unit in order.soldiers:
			if unit.hp <= 0.0 or not unit.active:
				continue
			if members.has(unit):
				assigned[order.role] += 1
			else:
				in_main += 1
		main[order.role] += in_main
		origins[order] = in_main
	for unit in members.keys():
		var member := members[unit]
		var role := member.order.role
		if assigned[role] > wanted[role] or main[role] < MAIN_MINIMUM[role] or origins[member.order] < _donor_minimum(member.order):
			_remove(unit)
			assigned[role] -= 1
			main[role] += 1
			origins[member.order] += 1
	anchor = _main_front(battle, player)
	for role in wanted.size():
		while assigned[role] < wanted[role] and main[role] > MAIN_MINIMUM[role]:
			var pick: BattalionBattle.Soldier
			var score := INF
			for order in origins:
				if order.role != role:
					continue
				if origins[order] <= _donor_minimum(order):
					continue
				for unit in order.soldiers:
					if unit.hp <= 0.0 or not unit.active or members.has(unit):
						continue
					var donor_share := float(origins[order]) / maxi(1, order.count)
					var cost := unit.position.distance_to(anchor) - donor_share * 500.0
					if cost < score:
						pick = unit
						score = cost
			if pick == null:
				break
			var order := battle.squads[pick.squad_index]
			battle.rear_response.release_unit(pick)
			if order.player_aim != null:
				battle._cancel_player_volley(order)
			var member := Member.new()
			member.unit = pick
			member.order = order
			member.seat = _open_seat(role)
			pick.pursuit_assigned = true
			battle.cover.release(pick.cover_slot, pick.get_instance_id())
			pick.cover_slot = -1
			pick.evade_point = Vector2.ZERO
			pick.firing_point = Vector2.ZERO
			pick.firing_blocked = false
			pick.peeking = false
			member.shooters.append(pick)
			members[pick] = member
			assigned[role] += 1
			main[role] -= 1
			origins[order] -= 1
	_guards.clear()
	for member: Member in members.values():
		if member.order.role == BattalionBattle.Role.SHIELD:
			_guards.append(member)

func _open_seat(role: int) -> int:
	var occupied := {}
	for member: Member in members.values():
		if member.order.role == role:
			occupied[member.seat] = true
	var seat := 0
	while occupied.has(seat):
		seat += 1
	return seat

func advance(battle: BattalionBattle, delta: float, player: Vector2, boss: FieldBoss, bullets: BulletField) -> void:
	if members.is_empty():
		return
	anchor = _main_front(battle, player)
	var heading := anchor.direction_to(player)
	if heading != Vector2.ZERO:
		_facing = Vector2.from_angle(rotate_toward(_facing.angle(), heading.angle(), 5.0 * delta))
	_update_lead_guard(player)
	var lead_index := _guards.find(_lead_guard)
	for index in _guards.size():
		var member := _guards[index]
		if not _can_move(member, battle.clock):
			continue
		var rank := index
		if index == 0:
			rank = lead_index
		elif index == lead_index:
			rank = 0
		var unit := member.unit
		var goal := _guard_goal(battle, unit, player, rank)
		unit.guard_facing = unit.position.direction_to(player)
		_update_joining(member, goal)
		_move(battle, unit, goal, player, delta, false, true)
	for member: Member in members.values():
		if member.order.role == BattalionBattle.Role.SHIELD or not _can_move(member, battle.clock):
			continue
		var unit := member.unit
		var reach := MAGE_FIRE_REACH if member.order.role == BattalionBattle.Role.MAGE else ARCHER_FIRE_REACH
		if battle.clock < unit.close_escape_until:
			_cancel(member)
			_move(battle, unit, unit.close_goal, player, delta)
			battle.advance_mobile_fire(member.order, unit, player, reach, bullets, true)
			continue
		var guard := _rear_guard(member)
		var goal := _rear_station(battle, member, guard, player)
		if member.order.role != BattalionBattle.Role.CLERIC:
			_update_firing_post(battle, member, guard, goal, player)
			if member.firing_post != Vector2.INF:
				goal = member.firing_post
				guard = member.firing_guard
		_update_joining(member, goal)
		if unit.mobile_warning != null:
			_move(battle, unit, goal, player, delta)
			battle.advance_mobile_fire(member.order, unit, player, reach, bullets, true)
			continue
		if member.order.role == BattalionBattle.Role.CLERIC:
			goal = _cleric_goal(battle, member, goal)
		else:
			if unit.ward_points.is_empty() and _ready_to_aim(member, guard, player):
				member.joining = false
				_aim_at_player(battle, member, player, boss, bullets)
			elif member.warning != null:
				_cancel(member)
		var releasing := member.order.role == BattalionBattle.Role.RANGED and member.plan.committed and not member.plan.shots.is_empty()
		_move(battle, unit, goal, player, delta, releasing)

func _ready_to_aim(member: Member, guard: Member, player: Vector2) -> bool:
	var aiming := member.warning != null
	var mage := member.order.role == BattalionBattle.Role.MAGE
	var fire_reach := MAGE_FIRE_REACH if mage else ARCHER_FIRE_REACH
	var keep_reach := MAGE_AIM_KEEP_REACH if mage else ARCHER_AIM_KEEP_REACH
	var reach := keep_reach if aiming else fire_reach
	var position := member.unit.position
	if position.distance_squared_to(player) > reach ** 2:
		return false
	if guard == null:
		return not member.joining
	return _behind_guard(guard, position, player, aiming)

func _behind_guard(guard: Member, point: Vector2, player: Vector2, aiming := false) -> bool:
	var forward := guard.unit.position.direction_to(player)
	var offset := point - guard.unit.position
	var depth := offset.dot(-forward)
	return depth >= (12.0 if aiming else 25.0) and depth <= 170.0 and absf(offset.cross(forward)) <= (100.0 if aiming else 75.0)

func _guard_goal(battle: BattalionBattle, unit: BattalionBattle.Soldier, player: Vector2, rank: int) -> Vector2:
	var gap := GUARD_REACH if rank < 5 else SECOND_LINE_REACH
	var angle := 0.0
	if rank >= 5:
		angle = (rank - 6.5) * 0.42
	elif rank > 0:
		var side := 1.0 if rank % 2 == 1 else -1.0
		angle = side * (0.66 + 0.66 * ((rank - 1) >> 1))
	var station_direction := -_facing.rotated(angle)
	var offset := unit.position - player
	var distance := offset.length()
	var outward := offset / distance if distance > 0.01 else station_direction
	if distance < GUARD_MIN_REACH:
		return _guard_spacing_point(battle, player, outward, gap)
	if distance < gap + 55.0:
		# Take a short step around the player when the formation turns across them.
		var turn := outward.angle_to(station_direction)
		var step := outward.rotated(clampf(turn, -0.48, 0.48))
		if rank < 5 and distance <= GUARD_MAX_REACH and absf(turn) > 0.12:
			gap = distance
		return _guard_spacing_point(battle, player, step, gap)
	return battle._within_field(player + station_direction * gap)

func _guard_spacing_point(battle: BattalionBattle, player: Vector2, direction: Vector2, gap: float) -> Vector2:
	var point := battle._within_field(player + direction * gap)
	if point.distance_squared_to(player) >= GUARD_MIN_REACH ** 2 and battle.cover.outside_ruins(point, point).is_equal_approx(point):
		return point
	var best := point
	var best_distance := point.distance_squared_to(player)
	for turn in [0.55, -0.55, 1.10, -1.10, 1.65, -1.65]:
		var candidate := battle._within_field(player + direction.rotated(turn) * gap)
		if not battle.cover.outside_ruins(candidate, candidate).is_equal_approx(candidate):
			continue
		var distance := candidate.distance_squared_to(player)
		if distance >= GUARD_MIN_REACH ** 2:
			return candidate
		if distance > best_distance:
			best = candidate
			best_distance = distance
	return best

func _update_lead_guard(focus: Vector2) -> void:
	if not _guards.has(_lead_guard) or _lead_guard.unit.hp <= 0.0:
		_lead_guard = null
	var best := _lead_guard.unit.position.distance_to(focus) - 32.0 if _lead_guard != null else INF
	for guard in _guards:
		var distance := guard.unit.position.distance_to(focus)
		if guard.unit.hp > 0.0 and distance < best:
			_lead_guard = guard
			best = distance

func _can_move(member: Member, now: float) -> bool:
	var unit := member.unit
	if unit.hp <= 0.0 or now < maxf(unit.stun_until, unit.blink_until):
		_cancel(member)
		unit.velocity = Vector2.ZERO
		return false
	return true

func _update_joining(member: Member, goal: Vector2) -> void:
	if member.joining and member.unit.position.distance_squared_to(goal) <= JOIN_REACH ** 2:
		member.joining = false

func _rear_guard(member: Member) -> Member:
	for offset in _guards.size():
		var guard := _guards[(member.seat + offset) % _guards.size()]
		if guard.unit.hp > 0.0:
			return guard
	return null

func _rear_station(battle: BattalionBattle, member: Member, guard: Member, player: Vector2) -> Vector2:
	var rank := floori(float(member.seat) / maxi(1, _guards.size()))
	var depth := 48.0 + rank * 16.0
	if member.order.role == BattalionBattle.Role.MAGE:
		depth += 44.0
	elif member.order.role == BattalionBattle.Role.CLERIC:
		depth += 83.0
	if guard == null:
		var fallback_depth := 150.0 + mini(rank, 2) * 16.0
		if member.order.role == BattalionBattle.Role.CLERIC:
			fallback_depth += 60.0
		var across := (member.seat % 5 - 2) * 29.0
		return battle._within_field(player - _facing * fallback_depth + _facing.orthogonal() * across)
	var forward := guard.unit.position.direction_to(player)
	if forward == Vector2.ZERO:
		forward = _facing
	var side := forward.orthogonal()
	var lane := -10.0 if rank % 2 == 0 else 10.0
	return battle._within_field(guard.unit.position - forward * depth + side * lane)

func _update_firing_post(battle: BattalionBattle, member: Member, guard: Member, station: Vector2, player: Vector2) -> void:
	var unit := member.unit
	var reach := MAGE_NOTICE_REACH if member.order.role == BattalionBattle.Role.MAGE else ARCHER_NOTICE_REACH
	if unit.position.distance_squared_to(player) > reach ** 2:
		member.firing_post = Vector2.INF
		member.firing_guard = null
		return
	if member.firing_post != Vector2.INF and (unit.travel.avoids(member.firing_post, battle.clock)
			or (member.firing_guard != null and (not members.has(member.firing_guard.unit)
				or not _behind_guard(member.firing_guard, member.firing_post, player)))
			or member.firing_post.distance_squared_to(station) > 145.0 ** 2):
		member.firing_post = Vector2.INF
		member.firing_guard = null
		member.next_post_check = battle.clock
	if battle.clock < member.next_post_check:
		return
	member.next_post_check = battle.clock + 0.20
	if member.firing_post != Vector2.INF and battle.cover.firing_obstacle(member.firing_post, player) < 0:
		return
	member.firing_post = Vector2.INF
	member.firing_guard = null
	var obstacle := battle.cover.firing_obstacle(station, player)
	if obstacle < 0 and battle.cover.firing_obstacle(unit.position, player) < 0:
		return
	_find_firing_post(battle, member, guard, station, player, obstacle)
	if member.firing_post != Vector2.INF or guard == null:
		return
	var index := _guards.find(guard)
	for offset in [-1, 1]:
		var neighbor := index + int(offset)
		if neighbor >= 0 and neighbor < _guards.size():
			var relief := _guards[neighbor]
			var alternate := _rear_station(battle, member, relief, player)
			_find_firing_post(battle, member, relief, alternate, player, battle.cover.firing_obstacle(alternate, player))
			if member.firing_post != Vector2.INF:
				return

func _find_firing_post(battle: BattalionBattle, member: Member, guard: Member, station: Vector2, player: Vector2, obstacle: int) -> void:
	var unit := member.unit
	var best := INF
	for candidate in battle.cover.firing_positions(unit.position, station, player, obstacle):
		var point := battle._within_field(candidate)
		if point.distance_squared_to(station) > 112.0 ** 2 or unit.travel.avoids(point, battle.clock):
			continue
		if guard != null and not _behind_guard(guard, point, player):
			continue
		if not battle.cover.outside_ruins(point, point).is_equal_approx(point) or battle.cover.firing_obstacle(point, player) >= 0:
			continue
		var step := battle.cover.walk_target(unit.position, point)
		if battle.rear_safety.threat(battle, unit.team, unit.position, step) != Vector2.INF:
			continue
		var score := unit.position.distance_to(step) + step.distance_to(point) + station.distance_to(point) * 0.25
		if score < best:
			member.firing_post = point
			member.firing_guard = guard
			best = score

func _donor_minimum(order: BattalionBattle.Squad) -> int:
	match order.role:
		BattalionBattle.Role.SHIELD:
			return maxi(1, ceili(order.count * 0.5))
		BattalionBattle.Role.RANGED:
			return maxi(1, floori(order.count * 0.35))
	return 1

func _cleric_goal(battle: BattalionBattle, member: Member, station: Vector2) -> Vector2:
	var unit := member.unit
	var threat := battle.rear_safety.threat(battle, member.order.team, unit.position, unit.position)
	if threat != Vector2.INF:
		battle.clerics.advance_member(battle, member.order, unit)
		return battle.clerics.retreat(battle, member.order, unit.position, threat, unit.heal_patient)
	if battle.rear_safety.threat(battle, member.order.team, unit.position, station) != Vector2.INF:
		station = unit.position
	if member.joining:
		return station
	battle.clerics.advance_member(battle, member.order, unit)
	if unit.heal_patient == null:
		return station
	if unit.heal_at >= 0.0:
		return battle.clerics.channel_goal(battle, member.order, unit, station, true)
	if unit.heal_position.distance_squared_to(station) <= ClericAi.HEAL_NEARBY_SEARCH ** 2:
		return unit.heal_position
	battle.clerics.clear_treatment(battle, unit)
	return station

func _move(battle: BattalionBattle, unit: BattalionBattle.Soldier, goal: Vector2, player: Vector2, delta: float, releasing := false, shield := false) -> void:
	var point := battle._within_field(goal)
	var waypoint := battle.cover.travel_step(unit.travel, unit.position, point, battle.clock, 15.0)
	var speed := SPEED * RELEASE_SPEED_FACTOR if releasing else SPEED
	var velocity := BattleSteering.seek(unit.position, waypoint, speed, GUARD_ARRIVAL_RADIUS if shield else 35.0)
	var outward := player.direction_to(unit.position)
	var minimum := GUARD_MIN_REACH if shield else unit.hit_radius + CombatTarget.DEFAULT_HIT_RADIUS + 10.0
	var too_close := unit.position.distance_squared_to(player) < minimum ** 2
	if too_close and velocity.dot(outward) < 0.0:
		velocity = velocity.slide(outward)
	unit.velocity = BattleSteering.accelerate(unit.velocity, velocity, 3000.0 if releasing else 1600.0, delta).limit_length(SPEED)
	if shield and too_close and unit.velocity.dot(outward) < 0.0:
		unit.velocity = unit.velocity.slide(outward)
	var next := unit.position + unit.velocity * delta
	unit.position = battle._within_field(battle.cover.outside_ruins(next, unit.position))
	if unit.velocity.length_squared() > 22.0 ** 2:
		unit.pursuit_heading = unit.velocity.normalized()

func _aim_at_player(battle: BattalionBattle, member: Member, player: Vector2, boss: FieldBoss, bullets: BulletField) -> void:
	var unit := member.unit
	var mage := member.order.role == BattalionBattle.Role.MAGE
	if not member.plan.committed and boss != null and boss.active and boss.charge_threatens(player):
		_cancel(member)
		return
	if member.warning == null:
		if battle.clock < maxf(member.next_aim, unit.shot_ready_at):
			return
		if battle.cover.firing_obstacle(unit.position, player) >= 0:
			return
		var stagger := float((unit.formation_index * 3 + unit.squad_index) % 9) * 0.032
		var fire_at := battle.clock + (0.58 if mage else 0.42) + stagger
		member.warning = VolleyWarning.new(1, unit.position, fire_at, SoldierFire.lifetime(mage, true))
		unit.responding = true
		unit.attack_direction = unit.position.direction_to(player)
		unit.response_fire_at = fire_at
		battle.wards.watch(member.warning)
	SoldierFire.update_plan(battle, member.plan, member.warning, member.shooters, player, mage, true, RELEASE_TIME)
	if member.warning.launch_at > battle.clock:
		if member.plan.committed:
			SoldierFire.refresh_moving_warning(battle, member.plan, member.warning, mage)
		return
	SoldierFire.launch_plan(battle, member.plan, member.warning, mage, bullets, true)
	member.next_aim = battle.clock + 0.18
	_cancel(member)

func _main_front(battle: BattalionBattle, fallback: Vector2) -> Vector2:
	var primary := Vector2.ZERO
	var shield_count := 0
	var backup := Vector2.ZERO
	var backup_count := 0
	for order in battle.squads:
		if order.team != 1 or order.count == 0:
			continue
		for unit in order.soldiers:
			if unit.hp <= 0.0 or members.has(unit):
				continue
			backup += unit.position
			backup_count += 1
			if order.role == BattalionBattle.Role.SHIELD:
				primary += unit.position
				shield_count += 1
	if shield_count > 0:
		return primary / shield_count
	return backup / backup_count if backup_count > 0 else fallback

func _cancel(member: Member) -> void:
	if member.warning != null and not member.warning.released:
		member.warning.cancelled = true
	member.warning = null
	member.plan.cancel()
	member.unit.responding = false

func _remove(unit: BattalionBattle.Soldier) -> void:
	_cancel(members[unit])
	unit.pursuit_assigned = false
	unit.personal_plan_at = 0.0
	SoldierFire.cancel_mobile(unit)
	unit.pursuit_heading = Vector2.ZERO
	members.erase(unit)

func cancel_aim() -> void:
	for member in members.values():
		_cancel(member)

func clear() -> void:
	for unit in members.keys():
		_remove(unit)
	_last_total = -1
	_guards.clear()
	_lead_guard = null
