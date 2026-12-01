class_name CounterEncounter
extends RefCounted

const ARTILLERY := Vector2(770, 660)
const ARTILLERY_HP := 21.0
const WALL_HALF_LENGTH := 55.0
const CHARGE_WINDOW := 2.4
const CHARGE_KIND := 1
const COUNTER_KIND := 2
const ARROW_KIND := 3
const WAVE_NAMES := ["ROYAL FIRING LINE", "FLANKING FIRING LINE", "THE ROYAL HERO"]

class Enemy:
	var position: Vector2
	var origin: Vector2
	var velocity := Vector2.ZERO
	var desired := Vector2.ZERO
	var think_at := 0.0
	var hp: float
	var max_hp: float
	var shield: bool
	var hit_at := -10.0
	var hit_direction := Vector2.ZERO
	var heavy_hit := false

	func _init(point: Vector2, health: float, guarded: bool = false) -> void:
		position = point
		origin = point
		hp = health
		max_hp = health
		shield = guarded

var enemies: Array[Enemy] = []
var positions := PackedVector2Array()
var units := PackedVector4Array()
var artillery_health := ARTILLERY_HP
var artillery_support := SupportStatus.new()
var artillery_hit_at := -10.0
var phase := 0
var won := false
var attack_from := Vector2.ZERO
var attack_target := Vector2.ZERO
var aiming := false
var charge_position := Vector2.ZERO
var charge_until := 0.0
var guard_count := 0
var finish_at := 0.0
var _shot_at := 0.0
var _shooter: Enemy
var _next_phase_at := INF
var _barrage := 0
var _charged_barrage := 0
var _aimed_at_artillery := false
var _artillery_fire_at := INF
var _artillery_target := Vector2.ZERO
var _artillery_index := -1
var _targets: Array[Enemy] = []

func _init() -> void:
	_start_phase(0.0)

func _start_phase(clock: float) -> void:
	enemies.clear()
	_shooter = null
	_next_phase_at = INF
	_shot_at = clock + 2.8
	match phase:
		0:
			for i in 5:
				enemies.append(Enemy.new(Vector2(1420 + abs(i - 2) * 32, 425 + i * 67), 11.6, i % 2 == 0))
		1:
			for i in 6:
				enemies.append(Enemy.new(Vector2(250 + i * 85, 235 + abs(i - 2) * 18), 12.8, i % 2 == 1))
		2:
			enemies.append(Enemy.new(Vector2(1490, 560), 125.0, true))

func advance(delta: float, clock: float, player: Vector2, bullets: BulletField) -> void:
	if clock >= _next_phase_at:
		phase += 1
		_start_phase(clock)
	if clock >= _artillery_fire_at:
		_artillery_fire_at = INF
		if artillery_health > 0.0:
			_fire_artillery(bullets, clock)
	var attackers: Array[Enemy] = []
	for enemy in enemies:
		if enemy.hp <= 0.0:
			continue
		attackers.append(enemy)
		_steer_enemy(enemy, player, clock, delta)
	if attackers.is_empty() or _next_phase_at < INF:
		return
	if aiming and _shooter.hp <= 0.0:
		aiming = false
		_shot_at = clock + 1.7
	if not aiming and clock + 1.10 >= _shot_at:
		aiming = true
		_shooter = attackers[_barrage % attackers.size()]
		attack_from = _shooter.position
		_aimed_at_artillery = artillery_health > 0.0 and (phase == 0 or _barrage % 2 == 0)
		attack_target = ARTILLERY if _aimed_at_artillery else player
	if aiming and clock >= _shot_at:
		var direction := attack_from.direction_to(attack_target)
		if direction != Vector2.ZERO:
			for i in 9:
				var offset := float(i % 3 - 1)
				var origin := attack_from + direction * 22 + direction.orthogonal() * offset * 11.0
				bullets.spawn(origin, direction.rotated(offset * 0.013) * (540.0 + (i / 3) * 43.0), 1, 2.6, 3.5, CHARGE_KIND)
			if phase > 0:
				for i in 8:
					var spread := lerpf(-0.46, 0.46, float(i) / 7.0)
					bullets.spawn(attack_from + direction * 20, direction.rotated(spread) * 485.0, 1, 1.2, 3.1)
		_barrage += 1
		aiming = false
		_shot_at = clock + (3.35 if phase == 2 else 3.95)

func _steer_enemy(enemy: Enemy, player: Vector2, clock: float, delta: float) -> void:
	if aiming and enemy == _shooter:
		enemy.velocity = Vector2.ZERO
		return
	if clock >= enemy.think_at:
		enemy.think_at = clock + 0.16
		match phase:
			0:
				var slot := enemy.origin + Vector2(-110.0, sin(clock * 0.75) * 58.0)
				var adjust := BattleSteering.keep_range(enemy.position, ARTILLERY, 575.0, 30.0) * 30.0
				enemy.desired = BattleSteering.seek(enemy.position, slot, 86.0, 75.0) + adjust
			1:
				var flank := enemy.origin + Vector2(72.0, 180.0 + sin(clock * 1.25) * 35.0)
				var adjust := BattleSteering.keep_range(enemy.position, player, 245.0, 46.0) * 48.0
				enemy.desired = BattleSteering.seek(enemy.position, flank, 132.0, 85.0) + adjust
			2:
				var toward := enemy.position.direction_to(player)
				var strafe := 1.0 if _barrage % 2 == 0 else -1.0
				if (enemy.position.y < 245.0 and toward.orthogonal().y * strafe < 0.0) or (enemy.position.y > 880.0 and toward.orthogonal().y * strafe > 0.0):
					strafe = -strafe
				enemy.desired = BattleSteering.keep_range(enemy.position, player, 565.0, 65.0) * 138.0 + toward.orthogonal() * strafe * 125.0
	enemy.velocity = BattleSteering.accelerate(enemy.velocity, enemy.desired, 660.0, delta)
	enemy.position = (enemy.position + enemy.velocity * delta).clamp(Vector2(150, 215), Vector2(1770, 940))

