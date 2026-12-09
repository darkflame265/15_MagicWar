class_name ClericAi
extends RefCounted

const HEAL_WINDUP := 0.6
const HEAL_COOLDOWN := 3.0
const HEAL_PER_SECOND := 3.6
const HEAL_APPROACH_TIMEOUT := 5.0
const HEAL_NEARBY_SEARCH := 365.0
const HEAL_RANGE := 405.0
const HEAL_FOLLOW_START := 320.0
const HEAL_FOLLOW_STOP := 275.0
const HEAL_FOLLOW_SPEED := 175.0
const HEAL_FOLLOW_LOOKAHEAD := 0.25
const HEAL_FOLLOW_LEASH := 300.0
const HEAL_RECONNECT_TIME := 0.25
const HEAL_PLAN_INTERVAL := 0.24

var reservations: Dictionary[CombatTarget, BattalionBattle.Soldier] = {}
var _wounded: Array[Array] = [[],[]]
var _wounded_clock := PackedFloat64Array([-INF,-INF])
var _wounded_revision := PackedInt64Array([-1,-1])
var _wounded_target_revision := PackedInt64Array([-1,-1])
var wounded_cache_builds := 0
var wounded_cache_hits := 0

# Keep original target order. Blink, reservations, live HP and range are
# checked on each query. Same-tick damage, healing and team changes invalidate.
func patient_candidates(battle: BattalionBattle, team: int) -> Array:
	if not battle.individual.use_group_movement or not battle._ai_targets_valid:
		return battle.melee_targets(team)
	if _wounded_clock[team] == battle.clock and _wounded_revision[team] == CombatTarget.wounded_revision and _wounded_target_revision[team] == CombatTarget.targetability_revision:
		wounded_cache_hits += 1
		return _wounded[team]
	_wounded[team].clear()
	for patient in battle.melee_targets(team):
		if patient.hp > 0.0 and patient.hp < patient.max_hp:
			_wounded[team].append(patient)
	_wounded_clock[team] = battle.clock
	_wounded_revision[team] = CombatTarget.wounded_revision
	_wounded_target_revision[team] = CombatTarget.targetability_revision
	wounded_cache_builds += 1
	return _wounded[team]

func advance(battle: BattalionBattle, squad: BattalionBattle.Squad) -> void:
	for cleric in squad.soldiers:
		if not cleric.pursuit_assigned:
			advance_member(battle, squad, cleric)

func advance_member(battle: BattalionBattle, squad: BattalionBattle.Squad, cleric: BattalionBattle.Soldier, hazard_known := false, known_hazard := Vector2.INF) -> void:
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		advance_member_ai_impl(battle, squad, cleric, hazard_known, known_hazard)
		return
	var started: int = profile.ai_stamp()
	advance_member_ai_impl(battle, squad, cleric, hazard_known, known_hazard)
	profile.ai_record("special_heal_total",started)

func advance_member_ai_impl(battle: BattalionBattle, squad: BattalionBattle.Squad, cleric: BattalionBattle.Soldier, hazard_known := false, known_hazard := Vector2.INF) -> void:
	if cleric.undead:
		return
	var patient := cleric.heal_patient
	if not _ready_to_heal(battle, cleric):
		if patient != null:
			clear_treatment(battle, cleric)
		return
	if patient != null and not _valid_patient(battle, patient):
		clear_treatment(battle, cleric)
		patient = null
	if cleric.heal_at >= 0.0:
		_advance_channel(battle, cleric, patient)
		return

	var threat := known_hazard if hazard_known else battle.rear_safety.threat(battle, squad.team, cleric.position, cleric.position)
	var withdrawing := not cleric.pursuit_assigned and battle._withdrawing(squad)
	var mobile := threat != Vector2.INF or withdrawing
	if patient != null and battle.clock >= cleric.heal_approach_until:
		cleric.support_failed_id = patient.get_instance_id()
		cleric.support_failed_until = battle.clock + 2.0
		clear_treatment(battle, cleric)
		cleric.heal_plan_at = battle.clock + HEAL_PLAN_INTERVAL
		return
	if battle.clock >= cleric.heal_plan_at:
		var escape_post := _mobile_heal_post(battle, squad, cleric.position, threat) if mobile else Vector2.ZERO
		if patient != null and not _can_start_treatment(battle, squad, cleric, patient, mobile):
			if mobile:
				cleric.heal_position = escape_post if _in_heal_range(escape_post, patient) and _has_heal_link(battle, escape_post, patient) else Vector2.ZERO
			else:
				cleric.heal_position = _heal_post(battle, squad, cleric, patient)
			if cleric.heal_position == Vector2.ZERO:
				clear_treatment(battle, cleric)
				patient = null
		if patient == null:
			_find_patient(battle, squad, cleric, mobile, escape_post)
			patient = cleric.heal_patient
		cleric.heal_plan_at = battle.clock + HEAL_PLAN_INTERVAL
	if patient != null and _can_start_treatment(battle, squad, cleric, patient, mobile):
		cleric.heal_at = battle.clock + HEAL_WINDUP
		cleric.heal_last_tick = cleric.heal_at

