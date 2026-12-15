class_name LightningFx
extends RefCounted

const GOLD := Color("#ffcb58")
const CORE := Color("#fff5c9")
const RETICLE := Color("#f3ca76")
const MAX_STRIKES := 12

var _cast_origin := Vector2.ZERO
var _cast_axis := Vector2.RIGHT
var _cast_at := -INF
var _impact_point := Vector2.ZERO
var _impact_axis := Vector2.RIGHT
var _impact_at := -INF
var _field_point := Vector2.ZERO
var _field_at := -INF
var _field_contacts := PackedVector2Array()

func cast(origin: Vector2, axis: Vector2, clock: float) -> void:
	_cast_origin = origin
	_cast_axis = axis if axis != Vector2.ZERO else Vector2.RIGHT
	_cast_at = clock

func impact(point: Vector2, axis: Vector2, clock: float) -> void:
	_impact_point = point
	_impact_axis = axis if axis != Vector2.ZERO else Vector2.RIGHT
	_impact_at = clock

func place_field(center: Vector2, contacts: PackedVector2Array, clock: float) -> void:
	_field_point = center
	_field_at = clock
	_field_contacts = contacts.slice(0, MAX_STRIKES)

func set_native_field_contacts(contacts: PackedVector2Array) -> void:
	_field_contacts = contacts.slice(0, MAX_STRIKES)

static func draw_reticle(canvas: CanvasItem, center: Vector2, radius: float, clock: float, valid: bool) -> void:
	var ink := RETICLE if valid else Color("#f18487")
	canvas.draw_arc(center, radius, 0.0, TAU, 64, Color(ink, 0.78), 2.0, true)
	for index in 8:
		var axis := Vector2.from_angle(index * TAU / 8.0)
		var size := 11.0 if index % 2 == 0 else 6.0
		canvas.draw_line(center + axis * (radius - size), center + axis * (radius + 3.0), Color(ink, 0.78), 1.7, true)
	var cross := 6.0 + sin(clock * 5.0)
	canvas.draw_line(center - Vector2(cross, 0), center + Vector2(cross, 0), ink, 1.4, true)
	canvas.draw_line(center - Vector2(0, cross), center + Vector2(0, cross), ink, 1.4, true)

func may_draw(clock: float) -> bool:
	return clock-_cast_at<.20 or clock-_impact_at<.23 or clock-_field_at<.37

func draw(canvas: CanvasItem, clock: float) -> void:
	var cast_age := clock - _cast_at
	if cast_age < 0.20:
		_draw_cast(canvas, cast_age / 0.20)
	var hit_age := clock - _impact_at
	if hit_age < 0.23:
		var p := hit_age / 0.23
		_sparks(canvas, _impact_point, _impact_axis, p, 1.0 - p)
	var field_age := clock - _field_at
	if field_age < 0.37:
		_draw_field(canvas, field_age)

func _draw_cast(canvas: CanvasItem, progress: float) -> void:
	var fade := 1.0 - progress
	var radius := lerpf(25.0, 9.0, progress)
	var side := _cast_axis.orthogonal() * radius
	var forward := _cast_axis * radius * 0.54
	var ring := PackedVector2Array()
	for i in 29:
		var theta := i * TAU / 28.0
		ring.append(_cast_origin + side * cos(theta) + forward * sin(theta))
	canvas.draw_polyline(ring, Color(GOLD, fade * 0.24), 7.0, true)
	canvas.draw_polyline(ring, Color(CORE, fade), 1.9, true)
	for i in 4:
		var point := ring[i * 7]
		canvas.draw_line(point, point.lerp(_cast_origin, 0.28), Color(GOLD, fade), 2.0, true)
	canvas.draw_circle(_cast_origin, 3.0 + fade * 3.0, Color(CORE, fade), true, -1.0, true)

func _draw_field(canvas: CanvasItem, age: float) -> void:
	var fade := 1.0 - age / 0.37
	var radius := BattleSpells.FIELD_RADIUS
	var sweep := smoothstep(0.0, 0.13, age)
	canvas.draw_arc(_field_point, radius, 0.0, TAU, 64, Color(GOLD, fade * 0.25), 9.0, true)
	for i in 4:
		var start := i * TAU / 4.0
		canvas.draw_arc(_field_point, radius, start, start + TAU * 0.25 * sweep, 18, Color(CORE, fade), 2.4, true)
		var axis := Vector2.from_angle(start)
		canvas.draw_line(_field_point + axis * (radius - 14.0), _field_point + axis * (radius + 4.0),
			Color(GOLD, fade), 2.3, true)
	canvas.draw_arc(_field_point, lerpf(radius * 0.40, radius, sweep), 0.0, TAU, 40, Color(GOLD, fade * 0.66), 1.3, true)
	if age >= 0.14:
		return
	var strike_fade := 1.0 - age / 0.14
	for i in _field_contacts.size():
		var point := _field_contacts[i]
		var start := point + Vector2(-18.0 if i % 2 == 0 else 14.0, -82.0)
		var path := PackedVector2Array([start, start.lerp(point, 0.34) + Vector2(9, 0),
			start.lerp(point, 0.58) + Vector2(-11, 0), start.lerp(point, 0.78) + Vector2(7, 0), point])
		canvas.draw_polyline(path, Color(GOLD, strike_fade * 0.41), 8.0, true)
		canvas.draw_polyline(path, Color(CORE, strike_fade), 2.6, true)
		canvas.draw_arc(point, 7.0 + age * 85.0, 0.0, TAU, 12, Color(GOLD, strike_fade), 1.7, true)

static func _sparks(canvas: CanvasItem, point: Vector2, heading: Vector2, progress: float, fade: float) -> void:
	for i in 7:
		var axis := heading.rotated(i * TAU / 7.0)
		var distance := (11.0 + progress * 25.0) * (0.74 + (i % 3) * 0.17)
		var mid := point + axis * (distance * 0.58) + axis.orthogonal() * 4.0
		canvas.draw_polyline(PackedVector2Array([point + axis * 3.0, mid, point + axis * distance]),
			Color(CORE if i % 3 == 0 else GOLD, fade), 1.8, true)

static func draw_stun(canvas: CanvasItem, center: Vector2, clock: float) -> void:
	var turn := floorf(clock * 12.0) * 0.37
	for i in 2:
		var axis := Vector2.from_angle(turn + i * PI)
		var at := center + axis * 18.0
		canvas.draw_polyline(PackedVector2Array([at - Vector2(4, 9), at + Vector2(3, -3), at - Vector2(2, 0),
			at + Vector2(5, 7)]), Color(GOLD if i else CORE, 0.84), 1.8, true)

static func draw_emblem(canvas: CanvasItem, center: Vector2, radius: float, opacity := 1.0) -> void:
	var ring := Color(GOLD, opacity * 0.78)
	canvas.draw_arc(center, radius, 0.0, TAU, 32, ring, maxf(1.2, radius * 0.075), true)
	for i in 4:
		var axis := Vector2.from_angle(PI * (0.25 + i * 0.50))
		canvas.draw_line(center + axis * radius * 0.75, center + axis * radius * 1.11, ring, 1.8, true)
	var path := PackedVector2Array([center + Vector2(0.28, -0.71) * radius,
		center + Vector2(-0.28, -0.04) * radius, center + Vector2(0.15, -0.04) * radius,
		center + Vector2(-0.27, 0.70) * radius])
	canvas.draw_polyline(path, Color(GOLD, opacity * 0.42), radius * 0.24, true)
	canvas.draw_polyline(path, Color(CORE, opacity), maxf(1.0, radius * 0.095), true)
