class_name BattalionBattle
extends RefCounted

const FIELD := Rect2(0, 0, 3200, 2000)
const DURATION := 75.0
const ALLY_COLOR := Color("#71dba8")
const ENEMY_COLOR := Color("#ff748a")
const GRID_SIZE := 72.0
const STEERING_GROUPS := 8
const TARGET_GROUPS := 12
const ALLIED_BOSS_DAMAGE := 0.18
const COVER_PICK_RADIUS := 29.0
const RALLY_REACH := 550.0

const HEAL_WINDUP := 0.6
const HEAL_COOLDOWN := 5.0

enum Role { SHIELD, RANGED, MAGE, CLERIC }

enum State { ADVANCE, AIM, FIRE, FALL_BACK }

class Soldier:
	var squad_index := -1
	var seeking_treatment := false
	var cleric_heal_at := -10.0
	var position := Vector2.ZERO
	var previous := Vector2.ZERO
	var slot := Vector2.ZERO
	var hp := 0.0
	var max_hp := 0.0
	var support := SupportStatus.new()
	var velocity := Vector2.ZERO
	var team := 0
	var steering_group := 0
	var push := Vector2.ZERO
	var attack_direction := Vector2.RIGHT
	var hit_at := -10.0
	var hit_direction := Vector2.ZERO
	var shield_hit := false
	var guard_facing := Vector2.ZERO
	var formation_index := 0
	var cover_slot := -1
	var stun_until := 0.0
	var blink_until := 0.0

class Squad:
	var team := 0
	var role := Role.SHIELD
	var center := Vector2.ZERO
	var facing := Vector2.RIGHT
	var side := Vector2.UP
	var velocity := Vector2.ZERO
	var count := 0
	var soldiers: Array[Soldier] = []
	var healer: Soldier
	var patient: Soldier
	var heal_at := 0.0
	var heal_ready := 0.0
	var shelter := Vector2.ZERO
	var target_index := -1
	var waypoint := Vector2.ZERO
	var state := State.ADVANCE
	var volley_at := 0.0
	var flash_until := 0.0
	var rally_rank := -1
	var aiming_at := Vector2.ZERO
	var escort := -1
	var rear_depth := 92.0
	var danger := Vector2.ZERO
	var warning_until := -1.0
	var incoming_axis := Vector2.ZERO
	var last_origin := Vector2.ZERO
	var last_target := Vector2.ZERO
	var ward_ready := 0.0
	var casting_until := -1.0
	var ward_caster: Soldier
	var ward_center := Vector2.ZERO
	var ward_threat := Vector2.ZERO
	var next_plan := 0.0
	var advance_scale := 1.0

var squads: Array[Squad] = []
var counts := Vector2i.ZERO
var command_squad: Squad
var rally_point := Vector2.ZERO
var rally_count := 0
var _rally_heading := Vector2.RIGHT
var _shield_squads := 0
var boss_body := -1
var clock := 0.0
var xp := 0.0
var charge_damage := 0.0
var charge_direction := Vector2.ZERO
var charge_impacts := PackedVector4Array()
var _reinforcements := Vector2i.ZERO
var _stress := false
var _grid := {}
var _tick := 0
var _body_owners: Array[Soldier] = []
var _body_teams := PackedByteArray()
var collision_positions := PackedVector2Array()
var collision_units := PackedVector4Array()

var cover: FormationCover
var spells: BattleSpells
var golem_body := -1
func setup(stress: bool, system: BarrierSystem = null, battle_spells: BattleSpells = null) -> void:
	spells = battle_spells
	if not stress:
		cover = FormationCover.new(system if system != null else BarrierSystem.new(), false)
	_stress = stress
	for team in 2:
		var direction := 1.0 if team == 0 else -1.0
		var origin := 1200.0 if team == 0 else 2000.0
		if stress:
			for index in 25:
				var lane := index % 5
				var depth := floori(index / 5.0)
				var role: int = [Role.SHIELD, Role.RANGED, Role.RANGED, Role.RANGED, Role.RANGED][depth]
				_add_squad(team, role, Vector2(origin - direction * depth * 112, 650 + lane * 172), Vector2.ZERO)
		else:
			_add_squad(team, Role.SHIELD, Vector2(origin, 915), Vector2.ZERO)
			_add_squad(team, Role.SHIELD, Vector2(origin, 1090), Vector2.ZERO)
			_add_squad(team, Role.RANGED, Vector2(origin - direction * 90, 915), Vector2.ZERO)
			_add_squad(team, Role.RANGED, Vector2(origin - direction * 90, 1090), Vector2.ZERO)
			_add_squad(team, Role.RANGED, Vector2(origin - direction * 165, 915), Vector2.ZERO, 3)
			_add_squad(team, Role.MAGE, Vector2(origin - direction * 165, 1090), Vector2.ZERO, 4)
			_add_squad(team, Role.RANGED, Vector2(origin - direction * 218, 1090), Vector2.ZERO)
			if team == 1:
				command_squad = squads[-1]
	if not stress:
		_add_squad(0, Role.CLERIC, Vector2(1000, 915), Vector2.ZERO, 3)
		_add_squad(1, Role.CLERIC, Vector2(2200, 915), Vector2.ZERO, 3)
		for squad in squads:
			_pair(squad)
			for soldier in squad.soldiers:
				if squad.escort >= 0:
					soldier.position = squad.center + _slot_offset(squad, soldier) if squad.role == Role.CLERIC else _rear_slot(squad, soldier)
					soldier.previous = soldier.position

