class_name KnightPose
extends RefCounted

const ATLAS := preload("res://art/troops/royal_knight_atlas.webp")
const CELL := Vector2(192, 192)
const BODY := Rect2(-34, -51, 68, 68)
const COLUMNS := [2, 1, 0, 1, 2, 3, 3, 3]
# The glove position relative to the ground anchor for each painted pose and direction.
const GRIP := [
	[Vector2(1.1, -10.4), Vector2(9.6, -12.4), Vector2(14.9, -13.1), Vector2(5.6, -12.0)],
	[Vector2(1.6, -15.6), Vector2(11.4, -15.6), Vector2(15.6, -14.7), Vector2(6.0, -16.2)],
	[Vector2(-12.3, -30.0), Vector2(-8.9, -29.0), Vector2(-3.3, -27.0), Vector2(12.5, -30.0)],
	[Vector2(-8.9, -10.2), Vector2(-2.5, -12.2), Vector2(15.4, -14.9), Vector2(12.3, -12.2)],
]

enum Pose { IDLE, STEP, BRACE, EVADE }

static func draw_body(canvas: CanvasItem, point: Vector2, facing: Vector2, pose: Pose,
		team: int, rotation: float, hit: float) -> void:
	var brightness := 1.0 + hit * 0.40
	_draw_cell(canvas, point, facing, pose, team, rotation, Color(brightness, brightness, brightness))

static func draw_dodge(canvas: CanvasItem, point: Vector2, dodge: KnightDodge, team: int, clock: float) -> void:
	var age := clock - dodge.started_at
	if age >= 0.22:
		return
	var fade := 1.0 - age / 0.22
	var ink := Color("#d3e4f9") if team == 0 else Color("#ffe4be")
	for i in 2:
		var distance := minf(dodge.origin.distance_to(point), 15.0 + 21.0 * i)
		_draw_cell(canvas, point - dodge.axis * distance, dodge.axis, Pose.EVADE, team, 0.0,
			Color(ink, fade * (0.32 if i == 0 else 0.20)))
	var towards := dodge.axis
	var side := towards.orthogonal()
	for i in 3:
		var start := point + side * (i - 1) * 12.0 - towards * (7.0 + i * 5.0)
		canvas.draw_line(start, start - towards * (15.0 + fade * 23.0), Color(ink, fade * 0.64), 1.6, true)
	if dodge.remaining <= 0.0:
		canvas.draw_arc(point + Vector2(0, 8), 10.0 + age * 36.0, towards.angle() - 1.05, towards.angle() + 1.05,
			12, Color(ink, fade * 0.56), 1.55, true)

static func draw_cooldown(canvas: CanvasItem, point: Vector2, dodge: KnightDodge, clock: float) -> void:
	if clock >= dodge.ready_at:
		return
	var center := point + Vector2(0, -54.0)
	var amount := clampf(1.0 - (dodge.ready_at - clock) / KnightDodge.COOLDOWN, 0.03, 1.0)
	var light := Color("#e6b475")
	canvas.draw_circle(center, 8.1, Color("#111626e8"), true, -1.0, true)
	canvas.draw_arc(center, 6.4, 0.0, TAU, 20, Color(light, 0.32), 1.6, true)
	canvas.draw_arc(center, 6.4, -PI * 0.5, -PI * 0.5 + amount * TAU, 20, light, 2.1, true)

static func grip_point(point: Vector2, facing: Vector2, pose: Pose, rotation: float) -> Vector2:
	var sector := _sector(facing)
	return _pose_transform(point, sector, rotation) * GRIP[pose][COLUMNS[sector]]

static func _sector(facing: Vector2) -> int:
	return posmod(roundi(facing.angle() / (PI * 0.25)), 8)

static func _pose_transform(point: Vector2, sector: int, rotation: float) -> Transform2D:
	var mirror := -1.0 if sector in [3, 4, 5] else 1.0
	var lean := -0.14 if sector == 5 else (0.14 if sector == 7 else 0.0)
	return Transform2D(rotation + lean, Vector2(mirror, 1.0), 0.0, point)

static func _draw_cell(canvas: CanvasItem, point: Vector2, facing: Vector2, pose: Pose, team: int, rotation: float, ink: Color) -> void:
	var sector := _sector(facing)
	canvas.draw_set_transform_matrix(_pose_transform(point, sector, rotation))
	var row := int(pose) + (4 if team == 0 else 0)
	canvas.draw_texture_rect_region(ATLAS, BODY, Rect2(Vector2(COLUMNS[sector], row) * CELL, CELL), ink)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
