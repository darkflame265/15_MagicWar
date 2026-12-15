class_name FieldBoss
extends CombatTarget

const MAX_HP := 960.0
const HIT_RADIUS := 25.0
const ATTACK_INTERVAL := 0.86
const WARNING_TIME := 5.0
const CHARGE_WIDTH := 52.0
const CHARGE_LENGTH := 630.0
const CHARGE_SPEED := 1150.0
const CHARGE_DAMAGE := 13.0
const PROJECTILE_DAMAGE := 2.0
const FLANK_PROJECTILE_DAMAGE := 3.0

enum Pattern { SPEAR, CHARGE, FLANK }

var previous: Vector2
var arrives_at: float
var pattern := Pattern.SPEAR
var aiming := false
var aim := Vector2.ZERO
var recovering := false
var dashing := false
var dash_path_active := false
var locked_target := Vector2.ZERO
var charge_start := Vector2.ZERO
var charge_end := Vector2.ZERO
var wing_origins := PackedVector2Array()
var projectile_warnings: Array[VolleyWarning] = []
var _fire_at := 0.0
var stun_until := 0.0
var _attack_index := 0
var _defend_at := 0.0
var _recover_until := 0.0
var _hit_ids := {}
var _entry: Vector2
var _travel := FormationCover.Travel.new()

func _init(spawn_point: Vector2, arrival_time: float) -> void:
	team = 1
	hit_radius = HIT_RADIUS
	max_hp = MAX_HP
	hp = MAX_HP
	active = false
	position = spawn_point
	previous = spawn_point
	arrives_at = arrival_time
	_entry = Vector2(minf(spawn_point.x, 1760.0), clampf(spawn_point.y, 570.0, 1430.0))

func uses_army_front_targets() -> bool:
	return true

func advance(delta: float, player: Vector2, front: Vector2, fire_line: Vector2, barriers: BarrierSystem, bullets: BulletField,
		bodies: PackedVector2Array, rallied := false, taunted := false, cover: FormationCover = null, field := Rect2()) -> void:
	previous = position
	dash_path_active = false
	var clock := barriers.clock
	if not active:
		if clock < arrives_at:
			return
		active = true
		_fire_at = clock + 2.1
	if dashing:
		dash_path_active = true
		position = position.move_toward(charge_end, CHARGE_SPEED * movement_factor(clock) * delta)
		if position == charge_end:
			dashing = false
			_recover(clock, 1.65)
		return
	if recovering:
		if clock < _recover_until:
			return
		recovering = false
	if clock >= _defend_at:
		_defend_at = clock + 0.24
		_defend(barriers, bullets, bodies)
	if clock < stun_until:
		return
	if aiming:
		if clock >= _fire_at:
			aiming = false
			_attack_index += 1
			if pattern == Pattern.CHARGE:
				dashing = true
				_hit_ids.clear()
			else:
				_release(bullets)
				_recover(clock, 0.85 if pattern == Pattern.SPEAR else 1.15)
		return
	if clock + 1.05 >= _fire_at:
		_lock_attack(player, front, fire_line, rallied, taunted)
		return
	var destination := _entry if position.distance_to(_entry) > 32.0 and _attack_index == 0 else front
	var offset := destination - position
	if _attack_index == 0 or offset.length() > 510.0:
		var waypoint := destination if cover == null else cover.routed_step(_travel, position, destination, clock, hit_radius, field.grow(-hit_radius))
		var next := position.move_toward(waypoint, 160.0 * movement_factor(clock) * delta)
		position = next if cover == null else cover.constrain_step(position, next, hit_radius)

func hit_lightning(clock: float, duration := BattleSpells.LIGHTNING_STUN) -> void:
	if not active or hp <= 0.0:
		return
	if dashing:
		dashing = false
		dash_path_active = false
	if aiming:
		for warning in projectile_warnings:
			warning.cancelled = true
		projectile_warnings.clear()
	aiming = false
	stun_until = maxf(stun_until, clock + duration)
	_fire_at = maxf(_fire_at, stun_until + 1.1)