func _add_squad(team: int, role: Role, center: Vector2, waypoint: Vector2, size: int = 10) -> void:
	var squad := Squad.new()
	squad.team = team
	squad.role = role
	squad.center = center
	squad.facing = Vector2.RIGHT if team == 0 else Vector2.LEFT
	squad.side = squad.facing.orthogonal()
	squad.waypoint = waypoint
	for index in size:
		var soldier := Soldier.new()
		soldier.team = team
		soldier.squad_index = squads.size()
		soldier.formation_index = index
		soldier.steering_group = (squads.size() * 10 + index) % STEERING_GROUPS
		soldier.slot = Vector2(-float(floori(index / 5.0)) * 36.0, (index % 5 - (mini(size, 5) - 1) * 0.5) * 37.0)
		if not _stress and role == Role.SHIELD:
			soldier.slot = Vector2(0, (index - (size - 1) * 0.5) * 19.0)
			soldier.guard_facing = squad.facing
		if role == Role.CLERIC:
			var slots := [Vector2(16, 0), Vector2(-15, 21), Vector2(-15, -21)]
			soldier.slot = slots[index]
		soldier.position = center + _slot_offset(squad, soldier)
		soldier.previous = soldier.position
		soldier.max_hp = [72.0, 43.0, 38.0, 38.0][role]
		soldier.hp = soldier.max_hp
		squad.soldiers.append(soldier)
	squad.next_plan = clock + (squads.size() % 5) * 0.035
	squad.count = size
	squads.append(squad)
	counts[team] += squad.count

func advance(delta: float, bullets: BulletField, player: Vector2, boss: FieldBoss = null) -> void:
	clock += delta
	_advance_golem(delta)
	charge_damage = 0.0
	charge_impacts.clear()
	if not _stress:
		_update_reinforcements()
	_rebuild_grid()
	if rally_count > 0:
		rally_point = player
		var threat := boss.position if boss != null and boss.active else _nearest_threat(player)
		var heading := player.direction_to(threat)
		if heading != Vector2.ZERO:
			_rally_heading = Vector2.from_angle(lerp_angle(_rally_heading.angle(), heading.angle(), minf(1.0, 3.5 * delta)))
	var target_group := _tick % TARGET_GROUPS
	for index in squads.size():
		var squad := squads[index]
		if squad.count == 0:
			continue
		if index % TARGET_GROUPS == target_group:
			_update_target(squad)
		if cover != null and (clock >= squad.next_plan or (squad.escort >= 0 and squads[squad.escort].count == 0)):
			_plan_cover(squad, bullets)
			squad.next_plan = clock + 0.20
		if squad.ward_caster != null and clock >= squad.casting_until:
			if squad.ward_caster.hp > 0:
				cover.barriers.cast_ward(squad.team, squad.ward_center, squad.ward_threat)
			squad.ward_caster = null
		_move_squad(squad, delta, bullets, player, boss)
		for soldier in squad.soldiers:
			if soldier.hp > 0:
				_move_soldier(squad, soldier, delta, boss)
		if squad.role == Role.CLERIC:
			_advance_cleric(squad)
	_tick += 1

func _update_reinforcements() -> void:
	if clock >= 23.0 and _reinforcements.y == 0:
		_reinforcements.y = 1
		_add_squad(1, Role.RANGED, Vector2(3000, 570), Vector2(1860, 570))
	if clock >= 31.0 and _reinforcements.x == 0:
		_reinforcements.x = 1
		_add_squad(0, Role.SHIELD, Vector2(180, 1430), Vector2(1350, 1430))

func collect_bodies(player: Vector2, boss: FieldBoss = null) -> void:
	collision_positions = PackedVector2Array([player])
	collision_units = PackedVector4Array([Vector4.ZERO])
	_body_owners.clear()
	_body_teams.clear()
	for squad in squads:
		for soldier in squad.soldiers:
			if soldier.hp <= 0.0:
				continue
			collision_positions.append(soldier.position)
			var facing := soldier.guard_facing if soldier.guard_facing != Vector2.ZERO else squad.facing
			var reduction := 0.82 if squad.role == Role.SHIELD else 0.0
			collision_units.append(Vector4(squad.team, facing.x, facing.y, reduction))
			_body_owners.append(soldier)
			_body_teams.append(squad.team)
	boss_body = -1
	if boss != null and boss.active:
		boss_body = collision_positions.size()
		collision_positions.append(boss.position)
		collision_units.append(Vector4(1, 0, 0, 0))

	golem_body = -1
	if spells != null and spells.hp > 0:
		golem_body = collision_positions.size()
		collision_positions.append(spells.point)
		collision_units.append(Vector4.ZERO)