func _advance_channel(battle: BattalionBattle, cleric: BattalionBattle.Soldier, patient: CombatTarget) -> void:
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		_advance_channel_ai_impl(battle, cleric, patient)
		return
	var started: int = profile.ai_stamp()
	_advance_channel_ai_impl(battle, cleric, patient)
	profile.ai_record("special_heal_channel",started)

func _advance_channel_ai_impl(battle: BattalionBattle, cleric: BattalionBattle.Soldier, patient: CombatTarget) -> void:
	if patient == null or not _has_heal_link(battle, cleric.position, patient):
		clear_treatment(battle, cleric)
		return
	if cleric.heal_reconnect_until >= 0.0 and battle.clock >= cleric.heal_reconnect_until:
		clear_treatment(battle, cleric)
		return
	if not _in_heal_range(cleric.position, patient):
		if cleric.heal_reconnect_until < 0.0:
			cleric.heal_reconnect_until = battle.clock + HEAL_RECONNECT_TIME
		cleric.heal_last_tick = maxf(battle.clock, cleric.heal_at)
		return
	if cleric.heal_reconnect_until >= 0.0:
		cleric.heal_reconnect_until = -1.0
		cleric.heal_last_tick = maxf(battle.clock, cleric.heal_at)
		return
	if battle.clock <= cleric.heal_last_tick:
		return
	patient.hp = minf(patient.max_hp, patient.hp + HEAL_PER_SECOND * (battle.clock - cleric.heal_last_tick))
	cleric.heal_last_tick = battle.clock
	cleric.heal_had_effect = true
	if patient.hp >= patient.max_hp:
		var troop := patient as BattalionBattle.Soldier
		if troop != null:
			troop.support.heal_until = battle.clock + 0.45
			troop.cleric_heal_at = battle.clock
		clear_treatment(battle, cleric)

func _mobile_heal_post(battle: BattalionBattle, squad: BattalionBattle.Squad, from: Vector2, threat: Vector2) -> Vector2:
	if threat != Vector2.INF:
		return retreat(battle, squad, from, threat)
	var waypoint := battle.cover.walk_target(from, squad.fallback_point)
	return from.move_toward(waypoint, RearSafety.RETREAT_STEP)

func clear_treatment(battle: BattalionBattle, cleric: BattalionBattle.Soldier) -> void:
	var patient := cleric.heal_patient
	if patient != null and reservations.get(patient) == cleric:
		reservations.erase(patient)
	if cleric.heal_had_effect:
		cleric.heal_ready = battle.clock + HEAL_COOLDOWN
	cleric.heal_patient = null
	cleric.heal_at = -1.0
	cleric.heal_last_tick = 0.0
	cleric.heal_reconnect_until = -1.0
	cleric.heal_had_effect = false
	cleric.heal_following = false
	cleric.heal_position = Vector2.ZERO
	cleric.heal_plan_at = cleric.heal_ready

func release_patient(battle: BattalionBattle, patient: CombatTarget) -> void:
	if patient != null and reservations.has(patient):
		clear_treatment(battle, reservations[patient])

func _valid_patient(battle: BattalionBattle, patient: CombatTarget) -> bool:
	if patient == null or not patient.active or patient.hp <= 0.0 or patient.hp >= patient.max_hp:
		return false
	var troop := patient as BattalionBattle.Soldier
	return troop == null or battle.clock >= troop.blink_until

