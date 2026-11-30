class_name TacticalTrial
extends RefCounted

const FIELD := Rect2(100, 170, 1720, 800)
const PHASES := ["BREAK THE MAGE CAST", "SPLIT THE VOLLEYS", "EVADE THE VANGUARD"]
enum AttackType { MAGIC, ARROW, CHARGE }

class Ally extends CombatTarget:
	var point: Vector2:
		get: return position
		set(value): position = value
	var group: int
	var support := SupportStatus.new()
	var fire_at := 0.0
	var blink_until := 0.0
	var goal := Vector2.ZERO
	var facing := Vector2.RIGHT
	var seat := 0
	var cover_slot := -1
	var mage := false
	var hiding := false
	var cast_until := -1.0
	var hit_until := 0.0

	func _init(start: Vector2, squad: int, health: float) -> void:
		position = start
		group = squad
		hp = health
		max_hp = health

class Enemy:
	var point: Vector2
	var kind: AttackType
	var next_at: float
	var hp: float
	var max_hp: float
	var stopped_until := 0.0
	var flash_until := 0.0

	func _init(position: Vector2, type: AttackType, health: float, first_attack: float) -> void:
		point = position
		kind = type
		hp = health
		max_hp = health
		next_at = first_attack

class Attack:
	var source: Enemy
	var origin: Vector2
	var target: Vector2
	var target_group: int
	var launch_at: float
	var impact_at: float
	var first_impact: float
	var launched := false
	var pulses := 3
	var lanes := PackedVector2Array()
	var sent := 0

var allies: Array[Ally] = []
var enemies: Array[Enemy] = []
var attacks: Array[Attack] = []
var spells: BattleSpells
var positions := PackedVector2Array()
var units := PackedVector4Array()
var phase := 0
var won := false
var player_damage := 0.0
var hurt_direction := Vector2.ZERO
var notice := ""
var notice_until := 0.0
var _next_phase := INF
var _targets: Array[Enemy] = []

var cover: FormationCover
var rear_anchor := Vector2(699, 606)
var ward_ready := 0.0
var _hit_allies: Array[Ally] = []
var _golem_index := -1
var _previous_clock := 0.0
var _next_plan := 0.0
var _owns_barriers := false

func _init(system: BarrierSystem = null, battle_spells: BattleSpells = null) -> void:
	spells = battle_spells if battle_spells != null else BattleSpells.new()
	_owns_barriers = system == null
	cover = FormationCover.new(BarrierSystem.new() if _owns_barriers else system, true)
	for group in [1, 2]:
		for i in 4:
			var center := rear_anchor + Vector2(147.0 if group == 1 else 0.0, (1.5 - i) * 30.0)
			var ally := Ally.new(center, group, 66.0 if group == 1 else 46.0)
			ally.goal = center
			ally.seat = i
			ally.mage = group == 2 and i == 3
			ally.fire_at = 0.75 + 0.13 * i
			allies.append(ally)
	_start_phase(0.0)

func _start_phase(clock: float) -> void:
	_next_phase = INF
	enemies.clear()
	match phase:
		0:
			enemies.append(Enemy.new(Vector2(1380, 724), AttackType.MAGIC, 128.0, clock + 0.65))
		1:
			enemies.append(Enemy.new(Vector2(1320, 435), AttackType.ARROW, 142.0, clock + 0.9))
			enemies.append(Enemy.new(Vector2(925, 904), AttackType.ARROW, 142.0, clock + 1.2))
			enemies.append(Enemy.new(Vector2(1470, 770), AttackType.MAGIC, 82.0, clock + 4.8))
		2:
			enemies.append(Enemy.new(Vector2(1410, 630), AttackType.CHARGE, 340.0, clock + 1.0))

func say(message: String, clock: float) -> void:
	notice = message
	notice_until = clock + 1.3

func group_at(group: int, player: Vector2) -> Vector2:
	if group == 0:
		return player
	if group == 3:
		return spells.point
	var total := Vector2.ZERO
	var count := 0
	for ally in allies:
		if ally.group == group and ally.hp > 0.0:
			total += ally.point
			count += 1
	return total / count if count > 0 else Vector2.ZERO

