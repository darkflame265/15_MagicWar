class_name ArcaneVolleyFx
extends RefCounted

const INK := Color("#bda6ff")
const CORE := Color("#faf3ff")
const WINDUP := 0.075
const LIFETIME := 0.18
const CAPACITY := 8

class Muzzle:
	var origin := Vector2.ZERO
	var direction := Vector2.RIGHT
	var fired_at := -INF

var _muzzles: Array[Muzzle] = []
var _next_muzzle := 0
var _outer := PackedVector2Array()
var _inner := PackedVector2Array()
var _runes := PackedVector2Array()
var _flash := PackedVector2Array([Vector2(-11, 0), Vector2(-4, -3), Vector2(1, -12), Vector2(5, -3), Vector2(30, 0), Vector2(5, 3), Vector2(1, 12), Vector2(-4, 3)])

func _init() -> void:
	for i in CAPACITY:
		_muzzles.append(Muzzle.new())
	for step in 33:
		_outer.append(Vector2.from_angle(step * TAU / 32.0) * 24.0)
	for step in 25:
		_inner.append(Vector2.from_angle(step * TAU / 24.0) * 17.0)
	for index in 8:
		var axis := Vector2.from_angle(index * TAU / 8.0 + PI / 8.0)
		_runes.append(axis * 19.5)
		_runes.append(axis * 22.0)

func fire(origin: Vector2, direction: Vector2, clock: float) -> void:
	var muzzle := _muzzles[_next_muzzle]
	_next_muzzle = (_next_muzzle + 1) % CAPACITY
	muzzle.origin = origin
	muzzle.direction = direction
	muzzle.fired_at = clock

func clear() -> void:
	for muzzle in _muzzles:
		muzzle.fired_at = -INF

func may_draw(clock: float, volley: ArcaneVolley) -> bool:
	if not volley.pending.is_empty() or (volley.regular_at>clock and not volley.regular_offsets.is_empty()):return true
	for muzzle in _muzzles:
		var age:=clock-muzzle.fired_at
		if age>=0.0 and age<LIFETIME:return true
	return false

func draw(canvas: CanvasItem, clock: float, view: Rect2, player: Vector2, aim: Vector2, volley: ArcaneVolley, constellation_scale := Vector2.ONE, locked_aim := Vector2.INF, resolve_origin := Callable()) -> void:
	for muzzle in _muzzles:
		var age := clock - muzzle.fired_at
		if age >= 0.0 and age < LIFETIME and view.has_point(muzzle.origin):
			_draw_release(canvas, muzzle, age)
	var heading := ArcaneVolley.axis(player, aim)
	var charge_aim := locked_aim if volley.auto_tracking and volley.beam_rank > 0 and locked_aim != Vector2.INF else aim
	if volley.regular_at > clock and not volley.regular_offsets.is_empty():
		for raw_origin in volley.regular_positions(player, aim):
			var origin: Vector2 = resolve_origin.call(raw_origin) if resolve_origin.is_valid() else raw_origin
			if origin.is_finite() and view.has_point(origin):
				_draw_charge(canvas, clock, origin, charge_aim, volley.regular_at, volley.beam_rank)
	for portal in volley.pending:
		var wait := portal.fire_at - clock
		if wait < 0.0 or (volley.beam_rank > 0 and wait > ArcaneVolley.WINDUP):
			continue
		var origin := player + ArcaneVolley.world_offset(heading, portal.offset * constellation_scale)
		if resolve_origin.is_valid():
			origin = resolve_origin.call(origin)
		if not origin.is_finite() or not view.has_point(origin):
			continue
		if wait <= 0.13:
			_draw_charge(canvas, clock, origin, charge_aim, portal.fire_at, volley.beam_rank)
		else:
			canvas.draw_set_transform(origin, origin.direction_to(aim).angle(), Vector2(0.49, 0.78))
			canvas.draw_polyline(_outer, Color(INK, 0.29), 1.7, true)
			canvas.draw_set_transform(Vector2.ZERO)