func _find_patient(battle: BattalionBattle, squad: BattalionBattle.Squad, cleric: BattalionBattle.Soldier,
		mobile: bool, escape_post: Vector2) -> void:
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		_find_patient_ai_impl(battle, squad, cleric, mobile, escape_post)
		return
	var started: int = profile.ai_stamp()
	_find_patient_ai_impl(battle, squad, cleric, mobile, escape_post)
	profile.ai_record("special_patient_search",started)

func _find_patient_ai_impl(battle: BattalionBattle, squad: BattalionBattle.Squad, cleric: BattalionBattle.Soldier,
		mobile: bool, escape_post: Vector2) -> void:
	var chosen: CombatTarget
	var position := Vector2.ZERO
	var ready_to_cast := false
	var health_band := 9
	var nearest := INF
	var targets: Array = patient_candidates(battle,squad.team) if not battle.director.enabled else [battle.director.support_for(cleric)]
	if battle.director.enabled and targets[0]==null:
		return
	for local_search in [true, false]:
		for patient in targets:
			if reservations.has(patient) or not _valid_patient(battle, patient) or (battle.clock < cleric.support_failed_until and patient.get_instance_id() == cleric.support_failed_id):
				continue
			var gap := cleric.position.distance_squared_to(patient.position)
			var troop := patient as BattalionBattle.Soldier
			if (gap <= maxf(HEAL_NEARBY_SEARCH, HEAL_RANGE) ** 2) != local_search:
				continue
			var band := floori(patient.hp / patient.max_hp * 10)
			if cleric.pursuit_assigned and troop != null and troop.pursuit_assigned:
				band -= 2
			# Once an immediate patient is selected, a worse-ranked candidate
			# cannot win even if it is immediately treatable.
			if battle.individual.use_group_movement and ready_to_cast and (band > health_band or (band == health_band and gap >= nearest)):
				continue
			var immediate := _can_start_treatment(battle, squad, cleric, patient, mobile)
			if ready_to_cast and not immediate:
				continue
			if immediate == ready_to_cast and (band > health_band or (band == health_band and gap >= nearest)):
				continue
			var post := cleric.position
			if not immediate:
				if mobile:
					if not _in_heal_range(escape_post, patient) or not _has_heal_link(battle, escape_post, patient):
						continue
					post = escape_post
				else:
					post = _heal_post(battle, squad, cleric, patient)
			if post == Vector2.ZERO:
				continue
			ready_to_cast = immediate
			health_band = band
			nearest = gap
			chosen = patient
			position = post
		if chosen != null or mobile or cleric.pursuit_assigned:
			break
	if chosen != null:
		reservations[chosen] = cleric
		cleric.heal_patient = chosen
		cleric.heal_position = position
		var travel := cleric.position.distance_to(position)
		cleric.heal_approach_until = battle.clock + maxf(HEAL_APPROACH_TIMEOUT, travel / 100.0 + 1.5)

func _patient_rear(battle: BattalionBattle, squad: BattalionBattle.Squad, patient: CombatTarget) -> Vector2:
	var troop := patient as BattalionBattle.Soldier
	if battle.individual.active and troop != null:
		var threat := troop.personal_target.get_ref() as CombatTarget if troop.personal_target != null else null
		if threat != null and threat.position != patient.position:
			return threat.position.direction_to(patient.position)
	if troop != null and troop.pursuit_assigned and battle.player_target != null:
		var rear := battle.player_target.position.direction_to(patient.position)
		if rear != Vector2.ZERO:
			return rear
	var formation := battle.squads[troop.squad_index] if troop != null else squad
	var threat := troop.danger if troop != null and troop.danger != Vector2.ZERO else formation.danger
	if threat == Vector2.ZERO:
		threat = squad.danger
	if threat != Vector2.ZERO:
		var rear := threat.direction_to(patient.position)
		if rear != Vector2.ZERO:
			return rear
	return -formation.facing

func _heal_post(battle: BattalionBattle, squad: BattalionBattle.Squad, cleric: BattalionBattle.Soldier, patient: CombatTarget) -> Vector2:
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		return _heal_post_ai_impl(battle, squad, cleric, patient)
	var started: int = profile.ai_stamp()
	var result: Vector2 = _heal_post_ai_impl(battle, squad, cleric, patient)
	profile.ai_record("special_heal_post",started)
	return result

