class_name BarrierCastFx
extends RefCounted

const ARRIVAL_TIME := 0.15
const READY_FLASH_TIME := 0.22
const TIMER_OFFSET := Vector2(0.0, -24.0)

static func ward_ink(team: int) -> Color:
	return Color("#8ceaff") if team == 0 else Color("#ff9aba")

static func draw_seed(canvas: CanvasItem, caster: Vector2, target: Vector2, progress: float, ink: Color) -> void:
	var direction := caster.direction_to(target)
	var start := caster + direction * minf(13.0, caster.distance_to(target) * 0.24)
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
