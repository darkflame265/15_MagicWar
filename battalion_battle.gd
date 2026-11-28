class_name BattalionBattle
extends RefCounted

const FIELD := Rect2(0, 0, 3200, 2000)
const DURATION := 75.0
const ALLY_COLOR := Color("#71dba8")
const ENEMY_COLOR := Color("#ff748a")
const GRID_SIZE := 72.0
const STEERING_GROUPS := 8
const TARGET_GROUPS := 12
const RANGED_ATTACK_REACH := 690.0
const SHIELD_FACING_DOT := 0.58
const SHIELD_REDUCTION := 0.82
const COVER_PICK_RADIUS := 29.0
const VOLLEY_REACH := 875.0
const LOCAL_VOLLEY_HALF_WIDTH := 50.0
const EVASION_STEP := 58.0
const REAR_REPOSITION_REACH := 112.0
const ARCHER_PEEK_LEAD := 0.72
const FIRING_MOVE_LEAD := 1.15
const RALLY_REACH := 550.0
const FALLBACK_DISTANCE := 180.0
const FALLBACK_TIMEOUT := 4.0
const SUPPORT_PUSH_GAP := 320.0
const LINE_REJOIN_REACH := 420.0

const HEAL_WINDUP := 0.6
const HEAL_COOLDOWN := 3.0
const HEAL_PER_SECOND := 18.0
const HEAL_APPROACH_TIMEOUT := 5.0
const HEAL_NEARBY_SEARCH := 365.0
const HEAL_RANGE := 230.0
const HEAL_PLAN_INTERVAL := 0.24
const HEAL_KNIGHT_CLEARANCE := BattleKnight.WHIRL_RANGE + 60.0
const HEAL_KNIGHT_LOOKAHEAD := 0.30
const HEAL_KNIGHT_RETREAT := 110.0

enum Role { SHIELD, RANGED, MAGE, CLERIC, KNIGHT }

enum State { ADVANCE, AIM, FIRE, FALL_BACK }

class Soldier extends CombatTarget:
	var squad_index := -1
	var cleric_heal_at := -10.0
	var heal_ready := 0.0
	var _heal_patient: WeakRef
	var heal_patient: Soldier:
		get:
			return _heal_patient.get_ref() as Soldier if _heal_patient != null else null
		set(value):
			_heal_patient = weakref(value) if value != null else null
	var heal_at := -1.0
	var heal_last_tick := 0.0
	var heal_approach_until := 0.0
	var heal_position := Vector2.ZERO
	var heal_plan_at := 0.0
	var ward_ready := 0.0
	var ward_status := WardPlanner.Status.READY
	var ward_points := PackedVector2Array()
	var ward_cast_at := 0.0
	var ward_cast_origin := Vector2.ZERO
	var ward_deploy_at := 0.0
	var previous := Vector2.ZERO
	var slot := Vector2.ZERO
	var support := SupportStatus.new()
	var velocity := Vector2.ZERO
	var steering_group := 0
	var push := Vector2.ZERO
	var attack_direction := Vector2.RIGHT
	var shot_flash_until := 0.0
	var peeking := false
	var firing_point := Vector2.ZERO
	var firing_blocked := false
	var hit_at := -10.0
	var hit_direction := Vector2.ZERO
	var shield_hit := false
	var guard_facing := Vector2.ZERO
	var danger := Vector2.ZERO
	var evade_point := Vector2.ZERO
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
	var knight: BattleKnight
	var shelter := Vector2.ZERO
	var target_index := -1
	var waypoint := Vector2.ZERO
	var fallback_point := Vector2.ZERO
	var fallback_until := 0.0
	var state := State.ADVANCE
	var volley_at := 0.0
	var rally_rank := -1
	var aiming_at := Vector2.ZERO
	var escort := -1
	var rear_depth := 92.0
	var danger := Vector2.ZERO
	var warning_until := -1.0
	var incoming_axis := Vector2.ZERO
	var last_origin := Vector2.ZERO
	var last_target := Vector2.ZERO
	var volley_spread := Vector2.ZERO
	var volley_warning: VolleyWarning
	var next_plan := 0.0
	var advance_scale := 1.0

var squads: Array[Squad] = []
var knights: Array[Squad] = []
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
var _broken_line := [false, false]
var _stress := false
var _grid := {}
var _treatment_reservations: Dictionary[Soldier, Soldier] = {}
var _tick := 0
var _body_owners: Array[Soldier] = []
var _body_teams := PackedByteArray()
var collision_positions := PackedVector2Array()
var collision_units := PackedVector4Array()

var cover: FormationCover
var wards := WardPlanner.new()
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
		_add_squad(0, Role.KNIGHT, Vector2(1150, 720), Vector2.ZERO, 1)
		_add_squad(1, Role.KNIGHT, Vector2(2050, 1280), Vector2.ZERO, 1)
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
	if role == Role.KNIGHT:
		squad.knight = BattleKnight.new()
		knights.append(squad)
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
		soldier.max_hp = [72.0, 43.0, 38.0, 38.0, BattleKnight.MAX_HP][role]
		soldier.hp = soldier.max_hp
		squad.soldiers.append(soldier)
	squad.next_plan = clock + (squads.size() % 5) * 0.035
	squad.count = size
	squads.append(squad)
	counts[team] += squad.count

func advance(delta: float, bullets: BulletField, player: Vector2, boss: FieldBoss = null, player_hp := 100.0) -> void:
	clock += delta
	_advance_golem(delta, boss)
	charge_damage = 0.0
	charge_impacts.clear()
	if not _stress:
		_update_reinforcements()
		_update_broken_lines()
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
			if squad.volley_warning != null and not squad.volley_warning.released:
				squad.volley_warning.cancelled = true
			if squad.role == Role.CLERIC:
				for cleric in squad.soldiers:
					_clear_treatment(cleric)
			continue
		if squad.knight != null:
			squad.knight.advance(self, squad, delta, boss)
			continue
		if index % TARGET_GROUPS == target_group:
			_update_target(squad)
		if cover != null and (clock >= squad.next_plan or (squad.escort >= 0 and squads[squad.escort].count == 0)):
			_plan_cover(squad, bullets)
			squad.next_plan = clock + 0.20
		_move_squad(squad, delta, bullets, player, boss)
		for soldier in squad.soldiers:
			if soldier.hp > 0:
				_move_soldier(squad, soldier, delta, boss)
		if squad.role == Role.CLERIC:
			_advance_clerics(squad)
	if not _stress:
		if boss != null:
			for warning in boss.projectile_warnings:
				wards.watch(warning)
		wards.advance(self, player, player_hp)
	_tick += 1