func _lock_attack(player: Vector2, front: Vector2, fire_line: Vector2, rallied: bool, taunted: bool = false) -> void:
	var sequence := [Pattern.SPEAR, Pattern.CHARGE, Pattern.FLANK]
	if hp <= max_hp * 0.5:
		sequence = [Pattern.FLANK, Pattern.CHARGE, Pattern.FLANK]
	pattern = sequence[_attack_index % sequence.size()]
	aiming = true
	locked_target = fire_line if pattern == Pattern.FLANK or (_attack_index > 0 and position.distance_to(player) > 650.0) else front
	if pattern == Pattern.CHARGE and not taunted and not rallied and _attack_index % 3 == 1 and position.distance_to(player) < CHARGE_LENGTH:
		locked_target = player
	aim = position.direction_to(locked_target)
	if aim == Vector2.ZERO:
		aim = Vector2.LEFT
	charge_start = position
	charge_end = _clamp_field(position + aim * CHARGE_LENGTH)
	wing_origins = PackedVector2Array([
		_clamp_field(locked_target - aim * 100.0 + aim.orthogonal() * 320.0),
		_clamp_field(locked_target - aim * 100.0 - aim.orthogonal() * 320.0),
	])
	projectile_warnings = _build_projectile_warnings()

func _clamp_field(point: Vector2) -> Vector2:
	return point.clamp(Vector2(48, 48), Vector2(3152, 1952))

func _recover(clock: float, duration: float) -> void:
	recovering = true
	_recover_until = clock + duration
	_fire_at = _recover_until + ATTACK_INTERVAL

func _defend(barriers: BarrierSystem, bullets: BulletField, bodies: PackedVector2Array) -> void:
	var threat := bullets.incoming_direction(position, 1)
	if threat.length() < 1.5:
		return
	var direction := threat.normalized()
	var center := position + direction * 78.0
	var across := direction.orthogonal() * (62.0 if threat.length() >= 4.0 else 30.0)
	barriers.place(1, position, center - across, center + across, bodies)

func _build_projectile_warnings() -> Array[VolleyWarning]:
	var warnings: Array[VolleyWarning] = []
	match pattern:
		Pattern.SPEAR:
			var warning := VolleyWarning.new(1, position, _fire_at, 2.9)
			for i in 21:
				var direction := aim.rotated(float(i % 7 - 3) * 0.038)
				warning.add_ray(position + direction * 24.0, direction * (650.0 + floorf(i / 7.0) * 115.0), PROJECTILE_DAMAGE)
			warnings.append(warning)
		Pattern.FLANK:
			for origin in wing_origins:
				var warning := VolleyWarning.new(1, origin, _fire_at, 2.25)
				var heading := origin.direction_to(locked_target)
				for i in 17:
					var direction := heading.rotated(lerpf(-0.34, 0.34, float(i) / 16.0))
					warning.add_ray(origin, direction * 580.0, FLANK_PROJECTILE_DAMAGE)
				warnings.append(warning)
	return warnings

func _release(bullets: BulletField) -> void:
	if projectile_warnings.is_empty():
		projectile_warnings = _build_projectile_warnings()
	for warning in projectile_warnings:
		for index in warning.rays.size():
			var ray := warning.rays[index]
			bullets.spawn(Vector2(ray.x, ray.y), Vector2(ray.z, ray.w), warning.team, warning.damage[index], warning.lifetime, CounterEncounter.CHARGE_KIND)
		warning.released = true
	projectile_warnings.clear()

func charge_threatens(point: Vector2) -> bool:
	if not active or pattern != Pattern.CHARGE or not (aiming or dashing):
		return false
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point, charge_start, charge_end)) < CHARGE_WIDTH + 30.0

func charge_escape(point: Vector2) -> Vector2:
	var across := aim.orthogonal()
	var side := signf((point - charge_start).dot(across))
	return across * (side if side != 0.0 else 1.0)

func charge_hits(point: Vector2, target_id: int) -> bool:
	if not dash_path_active or _hit_ids.has(target_id):
		return false
	var contact := Geometry2D.get_closest_point_to_segment(point, previous, position)
	if point.distance_squared_to(contact) > CHARGE_WIDTH * CHARGE_WIDTH:
		return false
	_hit_ids[target_id] = true
	return true