func _draw_charge(canvas: CanvasItem, clock: float, origin: Vector2, aim: Vector2, deadline: float, beam_rank: int) -> void:
	if beam_rank == 0:
		_draw_preview(canvas, clock, origin, aim, deadline)
		return
	var progress := clampf(1.0 - (deadline - clock) / ArcaneVolley.WINDUP, 0.0, 1.0)
	var gathered := smoothstep(0.43, 1.0, progress)
	var angle_to_target := ArcaneVolley.axis(origin, aim).angle()
	var final_beam := beam_rank == ArcaneBeam.FINAL
	var charge_size := 1.12 if final_beam else 1.0
	var charge_core := ArcaneBeam.FINAL_CORE if final_beam else CORE
	_draw_ring(canvas, origin, angle_to_target, lerpf(0.48, 1.09, progress) * charge_size, 0.64, lerpf(0.26, 0.96, progress), true)
	for i in 6:
		var angle := i * TAU / 6.0 + progress * 2.30
		var direction := Vector2.from_angle(angle)
		var reach := lerpf(37.0 + (i % 2) * 8.0, 5.0, gathered)
		var point := origin + (direction * Vector2(0.60, 1.0)).rotated(angle_to_target) * reach
		canvas.draw_line(point, point.lerp(origin, 0.25), Color(INK, 0.24 + gathered * 0.65), 1.4 + gathered, true)
	canvas.draw_circle(origin, (3.0 + gathered * 13.0) * charge_size, Color(INK, 0.16 + gathered * 0.17), true, -1.0, true)
	canvas.draw_circle(origin, (1.7 + gathered * 5.5) * charge_size, Color(charge_core, 0.32 + gathered * 0.68), true, -1.0, true)


func _draw_preview(canvas: CanvasItem, clock: float, origin: Vector2, aim: Vector2, deadline: float) -> void:
	var heading := ArcaneVolley.axis(origin, aim)
	var progress := 1.0 - clampf((deadline - clock) / WINDUP, 0.0, 1.0)
	_draw_ring(canvas, origin, heading.angle(), lerpf(0.48, 1.0, progress), 0.55, lerpf(0.32, 0.93, progress), true)
	canvas.draw_circle(origin, lerpf(2.0, 5.0, progress), Color(CORE, 0.82 * progress), true, -1.0, true)

func draw_active_beam_portal(canvas: CanvasItem, origin: Vector2, axis: Vector2, rank: int,
		fade: float, age: float, impact_age: float, view: Rect2) -> void:
	if not view.has_point(origin):
		return
	var impact := 1.0 - smoothstep(0.0, 0.055, impact_age)
	var launch := 1.0 - smoothstep(0.0, 0.08, age)
	var final_beam := rank == ArcaneBeam.FINAL
	var strength := launch if final_beam else maxf(impact, launch)
	var radius := 1.12 if final_beam else 1.0
	var ink := fade * lerpf(0.57, 0.97, strength)
	_draw_ring(canvas, origin, axis.angle(), radius, 0.64, ink, true)
	if final_beam and launch > 0.0:
		canvas.draw_circle(origin, 4.6 * launch, Color(ArcaneBeam.FINAL_FLASH_CORE, fade * launch * 0.9), true, -1.0, true)

func _draw_release(canvas: CanvasItem, muzzle: Muzzle, age: float) -> void:
	var angle := muzzle.direction.angle()
	var fade := 1.0 - age / LIFETIME
	var kick := maxf(0.0, 1.0 - age / 0.065)
	var shifted := muzzle.origin - muzzle.direction * (6.0 * kick)
	_draw_ring(canvas, shifted, angle, 1.0 + age * 1.25, 0.57 - 0.20 * kick, fade * 0.83, age < 0.09)
	var flash := maxf(0.0, 1.0 - age / 0.071)
	if flash > 0.0:
		canvas.draw_set_transform(muzzle.origin, angle, Vector2.ONE * lerpf(0.63, 1.0, flash))
		canvas.draw_colored_polygon(_flash, Color(INK, 0.83 * flash))
		canvas.draw_line(Vector2(-5, 0), Vector2(20, 0), Color(CORE, flash), 3.2, true)
		canvas.draw_set_transform(Vector2.ZERO)