func _warn(enemy: Enemy, player: Vector2, clock: float) -> void:
	var shot := Attack.new()
	shot.source = enemy
	shot.origin = enemy.point
	shot.target_group = 2 if enemy.point.y > 600.0 else 1
	if group_at(shot.target_group, player) == Vector2.ZERO:
		shot.target_group = 0
	if spells.taunts(enemy.point):
		shot.target_group = 3
	shot.target = group_at(shot.target_group, player)
	var delay := 1.16 if enemy.kind == AttackType.MAGIC else (1.24 if enemy.kind == AttackType.CHARGE else 0.78)
	shot.launch_at = clock + delay
	var speed := 410.0 if enemy.kind == AttackType.MAGIC else (1200.0 if enemy.kind == AttackType.CHARGE else 720.0)
	shot.impact_at = shot.launch_at + clampf(shot.origin.distance_to(shot.target) / speed, 0.18, 1.65)
	shot.first_impact = shot.impact_at
	if enemy.kind == AttackType.CHARGE:
		shot.pulses = 1
	if enemy.kind == AttackType.ARROW:
		var forward := shot.origin.direction_to(shot.target)
		for lane in [-1, 0, 1]:
			var aim: Vector2 = shot.target + forward.orthogonal() * (lane * 30.0)
			shot.lanes.append(aim + shot.origin.direction_to(aim) * 100.0)
	_next_plan = 0.0
	attacks.append(shot)
	enemy.next_at = shot.impact_at + (2.1 if enemy.kind == AttackType.CHARGE else 1.45)

func first_contact(attack: Attack, end: Vector2, player: Vector2) -> Vector2:
	var start := attack.origin
	var closest := INF
	var group := -1
	for wall in cover.barriers.walls:
		if wall.hp <= 0 or wall.team == 1 or cover.barriers.clock < wall.deploy_at or cover.barriers.clock >= wall.expires_at:
			continue
		for i in range(1, wall.points.size()):
			closest = minf(closest, BulletSimulation.screen_contact(start, end, wall.points[i - 1], wall.points[i], 7.5))
	for ally in allies:
		if ally.hp <= 0:
			continue
		var time := BulletSimulation.screen_contact(start, end, ally.point, ally.point, 17.5)
		if ally.group == 1:
			time = minf(time, BulletSimulation.shield_contact(start, end, ally.point, ally.facing))
		if time < closest:
			closest = time
			group = ally.group
	var player_hit := BulletSimulation.screen_contact(start, end, player, player, 17.5)
	if player_hit < closest:
		closest = player_hit
		group = 0
	if spells.hp > 0:
		var golem_hit := BulletSimulation.screen_contact(start, end, spells.point, spells.point, 17.5)
		if golem_hit < closest:
			closest = golem_hit
			group = 3
	return Vector2(group, closest)

func _launch_arrows(attack: Attack, clock: float, bullets: BulletField) -> void:
	while attack.sent < 3 and clock >= attack.launch_at + attack.sent * 0.09:
		for end in attack.lanes:
			var direction := attack.origin.direction_to(end)
			bullets.spawn(attack.origin, direction * 720.0, 1, 12, attack.origin.distance_to(end) / 720.0, CounterEncounter.ARROW_KIND)
		attack.sent += 1

func _shield_for(ally: Ally) -> Ally:
	var first := allies[ally.seat]
	if first.hp > 0:
		return first
	var best: Ally
	for candidate in allies:
		if candidate.hp > 0 and candidate.group == 1 and (best == null or candidate.point.distance_squared_to(ally.point) < best.point.distance_squared_to(ally.point)):
			best = candidate
	return best

