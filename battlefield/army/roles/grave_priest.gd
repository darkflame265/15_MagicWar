class_name GravePriest
extends RefCounted

const CAST_RANGE := 300.0
const WINDUP := 0.60
const COOLDOWN := 6.0
const PLAN_INTERVAL := 0.24
const APPROACH_TIMEOUT := 2.4
const APPROACH_LIMIT := 140.0

var _graves: Array[BattalionBattle.Soldier] = []
var _refresh_at := -INF
var _reservations: Dictionary[BattalionBattle.Soldier, BattalionBattle.Soldier] = {}

func advance_member(battle: BattalionBattle, priest: BattalionBattle.Soldier, station: Vector2, threatened: bool) -> Vector2:
	var grave := priest.grave_target
	if threatened or not priest.active or priest.hp <= 0.0 or battle.clock < maxf(priest.grave_ready, maxf(priest.stun_until, priest.blink_until)):
		cancel(priest)
		return station
	if grave != null and (not battle.has_grave(grave) or (priest.grave_cast_at == INF and battle.clock >= priest.grave_approach_until)):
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
	if not _has_cast_line(battle, priest.position, grave.position):
		if priest.grave_cast_at != INF or battle.rear_safety.threat(battle, priest.team, priest.position, priest.grave_post) != Vector2.INF:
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
	var distance_limit := (CAST_RANGE + APPROACH_LIMIT) ** 2
	for grave in _graves:
		var gap := priest.position.distance_squared_to(grave.position)
		if gap >= distance_limit or not battle.has_grave(grave):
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
		priest.grave_approach_until = battle.clock + APPROACH_TIMEOUT

func _safe_post(battle: BattalionBattle, priest: BattalionBattle.Soldier, grave: Vector2) -> Vector2:
	if _has_cast_line(battle, priest.position, grave):
		return priest.position
	var rear := grave.direction_to(priest.position)
	for angle in [0.0, -0.32, 0.32]:
		var post := battle._within_field(grave + rear.rotated(angle) * (CAST_RANGE - 18.0))
		if priest.position.distance_squared_to(post) <= APPROACH_LIMIT ** 2 and _has_cast_line(battle, post, grave) \
			and battle.cover.clear_travel(priest.position, post, priest.movement_clearance) \
			and battle.rear_safety.threat(battle, priest.team, priest.position, post) == Vector2.INF:
			return post
	return Vector2.INF

static func _has_cast_line(battle: BattalionBattle, source: Vector2, grave: Vector2) -> bool:
	return source.distance_squared_to(grave) <= CAST_RANGE ** 2 and battle.cover.firing_obstacle(source, grave) < 0