static func draw_tracking_mark(canvas: CanvasItem, center: Vector2, radius: float, opacity: float) -> void:
	var ink := Color("#c2eaff", opacity * 0.83)
	for i in 4:
		var axis := Vector2.from_angle(PI * 0.25 + i * PI * 0.5)
		var point := center + axis * radius
		var side := axis.orthogonal() * 4.0
		canvas.draw_polyline(PackedVector2Array([point - axis * 4.0 + side, point, point - axis * 4.0 - side]), ink, 1.6, true)

func _draw_ring(canvas: CanvasItem, origin: Vector2, angle: float, radius: float, width: float, fade: float, detailed: bool) -> void:
	canvas.draw_set_transform(origin, angle, Vector2(width, 1.0) * radius)
	canvas.draw_polyline(_outer, Color(INK, 0.29 * fade), 6.0, true)
	canvas.draw_polyline(_outer, Color(INK, fade), 2.4, true)
	if detailed:
		canvas.draw_polyline(_inner, Color(CORE, 0.55 * fade), 1.4, true)
		canvas.draw_multiline(_runes, Color(INK, fade), 1.8, true)
	canvas.draw_set_transform(Vector2.ZERO)

class ChainRing:
	var items := PackedVector4Array()
	var times := PackedFloat32Array()
	var cursor := 0
	var limit: int
	var latest := -INF

	func _init(capacity: int) -> void:
		limit = capacity

	func append(data: Vector4, clock: float) -> void:
		if items.size() < limit:
			items.append(data)
			times.append(clock)
		else:
			items[cursor] = data
			times[cursor] = clock
		latest=maxf(latest,times[cursor])
		cursor = (cursor + 1) % limit

	func clear() -> void:
		items.clear()
		times.clear()
		cursor = 0
		latest = -INF