func apply_charge(boss: FieldBoss, player: Vector2) -> void:
	if boss == null or not boss.dash_path_active or _stress:
		return
	for soldier in _body_owners:
		if soldier.team == 0 and soldier.hp > 0.0 and boss.charge_hits(soldier.position, soldier.get_instance_id()):
			soldier.hp -= soldier.support.remaining_damage(64.0, clock)
			_mark_hit(soldier, boss.aim, false, CombatEffects.now())
			charge_impacts.append(Vector4(soldier.position.x, soldier.position.y, boss.aim.x, boss.aim.y))
	if golem_body >= 0 and boss.charge_hits(spells.point, -1):
		spells.hp = maxf(0, spells.hp - 64.0)
	if boss.charge_hits(player, 0):
		charge_direction = boss.aim
		charge_damage += 24.0

func apply_damage(hits: PackedFloat32Array, absorbed: float, player: Vector2) -> void:
	if _stress:
		return
	if golem_body >= 0:
		spells.hp = maxf(0, spells.hp - hits[golem_body])
	xp += absorbed * 0.08
	for i in _body_owners.size():
		var soldier := _body_owners[i]
		var was_alive := soldier.hp > 0.0
		soldier.hp -= soldier.support.remaining_damage(hits[i + 1], clock)
		if was_alive and soldier.hp <= 0.0 and cover != null:
			cover.release(soldier.cover_slot, soldier.get_instance_id())
		if was_alive and soldier.hp <= 0.0 and _body_teams[i] == 1 and player.distance_squared_to(soldier.position) < 360.0 * 360.0:
			xp += 3.0
	counts = Vector2i.ZERO
	for squad in squads:
		squad.count = 0
		for soldier in squad.soldiers:
			if soldier.hp > 0.0:
				squad.count += 1
		counts[squad.team] += squad.count
	if rally_count > 0:
		rally_count = 0
		_shield_squads = 0
		for squad in squads:
			if squad.rally_rank < 0:
				continue
			if squad.count == 0:
				squad.rally_rank = -1
				continue
			rally_count += 1
			if squad.role == Role.SHIELD:
				squad.rally_rank = _shield_squads
				_shield_squads += 1

func _pair(squad: Squad) -> void:
	if squad.role == Role.SHIELD:
		return
	if squad.escort >= 0 and squads[squad.escort].count > 0:
		return
	squad.escort = -1
	var best := INF
	for i in squads.size():
		var guard := squads[i]
		if guard.team == squad.team and guard.role == Role.SHIELD and guard.count > 0:
			var distance := squad.center.distance_squared_to(guard.center)
			if distance < best:
				squad.escort = i
				best = distance
	if squad.escort >= 0:
		var pairing := squads[squad.escort]
		var depth := absf((squad.center - pairing.center).dot(pairing.facing))
		squad.rear_depth = clampf(depth, 82.0, 215.0)

func _shield_slot(squad: Squad, soldier: Soldier) -> Vector2:
	if squad.count == squad.soldiers.size():
		return squad.center + _slot_offset(squad, soldier)
	var rank := 0
	for other in squad.soldiers:
		if other == soldier:
			break
		if other.hp > 0:
			rank += 1
	return squad.center + squad.side * (rank - (squad.count - 1) * 0.5) * 19.0

func _rear_slot(squad: Squad, soldier: Soldier) -> Vector2:
	var guard := squads[squad.escort]
	var index := clampi((soldier.formation_index % 5) * 2 + floori(soldier.formation_index / 5.0), 0, guard.soldiers.size() - 1)
	var best: Soldier = guard.soldiers[index]
	if best.hp <= 0.0:
		var distance := INF
		for candidate in guard.soldiers:
			var gap := absi(candidate.formation_index - index)
			if candidate.hp > 0.0 and gap < distance:
				distance = gap
				best = candidate
	var threat := guard.danger if guard.danger != Vector2.ZERO else guard.center + guard.facing * 650.0
	if squad.danger != Vector2.ZERO:
		threat = squad.danger
	return FormationCover.rear_point(best.position, threat, squad.rear_depth + 23.0 * floori(soldier.formation_index / 5.0))