func _plan_formation(clock: float, nearest: Enemy) -> void:
	var front := nearest.point
	if phase == 1 and enemies[0].hp > 0:
		front = enemies[0].point
	for attack in attacks:
		if attack.source.kind == AttackType.ARROW and attack.target_group in [1, 2]:
			front = attack.origin
			if attack.target_group == 1:
				break
	var heading := rear_anchor.direction_to(front)
	var danger := Vector2.ZERO
	var mage: Ally
	for ally in allies:
		if ally.group == 1:
			ally.facing = ally.point.direction_to(front)
	for attack in attacks:
		if attack.source.kind != AttackType.ARROW or attack.target_group == 3:
			continue
		var exposed := PackedVector2Array()
		for ally in allies:
			if ally.hp <= 0 or ally.group != 2:
				continue
			if ally.mage:
				mage = ally
			if _in_attack(attack, ally.point) and not _protected(attack.origin, ally.point):
				exposed.append(ally.point)
		if not exposed.is_empty():
			danger = attack.origin
		if exposed.size() >= 2 and mage != null and clock >= ward_ready and attack.first_impact - clock < 0.95:
			var center := Vector2.ZERO
			for point in exposed:
				center += point
			center /= exposed.size()
			if mage.point.distance_to(center) < 195.0:
				cover.barriers.cast_ward(0, center + center.direction_to(attack.origin) * 39.0, attack.origin)
				ward_ready = clock + FormationCover.WARD_COOLDOWN
				mage.fire_at = maxf(mage.fire_at, clock + 0.8)
				mage.cast_until = clock + 0.65
	for ally in allies:
		if ally.hp <= 0:
			cover.release(ally.cover_slot, ally.get_instance_id())
			continue
		var lane := (ally.seat - 1.5) * 30.0
		if ally.group == 1:
			ally.goal = rear_anchor + heading * 147.0 + heading.orthogonal() * lane
			continue
		var shield := _shield_for(ally)
		var seat := FormationCover.rear_point(shield.point, front, 147.0) if shield != null else rear_anchor + heading.orthogonal() * lane
		var threat := danger if danger != Vector2.ZERO else nearest.point
		ally.cover_slot = cover.assign(ally.get_instance_id(), ally.cover_slot, seat, threat)
		ally.hiding = danger != Vector2.ZERO and ally.cover_slot >= 0
		ally.goal = seat
		if ally.cover_slot >= 0:
			var peek := not ally.hiding and ally.fire_at - clock < 0.65 and clock >= ally.cast_until
			ally.goal = cover.cover_point(ally.cover_slot, threat, peek)
		elif danger != Vector2.ZERO and shield != null:
			ally.goal = FormationCover.rear_point(shield.point, danger, 48.0)

func _protected(from: Vector2, to: Vector2) -> bool:
	if cover.screened(from, to, 0):
		return true
	for guard in allies:
		if guard.group == 1 and guard.hp > 0 and FormationCover.faces_shot(guard.point, guard.facing, from, to):
			return true
	return false

func _move_allies(delta: float) -> void:
	for ally in allies:
		if ally.hp <= 0:
			continue
		if _previous_clock < ally.blink_until:
			continue
		var goal := cover.walk_target(ally.point, ally.goal)
		var next := ally.point.move_toward(goal, delta * 125.0)
		ally.point = cover.outside_ruins(next, ally.point).clamp(FIELD.position + Vector2.ONE * 16, FIELD.end - Vector2.ONE * 16)