func _fire_artillery(bullets: BulletField, clock: float) -> void:
	var target: Enemy
	var nearest := INF
	for enemy in enemies:
		var distance := _artillery_target.distance_squared_to(enemy.position)
		if enemy.hp > 0.0 and distance < nearest:
			nearest = distance
			target = enemy
	if target != null:
		var aim := ARTILLERY.direction_to(target.position)
		for i in 3:
			bullets.spawn(ARTILLERY + aim * 20, aim.rotated((i - 1) * 0.035) * 990.0, 0, 3.2 * artillery_support.attack_multiplier(clock), 1.7)

func collect(player: Vector2) -> void:
	positions = PackedVector2Array([player])
	units = PackedVector4Array([Vector4.ZERO])
	_artillery_index = -1
	if artillery_health > 0.0:
		_artillery_index = positions.size()
		positions.append(ARTILLERY)
		units.append(Vector4.ZERO)
	_targets.clear()
	for enemy in enemies:
		if enemy.hp <= 0.0:
			continue
		var facing := Vector2.RIGHT if phase == 1 else Vector2.LEFT
		var directional_guard := 0.46 if enemy.shield else 0.0
		positions.append(enemy.position)
		units.append(Vector4(1, facing.x, facing.y, directional_guard))
		_targets.append(enemy)

func apply_hits(hits: PackedFloat32Array, clock: float,
		player_hits := PackedFloat32Array(), report_player_hit := Callable()) -> void:
	if _artillery_index >= 0:
		var damage := artillery_support.remaining_damage(hits[_artillery_index], clock)
		if damage >= 2.4 or artillery_health <= damage:
			artillery_hit_at = CombatEffects.now()
		artillery_health = CombatTarget.health_after_hit(artillery_health, damage)
	var any_enemies_alive := false
	var first := 2 if _artillery_index >= 0 else 1
	for i in _targets.size():
		var enemy := _targets[i]
		var index := first + i
		var hit := hits[index]
		var before := enemy.hp
		enemy.hp = CombatTarget.health_after_hit(enemy.hp, hit)
		if index < player_hits.size() and player_hits[index] > 0.0 and report_player_hit.is_valid():
			var loss := BulletField.player_loss(before - enemy.hp, hit, player_hits[index])
			report_player_hit.call(enemy.get_instance_id(), enemy.position, CombatTarget.DEFAULT_HIT_RADIUS, loss)
		if enemy.hp > 0.0:
			any_enemies_alive = true
	if not any_enemies_alive and _next_phase_at == INF:
		aiming = false
		if phase == WAVE_NAMES.size() - 1:
			won = true
			finish_at = clock
		else:
			_next_phase_at = clock + 0.9

func is_artillery(body: int) -> bool:
	return _artillery_index >= 0 and body == _artillery_index

func register_hit(body: int, direction: Vector2, heavy: bool, time: float) -> void:
	var index := body - (2 if _artillery_index >= 0 else 1)
	if index < 0 or index >= _targets.size():
		return
	var enemy := _targets[index]
	if not heavy and enemy.heavy_hit and time - enemy.hit_at < 0.12:
		return
	enemy.hit_at = time
	enemy.hit_direction = direction
	enemy.heavy_hit = heavy

func claim_counter(walls: Array[BarrierSystem.Wall], clock: float) -> bool:
	if _barrage == _charged_barrage:
		return false
	for wall in walls:
		if wall.team != 0 or wall.marked_absorbed <= 0.0:
			continue
		_charged_barrage = _barrage
		charge_position = wall.midpoint()
		charge_until = clock + CHARGE_WINDOW
		guard_count += 1
		if _aimed_at_artillery and artillery_health > 0.0 and charge_position.distance_to(ARTILLERY) <= 250.0:
			_artillery_target = attack_from
			_artillery_fire_at = clock + 0.23
		return true
	return false

func has_charge(clock: float) -> bool:
	return clock < charge_until

func fire_counter(cursor: Vector2, clock: float, bullets: BulletField, attack_scale: float = 1.0) -> bool:
	if not has_charge(clock):
		return false
	var aim := charge_position.direction_to(cursor)
	if aim == Vector2.ZERO:
		return false
	charge_until = 0.0
	launch_counter(charge_position, aim, bullets, attack_scale)
	return true

static func launch_counter(origin: Vector2, aim: Vector2, bullets: BulletField, attack_scale: float = 1.0, tracker: WardPlanner = null, clock := 0.0) -> void:
	var muzzle := origin + aim * 12.0
	var power := 8.4 * attack_scale
	var warning := VolleyWarning.new(0, muzzle, clock, 1.7) if tracker != null else null
	for i in 5:
		var velocity := aim.rotated((i - 2) * 0.028) * 1770.0
		bullets.spawn(muzzle, velocity, 0, power, 1.7, COUNTER_KIND, true)
		if warning != null:
			warning.add_ray(muzzle, velocity, power)
	if warning != null:
		warning.released = true
		tracker.watch(warning)

func intermission() -> bool:
	return _next_phase_at < INF
