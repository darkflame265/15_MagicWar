class_name GravePriest
extends RefCounted

const CAST_RANGE := ClericAi.HEAL_RANGE
const WINDUP := 0.60
const COOLDOWN := 6.0
const PLAN_INTERVAL := 0.24
const APPROACH_TIMEOUT := 5.0
const APPROACH_SPEED := ClericAi.HEAL_FOLLOW_SPEED
const APPROACH_ANGLES := [0.0, -0.32, 0.32, -0.65, 0.65, -1.25, 1.25, -1.8, 1.8]

var _graves: Array[BattalionBattle.Soldier] = []
var _refresh_at := -INF
var _reservations: Dictionary[BattalionBattle.Soldier, BattalionBattle.Soldier] = {}

func advance_member(battle: BattalionBattle, priest: BattalionBattle.Soldier, station: Vector2, threatened: bool) -> Vector2:
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		return advance_member_ai_impl(battle, priest, station, threatened)
	var started: int = profile.ai_stamp()
	var result: Vector2 = advance_member_ai_impl(battle, priest, station, threatened)
	profile.ai_record("special_resurrect_total",started)
	return result

func advance_member_ai_impl(battle: BattalionBattle, priest: BattalionBattle.Soldier, station: Vector2, threatened: bool) -> Vector2:
	var grave := priest.grave_target
	if threatened or not priest.active or priest.hp <= 0.0 or battle.clock < maxf(priest.grave_ready, maxf(priest.stun_until, priest.blink_until)):
		cancel(priest)
		return station
	if grave != null and (not battle.has_grave(grave) or (priest.grave_cast_at == INF and battle.clock >= priest.grave_approach_until)):
		if battle.has_grave(grave):
			priest.support_failed_id = grave.get_instance_id()
			priest.support_failed_until = battle.clock + 2.0
		cancel(priest)
		grave = null
	if grave == null:
		if battle.clock < priest.grave_plan_at:
			return station
		priest.grave_plan_at = battle.clock + PLAN_INTERVAL
		_reserve_grave(battle, priest)
		grave = priest.grave_target
		if grave == null:
			return station
	if not _in_cast_range(priest.position, grave.position):
		priest.grave_cast_at = INF
		if battle.clock >= priest.grave_plan_at:
			priest.grave_plan_at = battle.clock + PLAN_INTERVAL
			priest.grave_post = _safe_post(battle, priest, grave.position)
		if not priest.grave_post.is_finite():
			cancel(priest)
			return station
		if battle.cover.clear_travel(priest.position, priest.grave_post, priest.movement_clearance) and battle.rear_safety.threat(battle, priest.team, priest.position, priest.grave_post) != Vector2.INF:
			cancel(priest)
			return station
		return priest.grave_post
	if priest.grave_cast_at == INF:
		priest.grave_cast_at = battle.clock + WINDUP
	elif battle.clock >= priest.grave_cast_at:
		var occupied := battle.blink_obstacles()
		for body in [battle.player_target, battle.boss_target, battle.spells.golem_target if battle.spells != null else null]:
			if body != null and body.active and body.hp > 0.0:
				occupied.append(Vector3(body.position.x, body.position.y, body.hit_radius))
		var landing := BattleSpells.nearby_landing(grave.position, occupied, battle.field, battle.cover, grave.hit_radius)
		if landing.is_finite() and battle.resurrect(grave, landing):
			priest.grave_ready = battle.clock + COOLDOWN
		cancel(priest)
	return priest.position

func cancel(priest: BattalionBattle.Soldier) -> void:
	var grave := priest.grave_target
	if grave != null and _reservations.get(grave) == priest:
		_reservations.erase(grave)
	priest.grave_target = null
	priest.grave_cast_at = INF

func release_grave(grave: BattalionBattle.Soldier) -> void:
	var priest := _reservations.get(grave) as BattalionBattle.Soldier
	if priest != null:
		cancel(priest)

func clear() -> void:
	for priest in _reservations.values():
		cancel(priest)
	_graves.clear()
	_refresh_at = -INF

func _reserve_grave(battle: BattalionBattle, priest: BattalionBattle.Soldier) -> void:
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		_reserve_grave_ai_impl(battle, priest)
		return
	var started: int = profile.ai_stamp()
	_reserve_grave_ai_impl(battle, priest)
	profile.ai_record("special_grave_search",started)