func _update_reinforcements() -> void:
	if clock >= 23.0 and _reinforcements.y == 0:
		_reinforcements.y = 1
		_add_squad(1, Role.RANGED, Vector2(3000, 570), Vector2(1860, 570))
	if clock >= 31.0 and _reinforcements.x == 0:
		_reinforcements.x = 1
		_add_squad(0, Role.SHIELD, Vector2(180, 1430), Vector2(1350, 1430))

func _update_broken_lines() -> void:
	var shield_counts := Vector2i.ZERO
	for squad in squads:
		if squad.role == Role.SHIELD:
			shield_counts[squad.team] += squad.count
	for team in 2:
		if shield_counts[team] == 0:
			_broken_line[team] = counts[team] > 0
		elif _broken_line[team]:
			_broken_line[team] = not _shield_rejoins_line(team)
	for squad in squads:
		if squad.count == 0 or squad.role == Role.SHIELD or squad.role == Role.KNIGHT:
			continue
		if _broken_line[squad.team]:
			if squad.fallback_point == Vector2.ZERO:
				squad.fallback_point = _choose_fallback(squad)
				squad.fallback_until = clock + FALLBACK_TIMEOUT
				squad.waypoint = Vector2.ZERO
				squad.escort = -1
				if squad.state == State.AIM:
					squad.warning_until = minf(squad.warning_until, clock)
					if squad.volley_warning != null:
						squad.volley_warning.cancelled = true
				squad.state = State.FALL_BACK
				squad.next_plan = clock
		else:
			squad.fallback_point = Vector2.ZERO
			squad.fallback_until = 0.0

func _shield_rejoins_line(team: int) -> bool:
	for guard in squads:
		if guard.team != team or guard.role != Role.SHIELD or guard.count == 0:
			continue
		for rear in squads:
			if rear.team == team and rear.fallback_point != Vector2.ZERO and rear.count > 0 and guard.center.distance_squared_to(rear.center) <= LINE_REJOIN_REACH ** 2:
				return true
	return false

func _choose_fallback(squad: Squad) -> Vector2:
	var threat := squad.center + squad.facing * 500.0
	var distance := INF
	for opponent in squads:
		if opponent.team == squad.team or opponent.role != Role.SHIELD or opponent.count == 0:
			continue
		var gap := opponent.center.distance_squared_to(squad.center)
		if gap < distance:
			threat = opponent.center
			distance = gap
	var rear := threat.direction_to(squad.center)
	if rear == Vector2.ZERO:
		rear = -squad.facing
	var preferred := _within_field(squad.center + rear * FALLBACK_DISTANCE)
	var candidates := PackedVector2Array([preferred, preferred + rear.orthogonal() * 92.0, preferred - rear.orthogonal() * 92.0])
	for slot in cover.ruins.size() * 2:
		var shelter := cover.cover_point(slot, threat, false)
		var offset := shelter - squad.center
		if offset.dot(rear) >= 70.0 and offset.length_squared() <= 250.0 ** 2:
			candidates.append(shelter)
	var best := cover.outside_ruins(preferred, squad.center)
	var best_score := INF
	for candidate in candidates:
		var point := _within_field(candidate)
		if not cover.outside_ruins(point, point).is_equal_approx(point):
			continue
		var score := preferred.distance_to(point)
		if not cover.screened(threat, point, squad.team):
			score += 72.0
		for friendly in squads:
			if friendly != squad and friendly.team == squad.team and friendly.count > 0 and friendly.fallback_point != Vector2.ZERO:
				score += maxf(0.0, 88.0 - point.distance_to(friendly.fallback_point))
		if score < best_score:
			best = point
			best_score = score
	return _within_field(best)

func _withdrawing(squad: Squad) -> bool:
	return squad.fallback_point != Vector2.ZERO and clock < squad.fallback_until and squad.center.distance_squared_to(squad.fallback_point) > 28.0 ** 2

func _rear_support_ready(guard: Squad, toward: Vector2) -> bool:
	for rear in squads:
		if rear.count == 0 or (rear.role != Role.RANGED and rear.role != Role.MAGE) or rear.escort < 0 or squads[rear.escort] != guard:
			continue
		var offset := guard.center - _live_center(rear)
		if offset.dot(toward) >= -28.0 and offset.length_squared() <= (rear.rear_depth + 85.0) ** 2:
			return true
	return false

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
			var reduction := SHIELD_REDUCTION if squad.role == Role.SHIELD else 0.0
			collision_units.append(Vector4(squad.team, facing.x, facing.y, reduction))
			_body_owners.append(soldier)
			_body_teams.append(squad.team)
	boss_body = -1
	if boss != null and boss.active and boss.hp > 0.0:
		boss_body = collision_positions.size()
		collision_positions.append(boss.position)
		collision_units.append(Vector4(boss.team, 0, 0, 0))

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
			soldier.take_damage(soldier.support.remaining_damage(FieldBoss.CHARGE_DAMAGE, clock), clock)
			_mark_hit(soldier, boss.aim, false, CombatEffects.now())
			charge_impacts.append(Vector4(soldier.position.x, soldier.position.y, boss.aim.x, boss.aim.y))
	if golem_body >= 0 and boss.charge_hits(spells.point, -1):
		spells.hp = maxf(0.0, spells.hp - FieldBoss.CHARGE_DAMAGE)
	if boss.charge_hits(player, 0):
		charge_direction = boss.aim
		charge_damage += FieldBoss.CHARGE_DAMAGE

func apply_damage(hits: PackedFloat32Array, absorbed: float, player: Vector2) -> void:
	if _stress:
		return
	if golem_body >= 0:
		spells.hp = maxf(0, spells.hp - hits[golem_body])
	xp += absorbed * 0.08
	for i in _body_owners.size():
		if hits[i + 1] <= 0.0:
			continue
		var soldier := _body_owners[i]
		var was_alive := soldier.hp > 0.0
		soldier.take_damage(soldier.support.remaining_damage(hits[i + 1], clock), clock)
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
	if squad.role == Role.SHIELD or squad.role == Role.KNIGHT:
		return
	if _broken_line[squad.team]:
		squad.escort = -1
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
	return best.position - guard.facing * (squad.rear_depth + 23.0 * floori(soldier.formation_index / 5.0))

