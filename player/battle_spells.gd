class_name BattleSpells
extends RefCounted

const LIGHTNING := 4
const LIGHTNING_IMPACT := 7
const LIGHTNING_STUN := 1.4
const BLINK_REACH := 250.0
const BLINK_RANGE := 680.0
const GOLEM_HP := 520.0
const GOLEM_HIT_RADIUS := 26.0
const GOLEM_DAMAGE := 15.0
const STRIKE_REACH := 65.0
const STRIKE_START_REACH := 52.0
const TAUNT_RADIUS := 620.0
const COOLDOWNS := [0.0, 6.0, 12.0, 10.0]

var ready := PackedFloat32Array([0, 0, 0, 0])
var golem_target := _new_golem_target()
var point: Vector2:
	get: return golem_target.position
	set(value): golem_target.position = value
var home := Vector2.ZERO
var hp: float:
	get: return golem_target.hp
	set(value): golem_target.hp = value
var born := 0.0
var facing := Vector2.RIGHT
var strike_at := INF
var recoil_until := 0.0
var target_id := 0
var _golem_area := Rect2()
var _golem_route := PackedVector2Array()
var _golem_step := 0
var _golem_destination := Vector2.INF
var _golem_retry_at := 0.0
var _golem_travel := FormationCover.Travel.new()
var slam_at := -10.0
var slam_point := Vector2.ZERO
var bolt_origin := Vector2.ZERO
var bolt_direction := Vector2.ZERO
var bolt_at := -10.0
var bolt_until := -10.0
var lightning_hit := Vector2.ZERO
var lightning_hit_at := -10.0
var blink_from := Vector2.ZERO
var blink_to := Vector2.ZERO
var blink_echoes := PackedVector2Array()
var blink_at := -10.0

func emit_close_pressure(safety: RearSafety) -> void:
	if hp > 0.0 and (target_id != 0 or strike_at < INF):
		safety.add_pressure(golem_target, point, point, STRIKE_REACH + 55.0)
		if strike_at < INF:
			safety.add_pressure(golem_target, point, point, STRIKE_REACH, true)

func _new_golem_target() -> CombatTarget:
	var target := CombatTarget.new()
	target.max_hp = GOLEM_HP
	target.hit_radius = GOLEM_HIT_RADIUS
	return target

func shoot(from: Vector2, cursor: Vector2, clock: float, bullets: BulletField, tracker: WardPlanner = null) -> void:
	if clock < ready[1] or from.distance_squared_to(cursor) < 1:
		return
	bolt_direction = from.direction_to(cursor)
	bolt_origin = from + bolt_direction * 24
	bolt_at = clock
	bolt_until = clock + 0.5
	ready[1] = clock + COOLDOWNS[1]
	bullets.spawn(bolt_origin, bolt_direction * 1920, 0, 8, 0.5, LIGHTNING, true)
	if tracker != null:
		tracker.track_projectile(0, bolt_origin, bolt_direction * 1920, 8.0, 0.5, clock)

func summon(cursor: Vector2, clock: float, bounds: Rect2, cover: FormationCover) -> bool:
	var area := bounds.grow(-GOLEM_HIT_RADIUS)
	if clock < ready[2] or not area.has_point(cursor) or not cover.outside_ruins(cursor, cursor, GOLEM_HIT_RADIUS).is_equal_approx(cursor):
		return false
	ready[2] = clock + COOLDOWNS[2]
	golem_target.active = false
	golem_target = _new_golem_target()
	home = cursor
	point = cursor
	_golem_area = area
	_golem_route.clear()
	_golem_step = 0
	_golem_destination = Vector2.INF
	_golem_retry_at = clock
	_golem_travel = FormationCover.Travel.new()
	hp = GOLEM_HP
	born = clock
	strike_at = INF
	target_id = 0
	slam_at = -10.0
	recoil_until = 0
	return true

func taunts(origin: Vector2) -> bool:
	return hp > 0.0 and origin.distance_squared_to(point) <= TAUNT_RADIUS ** 2

