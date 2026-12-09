class_name SoldierFire
extends RefCounted

const LOCK_TIME := 0.20
const REFRESH_TIME := 0.08
const PURSUIT_ARROW_REACH := 1780.0
const PURSUIT_MAGE_REACH := 1940.0

class Shot:
	var unit: BattalionBattle.Soldier
	var aim: Vector2
	var ray: Vector4

class AimPlan:
	var committed := false
	var update_at := -INF
	var shots: Array[Shot] = []

	func cancel() -> void:
		for shot in shots:
			shot.unit.aim_lock_until = -INF
			shot.unit.lead_aim = Vector2.INF
			shot.unit.lead_origin = Vector2.INF
		shots.clear()
		committed = false
		update_at = -INF

static func speed(mage: bool, pursuit := false) -> float:
	if pursuit:
		return 700.0 if mage else 780.0
	return 565.0 if mage else 710.0

static func lifetime(mage: bool, pursuit := false) -> float:
	if pursuit:
		return (reach(mage, true) - _muzzle_offset(mage)) / speed(mage, true)
	return 1.6 if mage else 1.15

static func reach(mage: bool, pursuit := false) -> float:
	if pursuit:
		return PURSUIT_MAGE_REACH if mage else PURSUIT_ARROW_REACH
	return BattalionBattle.RANGED_ATTACK_REACH

static func _muzzle_offset(mage: bool) -> float:
	return 29.0 if mage else 20.0

static func interval(mage: bool) -> float:
	return 2.4 if mage else 1.35

static func power(unit: BattalionBattle.Soldier, mage: bool, clock: float) -> float:
	var role := ArmyFormation.MAGE if mage else ArmyFormation.ARCHER
	var power := BattalionBattle.unit_base_power(base_power(mage) + unit.army_rank * float(ArmyFormation.UPGRADE_STEP[role]),unit.team,unit.undead)
	return (power + unit.support.attack_bonus(clock))*unit.item_attack_multiplier

static func base_power(mage: bool) -> float:
	return 2.0 if mage else 1.0

static func prepare(unit: BattalionBattle.Soldier, aim: Vector2, mage: bool, cover: FormationCover) -> Shot:
	if aim == Vector2.INF or unit.position.is_equal_approx(aim) or (cover != null and cover.firing_obstacle(unit.position, aim) >= 0):
		return null
	if unit.pursuit_assigned and unit.position.distance_squared_to(aim) > reach(mage, true) ** 2:
		return null
	var shot := Shot.new()
	shot.unit = unit
	shot.aim = aim
	shot.ray = _shot_ray(unit.position, aim, mage, unit.pursuit_assigned)
	return shot

static func _shot_ray(origin: Vector2, aim: Vector2, mage: bool, pursuit: bool) -> Vector4:
	var direction := origin.direction_to(aim)
	var muzzle := origin + direction * minf(_muzzle_offset(mage), origin.distance_to(aim) * 0.5)
	var velocity := direction * speed(mage, pursuit)
	return Vector4(muzzle.x, muzzle.y, velocity.x, velocity.y)

static func predict(unit: BattalionBattle.Soldier, player: Vector2, velocity: Vector2, delay: float, mage: bool, cover: FormationCover, field := BattalionBattle.FIELD) -> Shot:
	var playable := field.grow(-CombatTarget.DEFAULT_HIT_RADIUS)
	var pursuit := unit.pursuit_assigned
	var aim := AimPrediction.intercept(unit.position, player, velocity, speed(mage, pursuit), delay, lifetime(mage, pursuit), _muzzle_offset(mage), playable)
	if aim == Vector2.INF:
		return null
	if unit.position.distance_squared_to(aim) > reach(mage, pursuit) ** 2:
		return null
	return prepare(unit, aim, mage, cover)

static func warn(warning: VolleyWarning, shot: Shot, mage: bool, clock: float) -> void:
	warning.add_ray(Vector2(shot.ray.x, shot.ray.y), Vector2(shot.ray.z, shot.ray.w), power(shot.unit, mage, clock))

static func launch(shot: Shot, mage: bool, clock: float, bullets: BulletField, warning: VolleyWarning) -> void:
	var unit := shot.unit
	var muzzle := Vector2(shot.ray.x, shot.ray.y)
	var velocity := Vector2(shot.ray.z, shot.ray.w)
	unit.firing_blocked = false
	unit.firing_point = Vector2.ZERO
	unit.shot_flash_until = clock + 0.12
	if unit.team == 1:
		unit.shot_ready_at = clock + interval(mage)
	unit.attack_direction = velocity.normalized()
	if warning != null:
		warn(warning, shot, mage, clock)
	var contribution := 0
	if unit.team == 0 and unit.undead:
		contribution = 1 << (ArmyFormation.MAGE if mage else ArmyFormation.ARCHER)
	bullets.spawn(muzzle, velocity, unit.team, power(unit, mage, clock), lifetime(mage, unit.pursuit_assigned), CounterEncounter.CHARGE_KIND if mage else CounterEncounter.ARROW_KIND, false, Vector3.ZERO, contribution)