func _incoming(squad: Squad) -> Vector2:
	var best := INF
	var danger := Vector2.ZERO
	for other in squads:
		if other.team == squad.team or clock > other.warning_until:
			continue
		var axis := other.last_origin.direction_to(other.last_target)
		var offset := squad.center - other.last_origin
		var along := offset.dot(axis)
		if along < 0.0 or along > VOLLEY_REACH or absf(offset.cross(axis)) > 128.0:
			continue
		if along < best:
			squad.incoming_axis = axis
			best = along
			danger = other.last_origin
	return danger

func _local_volley(team: int, point: Vector2, cover_squad: Squad = null) -> Squad:
	var nearest: Squad
	var nearest_distance := INF
	for attacker in squads:
		if attacker.team == team or clock > attacker.warning_until:
			continue
		var line := attacker.last_target - attacker.last_origin
		var length := line.length()
		if length < 1.0:
			continue
		var axis := line / length
		var offset := point - attacker.last_origin
		var along := offset.dot(axis)
		if along < 0.0 or along > minf(length + 110.0, VOLLEY_REACH) or absf(offset.cross(axis)) > LOCAL_VOLLEY_HALF_WIDTH:
			continue
		if along < nearest_distance and (cover_squad == null or not _is_screened(cover_squad, point, attacker.last_origin)):
			nearest = attacker
			nearest_distance = along
	return nearest

func _plan_soldier_cover(squad: Squad, soldier: Soldier, seat: Vector2, projectile_threat := Vector2.ZERO) -> void:
	var volley := _local_volley(squad.team, soldier.position)
	if squad.role != Role.SHIELD:
		var exposed := _local_volley(squad.team, soldier.position, squad)
		if exposed != null:
			volley = exposed
	if volley == null and squad.role != Role.SHIELD:
		volley = _local_volley(squad.team, seat)
	soldier.danger = volley.last_origin if volley != null else Vector2.ZERO
	soldier.evade_point = Vector2.ZERO
	if squad.role == Role.SHIELD:
		if volley == null and projectile_threat != Vector2.ZERO:
			var axis := projectile_threat.direction_to(squad.center)
			if absf((soldier.position - squad.center).cross(axis)) <= LOCAL_VOLLEY_HALF_WIDTH:
				soldier.danger = projectile_threat
		return
	var threat := soldier.danger if volley != null else squad.aiming_at
	if threat == Vector2.ZERO:
		threat = squad.center + squad.facing * 640.0
	if volley != null and not _exposed_to_volley(squad, soldier.position):
		if _exposed_to_volley(squad, seat):
			if soldier.cover_slot >= 0 and cover.screened_by_ruin(soldier.cover_slot, threat, soldier.position):
				return
			soldier.evade_point = soldier.position
		cover.release(soldier.cover_slot, soldier.get_instance_id())
		soldier.cover_slot = -1
		return
	if not _is_screened(squad, seat, threat):
		soldier.cover_slot = cover.assign(soldier.get_instance_id(), soldier.cover_slot, seat, threat)
	else:
		cover.release(soldier.cover_slot, soldier.get_instance_id())
		soldier.cover_slot = -1
	if volley == null:
		return
	var best := Vector2.ZERO
	var best_score := INF
	if soldier.cover_slot >= 0:
		var hide := cover.cover_point(soldier.cover_slot, threat, false)
		best_score = _rear_cover_score(squad, soldier, seat, hide, threat)
		if best_score == INF:
			cover.release(soldier.cover_slot, soldier.get_instance_id())
			soldier.cover_slot = -1
	if not _exposed_to_volley(squad, seat) and seat.distance_squared_to(soldier.position) <= REAR_REPOSITION_REACH ** 2:
		var score := _rear_cover_score(squad, soldier, seat, seat, threat)
		if score < best_score:
			best = seat
			best_score = score
	if squad.escort >= 0:
		var guard := squads[squad.escort]
		var rear := guard.facing * squad.rear_depth
		for shield in guard.soldiers:
			if shield.hp <= 0:
				continue
			var candidate := _within_field(shield.position - rear)
			var score := _rear_cover_score(squad, soldier, seat, candidate, threat)
			if score < best_score:
				best = candidate
				best_score = score
	var side := volley.last_origin.direction_to(volley.last_target).orthogonal()
	for direction in [side, -side]:
		var candidate := _within_field(seat + direction * EVASION_STEP)
		var score := _rear_cover_score(squad, soldier, seat, candidate, threat)
		if score < best_score:
			best = candidate
			best_score = score
	if best != Vector2.ZERO:
		cover.release(soldier.cover_slot, soldier.get_instance_id())
		soldier.cover_slot = -1
		soldier.evade_point = best

func _exposed_to_volley(squad: Squad, position: Vector2) -> bool:
	return _local_volley(squad.team, position, squad) != null

func _rear_cover_score(squad: Squad, soldier: Soldier, seat: Vector2, position: Vector2, threat: Vector2) -> float:
	var travel := soldier.position.distance_squared_to(position)
	if travel > REAR_REPOSITION_REACH ** 2 or seat.distance_squared_to(position) > REAR_REPOSITION_REACH ** 2:
		return INF
	if not cover.outside_ruins(position, position).is_equal_approx(position) or _exposed_to_volley(squad, position):
		return INF
	return sqrt(travel) + (0.0 if _is_screened(squad, position, threat) else 32.0)

func _plan_cover(squad: Squad, bullets: BulletField) -> void:
	_pair(squad)
	squad.danger = _incoming(squad)
	var projectile_threat := Vector2.ZERO
	if squad.danger == Vector2.ZERO and (squad.role == Role.SHIELD or squad.role == Role.MAGE):
		var incoming := bullets.incoming_direction(squad.center, squad.team)
		if incoming.length_squared() >= 1.5:
			squad.incoming_axis = -incoming.normalized()
			squad.danger = squad.center - squad.incoming_axis * 540.0
			projectile_threat = squad.danger
	if squad.role == Role.SHIELD:
		for soldier in squad.soldiers:
			if soldier.hp > 0:
				_plan_soldier_cover(squad, soldier, soldier.position, projectile_threat)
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
		_plan_soldier_cover(squad, soldier, seat)
		_plan_firing_position(squad, soldier, seat)