func _incoming(squad: Squad) -> Vector2:
	var best := INF
	var danger := Vector2.ZERO
	for other in squads:
		if other.team == squad.team or clock > other.warning_until:
			continue
		var axis := other.last_origin.direction_to(other.last_target)
		var offset := squad.center - other.last_origin
		var along := offset.dot(axis)
		if along < 0.0 or along > 875.0 or absf(offset.cross(axis)) > 128.0:
			continue
		if along < best:
			squad.incoming_axis = axis
			best = along
			danger = other.last_origin
	return danger

func _plan_cover(squad: Squad, bullets: BulletField) -> void:
	_pair(squad)
	squad.danger = _incoming(squad)
	if squad.danger == Vector2.ZERO and (squad.role == Role.SHIELD or (squad.role == Role.MAGE and clock >= squad.ward_ready)):
		var incoming := bullets.incoming_direction(squad.center, squad.team)
		if incoming.length_squared() >= 1.5:
			squad.incoming_axis = -incoming.normalized()
			squad.danger = squad.center - squad.incoming_axis * 540.0
	var threat := squad.danger if squad.danger != Vector2.ZERO else squad.aiming_at
	if threat == Vector2.ZERO:
		threat = squad.center + squad.facing * 640.0
	if squad.role == Role.SHIELD:
		squad.advance_scale = 1.0
		for rear in squads:
			if rear.escort < 0 or squads[rear.escort] != squad or rear.count == 0:
				continue
			var lagging := 0
			for member in rear.soldiers:
				if member.hp > 0 and (squad.center - member.position).dot(squad.facing) > rear.rear_depth + 76.0:
					lagging += 1
			if lagging * 2 >= rear.count:
				squad.advance_scale = 0.55
				break
		return
	if squad.role == Role.CLERIC:
		squad.shelter = _cleric_shelter(squad) if squad.danger != Vector2.ZERO else Vector2.ZERO
		return
	for soldier in squad.soldiers:
		if soldier.hp <= 0:
			cover.release(soldier.cover_slot, soldier.get_instance_id())
			continue
		var seat := _rear_slot(squad, soldier) if squad.escort >= 0 else squad.center + _slot_offset(squad, soldier)
		soldier.cover_slot = cover.assign(soldier.get_instance_id(), soldier.cover_slot, seat, threat)
	if squad.role != Role.MAGE or squad.danger == Vector2.ZERO or clock < squad.ward_ready:
		return
	var exposed := PackedVector2Array()
	for nearby in squads:
		if nearby.team != squad.team or nearby.role == Role.SHIELD or nearby.center.distance_to(squad.center) > 220.0:
			continue
		for ally in nearby.soldiers:
			if ally.hp <= 0 or ally.position.distance_to(squad.center) > 155.0:
				continue
			var path := ally.position - threat
			if path.dot(squad.incoming_axis) <= 0 or absf(path.cross(squad.incoming_axis)) > 95.0:
				continue
			if cover.screened(threat, ally.position, squad.team):
				continue
			var blocked := false
			if nearby.escort >= 0:
				for shield in squads[nearby.escort].soldiers:
					if shield.hp > 0 and FormationCover.faces_shot(shield.position, shield.guard_facing, threat, ally.position):
						blocked = true
						break
			if not blocked:
				exposed.append(ally.position)
	if exposed.size() >= 2:
		var center := Vector2.ZERO
		var count := 0
		for point in exposed:
			if point.distance_to(exposed[0]) <= 95.0:
				center += point
				count += 1
		if count >= 2:
			center /= count
			for mage in squad.soldiers:
				if mage.hp > 0 and clock >= mage.stun_until:
					squad.ward_caster = mage
					break
			if squad.ward_caster == null:
				return
			squad.ward_center = center + center.direction_to(threat) * 32.0
			squad.ward_threat = threat
			squad.ward_ready = clock + FormationCover.WARD_COOLDOWN
			squad.casting_until = clock + 0.28
			squad.volley_at = maxf(squad.volley_at, squad.casting_until + windup(squad.role))

func _update_target(squad: Squad) -> void:
	var nearest := INF
	squad.target_index = -1
	for index in squads.size():
		var other := squads[index]
		if other.team == squad.team or other.count == 0:
			continue
		var score := squad.center.distance_squared_to(other.center)
		if score < nearest:
			nearest = score
			squad.target_index = index