func advance(clock: float, player: Vector2, bullets: BulletField) -> void:
	var delta := maxf(0, clock - _previous_clock)
	_previous_clock = clock
	if _owns_barriers:
		cover.barriers.advance(delta)
	player_damage = 0.0
	_advance_golem(delta, clock)
	if clock >= _next_phase:
		phase += 1
		_start_phase(clock)
	var nearest: Enemy
	var best := INF
	for enemy in enemies:
		if enemy.hp <= 0.0:
			continue
		if enemy.point.distance_squared_to(player) < best:
			best = enemy.point.distance_squared_to(player)
			nearest = enemy
		if clock >= enemy.next_at and clock >= enemy.stopped_until:
			_warn(enemy, player, clock)
	if nearest != null and clock >= _next_plan:
		_plan_formation(clock, nearest)
		_next_plan = clock + 0.20
	_move_allies(minf(delta, 0.1))
	for i in range(attacks.size() - 1, -1, -1):
		var attack := attacks[i]
		if attack.source.hp <= 0.0 and (not attack.launched or attack.source.kind == AttackType.CHARGE):
			attacks.remove_at(i)
			continue
		if clock >= attack.launch_at:
			attack.launched = true
		if attack.source.kind == AttackType.ARROW:
			if attack.launched:
				_launch_arrows(attack, clock, bullets)
			if clock > attack.first_impact + 0.4:
				attacks.remove_at(i)
			continue
		if clock >= attack.impact_at:
			_resolve(attack, player, clock)
			attack.pulses -= 1
			if attack.pulses <= 0:
				attacks.remove_at(i)
			else:
				attack.impact_at += 0.09
	if nearest != null:
		for ally in allies:
			if ally.group == 2 and ally.hp > 0.0 and clock >= ally.fire_at and ally.point.distance_to(nearest.point) < 1050.0:
				if ally.hiding or (ally.cover_slot >= 0 and cover.screened_by_ruin(ally.cover_slot, ally.point, nearest.point)):
					continue
				var direction := ally.point.direction_to(nearest.point)
				ally.facing = direction
				bullets.spawn(ally.point + direction * (28.0 if ally.mage else 14.0), direction * (565.0 if ally.mage else 720.0), 0, (5.5 if ally.mage else 3.2) * ally.support.attack_multiplier(clock), 1.65, CounterEncounter.CHARGE_KIND if ally.mage else CounterEncounter.ARROW_KIND)
				ally.fire_at = clock + 1.7 + ally.point.y * 0.0003

func _in_attack(attack: Attack, point: Vector2) -> bool:
	if attack.source.kind == AttackType.ARROW:
		for end in attack.lanes:
			if BulletSimulation.screen_contact(attack.origin, end, point, point, 17.5) < INF:
				return true
		return false
	if attack.source.kind == AttackType.CHARGE:
		var end := attack.target + attack.origin.direction_to(attack.target) * 90.0
		return point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point, attack.origin, end)) <= 52.0 * 52.0
	return point.distance_squared_to(attack.target) <= 91.0 * 91.0

func _resolve(attack: Attack, player: Vector2, clock: float) -> void:
	var damage := 42.0 if attack.source.kind == AttackType.CHARGE else (16.0 if attack.source.kind == AttackType.MAGIC else 12.0)
	if _in_attack(attack, player):
		player_damage += damage
		hurt_direction = attack.origin.direction_to(player)
	for ally in allies:
		if ally.hp <= 0.0 or not _in_attack(attack, ally.point):
			continue
		var damage_taken := ally.support.remaining_damage(damage, clock)
		if damage_taken > 0.0:
			ally.hit_until = clock + 0.20
			ally.take_damage(damage_taken, clock)
	if spells.hp > 0.0 and _in_attack(attack, spells.point):
		spells.golem_target.take_damage(damage, clock)
	if attack.source.kind == AttackType.CHARGE:
		attack.source.point = FIELD.grow(-15.0).get_center() if attack.target == Vector2.ZERO else (attack.target + attack.origin.direction_to(attack.target) * 90.0).clamp(FIELD.position + Vector2.ONE * 15.0, FIELD.end - Vector2.ONE * 15.0)

func spell_targets(player: Vector2) -> Array:
	var moving: Array[Ally] = []
	var from := PackedVector2Array()
	var occupied := PackedVector2Array([spells.point]) if spells.hp > 0 else PackedVector2Array()
	for enemy in enemies:
		if enemy.hp > 0:
			occupied.append(enemy.point)
	for ally in allies:
		if ally.hp <= 0:
			continue
		if ally.point.distance_squared_to(player) <= BattleSpells.BLINK_REACH ** 2:
			moving.append(ally)
			from.append(ally.point)
		else:
			occupied.append(ally.point)
	return [moving, from, occupied]

func teleport(moving: Array, landing: PackedVector2Array, shift: Vector2) -> void:
	var rear_total := 0
	var rear_moved := 0
	for ally in allies:
		if ally.group == 2 and ally.hp > 0:
			rear_total += 1
	for i in moving.size():
		var ally: Ally = moving[i]
		ally.point = landing[i]
		ally.goal = landing[i]
		cover.release(ally.cover_slot, ally.get_instance_id())
		ally.cover_slot = -1
		ally.blink_until = _previous_clock + 1.7
		if ally.group == 2:
			rear_moved += 1
	if rear_moved > 0 and rear_moved * 2 >= rear_total:
		rear_anchor = (rear_anchor + shift).clamp(FIELD.position + Vector2.ONE * 24, FIELD.end - Vector2.ONE * 24)
	_next_plan = 0.0