func _plan_firing_position(squad: Squad, soldier: Soldier, seat: Vector2) -> void:
	var previous := soldier.firing_point
	soldier.firing_point = Vector2.ZERO
	soldier.firing_blocked = false
	var time_to_shot := squad.volley_at - clock
	if soldier.evade_point != Vector2.ZERO or squad.aiming_at == Vector2.ZERO or time_to_shot <= 0.0 or time_to_shot > FIRING_MOVE_LEAD:
		return
	var aim := squad.aiming_at + squad.volley_spread * soldier.slot.y
	var preferred := seat
	if soldier.cover_slot >= 0:
		var threat := soldier.danger if soldier.danger != Vector2.ZERO else squad.aiming_at
		preferred = cover.cover_point(soldier.cover_slot, threat, true)
	var obstacle := cover.firing_obstacle(soldier.position, aim)
	if obstacle == -1 and cover.firing_obstacle(preferred, aim) == -1:
		return
	soldier.firing_blocked = obstacle >= 0
	if obstacle == -1:
		obstacle = cover.firing_obstacle(preferred, aim)
	if soldier.cover_slot >= 0 and not _exposed_to_volley(squad, preferred) and cover.firing_obstacle(preferred, aim) == -1:
		return
	if previous != Vector2.ZERO and _firing_position_score(squad, soldier, seat, previous, aim) < INF:
		soldier.firing_point = previous
		return
	var side := soldier.position.direction_to(aim).orthogonal()
	var edge := cover.ruins[obstacle].points
	var edge_axis := edge[0].direction_to(edge[1])
	var back := edge_axis.orthogonal()
	if back.dot(soldier.position - edge[0]) < 0.0:
		back = -back
	var candidates := PackedVector2Array([soldier.position, preferred,
		soldier.position + side * 36, soldier.position - side * 36,
		soldier.position + side * 72, soldier.position - side * 72,
		edge[0] - edge_axis * 34 + back * 26, edge[1] + edge_axis * 34 + back * 26])
	var best := INF
	for candidate in candidates:
		var point := _within_field(candidate)
		var score := _firing_position_score(squad, soldier, seat, point, aim)
		if score < best:
			best = score
			soldier.firing_point = point

func _firing_position_score(squad: Squad, soldier: Soldier, seat: Vector2, point: Vector2, aim: Vector2) -> float:
	var distance := soldier.position.distance_squared_to(point)
	if distance > REAR_REPOSITION_REACH ** 2 or point.distance_squared_to(seat) > REAR_REPOSITION_REACH ** 2:
		return INF
	if not cover.outside_ruins(point, point).is_equal_approx(point) or cover.firing_obstacle(point, aim) >= 0:
		return INF
	if not cover.walk_target(soldier.position, point).is_equal_approx(point):
		return INF
	if _exposed_to_volley(squad, point) or _exposed_to_volley(squad, soldier.position.lerp(point, 0.5)):
		return INF
	return distance

func _update_target(squad: Squad) -> void:
	if squad.role == Role.SHIELD and squad.target_index >= 0:
		var front := squads[squad.target_index]
		var offset := front.center - squad.center
		if front.count > 0 and offset.length_squared() <= VOLLEY_REACH ** 2 and offset.normalized().dot(squad.facing) >= 0.5:
			return
	var nearest := INF
	squad.target_index = -1
	for index in squads.size():
		var other := squads[index]
		if other.team == squad.team or other.count == 0 or other.role == Role.KNIGHT:
			continue
		var score := squad.center.distance_squared_to(other.center)
		if score < nearest:
			nearest = score
			squad.target_index = index

func _near_knight(squad: Squad) -> Squad:
	for enemy in knights:
		if enemy.team != squad.team and enemy.soldiers[0].hp > 0.0 and enemy.center.distance_squared_to(squad.center) <= 245.0 ** 2:
			return enemy
	return null