func _move_squad(squad: Squad, delta: float, bullets: BulletField, player: Vector2, boss: FieldBoss) -> void:
	var target := squads[squad.target_index] if squad.target_index >= 0 else null
	if target != null and target.count == 0:
		target = null
	var targets_boss := boss != null and squad.team == 0 and boss.active and (
		target == null or squad.center.distance_to(boss.position) < squad.center.distance_to(target.center) + 85.0)
	if targets_boss:
		target = null
	var regroup := _rally_anchor(squad) if squad.rally_rank >= 0 else squad.center
	var regrouping := squad.rally_rank >= 0 and squad.center.distance_to(regroup) > 18.0
	var taunted := spells != null and squad.team == 1 and spells.taunts(squad.center)
	if target == null and not targets_boss and not taunted and squad.state != State.AIM and squad.rally_rank < 0 and (squad.team == 0 or counts.x > 0):
		return
	var target_point: Vector2 = target.center if target != null else (boss.position if targets_boss else player)
	if target != null and target.count * 2 < target.soldiers.size():
		target_point = _live_center(target)
	if taunted:
		target = null
		target_point = spells.point
	if squad.state == State.AIM:
		target_point = squad.last_target
	squad.aiming_at = target_point
	var toward := squad.center.direction_to(target_point)
	var distance := squad.center.distance_to(target_point)
	var motion := Vector2.ZERO
	var next_state := State.ADVANCE
	if boss != null and squad.team == 0 and boss.charge_threatens(squad.center):
		next_state = State.FALL_BACK
		motion = boss.charge_escape(squad.center) * 175.0
	elif regrouping:
		motion = BattleSteering.seek(squad.center, regroup, 320.0, 72.0)
	elif squad.rally_rank >= 0 and squad.role == Role.SHIELD:
		toward = _rally_heading
	elif squad.waypoint != Vector2.ZERO and squad.center.distance_to(squad.waypoint) > 50.0 and distance > 185.0:
		motion = squad.center.direction_to(squad.waypoint) * 155.0
	else:
		squad.waypoint = Vector2.ZERO
		if squad.role == Role.RANGED or squad.role == Role.MAGE:
			var retreat_range := 325.0 if squad.state == State.FALL_BACK else 280.0
			if distance < retreat_range and squad.rally_rank < 0 and squad.escort < 0:
				next_state = State.FALL_BACK
				motion = BattleSteering.keep_range(squad.center, target_point, 390.0, 20.0) * 120.0
			elif distance > 640.0 and squad.rally_rank < 0:
				motion = toward * 107.0
			else:
				if squad.state != State.AIM and squad.state != State.FIRE:
					squad.volley_at = clock + 0.8
				next_state = State.AIM if clock + windup(squad.role) >= squad.volley_at else State.FIRE
				if next_state == State.AIM and squad.state != State.AIM:
					squad.last_origin = squad.center
					squad.last_target = target_point
					squad.warning_until = squad.volley_at + distance / (565.0 if squad.role == Role.MAGE else 710.0)
					for soldier in squad.soldiers:
						soldier.attack_direction = soldier.position.direction_to(target_point + (target.side if target != null else toward.orthogonal() * 0.13) * soldier.slot.y)
				if clock >= squad.volley_at and distance <= 690.0:
					_fire_volley(squad, target_point, target.side if target != null else toward.orthogonal() * 0.13, bullets)
					squad.volley_at = clock + (2.4 if squad.role == Role.MAGE else 1.35)
					next_state = State.FIRE
		else:
			var spacing := 580.0 if squad.role == Role.CLERIC else (190.0 if targets_boss else 155.0)
			motion = BattleSteering.keep_range(squad.center, target_point, spacing, 24.0) * 102.0 * squad.advance_scale
	if squad.escort >= 0 and squad.rally_rank < 0 and (boss == null or not boss.charge_threatens(squad.center)):
		var guard := squads[squad.escort]
		var rear := guard.center - guard.facing * squad.rear_depth
		motion = BattleSteering.seek(squad.center, rear, 138.0, 24.0)
	if squad.role == Role.CLERIC and squad.shelter != Vector2.ZERO:
		motion = BattleSteering.seek(squad.center, squad.shelter, 142.0, 16.0)
	if squad.role == Role.SHIELD and squad.danger != Vector2.ZERO:
		toward = squad.center.direction_to(squad.danger)
	squad.state = next_state
	if toward != Vector2.ZERO:
		squad.facing = Vector2.from_angle(lerp_angle(squad.facing.angle(), toward.angle(), minf(1.0, delta * 5.0)))
		squad.side = squad.facing.orthogonal()
	squad.velocity = BattleSteering.accelerate(squad.velocity, motion, 620.0, delta)
	squad.center = _within_field(squad.center + squad.velocity * delta)

