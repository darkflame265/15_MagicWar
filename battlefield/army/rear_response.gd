class_name RearResponse
extends RefCounted

const RESPONSE_RANGE := 440.0
const CLOSE_RANGE := 300.0
const RESPONSE_DWELL := 0.30
const RESPONSE_SCAN_INTERVAL := 0.10
const ALERT_CELL := 96.0
const ALERT_RADIUS := 240.0
const ALERT_TIME := 1.1
const MAX_STAGGER := 0.25

class Response:
	var mage: bool
	var warning: VolleyWarning
	var plan := SoldierFire.AimPlan.new()
	var shooters: Array[BattalionBattle.Soldier] = []

var _pending: Dictionary[BattalionBattle.Soldier, Response] = {}
var _seen_since: Dictionary[BattalionBattle.Soldier, float] = {}
var _alerts: Dictionary[Vector2i, Vector3] = {}
var _response_scan_at := 0.0

func note_attack(clock: float, point: Vector2) -> void:
	var cell := Vector2i(floori(point.x / ALERT_CELL), floori(point.y / ALERT_CELL))
	_alerts[cell] = Vector3(point.x, point.y, clock + ALERT_TIME)

func is_active() -> bool:
	return not _pending.is_empty() or not _seen_since.is_empty()

func plan(battle: BattalionBattle, player: Vector2, boss: FieldBoss = null) -> void:
	if battle.clock < _response_scan_at:
		return
	_response_scan_at = battle.clock + RESPONSE_SCAN_INTERVAL
	for cell in _alerts.keys():
		if _alerts[cell].z <= battle.clock:
			_alerts.erase(cell)
	var seen_now: Dictionary[BattalionBattle.Soldier, float] = {}
	for squad in battle.squads:
		if squad.team != 1 or squad.count == 0 or (squad.role != BattalionBattle.Role.RANGED and squad.role != BattalionBattle.Role.MAGE):
			continue
		if battle._response_taunted(squad):
			continue
		var front := battle.squads[squad.escort].facing if squad.escort >= 0 and battle.squads[squad.escort].count > 0 else squad.facing
		var mage := squad.role == BattalionBattle.Role.MAGE
		var windup := 0.60 if mage else 0.42
		var switched := false
		for unit in squad.soldiers:
			if unit.pursuit_assigned:
				continue
			var distance := unit.position.distance_squared_to(player)
			var holds_flank := battle.range_defense.watches(unit, player)
			if (distance > RESPONSE_RANGE ** 2 and not holds_flank) or not battle._ready_to_fire(unit):
				continue
			var close := distance <= CLOSE_RANGE ** 2
			var alerted := holds_flank or _is_alerted(unit.position)
			# At longer range leave the frontal exchange to the existing squad order.
			if not close and not alerted and front.dot(unit.position.direction_to(player)) > 0.28:
				continue
			if battle.cover != null and battle.cover.firing_obstacle(unit.position, player) >= 0:
				continue
			var seen_at: float = _seen_since.get(unit, battle.clock)
			seen_now[unit] = seen_at
			if _pending.has(unit) or unit.shot_ready_at > battle.clock + windup or battle.clock <= unit.aim_lock_until:
				continue
			if not close and not alerted and battle.clock - seen_at < RESPONSE_DWELL:
				continue
			if boss != null and boss.active and boss.charge_threatens(player):
				continue
			_begin(battle, unit, player, mage, windup)
			switched = true
		if switched and squad.volley_warning != null and not squad.volley_warning.released and not squad.volley_warning.cancelled:
			battle._warn_volley(squad, squad.aiming_at)
	for unit in _pending.keys():
		if not seen_now.has(unit) and not _pending[unit].plan.committed:
			_end(unit)
	_seen_since = seen_now

func _is_alerted(point: Vector2) -> bool:
	for alert in _alerts.values():
		if point.distance_squared_to(Vector2(alert.x, alert.y)) <= ALERT_RADIUS ** 2:
			return true
	return false

func _begin(battle: BattalionBattle, unit: BattalionBattle.Soldier, player: Vector2, mage: bool, windup: float) -> void:
	var phase := (unit.formation_index * 7 + unit.squad_index * 3) % 17
	var launch := battle.clock + windup + phase * MAX_STAGGER / 16.0
	var warning := VolleyWarning.new(unit.team, unit.position, launch, SoldierFire.lifetime(mage))
	var response := Response.new()
	response.mage = mage
	response.warning = warning
	response.shooters.append(unit)
	unit.responding = true
	unit.response_fire_at = launch
	SoldierFire.update_plan(battle, response.plan, warning, response.shooters, player, mage, true)
	_pending[unit] = response
	battle.wards.watch(warning)

func release(battle: BattalionBattle, player: Vector2, bullets: BulletField) -> void:
	for unit in _pending.keys():
		var response := _pending[unit]
		if not battle._ready_to_fire(unit):
			_end(unit)
			continue
		var warning := response.warning
		SoldierFire.update_plan(battle, response.plan, warning, response.shooters, player, response.mage, true)
		if battle.clock >= warning.launch_at:
			SoldierFire.launch_plan(battle, response.plan, warning, response.mage, bullets)
			_end(unit)

func release_unit(unit: BattalionBattle.Soldier) -> void:
	if _pending.has(unit):
		_end(unit)
	_seen_since.erase(unit)

func _end(unit: BattalionBattle.Soldier) -> void:
	var response := _pending[unit]
	response.plan.cancel()
	if not response.warning.released:
		response.warning.cancelled = true
	unit.responding = false
	_pending.erase(unit)

func cancel() -> void:
	for unit in _pending.keys():
		_end(unit)
	_seen_since.clear()
	_alerts.clear()
	_response_scan_at = 0.0