func advance(delta: float, clock: float, cover: FormationCover, targets: PackedVector2Array, target_ids: PackedInt64Array) -> int:
	if hp <= 0.0 or clock < born + 0.22:
		return -1
	var index := target_ids.find(target_id) if target_id != 0 else -1
	if index == -1 and target_id != 0:
		target_id = 0
		strike_at = INF
		_golem_route.clear()
		_golem_retry_at = clock
	if strike_at < INF:
		if clock < strike_at:
			return -1
		strike_at = INF
		recoil_until = clock + 0.68
		slam_point = point + facing * STRIKE_REACH
		slam_at = clock
		var victim := targets[index]
		var toward := point.direction_to(victim)
		if point.distance_squared_to(victim) <= STRIKE_REACH ** 2 and (toward == Vector2.ZERO or facing.dot(toward) >= 0.55) and not cover.screened(victim, point, 0):
			slam_point = victim
			return index
		return -1
	if clock < recoil_until:
		return -1
	if index < 0 and not targets.is_empty():
		if clock < _golem_retry_at:
			return -1
		index = _pick_golem_target(cover, targets, clock)
		_golem_retry_at = clock + 0.32
		if index < 0:
			return -1
		target_id = target_ids[index]
	var target := targets[index] if index >= 0 else home
	if index >= 0 and point.distance_squared_to(target) <= STRIKE_START_REACH ** 2 and not cover.screened(target, point, 0):
		facing = point.direction_to(target) if point != target else facing
		strike_at = clock + 0.23
		return -1
	if (_golem_step >= _golem_route.size() or (_golem_step == _golem_route.size() - 1
			and _golem_destination.distance_squared_to(target) > 24.0 ** 2)) and clock >= _golem_retry_at:
		_golem_retry_at = clock + 0.32
		_set_golem_route(cover, target, index >= 0, clock)
		if _golem_route.is_empty() and index >= 0:
			target_id = 0
			return -1
	if _golem_step >= _golem_route.size():
		return -1
	var step := _golem_route[_golem_step]
	if point.distance_squared_to(step) <= 2.0 ** 2:
		_golem_step += 1
		return -1
	if _golem_travel.advance(point, step, clock, 2.0):
		_golem_route.clear()
		_golem_retry_at = clock
		return -1
	facing = point.direction_to(step)
	point = cover.outside_ruins(point.move_toward(step, delta * 110.0), point, GOLEM_HIT_RADIUS)
	return -1

func _pick_golem_target(cover: FormationCover, targets: PackedVector2Array, clock: float) -> int:
	var ranked: Array[int] = []
	for index in targets.size():
		ranked.append(index)
	ranked.sort_custom(func(a: int, b: int) -> bool:
		return point.distance_squared_to(targets[a]) < point.distance_squared_to(targets[b]))
	for index: int in ranked:
		if point.distance_squared_to(targets[index]) <= STRIKE_START_REACH ** 2 and not cover.screened(targets[index], point, 0):
			return index
		_set_golem_route(cover, targets[index], true, clock)
		if not _golem_route.is_empty():
			return index
	return -1

func _set_golem_route(cover: FormationCover, target: Vector2, attack: bool, clock: float) -> void:
	var destinations := PackedVector2Array([target])
	if attack:
		destinations.clear()
		var outward := target.direction_to(point)
		if outward == Vector2.ZERO:
			outward = -facing
		for angle in [0.0, -0.55, 0.55, -1.10, 1.10, -1.75, 1.75, PI]:
			var post := target + outward.rotated(angle) * (STRIKE_START_REACH - 4.0)
			if not cover.screened(target, post, 0):
				destinations.append(post)
	_golem_route = cover.route_to(point, destinations, GOLEM_HIT_RADIUS, _golem_area, _golem_travel.avoid_point(clock))
	_golem_step = 0
	_golem_destination = target

static func landing(player: Vector2, cursor: Vector2, from: PackedVector2Array, occupied: PackedVector2Array, bounds: Rect2, cover: FormationCover) -> PackedVector2Array:
	var result := PackedVector2Array()
	if player.distance_to(cursor) > BLINK_RANGE or not _free(cursor, occupied, bounds, cover):
		return result
	var taken := occupied.duplicate()
	taken.append(cursor)
	for point in from:
		var desired := point + (cursor - player)
		var chosen := desired
		if not _free(desired, taken, bounds, cover):
			var found := false
			for radius in [30.0, 53.0]:
				for i in 8:
					var candidate := desired + Vector2.from_angle(i * TAU / 8) * float(radius)
					if _free(candidate, taken, bounds, cover):
						chosen = candidate
						found = true
						break
				if found:
					break
			if not found:
				return PackedVector2Array()
		result.append(chosen)
		taken.append(chosen)
	result.append(cursor)
	return result

static func _free(point: Vector2, occupied: PackedVector2Array, bounds: Rect2, cover: FormationCover) -> bool:
	if not bounds.grow(-17).has_point(point) or not cover.outside_ruins(point, point).is_equal_approx(point):
		return false
	for body in occupied:
		if point.distance_squared_to(body) < 24.0 * 24.0:
			return false
	return true