func _move_soldier(squad: Squad, soldier: Soldier, delta: float, boss: FieldBoss) -> void:
	if clock < soldier.stun_until or clock < soldier.blink_until:
		return
	soldier.guard_facing = Vector2.ZERO
	var destination := _within_field(squad.center + _slot_offset(squad, soldier))
	if cover != null and squad.rally_rank < 0:
		if squad.role == Role.SHIELD:
			soldier.guard_facing = squad.facing
			destination = _shield_slot(squad, soldier)
		elif squad.escort >= 0 and squad.role != Role.CLERIC:
			destination = _rear_slot(squad, soldier)
		if soldier.cover_slot >= 0:
			var peek := squad.danger == Vector2.ZERO and squad.volley_at - clock < windup(squad.role) + 0.4 and clock >= squad.casting_until
			var threat := squad.danger if squad.danger != Vector2.ZERO else squad.aiming_at
			destination = cover.cover_point(soldier.cover_slot, threat, peek)
	if cover != null and soldier.hp < soldier.max_hp * 0.32 and squad.danger != Vector2.ZERO:
		soldier.seeking_treatment = true
	if soldier.hp >= soldier.max_hp * 0.5:
		soldier.seeking_treatment = false
	if soldier.seeking_treatment and soldier.cover_slot < 0:
		var retreat := _treatment_position(soldier)
		if retreat != Vector2.ZERO:
			destination = retreat
	if squad.rally_rank >= 0 and squad.role == Role.SHIELD:
		var t := (float(squad.rally_rank) + (float(soldier.formation_index) + 0.5) / squad.soldiers.size()) / maxi(1, _shield_squads)
		var angle := lerpf(-1.30, 1.30, t)
		soldier.guard_facing = _rally_heading.rotated(angle)
		destination = _within_field(rally_point + soldier.guard_facing * (113.0 + 11.0 * (soldier.formation_index % 2)))
	if soldier.steering_group == _tick % STEERING_GROUPS:
		_update_steering(soldier)
	if boss != null and squad.team == 0 and boss.charge_threatens(soldier.position):
		destination = _within_field(soldier.position + boss.charge_escape(soldier.position) * 160.0)
	var speed := 145.0
	if squad.rally_rank >= 0:
		speed = 355.0
	if cover != null:
		destination = cover.walk_target(soldier.position, destination)
	var desired := BattleSteering.seek(soldier.position, destination, speed, 21.0) + soldier.push * 2.5
	soldier.velocity = BattleSteering.accelerate(soldier.velocity, desired.limit_length(speed + 25.0), 1150.0, delta)
	var next := soldier.position + soldier.velocity * delta
	soldier.position = _within_field(cover.outside_ruins(next, soldier.position) if cover != null else next)

func _treatment_position(soldier: Soldier) -> Vector2:
	var best := Vector2.ZERO
	var distance := 230.0 ** 2
	for nearby in squads:
		if nearby.team != soldier.team or nearby.role != Role.CLERIC:
			continue
		for cleric in nearby.soldiers:
			if cleric == soldier or cleric.hp <= 0:
				continue
			var gap := soldier.position.distance_squared_to(cleric.position)
			if gap < distance:
				distance = gap
				best = cleric.position - nearby.facing * 32
	return best

static func windup(role: Role) -> float:
	return 0.60 if role == Role.MAGE else 0.32

func note_projectile_hit(body: int, direction: Vector2, shield: bool, time: float) -> int:
	if body <= 0 or body > _body_owners.size():
		return -1
	var soldier := _body_owners[body - 1]
	_mark_hit(soldier, direction, shield, time)
	return soldier.team

func _mark_hit(soldier: Soldier, direction: Vector2, shield: bool, time: float) -> void:
	soldier.hit_at = time
	soldier.hit_direction = direction
	soldier.shield_hit = shield

func apply_support(skill: SupportStatus.Skill, center: Vector2) -> void:
	for squad in squads:
		if squad.team != 0 or squad.count == 0:
			continue
		for soldier in squad.soldiers:
			if soldier.hp > 0.0 and center.distance_squared_to(soldier.position) <= SupportStatus.REACH * SupportStatus.REACH:
				soldier.hp = soldier.support.apply(skill, soldier.hp, soldier.max_hp, clock)

func _live_center(squad: Squad) -> Vector2:
	var best := INF
	var point := squad.center
	for soldier in squad.soldiers:
		if soldier.hp > 0 and soldier.position.distance_squared_to(squad.center) < best:
			best = soldier.position.distance_squared_to(squad.center)
			point = soldier.position
	return point

func front_position(origin: Vector2, fallback: Vector2, seek_ranged: bool = false) -> Vector2:
	var best := INF
	var position := fallback
	for squad in squads:
		if squad.team == 0 and squad.count > 0:
			var distance := squad.center.distance_squared_to(origin)
			if seek_ranged:
				distance *= 0.52 if squad.role == Role.RANGED else (1.6 if squad.role == Role.SHIELD else 1.0)
			elif squad.role == Role.SHIELD:
				distance *= 0.72
			if distance < best:
				best = distance
				position = _live_center(squad)
	return position

func rally(player: Vector2) -> void:
	if rally_count > 0:
		for squad in squads:
			squad.rally_rank = -1
		rally_count = 0
		return
	var available: Array[Squad] = []
	for squad in squads:
		if squad.team == 0 and squad.count > 0 and squad.center.distance_squared_to(player) <= RALLY_REACH * RALLY_REACH:
			available.append(squad)
	if available.is_empty():
		return
	rally_point = player
	_rally_heading = player.direction_to(_nearest_threat(player))
	if _rally_heading == Vector2.ZERO:
		_rally_heading = Vector2.RIGHT
	available.sort_custom(func(a: Squad, b: Squad) -> bool:
		return a.center.distance_squared_to(player) < b.center.distance_squared_to(player))
	var ranks := PackedInt32Array([0, 0, 0, 0])
	rally_count = mini(3, available.size())
	for i in rally_count:
		var squad := available[i]
		squad.rally_rank = ranks[squad.role]
		ranks[squad.role] += 1
	_shield_squads = ranks[Role.SHIELD]