func _move_squad(squad: Squad, delta: float, bullets: BulletField, player: Vector2, boss: FieldBoss) -> void:
	var target := squads[squad.target_index] if squad.target_index >= 0 else null
	if target != null and target.count == 0:
		target = null
	var targets_boss := boss != null and boss.can_be_targeted_by(squad.team) and (
		target == null or squad.center.distance_to(boss.position) < squad.center.distance_to(target.center) + 85.0)
	if targets_boss:
		target = null
	var regroup := _rally_anchor(squad) if squad.rally_rank >= 0 else squad.center
	var regrouping := squad.rally_rank >= 0 and squad.center.distance_to(regroup) > 18.0
	var ranged := squad.role == Role.RANGED or squad.role == Role.MAGE
	var shoots_golem := ranged and spells != null and squad.team == 1 and spells.taunts(squad.center)
	var flanker := _near_knight(squad) if ranged and not _stress and not shoots_golem else null
	var knight_threat := _cleric_knight_threat(squad, squad.center, squad.center) if squad.role == Role.CLERIC else Vector2.ZERO
	if target == null and not targets_boss and not shoots_golem and flanker == null and knight_threat == Vector2.ZERO and squad.fallback_point == Vector2.ZERO and squad.state != State.AIM and squad.rally_rank < 0 and (squad.team == 0 or counts.x > 0):
		if squad.volley_warning != null and not squad.volley_warning.released:
			squad.volley_warning.cancelled = true
		return
	var front: Vector2 = target.center if target != null else (boss.position if targets_boss else player)
	if target != null and target.count * 2 < target.soldiers.size():
		front = _live_center(target)
	var toward := squad.center.direction_to(front)
	var distance := squad.center.distance_to(front)
	var aim := spells.point if shoots_golem else (flanker.center if flanker != null else front)
	if squad.state == State.AIM:
		aim = squad.last_target
	else:
		squad.volley_spread = target.side if target != null and not shoots_golem and flanker == null else squad.center.direction_to(aim).orthogonal() * 0.13
	squad.aiming_at = aim
	var motion := Vector2.ZERO
	var next_state := State.ADVANCE
	if boss != null and squad.team == 0 and boss.charge_threatens(squad.center):
		next_state = State.FALL_BACK
		motion = boss.charge_escape(squad.center) * 175.0
	elif regrouping:
		motion = BattleSteering.seek(squad.center, regroup, 320.0, 72.0)
	elif squad.rally_rank >= 0 and squad.role == Role.SHIELD:
		toward = _rally_heading
	elif squad.fallback_point != Vector2.ZERO:
		if _withdrawing(squad):
			next_state = State.FALL_BACK
			var goal := cover.walk_target(squad.center, squad.fallback_point)
			motion = BattleSteering.seek(squad.center, goal, 145.0, 26.0)
		else:
			squad.fallback_until = 0.0
			if ranged:
				next_state = _advance_volley(squad, aim, bullets)
	elif squad.waypoint != Vector2.ZERO and squad.center.distance_to(squad.waypoint) > 50.0 and distance > 185.0:
		motion = squad.center.direction_to(squad.waypoint) * 155.0
	elif squad.role == Role.SHIELD and _broken_line[1 - squad.team] and not targets_boss:
		if target != null and not _withdrawing(target) and distance > SUPPORT_PUSH_GAP and _rear_support_ready(squad, toward):
			motion = BattleSteering.keep_range(squad.center, front, SUPPORT_PUSH_GAP, 16.0) * 74.0 * squad.advance_scale
	else:
		squad.waypoint = Vector2.ZERO
		if ranged:
			var retreat_range := 325.0 if squad.state == State.FALL_BACK else 280.0
			var needs_room := distance < retreat_range and squad.rally_rank < 0 and squad.escort < 0
			var approaching := distance > 640.0 and squad.rally_rank < 0
			if needs_room:
				next_state = State.FALL_BACK
				motion = BattleSteering.keep_range(squad.center, front, 390.0, 20.0) * 120.0
			elif approaching:
				motion = toward * 107.0
			if squad.state == State.AIM or (not needs_room and (not approaching or shoots_golem or flanker != null)):
				next_state = _advance_volley(squad, aim, bullets)
		else:
			var spacing := 580.0 if squad.role == Role.CLERIC else (190.0 if targets_boss else 155.0)
			motion = BattleSteering.keep_range(squad.center, front, spacing, 24.0) * 102.0 * squad.advance_scale
	if squad.escort >= 0 and squad.rally_rank < 0 and (boss == null or not boss.charge_threatens(squad.center)):
		var guard := squads[squad.escort]
		var rear := guard.center - guard.facing * squad.rear_depth
		motion = BattleSteering.seek(squad.center, rear, 138.0, 24.0)
	if squad.role == Role.CLERIC and next_state != State.FALL_BACK:
		var destination := squad.shelter
		if knight_threat != Vector2.ZERO:
			destination = _cleric_retreat(squad, squad.center, knight_threat)
		elif destination != Vector2.ZERO:
			destination = cover.walk_target(squad.center, destination)
			if _cleric_knight_threat(squad, squad.center, destination) != Vector2.ZERO:
				destination = squad.center
		if destination != Vector2.ZERO:
			motion = BattleSteering.seek(squad.center, destination, 138.0, 16.0)
		elif _cleric_knight_threat(squad, squad.center, squad.center + motion * HEAL_KNIGHT_LOOKAHEAD) != Vector2.ZERO:
			motion = Vector2.ZERO
	if next_state != State.AIM and next_state != State.FIRE and squad.volley_warning != null and not squad.volley_warning.released:
		squad.volley_warning.cancelled = true
	squad.state = next_state
	if toward != Vector2.ZERO:
		squad.facing = Vector2.from_angle(lerp_angle(squad.facing.angle(), toward.angle(), minf(1.0, delta * 5.0)))
		squad.side = squad.facing.orthogonal()
	squad.velocity = BattleSteering.accelerate(squad.velocity, motion, 620.0, delta)
	squad.center = _within_field(squad.center + squad.velocity * delta)

func _advance_volley(squad: Squad, aim: Vector2, bullets: BulletField) -> State:
	if squad.state != State.AIM and squad.state != State.FIRE:
		squad.volley_at = clock + 0.8
	var distance := squad.center.distance_to(aim)
	if not squad.soldiers.any(func(soldier: Soldier) -> bool: return soldier.hp > 0.0 and _within_attack_range(soldier, aim + squad.volley_spread * soldier.slot.y)):
		if squad.volley_warning != null and not squad.volley_warning.released:
			squad.volley_warning.cancelled = true
		return State.FIRE
	if not _stress and squad.volley_at <= clock + 0.8 and (squad.volley_warning == null or squad.volley_warning.cancelled or squad.volley_warning.released):
		_warn_volley(squad, aim)
	if clock + windup(squad.role) < squad.volley_at:
		return State.FIRE
	if squad.state != State.AIM:
		squad.last_origin = squad.center
		squad.last_target = aim
		squad.warning_until = squad.volley_at + distance / (565.0 if squad.role == Role.MAGE else 710.0)
		for soldier in squad.soldiers:
			soldier.attack_direction = soldier.position.direction_to(aim + squad.volley_spread * soldier.slot.y)
		if not _stress:
			_warn_volley(squad, aim)
	if clock >= squad.volley_at:
		_fire_volley(squad, aim, bullets)
		squad.volley_at = clock + (2.4 if squad.role == Role.MAGE else 1.35)
		return State.FIRE
	return State.AIM