func _heal_post_ai_impl(battle: BattalionBattle, squad: BattalionBattle.Squad, cleric: BattalionBattle.Soldier, patient: CombatTarget) -> Vector2:
	if patient == cleric:
		return Vector2.ZERO
	if battle.director.enabled:
		var axis:=patient.position.direction_to(cleric.position)
		for angle in [0.0,-0.8,0.8]:
			var post:=battle._within_field(patient.position+axis.rotated(angle)*HEAL_FOLLOW_STOP)
			if battle.cover.outside_ruins(post,post,cleric.movement_clearance).is_equal_approx(post) and _has_heal_link(battle,post,patient):
				return post
		return Vector2.ZERO
	var origin := cleric.position
	var rear := _patient_rear(battle, squad, patient)
	var starts_screened := _safe_to_treat(battle, squad, patient, origin)
	var best := Vector2.ZERO
	var best_score := INF
	for angle in [0.0, -0.60, 0.60, -1.25, 1.25, -1.8, 1.8, PI]:
		for reach in [HEAL_RANGE - 25.0, HEAL_FOLLOW_STOP, 195.0, 130.0]:
			var post := battle._within_field(patient.position + rear.rotated(angle) * reach)
			var gap := post.distance_to(patient.position)
			var score := origin.distance_to(post) + (HEAL_RANGE - gap) * 0.6 + maxf(0.0, 42.0 - (post - patient.position).dot(rear)) * 0.5
			if score >= best_score or gap > HEAL_RANGE - 20.0 :
				continue
			if not battle.cover.outside_ruins(post, post).is_equal_approx(post) or not _safe_to_treat(battle, squad, patient, post):
				continue
			if not patient is BattalionBattle.Soldier and battle.cover.firing_obstacle(post, patient.position) >= 0:
				continue
			if cleric.travel.avoids(post, battle.clock):
				continue
			var direct := battle.cover.clear_travel(origin, post, cleric.movement_clearance)
			if direct:
				if battle.rear_safety.threat(battle, squad.team, origin, post) != Vector2.INF:
					continue
				if starts_screened and not _safe_to_treat(battle, squad, patient, origin.lerp(post, 0.5)):
					continue
			else:
				# Let the shared route solver handle complex footprints rather than
				# rejecting a valid treatment point based on the first wall alone.
				score += origin.distance_to(post) * 0.35
				if score >= best_score:
					continue
			best = post
			best_score = score
	return best

func retreat(battle: BattalionBattle, squad: BattalionBattle.Squad, position: Vector2, threat: Vector2,
		patient: CombatTarget = null, avoid := Vector2.INF) -> Vector2:
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		return retreat_ai_impl(battle, squad, position, threat, patient, avoid)
	var started: int = profile.ai_stamp()
	var result: Vector2 = retreat_ai_impl(battle, squad, position, threat, patient, avoid)
	profile.ai_record("defense_cleric_retreat",started)
	return result

func retreat_ai_impl(battle: BattalionBattle, squad: BattalionBattle.Squad, position: Vector2, threat: Vector2,
		patient: CombatTarget = null, avoid := Vector2.INF) -> Vector2:
	var keeps_link := Callable()
	if patient != null:
		keeps_link = func(waypoint: Vector2) -> bool:
			return _in_heal_range(waypoint, patient) and _has_heal_link(battle, waypoint, patient)
	return battle.rear_safety.retreat(battle, squad, position, threat, keeps_link, avoid)

func _safe_to_treat(battle: BattalionBattle, squad: BattalionBattle.Squad, patient: CombatTarget, position: Vector2) -> bool:
	var troop := patient as BattalionBattle.Soldier
	var formation := battle.squads[troop.squad_index] if troop != null else squad
	if battle.individual.active:
		return battle.rear_safety.threat(battle, squad.team, position, position) == Vector2.INF
	var volley := battle._local_volley(squad.team, position, formation)
	if volley != null and not battle._is_screened(squad, position, volley.last_origin):
		return false
	if formation.danger != Vector2.ZERO and not battle._is_screened(formation, position, formation.danger) and not battle._is_screened(squad, position, formation.danger):
		return false
	return squad.danger == Vector2.ZERO or squad.danger == formation.danger or battle._is_screened(squad, position, squad.danger) or battle._is_screened(formation, position, squad.danger)

func _ready_to_heal(battle: BattalionBattle, healer: BattalionBattle.Soldier) -> bool:
	return healer.hp > 0 and battle.clock >= healer.stun_until and battle.clock >= healer.blink_until and battle.clock >= healer.heal_ready