func _rally_anchor(squad: Squad) -> Vector2:
	var along := 73.0 if squad.role == Role.SHIELD else -125.0
	var side := 0.0 if squad.role == Role.SHIELD else float([0.0, -115.0, 115.0][squad.rally_rank])
	return _within_field(rally_point + _rally_heading * along + _rally_heading.orthogonal() * side)

func _nearest_threat(player: Vector2) -> Vector2:
	var nearest := INF
	var point := command_squad.center if command_squad != null else player + Vector2.RIGHT
	for squad in squads:
		if squad.team == 1 and squad.count > 0 and squad.center.distance_squared_to(player) < nearest:
			nearest = squad.center.distance_squared_to(player)
			point = squad.center
	return point

func _fire_volley(squad: Squad, target: Vector2, spread: Vector2, bullets: BulletField) -> void:
	if clock < squad.casting_until:
		return
	squad.flash_until = clock + 0.12
	for soldier in squad.soldiers:
		if soldier.hp <= 0.0 or clock < soldier.stun_until:
			continue
		var aim := squad.last_target if squad.state == State.AIM else target
		if soldier.cover_slot >= 0 and (squad.danger != Vector2.ZERO or cover.screened_by_ruin(soldier.cover_slot, soldier.position, aim)):
			continue
		var target_point := target + spread * soldier.slot.y
		var direction := soldier.attack_direction if squad.state == State.AIM else soldier.position.direction_to(target_point)
		soldier.attack_direction = direction
		var attack_scale := soldier.support.attack_multiplier(clock)
		if squad.role == Role.MAGE:
			bullets.spawn(soldier.position + direction * 29.0, direction * 565.0, squad.team, 10.0 * attack_scale, 1.6, 1.0, ALLIED_BOSS_DAMAGE if squad.team == 0 else 1.0, CounterEncounter.CHARGE_KIND)
		else:
			bullets.spawn(soldier.position + direction * 20.0, direction * 710.0, squad.team, 6.0 * attack_scale, 1.15, 1.0, ALLIED_BOSS_DAMAGE if squad.team == 0 else 1.0, CounterEncounter.ARROW_KIND)

func _advance_cleric(squad: Squad) -> void:
	if squad.healer != null:
		var healer := squad.healer
		var patient := squad.patient
		if not _can_heal(squad, healer) or not _can_treat(healer, patient):
			squad.heal_ready = clock + 0.24
		elif clock < squad.heal_at:
			return
		else:
			patient.hp = minf(patient.max_hp, patient.hp + patient.max_hp * 0.2)
			patient.support.heal_until = clock + 0.45
			patient.cleric_heal_at = clock
			squad.heal_ready = clock + HEAL_COOLDOWN
		squad.healer = null
		squad.patient = null
		return
	if clock < squad.heal_ready:
		return
	squad.heal_ready = clock + 0.24
	var lowest := 0.81
	var closest := INF
	for healer in squad.soldiers:
		if not _can_heal(squad, healer):
			continue
		for nearby in squads:
			if nearby.team != squad.team or nearby.count == 0 or nearby.center.distance_squared_to(healer.position) > 365.0 ** 2:
				continue
			for patient in nearby.soldiers:
				if healer == patient or not _can_treat(healer, patient):
					continue
				var health := patient.hp / patient.max_hp
				var gap := healer.position.distance_squared_to(patient.position)
				if health < lowest or (is_equal_approx(health, lowest) and gap < closest):
					lowest = health
					closest = gap
					squad.healer = healer
					squad.patient = patient
	if squad.healer != null:
		squad.heal_at = clock + HEAL_WINDUP

func _can_heal(squad: Squad, healer: Soldier) -> bool:
	return healer.hp > 0.0 and clock >= healer.stun_until and clock >= healer.blink_until and (
		squad.danger == Vector2.ZERO or _is_screened(squad, healer.position, squad.danger))

func _is_screened(squad: Squad, point: Vector2, threat: Vector2) -> bool:
	if cover.screened(threat, point, squad.team):
		return true
	var line := squad if squad.role == Role.SHIELD else (squads[squad.escort] if squad.escort >= 0 else null)
	if line != null:
		for guard in line.soldiers:
			if guard.hp > 0.0 and FormationCover.faces_shot(guard.position, guard.guard_facing, threat, point):
				return true
	return false