static func cancel_mobile(unit: BattalionBattle.Soldier) -> void:
	if unit.mobile_warning != null:
		unit.mobile_warning.cancelled = true
		unit.mobile_warning = null
		unit.lead_origin = Vector2.INF
		unit.lead_aim = Vector2.INF

static func advance_mobile(battle: BattalionBattle, unit: BattalionBattle.Soldier, shot: Shot,
		mage: bool, windup: float, bullets: BulletField) -> void:
	if shot == null or battle.clock < unit.shot_ready_at:
		cancel_mobile(unit)
		return
	var warning := unit.mobile_warning
	if warning == null:
		warning = VolleyWarning.new(unit.team, unit.position, battle.clock + windup, lifetime(mage, unit.pursuit_assigned))
		unit.mobile_warning = warning
		unit.response_fire_at = warning.launch_at
		battle.wards.watch(warning)
	warning.source = unit.position
	warning.clear_rays()
	unit.lead_origin = Vector2(shot.ray.x, shot.ray.y)
	unit.lead_aim = shot.aim
	unit.attack_direction = unit.position.direction_to(shot.aim)
	if battle.clock < warning.launch_at:
		warn(warning, shot, mage, battle.clock)
		return
	warning.released = true
	warning.launch_at = battle.clock
	launch(shot, mage, battle.clock, bullets, warning)
	unit.shot_ready_at = battle.clock + interval(mage)/battle.item_attack_speed(unit)
	unit.mobile_warning = null
	unit.lead_origin = Vector2.INF
	unit.lead_aim = Vector2.INF

static func update_plan(battle: BattalionBattle, plan: AimPlan, warning: VolleyWarning, candidates: Array[BattalionBattle.Soldier], player: Vector2, mage: bool, response: bool, lock_time := LOCK_TIME) -> void:
	if plan.committed:
		return
	var delay := maxf(0.0, warning.launch_at - battle.clock)
	var committing := delay <= lock_time
	if not committing and battle.clock < plan.update_at:
		return
	plan.cancel()
	plan.update_at = battle.clock + REFRESH_TIME
	plan.committed = committing
	warning.clear_rays()
	for unit in candidates:
		if unit.pursuit_assigned and not response:
			continue
		if not battle._ready_to_fire(unit) or unit.responding != response or unit.shot_ready_at > warning.launch_at + 0.0001:
			continue
		var shot := predict(unit, player, battle._player_velocity, delay, mage, battle.cover)
		if shot == null:
			continue
		plan.shots.append(shot)
		unit.firing_blocked = false
		unit.attack_direction = Vector2(shot.ray.z, shot.ray.w).normalized()
		unit.lead_aim = shot.aim
		unit.lead_origin = Vector2(shot.ray.x, shot.ray.y)
		if not response:
			unit.response_fire_at = warning.launch_at
		if committing:
			unit.aim_lock_until = warning.launch_at
		warn(warning, shot, mage, battle.clock)

static func refresh_moving_warning(battle: BattalionBattle, plan: AimPlan, warning: VolleyWarning, mage: bool) -> void:
	warning.clear_rays()
	for shot in plan.shots:
		var unit := shot.unit
		warning.source = unit.position
		if unit.position.is_equal_approx(shot.aim) or battle.cover.firing_obstacle(unit.position, shot.aim) >= 0:
			continue
		if unit.position.distance_squared_to(shot.aim) > reach(mage, unit.pursuit_assigned) ** 2:
			continue
		shot.ray = _shot_ray(unit.position, shot.aim, mage, unit.pursuit_assigned)
		unit.lead_origin = Vector2(shot.ray.x, shot.ray.y)
		unit.attack_direction = unit.position.direction_to(shot.aim)
		warn(warning, shot, mage, battle.clock)

static func launch_plan(battle: BattalionBattle, plan: AimPlan, warning: VolleyWarning, mage: bool, bullets: BulletField, moving := false) -> void:
	warning.clear_rays()
	warning.launch_at = battle.clock
	warning.released = true
	for shot in plan.shots:
		if battle._ready_to_fire(shot.unit) and shot.unit.shot_ready_at <= battle.clock + 0.0001:
			var ready := prepare(shot.unit, shot.aim, mage, battle.cover) if moving else shot
			if ready != null:
				if moving:
					warning.source = ready.unit.position
				launch(ready, mage, battle.clock, bullets, warning)