func _move_soldier(squad: Squad, soldier: Soldier, delta: float, boss: FieldBoss) -> void:
	if clock < soldier.stun_until or clock < soldier.blink_until:
		return
	if not soldier.ward_points.is_empty() and not (boss != null and squad.team == 0 and boss.charge_threatens(soldier.position)):
		soldier.velocity = Vector2.ZERO
		return
	soldier.guard_facing = Vector2.ZERO
	soldier.peeking = false
	var destination := _within_field(squad.center + _slot_offset(squad, soldier))
	if cover != null and squad.rally_rank < 0 and not _withdrawing(squad):
		if squad.role == Role.SHIELD:
			soldier.guard_facing = squad.facing
			if soldier.danger != Vector2.ZERO:
				var facing := soldier.position.direction_to(soldier.danger)
				if facing != Vector2.ZERO:
					soldier.guard_facing = facing
			destination = _shield_slot(squad, soldier)
		elif squad.escort >= 0 and squad.role != Role.CLERIC:
			destination = _rear_slot(squad, soldier)
		if soldier.evade_point != Vector2.ZERO:
			destination = soldier.evade_point
		elif soldier.firing_point != Vector2.ZERO and squad.volley_at > clock and squad.volley_at - clock <= FIRING_MOVE_LEAD:
			destination = soldier.firing_point
			soldier.peeking = true
		elif soldier.cover_slot >= 0:
			var threat := soldier.danger if soldier.danger != Vector2.ZERO else squad.aiming_at
			var peek_point := cover.cover_point(soldier.cover_slot, threat, true)
			var time_to_shot := squad.volley_at - clock
			var can_peek := time_to_shot > 0.0 and time_to_shot <= ARCHER_PEEK_LEAD
			if squad.aiming_at != Vector2.ZERO:
				can_peek = can_peek and cover.firing_obstacle(peek_point, squad.aiming_at + squad.volley_spread * soldier.slot.y) == -1
			if squad.role == Role.RANGED:
				soldier.peeking = can_peek and not _exposed_to_volley(squad, peek_point)
			else:
				soldier.peeking = can_peek and soldier.danger == Vector2.ZERO
			destination = peek_point if soldier.peeking else cover.cover_point(soldier.cover_slot, threat, false)
	if squad.rally_rank >= 0 and squad.role == Role.SHIELD:
		var t := (float(squad.rally_rank) + (float(soldier.formation_index) + 0.5) / squad.soldiers.size()) / maxi(1, _shield_squads)
		var angle := lerpf(-1.30, 1.30, t)
		soldier.guard_facing = _rally_heading.rotated(angle)
		destination = _within_field(rally_point + soldier.guard_facing * (113.0 + 11.0 * (soldier.formation_index % 2)))
	if soldier.steering_group == _tick % STEERING_GROUPS:
		_update_steering(soldier)
	var evades_charge := boss != null and squad.team == 0 and boss.charge_threatens(soldier.position)
	if evades_charge:
		destination = _within_field(soldier.position + boss.charge_escape(soldier.position) * 160.0)
	elif squad.role == Role.CLERIC and soldier.heal_patient != null and not _withdrawing(squad):
		destination = soldier.position if soldier.heal_at >= 0.0 else soldier.heal_position
	var speed := 145.0
	if squad.rally_rank >= 0:
		speed = 355.0
	if cover != null:
		destination = cover.walk_target(soldier.position, destination)
	if squad.role == Role.CLERIC and not evades_charge:
		var threat := _cleric_knight_threat(squad, soldier.position, soldier.position)
		if threat != Vector2.ZERO:
			destination = _cleric_retreat(squad, soldier.position, threat)
		elif _cleric_knight_threat(squad, soldier.position, destination) != Vector2.ZERO:
			destination = soldier.position
	var desired := BattleSteering.seek(soldier.position, destination, speed, 21.0) + soldier.push * 2.5
	soldier.velocity = BattleSteering.accelerate(soldier.velocity, desired.limit_length(speed + 25.0), 1150.0, delta)
	var next := soldier.position + soldier.velocity * delta
	soldier.position = _within_field(cover.outside_ruins(next, soldier.position) if cover != null else next)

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
				if squad.role == Role.SHIELD or squad.role == Role.KNIGHT:
					distance += 560.0 ** 2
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
		if squad.team == 0 and squad.count > 0 and squad.role != Role.KNIGHT and squad.center.distance_squared_to(player) <= RALLY_REACH * RALLY_REACH:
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

func _warn_volley(squad: Squad, target: Vector2) -> void:
	var mage := squad.role == Role.MAGE
	var warning := squad.volley_warning
	if warning == null or warning.cancelled or warning.released:
		warning = VolleyWarning.new(squad.team, squad.center, squad.volley_at, 1.6 if mage else 1.15)
	else:
		warning.clear_rays()
		warning.source = squad.center
	for soldier in squad.soldiers:
		if not _ready_to_fire(soldier):
			continue
		var aim := target + squad.volley_spread * soldier.slot.y
		if not _within_attack_range(soldier, aim):
			continue
		var direction := soldier.position.direction_to(aim)
		if direction == Vector2.ZERO or cover.firing_obstacle(soldier.position, aim) >= 0:
			continue
		warning.add_ray(soldier.position + direction * (29.0 if mage else 20.0), direction * (565.0 if mage else 710.0), (10.0 if mage else 6.0) * soldier.support.attack_multiplier(clock))
	squad.volley_warning = warning
	wards.watch(warning)

func _ready_to_fire(soldier: Soldier) -> bool:
	return soldier.hp > 0.0 and clock >= soldier.stun_until and clock >= soldier.blink_until and soldier.ward_points.is_empty() and soldier.evade_point == Vector2.ZERO

func _within_attack_range(soldier: Soldier, aim: Vector2) -> bool:
	return soldier.position.distance_squared_to(aim) <= RANGED_ATTACK_REACH ** 2

func _fire_volley(squad: Squad, target: Vector2, bullets: BulletField) -> void:
	var mage := squad.role == Role.MAGE
	var muzzle_offset := 29.0 if mage else 20.0
	var speed := 565.0 if mage else 710.0
	var warning := squad.volley_warning
	if warning != null and not warning.cancelled and not warning.released:
		warning.clear_rays()
		warning.launch_at = clock
		warning.released = true
	else:
		warning = null
	for soldier in squad.soldiers:
		if not _ready_to_fire(soldier):
			continue
		if cover != null and (soldier.cover_slot >= 0 or soldier.firing_point != Vector2.ZERO):
			if not soldier.peeking or _exposed_to_volley(squad, soldier.position):
				continue
		var aim := target + squad.volley_spread * soldier.slot.y
		if not _within_attack_range(soldier, aim):
			continue
		var direction := soldier.position.direction_to(aim)
		var muzzle := soldier.position + direction * muzzle_offset
		# Include the short segment to the muzzle so the spawn offset cannot skip a wall.
		soldier.firing_blocked = cover != null and cover.firing_obstacle(soldier.position, aim) >= 0
		if soldier.firing_blocked or direction == Vector2.ZERO:
			continue
		soldier.firing_point = Vector2.ZERO
		soldier.shot_flash_until = clock + 0.12
		soldier.attack_direction = direction
		var damage := (10.0 if mage else 6.0) * soldier.support.attack_multiplier(clock)
		if warning != null:
			warning.add_ray(muzzle, direction * speed, damage)
		if mage:
			bullets.spawn(muzzle, direction * speed, squad.team, damage, 1.6, CounterEncounter.CHARGE_KIND)
		else:
			bullets.spawn(muzzle, direction * speed, squad.team, damage, 1.15, CounterEncounter.ARROW_KIND)

