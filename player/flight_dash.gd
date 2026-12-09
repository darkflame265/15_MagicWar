class_name FlightDash
extends RefCounted

const DURATION := 0.18
const SPEED := 1000.0
const COOLDOWN := 0.5

var ready_at := 0.0
var remaining := 0.0
var direction := Vector2.ZERO
# Input history is independent of aim, pose, inertia and dash motion.
var last_move_direction := Vector2.DOWN
var started_at := -INF
var origin := Vector2.ZERO
# Duration spent dashing in the current physics tick, including the final partial tick.
var protected_time := 0.0

func remember_movement(movement: Vector2) -> void:
	if movement.is_finite() and not movement.is_zero_approx():
		last_move_direction = movement.normalized()

# Movement keys always win. A coincident cursor uses the last movement input.
# Direction resolution is separate from the existing movement/cooldown logic.
static func resolve_direction(movement: Vector2, last_move: Vector2, cursor_offset: Vector2, stationary_mode: String) -> Vector2:
	if movement.is_finite() and not movement.is_zero_approx():
		return movement.normalized()
	if stationary_mode == "mouse" and cursor_offset.is_finite() and not cursor_offset.is_zero_approx():
		return cursor_offset.normalized()
	return last_move.normalized() if last_move.is_finite() and not last_move.is_zero_approx() else Vector2.DOWN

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
	remaining = maxf(0.0,remaining-step)
	protected_time = step
	return step

func cancel() -> void:
	protected_time = 0.0
	remaining = 0.0
	started_at = -INF

func protection(delta: float) -> float:
	return clampf(protected_time/maxf(delta,0.000001),0.0,1.0)

func finish_tick() -> void:
	protected_time = 0.0

func draw(canvas: CanvasItem, clock: float) -> void:
	var age := clock - started_at
	if age >= 0.24:
		return
	var fade := 1.0 - age / 0.24
	var ink := Color("#a2f3ff")
	canvas.draw_arc(origin, 15.0 + age * 100.0, 0.0, TAU, 24, Color(ink, fade * 0.63), 2.0, true)