func _in_heal_range(position: Vector2, patient: CombatTarget) -> bool:
	return position.distance_squared_to(patient.position) <= HEAL_RANGE ** 2

func _has_heal_link(battle: BattalionBattle, position: Vector2, patient: CombatTarget) -> bool:
	return patient is BattalionBattle.Soldier or battle.cover == null or battle.cover.firing_obstacle(position, patient.position) < 0

func _can_start_treatment(battle: BattalionBattle, squad: BattalionBattle.Squad,
		healer: BattalionBattle.Soldier, patient: CombatTarget, mobile: bool) -> bool:
	if not _in_heal_range(healer.position, patient) or not _has_heal_link(battle, healer.position, patient):
		return false
	if mobile:
		return true
	var offset := healer.position - patient.position
	if not battle.individual.active and patient != healer and patient is BattalionBattle.Soldier and offset.dot(_patient_rear(battle, squad, patient)) < 32.0:
		return false
	return _safe_to_treat(battle, squad, patient, healer.position)

func channel_goal(battle: BattalionBattle, squad: BattalionBattle.Squad, cleric: BattalionBattle.Soldier,
		station: Vector2, keep_station: bool) -> Vector2:
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		return channel_goal_ai_impl(battle, squad, cleric, station, keep_station)
	var started: int = profile.ai_stamp()
	var result: Vector2 = channel_goal_ai_impl(battle, squad, cleric, station, keep_station)
	profile.ai_record("special_heal_follow",started)
	return result

func channel_goal_ai_impl(battle: BattalionBattle, squad: BattalionBattle.Squad, cleric: BattalionBattle.Soldier,
		station: Vector2, keep_station: bool) -> Vector2:
	var patient := cleric.heal_patient
	var origin := cleric.position
	if patient == null or patient == cleric:
		cleric.heal_following = false
		return station if keep_station else origin
	var projected := patient.position
	var troop := patient as BattalionBattle.Soldier
	if troop != null:
		projected += troop.velocity.limit_length(320.0) * HEAL_FOLLOW_LOOKAHEAD
	var current_distance := origin.distance_to(patient.position)
	var projected_distance := origin.distance_to(projected)
	var threshold := HEAL_FOLLOW_STOP if cleric.heal_following else HEAL_FOLLOW_START
	cleric.heal_following = maxf(current_distance, projected_distance) > threshold
	if not cleric.heal_following:
		if keep_station and station.distance_squared_to(projected) <= HEAL_FOLLOW_START ** 2 and _has_heal_link(battle, station, patient):
			return station
		return origin

	var rear := _patient_rear(battle, squad, patient)
	var best := origin
	var best_score := INF
	for angle in [0.0, -0.60, 0.60, -1.20, 1.20]:
		var desired := projected + rear.rotated(angle) * (HEAL_FOLLOW_STOP - 12.0)
		var point := battle._within_field(station + (desired - station).limit_length(HEAL_FOLLOW_LEASH))
		if cleric.travel.avoids(point, battle.clock) or not battle.cover.outside_ruins(point, point, cleric.movement_clearance + 3.0).is_equal_approx(point):
			continue
		if point.distance_squared_to(projected) >= projected_distance ** 2:
			continue
		if not _has_heal_link(battle, point, patient) or not _safe_to_treat(battle, squad, patient, point):
			continue
		var direct := battle.cover.clear_travel(origin, point, cleric.movement_clearance)
		if direct and battle.rear_safety.threat(battle, squad.team, origin, point) != Vector2.INF:
			continue
		var score := origin.distance_to(point) * (1.0 if direct else 1.35) + point.distance_to(projected) * 0.55
		if score < best_score:
			best = point
			best_score = score
	return best

func shelter(battle: BattalionBattle, squad: BattalionBattle.Squad) -> Vector2:
	var best := Vector2.ZERO
	var distance := 175.0 ** 2
	for slot in battle.cover.ruins.size() * 2:
		var center := battle.cover.cover_point(slot, squad.danger, false)
		var gap := squad.center.distance_squared_to(center)
		if gap >= distance:
			continue
		var safe := true
		for member in squad.soldiers:
			if member.hp > 0 and not battle.cover.screened_by_ruin(slot, squad.danger, center + battle._slot_offset(squad, member)):
				safe = false
				break
		if safe:
			best = center
			distance = gap
	return best
