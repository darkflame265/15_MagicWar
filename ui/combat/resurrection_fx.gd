class_name ResurrectionFx
extends RefCounted

const VIOLET := Color("#b686f5")
const JADE := Color("#93f5cd")
const PALE := Color("#ebdfff")
const RING_DURATION := 0.56
const RECOVERY_DURATION := 0.62
const PRIEST_RELEASE := 0.58

var _from := Vector2.ZERO
var _center := Vector2.ZERO
var _cast_at := -INF

func cast(origin: Vector2, center: Vector2, clock: float) -> void:
	_from = origin
	_center = center
	_cast_at = clock

func draw(canvas: CanvasItem, clock: float) -> void:
	var age := clock - _cast_at
	if age >= RING_DURATION:
		return
	var fade := 1.0 - age / RING_DURATION
	var radius := BattleSpells.REVIVE_RADIUS
	var sweep := smoothstep(0.0, 0.29, age)
	canvas.draw_arc(_center, radius, 0.0, TAU, 64, Color(VIOLET, fade * 0.32), 7.0, true)
	canvas.draw_arc(_center, radius, -PI * 0.5, -PI * 0.5 + TAU * maxf(sweep, 0.03), 64, Color(PALE, fade * 0.85), 2.7, true)
	canvas.draw_arc(_center, radius - 9.0, 0.0, TAU, 64, Color(VIOLET, fade * 0.48), 1.2, true)
	for i in 8:
		var axis := Vector2.from_angle(i * TAU / 8.0)
		var root := _center + axis * (radius - 8.0)
		canvas.draw_line(root, root + axis * (11.0 + sweep * 5.0), Color(JADE, fade), 1.9, true)
	if age < 0.25:
		var aim := _from.direction_to(_center)
		var origin := _from + aim * 22.0
		draw_emblem(canvas, origin, lerpf(25.0, 8.0, age / 0.25), 1.0 - age / 0.25)

static func draw_reticle(canvas: CanvasItem, font: Font, center: Vector2, count: int, valid: bool) -> void:
	var ink := (VIOLET if count > 0 else Color("#85749e")) if valid else Color("#ef8a9d")
	var radius := BattleSpells.REVIVE_RADIUS
	canvas.draw_arc(center, radius, 0.0, TAU, 72, Color(ink, 0.86), 1.9, true)
	for i in 4:
		var axis := Vector2.from_angle(i * TAU / 4.0)
		canvas.draw_line(center + axis * (radius - 10.0), center + axis * (radius + 4.0), ink, 2.1, true)
	var label := "REVIVE %d" % count if valid else "OUT OF RANGE"
	var label_at := center + Vector2(14.0, -14.0)
	canvas.draw_string_outline(font, label_at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 4, Color("#151124"))
	canvas.draw_string(font, label_at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, JADE if count > 0 else ink)

static func draw_priest_cast(canvas: CanvasItem, lantern: Vector2, grave: Vector2, progress: float) -> void:
	canvas.draw_circle(lantern, 3.5 + progress * 2.0, Color(JADE, 0.18 + progress * 0.28), true, -1.0, true)
	canvas.draw_circle(lantern, 1.7 + progress, Color(JADE, 0.55 + progress * 0.40), true, -1.0, true)
	if progress < PRIEST_RELEASE:
		return
	var flight := inverse_lerp(PRIEST_RELEASE, 1.0, progress)
	var foot := grave + Vector2(0.0, 8.0)
	for index in range(6, -1, -1):
		var tail := maxf(0.0, flight - index * 0.053)
		var ember := lantern.lerp(foot, tail) + Vector2.UP * (sin(tail * PI) * 19.0)
		canvas.draw_circle(ember, 3.0 - index * 0.33, Color(JADE, 0.95 - index * 0.115), true, -1.0, true)
	var ring := smoothstep(0.48, 1.0, flight)
	canvas.draw_set_transform(foot, 0.0, Vector2(1.0, 0.48))
	canvas.draw_arc(Vector2.ZERO, 14.0, -PI * 0.5, -PI * 0.5 + TAU * maxf(0.02, ring), 20, Color(JADE, ring * 0.86), 2.0, true)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