class ChainFx:
	const FLASH_LIFE := 0.14
	const TRAIL_LIFE := 0.10
	const ARRIVAL_LIFE := 0.10
	var _departures := ChainRing.new(48)
	var _beam_departures := ChainRing.new(48)
	var _arrivals := ChainRing.new(48)
	var _trails := ChainRing.new(128)

	func clear() -> void:
		_departures.clear()
		_beam_departures.clear()
		_arrivals.clear()
		_trails.clear()

	func depart(point: Vector2, incoming: Vector2, outgoing: Vector2, clock: float) -> void:
		_departures.append(Vector4(point.x, point.y, incoming.angle(), outgoing.angle()), clock)

	func depart_beam(point: Vector2, incoming: Vector2, outgoing: Vector2, clock: float) -> void:
		_beam_departures.append(Vector4(point.x, point.y, incoming.angle(), outgoing.angle()), clock)

	func arrive(point: Vector2, clock: float, beam := false) -> void:
		_arrivals.append(Vector4(point.x, point.y, float(beam), 0.0), clock)

	func record_native_trail(from: Vector2, to: Vector2, clock: float) -> void:
		_trails.append(Vector4(from.x,from.y,to.x,to.y),clock)

	func record_bolts(field: BulletField, clock: float) -> void:
		for segment in field.chain_trails:
			_trails.append(segment, clock)
		for point in field.chain_arrivals:
			arrive(point, clock)

	func may_draw(clock: float) -> bool:
		return clock-_trails.latest<TRAIL_LIFE or clock-_departures.latest<FLASH_LIFE or clock-_beam_departures.latest<ArcaneBeam.RELAY_FLASH_LIFE or clock-_arrivals.latest<.15

	func draw(canvas: CanvasItem, clock: float, view: Rect2) -> void:
		for index in _trails.items.size():
			var age := clock - _trails.times[index]
			if age >= TRAIL_LIFE:
				continue
			var segment := _trails.items[index]
			var from := Vector2(segment.x, segment.y)
			var to := Vector2(segment.z, segment.w)
			if not view.has_point(to):
				continue
			var fade := 1.0 - maxf(age, 0.0) / TRAIL_LIFE
			canvas.draw_line(from, to, Color(0.59, 0.28, 1.0, fade * 0.30), 7.0, true)
			canvas.draw_line(from, to, Color(0.92, 0.75, 1.0, fade * 0.65), 2.3, true)
		for index in _departures.items.size():
			var age := clock - _departures.times[index]
			if age >= FLASH_LIFE:
				continue
			var turn := _departures.items[index]
			var point := Vector2(turn.x, turn.y)
			if view.has_point(point):
				_draw_turn(canvas, point, Vector2.from_angle(turn.z), Vector2.from_angle(turn.w), maxf(age, 0.0))
		for index in _beam_departures.items.size():
			var age := clock - _beam_departures.times[index]
			if age >= ArcaneBeam.RELAY_FLASH_LIFE:
				continue
			var turn := _beam_departures.items[index]
			var point := Vector2(turn.x, turn.y)
			if view.has_point(point):
				_draw_beam_turn(canvas, point, Vector2.from_angle(turn.z), turn.w, maxf(age, 0.0))
		for index in _arrivals.items.size():
			var age := clock - _arrivals.times[index]
			var impact := _arrivals.items[index]
			var beam := impact.z > 0.0
			var lifetime := 0.15 if beam else ARRIVAL_LIFE
			if age >= lifetime:
				continue
			var point := Vector2(impact.x, impact.y)
			if not view.has_point(point):
				continue
			var fade := 1.0 - maxf(age, 0.0) / lifetime
			if beam:
				canvas.draw_circle(point, 6.0 + maxf(age, 0.0) * 85.0, Color(ArcaneBeam.RELAY_INK, fade), false, 2.4, true)
				canvas.draw_circle(point, 6.0 * fade, Color(ArcaneBeam.RELAY_FLASH_CORE, fade), true, -1.0, true)
				continue
			canvas.draw_circle(point, 5.0 + age * 60.0, Color(0.91, 0.71, 1.0, fade * 0.84), false, 1.7, true)
			canvas.draw_circle(point, 4.0 * fade, Color(1.0, 0.95, 1.0, fade), true, -1.0, true)

	func _draw_beam_turn(canvas: CanvasItem, point: Vector2, incoming: Vector2, outgoing_angle: float, age: float) -> void:
		var fade := 1.0 - smoothstep(0.0, ArcaneBeam.RELAY_FLASH_LIFE, age)
		var radius := 10.0 + age * 92.0
		var ink := Color(ArcaneBeam.RELAY_INK, fade)
		var glow := Color(ArcaneBeam.RELAY_GLOW, fade * 0.64)
		canvas.draw_line(point - incoming * 34.0, point, glow, 10.0, true)
		canvas.draw_line(point - incoming * 28.0, point, ink, 2.8, true)
		canvas.draw_circle(point, radius, glow, false, 3.0, true)
		canvas.draw_arc(point, radius + 5.0, outgoing_angle - 0.84, outgoing_angle + 0.84, 12, ink, 2.4, true)
		canvas.draw_circle(point, 8.0 * fade, Color(ArcaneBeam.RELAY_FLASH_CORE, fade), true, -1.0, true)

	func _draw_turn(canvas: CanvasItem, point: Vector2, incoming: Vector2, outgoing: Vector2, age: float) -> void:
		var fade := 1.0 - age / FLASH_LIFE
		var radius := lerpf(7.0, 25.0, 1.0 - fade * fade)
		canvas.draw_arc(point, radius, outgoing.angle() - 0.86, outgoing.angle() + 0.86, 12,
			Color(0.77, 0.46, 1.0, fade), 2.5, true)
		canvas.draw_circle(point, radius * 0.74, Color(0.51, 0.28, 0.97, fade * 0.20), true, -1.0, true)
		var path := PackedVector2Array([point - incoming * 19.0, point, point + outgoing * 14.0])
		canvas.draw_polyline(path, Color(0.66, 0.39, 1.0, fade * 0.53), 7.0, true)
		canvas.draw_polyline(path, Color(0.96, 0.85, 1.0, fade * 0.90), 2.0, true)
		canvas.draw_circle(point, 6.0 * fade, Color(1.0, 0.97, 1.0, fade), true, -1.0, true)