func _advance_clerics(squad: Squad) -> void:
	for cleric in squad.soldiers:
		_advance_cleric(squad, cleric)

func _advance_cleric(squad: Squad, cleric: Soldier) -> void:
	var patient := cleric.heal_patient
	if not _ready_to_heal(cleric) or _withdrawing(squad):
		if patient != null:
			_clear_treatment(cleric)
		return
	if patient != null and not _valid_patient(patient):
		_clear_treatment(cleric)
		patient = null
	if cleric.heal_at >= 0.0:
		if not _can_treat(squad, cleric, patient):
			_clear_treatment(cleric)
		elif clock > cleric.heal_last_tick:
			patient.hp = minf(patient.max_hp, patient.hp + HEAL_PER_SECOND * (clock - cleric.heal_last_tick))
			cleric.heal_last_tick = clock
			if patient.hp >= patient.max_hp:
				patient.support.heal_until = clock + 0.45
				patient.cleric_heal_at = clock
				_clear_treatment(cleric)
		return
	if patient != null and clock >= cleric.heal_approach_until:
		_clear_treatment(cleric)
		cleric.heal_plan_at = clock + HEAL_PLAN_INTERVAL
		return
	if clock >= cleric.heal_plan_at:
		if patient != null and not _can_treat(squad, cleric, patient):
			cleric.heal_position = _heal_post(squad, cleric, patient)
			if cleric.heal_position == Vector2.ZERO:
				_clear_treatment(cleric)
				patient = null
		if patient == null and _cleric_knight_threat(squad, cleric.position, cleric.position) == Vector2.ZERO:
			_find_patient(squad, cleric)
			patient = cleric.heal_patient
		cleric.heal_plan_at = clock + HEAL_PLAN_INTERVAL
	if patient != null and _can_treat(squad, cleric, patient):
		cleric.heal_at = clock + HEAL_WINDUP
		cleric.heal_last_tick = cleric.heal_at

func _clear_treatment(cleric: Soldier) -> void:
	var patient := cleric.heal_patient
	if patient != null and _treatment_reservations.get(patient) == cleric:
		_treatment_reservations.erase(patient)
	if cleric.heal_at >= 0.0 and cleric.heal_last_tick > cleric.heal_at:
		cleric.heal_ready = clock + HEAL_COOLDOWN
	cleric.heal_patient = null
	cleric.heal_at = -1.0
	cleric.heal_last_tick = 0.0
	cleric.heal_position = Vector2.ZERO
	cleric.heal_plan_at = cleric.heal_ready

func _valid_patient(patient: Soldier) -> bool:
	return patient.hp > 0.0 and patient.hp < patient.max_hp and clock >= patient.blink_until

func _find_patient(squad: Squad, cleric: Soldier) -> void:
	var chosen: Soldier
	var position := Vector2.ZERO
	var ready_to_cast := false
	var health_band := 9
	var nearest := INF
	for local_search in [true, false]:
		for nearby in squads:
			if nearby.team != squad.team or nearby.count == 0:
				continue
			for patient in nearby.soldiers:
				if patient == cleric or _treatment_reservations.has(patient) or not _valid_patient(patient):
					continue
				var gap := cleric.position.distance_squared_to(patient.position)
				if (gap <= HEAL_NEARBY_SEARCH ** 2) != local_search:
					continue
				var band := floori(patient.hp / patient.max_hp * 10)
				var immediate := _can_treat(squad, cleric, patient)
				if ready_to_cast and not immediate:
					continue
				if immediate == ready_to_cast and (band > health_band or (band == health_band and gap >= nearest)):
					continue
				var post := cleric.position if immediate else _heal_post(squad, cleric, patient)
				if post == Vector2.ZERO:
					continue
				ready_to_cast = immediate
				health_band = band
				nearest = gap
				chosen = patient
				position = post
		if chosen != null:
			break
	if chosen != null:
		_treatment_reservations[chosen] = cleric
		cleric.heal_patient = chosen
		cleric.heal_position = position
		var travel := cleric.position.distance_to(position)
		cleric.heal_approach_until = clock + maxf(HEAL_APPROACH_TIMEOUT, travel / 100.0 + 1.5)

func _patient_rear(squad: Squad, patient: Soldier) -> Vector2:
	var formation := squads[patient.squad_index]
	var threat := patient.danger if patient.danger != Vector2.ZERO else formation.danger
	if threat == Vector2.ZERO:
		threat = squad.danger
	if threat != Vector2.ZERO:
		var rear := threat.direction_to(patient.position)
		if rear != Vector2.ZERO:
			return rear
	return -formation.facing

func _heal_post(squad: Squad, cleric: Soldier, patient: Soldier) -> Vector2:
	var origin := cleric.position
	var rear := _patient_rear(squad, patient)
	var starts_screened := _safe_to_treat(squad, patient, origin)
	var best := Vector2.ZERO
	var best_score := INF
	for angle in [0.0, -0.60, 0.60, -1.25, 1.25]:
		for reach in [205.0, 155.0, 100.0]:
			var post := _within_field(patient.position + rear.rotated(angle) * reach)
			var gap := post.distance_to(patient.position)
			var score := origin.distance_to(post) + (HEAL_RANGE - gap) * 0.6
			if score >= best_score or gap > HEAL_RANGE - 20.0 or (post - patient.position).dot(rear) < 42.0:
				continue
			if not cover.outside_ruins(post, post).is_equal_approx(post) or not _safe_to_treat(squad, patient, post):
				continue
			var waypoint := cover.walk_target(origin, post)
			if _cleric_knight_threat(squad, origin, waypoint) != Vector2.ZERO or _cleric_knight_threat(squad, waypoint, post) != Vector2.ZERO:
				continue
			if starts_screened and (not _safe_to_treat(squad, patient, waypoint) or not _safe_to_treat(squad, patient, origin.lerp(waypoint, 0.5))):
				continue
			best = post
			best_score = score
	return best

