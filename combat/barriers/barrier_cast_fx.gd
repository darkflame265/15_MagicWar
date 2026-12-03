class_name BarrierCastFx
extends RefCounted

const ARRIVAL_TIME := 0.15
const READY_FLASH_TIME := 0.22
const TIMER_OFFSET := Vector2(0.0, -28.0)
const WARD_CELL_COUNT := 7
const WARD_CELL_RADIUS := 10.5
const WARD_OPEN_TIME := 0.15
const WARD_CLOSE_TIME := 0.24
const WARD_RIPPLE_TIME := 0.25
const SHIELD_RIPPLE_CELLS := [Vector2.ZERO, Vector2(0, -16.45), Vector2(-14.25, -8.23), Vector2(-14.25, 8.23), Vector2(0, 16.45)]
const BASE_CELL_RADIUS := 9.5

static var _hexagon := PackedVector2Array()
static var _hex_edge := PackedVector2Array()

static func _cache_hexagons() -> void:
	if not _hexagon.is_empty():
		return
	for corner in 6:
		_hexagon.append(Vector2.from_angle(corner * TAU / 6.0) * BASE_CELL_RADIUS)
	_hex_edge = _hexagon.duplicate()
	_hex_edge.append(_hexagon[0])

static func draw_impact_cells(canvas: CanvasItem, contact: Vector2, outward: Vector2, age: float, ink: Color) -> void:
	_cache_hexagons()
	var angle := outward.angle()
	var origin := contact - outward * 12.0
	for index in SHIELD_RIPPLE_CELLS.size():
		var delay := 0.0 if index == 0 else 0.10 + (index - 1) * 0.04
		if age < delay:
			continue
		var fade := (1.0 - age) / (1.0 - delay)
		var tint := ink.lerp(Color.WHITE, fade * 0.82) if index == 0 else ink
		canvas.draw_set_transform(origin + SHIELD_RIPPLE_CELLS[index].rotated(angle), angle)
		canvas.draw_colored_polygon(_hexagon, Color(tint, fade * (0.52 if index == 0 else 0.26)))
		canvas.draw_polyline(_hex_edge, Color(tint, fade * (1.0 if index == 0 else 0.86)), 1.7, true)
	canvas.draw_set_transform(Vector2.ZERO)

static func draw_ward(canvas: CanvasItem, wall: BarrierSystem.Wall, clock: float, ink: Color) -> void:
	_cache_hexagons()
	var age := clock - wall.deploy_at
	var time_left := wall.expires_at - clock
	var health := clampf(wall.hp / wall.max_hp, 0.0, 1.0)
	var center := wall.points[wall.points.size() >> 1]
	var outline_alpha := smoothstep(0.0, WARD_CLOSE_TIME, time_left)
	canvas.draw_polyline(wall.points, Color(ink, 0.19 * outline_alpha), 13.0, true)
	canvas.draw_polyline(wall.points, Color(ink, 0.51 * outline_alpha), 2.2, true)
	var middle_cell := (WARD_CELL_COUNT - 1) * 0.5
	for index in WARD_CELL_COUNT:
		var distance_from_center := absf(float(index) - middle_cell) / middle_cell
		var opening := smoothstep(0.0, 0.065, age - distance_from_center * (WARD_OPEN_TIME - 0.065))
		var closing := smoothstep(0.0, 0.11, time_left - distance_from_center * (WARD_CLOSE_TIME - 0.11))
		var opacity := opening * closing
		if opacity < 0.01:
			continue
		# Keep the visible cell centers on the collision curve, even when it follows its target.
		var sample := float(index + 1) * float(wall.points.size() - 1) / float(WARD_CELL_COUNT + 1)
		var segment := mini(floori(sample), wall.points.size() - 2)
		var point := wall.points[segment].lerp(wall.points[segment + 1], sample - segment)
		var tangent := wall.points[maxi(0, segment - 1)].direction_to(wall.points[segment + 1])
		var ripple := 0.0
		for hit in wall.ward_hits:
			var distance := point.distance_to(center + Vector2(hit.x, hit.y))
			var local_age := clock - hit.z - distance * 0.003
			if local_age >= 0.0:
				ripple = maxf(ripple, (1.0 - clampf(local_age / WARD_RIPPLE_TIME, 0.0, 1.0))
					* (1.0 - smoothstep(5.0, 51.0, distance)))
		var tint := ink.lerp(Color.WHITE, ripple * 0.82 + (1.0 - opening) * 0.14)
		var scale := Vector2(1.0, 1.42) * (WARD_CELL_RADIUS / BASE_CELL_RADIUS) * lerpf(0.86, 1.0, opening)
		canvas.draw_set_transform(point, tangent.angle(), scale)
		canvas.draw_colored_polygon(_hexagon, Color(tint, opacity * (0.11 + ripple * 0.36)))
		canvas.draw_polyline(_hex_edge, Color(tint, opacity * (0.76 + ripple * 0.24)), 1.5, true)
		if health < 0.55 and (index % 2 == 0 or health < 0.25):
			canvas.draw_line(Vector2(-3, -5), Vector2(1, -1), Color(tint, opacity * (1.0 - health)), 1.3, true)
			canvas.draw_line(Vector2(1, -1), Vector2(-1, 4), Color(tint, opacity * (1.0 - health)), 1.3, true)
	canvas.draw_set_transform(Vector2.ZERO)

static func draw_shatter_cell(canvas: CanvasItem, point: Vector2, angle: float, scale: float, ink: Color, fade: float) -> void:
	_cache_hexagons()
	canvas.draw_set_transform(point, angle, Vector2.ONE * scale)
	canvas.draw_colored_polygon(_hexagon, Color(ink, fade * 0.52))
	canvas.draw_polyline(_hex_edge, Color(ink.lerp(Color.WHITE, 0.4), fade), 2.0, true)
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
