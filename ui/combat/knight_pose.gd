class_name KnightPose
extends RefCounted

const ATLAS := preload("res://art/units/troops/royal_knight_atlas.webp")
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
		team: int, rotation: float, hit: float, empowered := false, batch: RefCounted = null) -> void:
	var brightness := 1.0 + hit * 0.40
	if empowered:
		if batch != null:
			batch.flush(canvas)
		for i in 8:
			var offset := Vector2.from_angle(float(i) * TAU / 8.0) * 1.8
			_draw_cell(canvas, point + offset, facing, pose, team, rotation, Color(1.0, 0.72, 0.23, 0.28),batch,true)
	var tint := Color(brightness * 1.16, brightness * 1.04, brightness * 0.78) if empowered else Color(brightness, brightness, brightness)
	_draw_cell(canvas, point, facing, pose, team, rotation, tint,batch,empowered)
	if batch != null:
		batch.flush(canvas)

static func draw_pursuit_dash(canvas: CanvasItem, point: Vector2, axis: Vector2, origin: Vector2, team: int, empowered := false) -> void:
	var ink := Color("#ffcf65") if empowered else (Color("#d3e4f9") if team == 0 else Color("#ffe4be"))
	for i in range(3, 0, -1):
		var distance := minf(origin.distance_to(point), 18.0 * i)
		if distance < 3.0:
			continue
		_draw_cell(canvas, point - axis * distance, axis, Pose.EVADE, team, axis.x * 0.15,
			Color(ink, 0.35 / float(i)))
	var side := axis.orthogonal()
	for i in range(-1, 2):
		var start := point - axis * 15.0 + side * float(i) * 11.0
		canvas.draw_line(start, start - axis * (30.0 + 8.0 * absf(float(i))), Color(ink, 0.48), 1.5, true)

static func draw_thrust_warning(canvas: CanvasItem, origin: Vector2, endpoint: Vector2, color: Color, locked: bool, progress: float, half_width: float) -> void:
	if origin.is_equal_approx(endpoint):
		return
	var direction := origin.direction_to(endpoint)
	var side := direction.orthogonal()*half_width
	var ink := Color("#ff9b85") if locked else color
	var shape := PackedVector2Array([origin+side,endpoint+side,endpoint-side,origin-side])
	canvas.draw_colored_polygon(shape,Color(ink,0.10+progress*0.12))
	canvas.draw_polyline(PackedVector2Array([origin+side,endpoint+side,endpoint-side,origin-side,origin+side]),Color(ink,0.45+progress*0.35),1.5,true)
	canvas.draw_line(origin,endpoint,Color(ink,0.60),1.5,true)

static func draw_iron_will_ground(canvas: CanvasItem, point: Vector2, clock: float, started: float) -> void:
	var age := maxf(0.0, clock - started)
	var gold := Color("#ffc45c")
	var pulse := 0.5 + 0.5 * sin(age * 8.0)
	canvas.draw_circle(point, 29.0, Color(gold, 0.07 + pulse * 0.04))
	canvas.draw_arc(point, 28.0, 0.0, TAU, 40, Color(gold, 0.58 + pulse * 0.22), 1.7, true)
	for i in 8:
		var angle := float(i) * TAU / 8.0
		var axis := Vector2.from_angle(angle)
		canvas.draw_line(point + axis * 23.0, point + axis * 30.0, Color(gold, 0.75), 1.4, true)
	if age < 0.42:
		var progress := age / 0.42
		var fade := 1.0 - progress
		canvas.draw_arc(point, lerpf(20.0, 105.0, progress), 0.0, TAU, 48, Color(gold, fade * 0.9), 2.8, true)
		canvas.draw_arc(point, lerpf(12.0, 66.0, progress), 0.0, TAU, 40, Color("#fff3cf", fade * 0.75), 1.5, true)
	for i in 6:
		var phase := fposmod(age * 1.4 + float(i) / 6.0, 1.0)
		var angle := float(i) * TAU / 6.0 + age * 0.55
		var particle := point + Vector2.from_angle(angle) * 24.0 - Vector2(0, phase * 42.0)
		canvas.draw_circle(particle, 1.4 + (1.0 - phase), Color(gold, sin(phase * PI) * 0.8))

static func draw_iron_will_status(canvas: CanvasItem, point: Vector2, clock: float, until: float) -> void:
	var center := point + Vector2(0, -58.0)
	var amount := clampf((until - clock) / 3.0, 0.0, 1.0)
	var gold := Color("#ffcf65")
	canvas.draw_circle(center, 8.0, Color("#30251ee8"), true, -1.0, true)
	canvas.draw_arc(center, 7.0, -PI * 0.5, -PI * 0.5 + TAU * amount, 24, gold, 1.7, true)
	var shield := PackedVector2Array([center + Vector2(-3,-3), center + Vector2(3,-3), center + Vector2(3,1), center + Vector2(0,4), center + Vector2(-3,1)])
	canvas.draw_colored_polygon(shield, gold)

static func grip_point(point: Vector2, facing: Vector2, pose: Pose, rotation: float) -> Vector2:
	var sector := _sector(facing)
	return _pose_transform(point, sector, rotation) * GRIP[pose][COLUMNS[sector]]

static func _sector(facing: Vector2) -> int:
	return posmod(roundi(facing.angle() / (PI * 0.25)), 8)

static func _pose_transform(point: Vector2, sector: int, rotation: float) -> Transform2D:
	var mirror := -1.0 if sector in [3, 4, 5] else 1.0
	var lean := -0.14 if sector == 5 else (0.14 if sector == 7 else 0.0)
	return Transform2D(rotation + lean, Vector2(mirror, 1.0), 0.0, point)

static func _draw_cell(canvas: CanvasItem, point: Vector2, facing: Vector2, pose: Pose, team: int, rotation: float, ink: Color, batch: RefCounted = null, ordered_overlap := false) -> void:
	var sector := _sector(facing)
	var transform := _pose_transform(point, sector, rotation)
	var row := int(pose) + (4 if team == 0 else 0)
	var region := Rect2(Vector2(COLUMNS[sector], row) * CELL, CELL)
	if batch != null:
		batch.add_sprite(canvas,ATLAS,BODY,region,transform,ink,ordered_overlap)
		return
	canvas.draw_set_transform_matrix(transform)
	canvas.draw_texture_rect_region(ATLAS, BODY, region, ink)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