func draw_world(canvas: CanvasItem, clock: float) -> void:
	var cyan := Color("#7ef8e0")
	if hp > 0:
		var rise := clampf((clock - born) / 0.24, 0.04, 1)
		var summon_fade := clampf(1.0 - (clock - born) / 0.7, 0, 1)
		if summon_fade > 0:
			canvas.draw_arc(home, TAUNT_RADIUS, 0, TAU, 80, Color(cyan, summon_fade * 0.42), 2.0, true)
			canvas.draw_arc(home, 44 * rise + 9, 0, TAU, 8, Color(cyan, summon_fade), 2.5, true)
			for i in 7:
				var stone := home + Vector2.from_angle(i * TAU / 7) * (48 * (1 - rise))
				canvas.draw_circle(stone, 5 * summon_fade, Color("#a0a7b3"))
		canvas.draw_circle(point + Vector2(4, 6), 33 * rise, Color("#101720"))
		canvas.draw_arc(point, 36, 0, TAU, 34, Color(cyan, 0.55), 1.7, true)
		_draw_stone(canvas, point, facing, 26 * rise, Color("#7c8895"))
		var swing := 11.0 if clock < recoil_until and clock > recoil_until - 0.18 else (-7.0 if strike_at < INF else 0.0)
		for side in [-1.0, 1.0]:
			var arm := point + facing.orthogonal() * (28.5 * float(side) * rise)
			_draw_stone(canvas, arm + facing * 3, facing, 17 * rise, Color("#667483"))
			_draw_stone(canvas, arm + facing * (21 + swing * maxf(0, float(side))), facing, 13 * rise, Color("#a1aab3"))
		canvas.draw_arc(point, 12 * rise, 0, TAU, 16, Color(cyan, 0.64), 2.0, true)
		canvas.draw_circle(point, 7.5 * rise, cyan)
		CombatHealthView.draw_bar(canvas, golem_target, point + Vector2(0, 46), Vector2(54, 3), cyan, clock)
	var slam_age := clock - slam_at
	if slam_age < 0.24:
		var fade := 1.0 - slam_age / 0.24
		canvas.draw_arc(slam_point, 8 + slam_age * 105, 0, TAU, 16, Color(Color("#d1c2a4"), fade), 2.4, true)
		for i in 6:
			var fragment := slam_point + Vector2.from_angle(i * TAU / 6) * (7 + slam_age * (65 + i * 12))
			canvas.draw_rect(Rect2(fragment, Vector2.ONE * 4.0 * fade), Color(Color("#a1aab3"), fade))
	if clock < bolt_until:
		var head := bolt_origin + bolt_direction * (maxf(0, clock - bolt_at) * 1920)
		var line := PackedVector2Array([head])
		for i in range(1, 6):
			line.append(head - bolt_direction * minf(i * 10.0, head.distance_to(bolt_origin)) + bolt_direction.orthogonal() * (5 if i % 2 else -5))
		canvas.draw_polyline(line, Color("#ffd84e66"), 7, true)
		canvas.draw_polyline(line, Color("#fff380"), 2.4, true)
		if clock - bolt_at < 0.16:
			canvas.draw_arc(bolt_origin, 18, 0, TAU, 6, Color("#ffe558"), 2, true)
	var hit_age := clock - lightning_hit_at
	if hit_age < 0.20:
		for i in 6:
			var angle := (i + 0.4) * TAU / 6
			var axis := Vector2.from_angle(angle)
			var tip := lightning_hit + axis * (13 + hit_age * 116)
			canvas.draw_polyline(PackedVector2Array([lightning_hit + axis * 3, tip - axis * 6 + axis.orthogonal() * 4, tip]), Color(Color.YELLOW, 1 - hit_age / 0.20), 2, true)
	var progress := (clock - blink_at) / 0.42
	if progress < 1.0:
		canvas.draw_arc(blink_from, maxf(8, (1.0 - progress) * BLINK_REACH), 0, TAU, 56, Color(cyan, 0.6 * (1 - progress)), 2, true)
		canvas.draw_arc(blink_to, 25 + 80 * progress, 0, TAU, 48, Color(cyan, 1 - progress), 3, true)
		for echo in blink_echoes:
			canvas.draw_circle(echo, 12 + 8 * progress, Color(cyan, 0.45 * (1 - progress)))

static func _draw_stone(canvas: CanvasItem, center: Vector2, axis: Vector2, radius: float, ink: Color) -> void:
	var points := PackedVector2Array()
	for i in 6:
		points.append(center + axis.rotated(i * TAU / 6) * radius * (0.85 if i % 2 else 1))
	canvas.draw_colored_polygon(points, ink)
	points.append(points[0])
	canvas.draw_polyline(points, Color("#293544"), 2.2, true)

static func draw_stun(canvas: CanvasItem, center: Vector2, clock: float) -> void:
	var path := PackedVector2Array()
	for i in 6:
		path.append(center + Vector2.from_angle(clock * 12 + i * 0.62) * (16 + i % 2 * 8))
	canvas.draw_polyline(path, Color("#ffee54"), 2.6, true)
