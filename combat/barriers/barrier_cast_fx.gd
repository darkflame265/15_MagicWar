class_name BarrierCastFx
extends RefCounted

const ARRIVAL_TIME := 0.15
const READY_FLASH_TIME := 0.22
const TIMER_OFFSET := Vector2(0.0, -28.0)
const HEX_NEIGHBORS := [Vector2.ZERO, Vector2(0, -16.45), Vector2(-14.25, -8.23), Vector2(-14.25, 8.23), Vector2(0, 16.45)]

static var _hexagons: Array[PackedVector2Array] = []
static var _hex_edges: Array[PackedVector2Array] = []

static func _cache_hexagons() -> void:
	if not _hexagons.is_empty():
		return
	for center in HEX_NEIGHBORS:
		var points := PackedVector2Array()
		for corner in 6:
			points.append(center + Vector2.from_angle(corner * TAU / 6.0) * 9.5)
		_hexagons.append(points)
		var outline := points.duplicate()
		outline.append(points[0])
		_hex_edges.append(outline)

static func draw_impact_cells(canvas: CanvasItem, contact: Vector2, outward: Vector2, age: float, ink: Color) -> void:
	_cache_hexagons()
	canvas.draw_set_transform(contact - outward * 12.0, outward.angle())
	for index in _hexagons.size():
		var delay := 0.0 if index == 0 else 0.10 + (index - 1) * 0.04
		if age < delay:
			continue
		var fade := (1.0 - age) / (1.0 - delay)
		var tint := ink.lerp(Color.WHITE, fade * 0.82) if index == 0 else ink
		canvas.draw_colored_polygon(_hexagons[index], Color(tint, fade * (0.52 if index == 0 else 0.26)))
		canvas.draw_polyline(_hex_edges[index], Color(tint, fade * (1.0 if index == 0 else 0.86)), 1.7, true)
	canvas.draw_set_transform(Vector2.ZERO)

static func draw_shatter_cell(canvas: CanvasItem, point: Vector2, angle: float, scale: float, ink: Color, fade: float) -> void:
	_cache_hexagons()
	canvas.draw_set_transform(point, angle, Vector2.ONE * scale)
	canvas.draw_colored_polygon(_hexagons[0], Color(ink, fade * 0.52))
	canvas.draw_polyline(_hex_edges[0], Color(ink.lerp(Color.WHITE, 0.4), fade), 2.0, true)
	canvas.draw_set_transform(Vector2.ZERO)

static func ward_ink(team: int) -> Color:
	return Color("#8ceaff") if team == 0 else Color("#ff9aba")

static func draw_seed(canvas: CanvasItem, caster: Vector2, target: Vector2, progress: float, ink: Color, initial_offset := 13.0) -> void:
	var direction := caster.direction_to(target)
	var start := caster + direction * minf(initial_offset, caster.distance_to(target) * 0.24)
	var head := start.lerp(target, pow(clampf(progress, 0.0, 1.0), 1.20))
	var tail := head.move_toward(start, 90.0)
	var glint := clampf(1.0 - progress * 2.8, 0.0, 1.0)
	if glint > 0.0:
		canvas.draw_arc(start, 5.0 + progress * 13.0, 0, TAU, 14, Color(ink, glint * 0.88), 2.0, true)
	if head.distance_squared_to(tail) > 0.1:
		canvas.draw_line(tail, head, Color(ink, 0.30), 4.5, true)
		canvas.draw_line(tail.lerp(head, 0.42), head, Color(ink, 0.80), 1.7, true)
	canvas.draw_circle(head, 6.7, Color(ink, 0.28), true, -1.0, true)
	canvas.draw_circle(head, 4.0, ink, true, -1.0, true)
	canvas.draw_circle(head, 1.9, Color.WHITE, true, -1.0, true)

static func draw_arrival(canvas: CanvasItem, wall: BarrierSystem.Wall, age: float, ink: Color) -> void:
	var progress := clampf(age / ARRIVAL_TIME, 0.0, 1.0)
	var flash := 1.0 - progress
	var center := wall.midpoint()
	var half := wall.length * 0.5
	var distance := half * lerpf(0.04, 1.0, progress)
	var width := minf(26.0, half * 0.44)
	var left := _path_span(wall.points, half - distance, minf(half, half - distance + width))
	var right := _path_span(wall.points, maxf(half, half + distance - width), half + distance)
	for pulse in [left, right]:
		if pulse.size() >= 2:
			canvas.draw_polyline(pulse, Color(ink, flash * 0.52), 13.0, true)
			canvas.draw_polyline(pulse, Color(Color.WHITE, flash * 0.92), 3.0, true)
	canvas.draw_arc(center, 5.0 + progress * 23.0, 0, TAU, 20, Color(ink, flash), 2.4, true)
	canvas.draw_circle(center, 4.8 * flash, Color(Color.WHITE, flash), true, -1.0, true)
	var tail := center.move_toward(wall.cast_origin, 90.0)
	if center.distance_squared_to(tail) > 0.1:
		canvas.draw_line(tail, center, Color(ink, flash * 0.26), 3.0, true)

static func _path_span(points: PackedVector2Array, start: float, finish: float) -> PackedVector2Array:
	var walked := 0.0
	var revealed := PackedVector2Array()
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var segment := a.distance_to(b)
		if segment <= 0.001:
			continue
		var next := walked + segment
		if next > start and walked < finish:
			if revealed.is_empty():
				revealed.append(a.lerp(b, clampf((start - walked) / segment, 0.0, 1.0)))
			revealed.append(a.lerp(b, clampf((finish - walked) / segment, 0.0, 1.0)))
		if next >= finish:
			break
		walked = next
	return revealed