func _reserve_grave_ai_impl(battle: BattalionBattle, priest: BattalionBattle.Soldier) -> void:
	if battle.director.enabled:
		var grave:=battle.director.support_for(priest) as BattalionBattle.Soldier
		if grave==null or not battle.has_grave(grave) or _reservations.has(grave):
			return
		var post:=_safe_post(battle,priest,grave.position)
		if not post.is_finite():
			return
		_reservations[grave]=priest
		priest.grave_target=grave
		priest.grave_post=post
		priest.grave_approach_until=battle.clock+maxf(APPROACH_TIMEOUT,priest.position.distance_to(post)/100.0+2.0)
		return
	if battle.clock >= _refresh_at:
		_refresh_at = battle.clock + PLAN_INTERVAL
		_graves.clear()
		for squad in battle.squads:
			if squad.team == 0:
				for soldier in squad.soldiers:
					if battle.has_grave(soldier):
						_graves.append(soldier)
	var closest: BattalionBattle.Soldier
	var cast_post := Vector2.INF
	var distance_limit := INF
	for grave in _graves:
		var gap := priest.position.distance_squared_to(grave.position)
		if gap >= distance_limit or not battle.has_grave(grave) or (battle.clock < priest.support_failed_until and grave.get_instance_id() == priest.support_failed_id):
			continue
		var other := _reservations.get(grave) as BattalionBattle.Soldier
		if other != null:
			if other.hp > 0.0 and other.active and battle.clock >= maxf(other.stun_until, other.blink_until):
				continue
			cancel(other)
		var post := _safe_post(battle, priest, grave.position)
		if not post.is_finite():
			continue
		closest = grave
		cast_post = post
		distance_limit = gap
	if closest != null:
		_reservations[closest] = priest
		priest.grave_target = closest
		priest.grave_post = cast_post
		priest.grave_approach_until = battle.clock + maxf(APPROACH_TIMEOUT, priest.position.distance_to(cast_post) / 100.0 + 2.0)

func _safe_post(battle: BattalionBattle, priest: BattalionBattle.Soldier, grave: Vector2) -> Vector2:
	var profile = battle.performance
	if profile == null or not profile.deep_ai:
		return _safe_post_ai_impl(battle, priest, grave)
	var started: int = profile.ai_stamp()
	var result: Vector2 = _safe_post_ai_impl(battle, priest, grave)
	profile.ai_record("special_grave_post",started)
	return result

func _safe_post_ai_impl(battle: BattalionBattle, priest: BattalionBattle.Soldier, grave: Vector2) -> Vector2:
	if _in_cast_range(priest.position, grave):
		return priest.position
	if battle.director.enabled:
		var axis:=grave.direction_to(priest.position)
		for angle in [0.0,-0.8,0.8]:
			var point:=battle._within_field(grave+axis.rotated(angle)*ClericAi.HEAL_FOLLOW_STOP)
			if battle.cover.outside_ruins(point,point,priest.movement_clearance).is_equal_approx(point):
				return point
		return Vector2.INF
	var rear := grave.direction_to(priest.position)
	var best := Vector2.INF
	var best_score := INF
	for angle: float in APPROACH_ANGLES:
		for reach: float in [CAST_RANGE - 25.0, ClericAi.HEAL_FOLLOW_STOP, 195.0]:
			var post := battle._within_field(grave + rear.rotated(angle) * reach)
			if not _in_cast_range(post, grave) or priest.travel.avoids(post, battle.clock):
				continue
			var base_cost := priest.position.distance_to(post)
			# The final cost is either base_cost or base_cost * 1.35.
			# Reject only candidates which cannot win, preserving strict ties.
			if battle.cover.campaign_fast_geometry and base_cost >= best_score:
				continue
			if not battle.cover.outside_ruins(post, post, priest.movement_clearance).is_equal_approx(post):
				continue
			if battle.rear_safety.threat(battle, priest.team, post, post) != Vector2.INF:
				continue
			var direct := battle.cover.clear_travel(priest.position, post, priest.movement_clearance)
			var cost := base_cost * (1.0 if direct else 1.35)
			if battle.cover.campaign_fast_geometry and cost >= best_score:
				continue
			if direct and battle.rear_safety.threat(battle, priest.team, priest.position, post) != Vector2.INF:
				continue
			if cost < best_score:
				best = post
				best_score = cost
	return best

# Like healing a soldier, resurrection does not require a projectile firing line.
static func _in_cast_range(source: Vector2, grave: Vector2) -> bool:
	return source.distance_squared_to(grave) <= CAST_RANGE ** 2