static func draw_rise(canvas: CanvasItem, point: Vector2, progress: float) -> void:
	var fade := 1.0 - progress
	var y := point + Vector2(0.0, 9.0)
	canvas.draw_set_transform(y, 0.0, Vector2(1.0, 0.48))
	canvas.draw_arc(Vector2.ZERO, 13.0 + progress * 11.0, 0.0, TAU, 24, Color(JADE, fade * 0.82), 2.8, true)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	for i in 7:
		var direction := Vector2.from_angle(i * TAU / 7.0 + 0.6)
		var dust := y + direction * (7.0 + progress * (15.0 + i % 3 * 4.0)) * Vector2(1.0, 0.5)
		dust.y -= sin(progress * PI) * (8.0 + i % 4 * 4.0)
		canvas.draw_circle(dust, (2.7 - progress * 1.5), Color("#b79b78", fade * 0.76))
	for i in 3:
		var spark := y + Vector2(-12.0 + i * 12.0, -progress * (22.0 + i * 8.0))
		canvas.draw_line(spark, spark + Vector2(1.0, -6.0), Color(JADE, fade * 0.85), 1.75, true)

static func draw_recovery(canvas: CanvasItem, foot: Vector2, body_radius: float, age: float) -> void:
	if age < 0.0 or age >= RECOVERY_DURATION:
		return
	var progress := age / RECOVERY_DURATION
	var fade := 1.0 - progress
	var radius := body_radius * lerpf(0.75, 1.95, ease(progress, 0.50))
	canvas.draw_set_transform(foot, 0.0, Vector2(1.0, 0.51))
	canvas.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, Color(VIOLET, fade * 0.82), 3.3, true)
	canvas.draw_arc(Vector2.ZERO, radius - 3.0, 0.0, TAU, 24, Color(PALE, fade * 0.66), 1.4, true)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	for index in 4:
		var point := foot + Vector2((float(index) - 1.5) * body_radius * 0.52, -progress * (28.0 + 5.0 * index))
		canvas.draw_circle(point, lerpf(2.5, 0.8, progress), Color(PALE, fade * 0.80), true)

static func draw_emblem(canvas: CanvasItem, center: Vector2, radius: float, opacity := 1.0) -> void:
	var ring := Color(VIOLET, opacity * 0.74)
	canvas.draw_arc(center, radius, TAU * 0.06, TAU * 0.44, 20, ring, maxf(1.0, radius * 0.06), true)
	canvas.draw_arc(center, radius, TAU * 0.56, TAU * 0.94, 20, ring, maxf(1.0, radius * 0.06), true)
	var silhouette := PackedVector2Array([center + Vector2(-0.53, 0.60) * radius,
		center + Vector2(-0.44, -0.19) * radius, center + Vector2(-0.23, -0.42) * radius,
		center + Vector2(0.22, -0.42) * radius, center + Vector2(0.43, -0.18) * radius,
		center + Vector2(0.53, 0.60) * radius])
	canvas.draw_polygon(silhouette, PackedColorArray([Color(VIOLET.darkened(0.36), opacity), Color(VIOLET, opacity),
		Color(PALE, opacity), Color(PALE, opacity), Color(VIOLET, opacity), Color(VIOLET.darkened(0.36), opacity)]))
	var path := PackedVector2Array([center + Vector2(-0.21, -0.02) * radius, center + Vector2(0, -0.25) * radius,
		center + Vector2(0.21, -0.02) * radius])
	canvas.draw_polyline(path, Color(JADE, opacity), maxf(1.0, radius * 0.092), true)
	canvas.draw_line(center + Vector2(0, -0.23) * radius, center + Vector2(0, 0.27) * radius,
		Color(JADE, opacity), maxf(1.0, radius * 0.092), true)