func hit_lightning(body: int, clock: float) -> void:
	if body <= 0 or body > _targets.size():
		return
	var enemy := _targets[body - 1]
	if enemy.hp <= 0:
		return
	enemy.stopped_until = clock + 1.4
	enemy.next_at = maxf(enemy.next_at, clock + 1.55)
	var previous_count := attacks.size()
	attacks = attacks.filter(func(attack: Attack) -> bool: return attack.source != enemy or attack.launched)
	say("CAST INTERRUPTED" if previous_count > attacks.size() else "PARALYZED", clock)

func _advance_golem(delta: float, clock: float) -> void:
	if spells.hp <= 0:
		return
	var targets := PackedVector2Array()
	var target_ids := PackedInt64Array()
	var owners: Array[Enemy] = []
	for enemy in enemies:
		if enemy.hp > 0:
			targets.append(enemy.point)
			owners.append(enemy)
			target_ids.append(enemy.get_instance_id())
	var struck := spells.advance(delta, clock, cover, targets, target_ids)
	if struck >= 0:
		var enemy := owners[struck]
		enemy.hp = maxf(0, enemy.hp - BattleSpells.GOLEM_DAMAGE)
		enemy.flash_until = clock + 0.18

func apply_support(skill: SupportStatus.Skill, player: Vector2, clock: float) -> void:
	for ally in allies:
		if ally.hp > 0.0 and ally.point.distance_squared_to(player) <= SupportStatus.REACH * SupportStatus.REACH:
			ally.hp = ally.support.apply(skill, ally.hp, ally.max_hp, clock)

func collect(player: Vector2) -> void:
	positions = PackedVector2Array([player])
	units = PackedVector4Array([Vector4.ZERO])
	_targets.clear()
	for enemy in enemies:
		if enemy.hp > 0.0:
			positions.append(enemy.point)
			units.append(Vector4(1, 0, 0, 0))
			_targets.append(enemy)
	_hit_allies.clear()
	for ally in allies:
		if ally.hp <= 0:
			continue
		positions.append(ally.point)
		units.append(Vector4(0, ally.facing.x, ally.facing.y, 0.82 if ally.group == 1 else 0.0))
		_hit_allies.append(ally)
	_golem_index = -1
	if spells.hp > 0:
		_golem_index = positions.size()
		positions.append(spells.point)
		units.append(Vector4.ZERO)

func apply_hits(hits: PackedFloat32Array, clock: float,
		player_hits := PackedFloat32Array(), report_player_hit := Callable()) -> void:
	player_damage += hits[0]
	for i in _hit_allies.size():
		var ally := _hit_allies[i]
		var amount := ally.support.remaining_damage(hits[1 + _targets.size() + i], clock)
		if amount > 0:
			ally.hit_until = clock + 0.2
			ally.take_damage(amount, clock)
			if ally.hp == 0:
				_next_plan = 0.0
	if _golem_index >= 0:
		spells.golem_target.take_damage(hits[_golem_index], clock)
	var alive := false
	for i in _targets.size():
		var enemy := _targets[i]
		if hits[i + 1] > 0.0:
			var before := enemy.hp
			var index := i + 1
			enemy.hp = maxf(0.0, enemy.hp - hits[index])
			if index < player_hits.size() and player_hits[index] > 0.0 and report_player_hit.is_valid():
				var loss := BulletField.player_loss(before - enemy.hp, hits[index], player_hits[index])
				report_player_hit.call(enemy.get_instance_id(), enemy.point, CombatTarget.DEFAULT_HIT_RADIUS, loss)
			enemy.flash_until = clock + 0.13
		alive = alive or enemy.hp > 0.0
	if alive or _next_phase < INF or not attacks.is_empty():
		return
	if phase == PHASES.size() - 1:
		won = true
		say("VICTORY", clock)
	else:
		_next_phase = clock + 1.6