func _can_treat(healer: Soldier, patient: Soldier) -> bool:
	if patient.hp <= 0.0 or patient.hp >= patient.max_hp or clock < patient.blink_until or healer.position.distance_squared_to(patient.position) > 175.0 ** 2:
		return false
	var squad := squads[patient.squad_index]
	return squad.danger == Vector2.ZERO or _is_screened(squad, patient.position, squad.danger)

func _cleric_shelter(squad: Squad) -> Vector2:
	var best := Vector2.ZERO
	var distance := 175.0 ** 2
	for slot in cover.ruins.size() * 2:
		var center := cover.cover_point(slot, squad.danger, false)
		var gap := squad.center.distance_squared_to(center)
		if gap >= distance:
			continue
		var safe := true
		for member in squad.soldiers:
			if member.hp > 0 and not cover.screened_by_ruin(slot, squad.danger, center + _slot_offset(squad, member)):
				safe = false
				break
		if safe:
			best = center
			distance = gap
	return best

func spell_targets(player: Vector2) -> Array:
	var moving: Array[Soldier] = []
	var from := PackedVector2Array()
	var occupied := PackedVector2Array([spells.point]) if spells.hp > 0 else PackedVector2Array()
	for squad in squads:
		for soldier in squad.soldiers:
			if soldier.hp <= 0:
				continue
			if squad.team == 0 and player.distance_squared_to(soldier.position) <= BattleSpells.BLINK_REACH ** 2:
				moving.append(soldier)
				from.append(soldier.position)
			else:
				occupied.append(soldier.position)
	return [moving, from, occupied]

func teleport(moving: Array, landing: PackedVector2Array, shift: Vector2) -> void:
	for i in moving.size():
		var soldier: Soldier = moving[i]
		soldier.position = landing[i]
		soldier.previous = landing[i]
		soldier.velocity = Vector2.ZERO
		soldier.blink_until = clock + 1.7
	for squad in squads:
		if squad.team != 0 or squad.count == 0:
			continue
		var moved := 0
		for soldier in squad.soldiers:
			if soldier in moving:
				moved += 1
				cover.release(soldier.cover_slot, soldier.get_instance_id())
				soldier.cover_slot = -1
		if moved == squad.count:
			squad.center = _within_field(squad.center + shift)
			for soldier in squad.soldiers:
				soldier.blink_until = clock
		if moved > 0:
			squad.next_plan = clock

func hit_lightning(body: int, now: float) -> void:
	if body <= 0 or body > _body_owners.size() or _body_teams[body - 1] != 1:
		return
	var soldier := _body_owners[body - 1]
	soldier.stun_until = now + 1.4
	for squad in squads:
		if squad.ward_caster == soldier:
			squad.ward_caster = null
			squad.casting_until = now

func _advance_golem(delta: float) -> void:
	if spells == null or spells.hp <= 0:
		return
	var targets := PackedVector2Array()
	var target_ids := PackedInt64Array()
	var owners: Array[Soldier] = []
	for squad in squads:
		if squad.team != 1 or squad.center.distance_squared_to(spells.point) > 360.0 ** 2:
			continue
		for soldier in squad.soldiers:
			if soldier.hp > 0:
				targets.append(soldier.position)
				owners.append(soldier)
				target_ids.append(soldier.get_instance_id())
	var struck := spells.advance(delta, clock, cover, targets, target_ids)
	if struck >= 0:
		owners[struck].hp -= BattleSpells.GOLEM_DAMAGE
		_mark_hit(owners[struck], spells.facing, false, CombatEffects.now())

func _slot_offset(squad: Squad, soldier: Soldier) -> Vector2:
	return squad.facing * soldier.slot.x + squad.side * soldier.slot.y

func _rebuild_grid() -> void:
	_grid.clear()
	for squad in squads:
		for soldier in squad.soldiers:
			if soldier.hp > 0.0:
				soldier.previous = soldier.position
				var cell := _cell(soldier.position)
				if not _grid.has(cell):
					_grid[cell] = []
				_grid[cell].append(soldier)

func _update_steering(soldier: Soldier) -> void:
	var push := Vector2.ZERO
	var cell := _cell(soldier.position)
	for y in range(-1, 2):
		for x in range(-1, 2):
			var coordinate := cell + Vector2i(x, y)
			if not _grid.has(coordinate):
				continue
			for other: Soldier in _grid[coordinate]:
				if other == soldier or other.hp <= 0.0:
					continue
				var gap := soldier.position - other.previous
				var distance := gap.length_squared()
				if distance > 0.01 and distance < 29.0 * 29.0:
					var length := sqrt(distance)
					push += gap / length * (29.0 - length)
	soldier.push = push.limit_length(36.0)

func _cell(point: Vector2) -> Vector2i:
	return Vector2i(point / GRID_SIZE)

func _within_field(point: Vector2) -> Vector2:
	return point.clamp(FIELD.position + Vector2.ONE * 24, FIELD.end - Vector2.ONE * 24)