func _cleric_knight_threat(squad: Squad, from: Vector2, to: Vector2, escaping := false) -> Vector2:
	for enemy in knights:
		var knight := enemy.soldiers[0]
		if knight.team == squad.team or knight.hp <= 0.0 or clock < knight.stun_until or clock < knight.blink_until:
			continue
		var point := knight.position
		if enemy.knight.attack != BattleKnight.Attack.NONE:
			point = enemy.knight.attack_origin
		if _cleric_path_enters_radius(from, to, point, HEAL_KNIGHT_CLEARANCE, escaping):
			return point
		if enemy.knight.attack != BattleKnight.Attack.NONE or clock < enemy.knight.recovery_until or knight.velocity.length_squared() <= 25.0:
			continue
		var projected := point + knight.velocity * HEAL_KNIGHT_LOOKAHEAD
		if _cleric_path_enters_radius(from, to, projected, BattleKnight.WHIRL_RANGE + 20.0, escaping):
			return projected
	return Vector2.ZERO

func _cleric_path_enters_radius(from: Vector2, to: Vector2, center: Vector2, radius: float, escaping: bool) -> bool:
	var nearest := from if from == to else Geometry2D.get_closest_point_to_segment(center, from, to)
	return center.distance_squared_to(nearest) < radius ** 2 and not (escaping and (to - from).dot(from - center) > 0.0)

func _cleric_retreat(squad: Squad, position: Vector2, threat: Vector2) -> Vector2:
	var away := threat.direction_to(position)
	if away == Vector2.ZERO:
		away = -squad.facing
	var best := position
	var best_score := -INF
	var shelter := squad.shelter
	if shelter == Vector2.ZERO and squad.escort >= 0:
		var escort := squads[squad.escort]
		if escort.count > 0:
			shelter = escort.center - escort.facing * squad.rear_depth
	for angle in [0.0, -0.65, 0.65, -1.35, 1.35]:
		var destination := _within_field(position + away.rotated(angle) * HEAL_KNIGHT_RETREAT)
		var waypoint := _within_field(cover.walk_target(position, destination))
		if waypoint.distance_squared_to(position) < 4.0 or _cleric_knight_threat(squad, position, waypoint, true) != Vector2.ZERO:
			continue
		var score := waypoint.distance_to(threat)
		if shelter != Vector2.ZERO:
			score -= waypoint.distance_to(shelter) * 0.3
		if score > best_score:
			best = waypoint
			best_score = score
	return best

func _safe_to_treat(squad: Squad, patient: Soldier, position: Vector2) -> bool:
	var formation := squads[patient.squad_index]
	var volley := _local_volley(squad.team, position, formation)
	if volley != null and not _is_screened(squad, position, volley.last_origin):
		return false
	if formation.danger != Vector2.ZERO and not _is_screened(formation, position, formation.danger) and not _is_screened(squad, position, formation.danger):
		return false
	return squad.danger == Vector2.ZERO or squad.danger == formation.danger or _is_screened(squad, position, squad.danger) or _is_screened(formation, position, squad.danger)

func _is_screened(squad: Squad, point: Vector2, threat: Vector2) -> bool:
	if cover.screened(threat, point, squad.team):
		return true
	var line := squad if squad.role == Role.SHIELD else (squads[squad.escort] if squad.escort >= 0 else null)
	if line != null:
		for guard in line.soldiers:
			if guard.hp > 0.0 and FormationCover.faces_shot(guard.position, guard.guard_facing, threat, point):
				return true
	return false

func _ready_to_heal(healer: Soldier) -> bool:
	return healer.hp > 0 and clock >= healer.stun_until and clock >= healer.blink_until and clock >= healer.heal_ready

func _can_treat(squad: Squad, healer: Soldier, patient: Soldier) -> bool:
	if not _ready_to_heal(healer):
		return false
	var offset := healer.position - patient.position
	return offset.length_squared() <= HEAL_RANGE ** 2 and offset.dot(_patient_rear(squad, patient)) >= 32.0 and _safe_to_treat(squad, patient, healer.position) and _cleric_knight_threat(squad, healer.position, healer.position) == Vector2.ZERO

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
		wards.cancel(soldier)
		soldier.position = landing[i]
		soldier.previous = landing[i]
		soldier.velocity = Vector2.ZERO
		soldier.blink_until = clock + 1.7
		var healer: Soldier = _treatment_reservations.get(soldier)
		if healer != null:
			_clear_treatment(healer)
		if soldier.heal_patient != null:
			_clear_treatment(soldier)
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
			if squad.fallback_point != Vector2.ZERO:
				squad.fallback_point = _within_field(squad.fallback_point + shift)
			for soldier in squad.soldiers:
				soldier.blink_until = clock
		if moved > 0:
			squad.next_plan = clock
			if squad.knight != null:
				squad.knight.interrupt()
				squad.knight.target = null

func hit_lightning(body: int, now: float) -> void:
	if body <= 0 or body > _body_owners.size() or _body_teams[body - 1] != 1:
		return
	var soldier := _body_owners[body - 1]
	soldier.stun_until = now + BattleSpells.LIGHTNING_STUN
	wards.cancel(soldier)
	if soldier.heal_patient != null:
		_clear_treatment(soldier)
	var knight := squads[soldier.squad_index].knight
	if knight != null:
		knight.interrupt()

func _advance_golem(delta: float, boss: FieldBoss) -> void:
	if spells == null or spells.hp <= 0:
		return
	var targets := PackedVector2Array()
	var target_ids := PackedInt64Array()
	var owners: Array[Soldier] = []
	for squad in squads:
		if squad.team != 1 or squad.count == 0:
			continue
		for soldier in squad.soldiers:
			if soldier.can_be_targeted_by(0):
				targets.append(soldier.position)
				owners.append(soldier)
				target_ids.append(soldier.get_instance_id())
	if boss != null and boss.can_be_targeted_by(0):
		targets.append(boss.position)
		target_ids.append(boss.get_instance_id())
	var struck := spells.advance(delta, clock, cover, targets, target_ids)
	if struck == -1:
		return
	if struck == owners.size():
		boss.take_damage(BattleSpells.GOLEM_DAMAGE, clock)
	else:
		var victim := owners[struck]
		victim.take_damage(victim.support.remaining_damage(BattleSpells.GOLEM_DAMAGE, clock), clock)
		_mark_hit(victim, spells.facing, false, CombatEffects.now())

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
