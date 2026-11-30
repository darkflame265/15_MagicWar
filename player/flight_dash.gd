class_name FlightDash
extends RefCounted

const DURATION := 0.18
const SPEED := 1000.0
const COOLDOWN := 1.35

var ready_at := 0.0
var remaining := 0.0
var direction := Vector2.ZERO
var started_at := -INF
var origin := Vector2.ZERO

func try_start(movement: Vector2, point: Vector2, clock: float) -> bool:
	if movement == Vector2.ZERO or clock < ready_at or remaining > 0.0:
		return false
	direction = movement.normalized()
	remaining = DURATION
	ready_at = clock + COOLDOWN
	started_at = clock
	origin = point
	return true

func consume(delta: float) -> float:
	var step := minf(remaining, delta)
	remaining -= step
	return step

func cancel() -> void:
	remaining = 0.0
	started_at = -INF

func draw(canvas: CanvasItem, point: Vector2, clock: float) -> void:
	var age := clock - started_at
	if age >= 0.24:
		return
	var fade := 1.0 - age / 0.24
	var ink := Color("#a2f3ff")
	canvas.draw_arc(origin, 15.0 + age * 100.0, 0.0, TAU, 24, Color(ink, fade * 0.63), 2.0, true)
	for i in range(1, 5):
		var weight := i * 0.16
		var ghost := point.lerp(origin, weight)
		var radius := 19.0 - i * 2.0
		canvas.draw_colored_polygon(PackedVector2Array([ghost + Vector2.UP * radius, ghost + Vector2.RIGHT * radius, ghost + Vector2.DOWN * radius, ghost + Vector2.LEFT * radius]), Color(ink, fade * (1.0 - weight) * 0.44))
