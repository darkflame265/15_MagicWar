class_name FlightDash
extends RefCounted

const DURATION := 0.18
const SPEED := 1000.0
const COOLDOWN := 0.5
const END_GRACE := 0.08
const INPUT_BUFFER := 0.10
const CORNER_LIMIT := 8.0

var ready_at := 0.0
var remaining := 0.0
var direction := Vector2.ZERO
# Input history is independent of aim, pose, inertia and dash motion.
var last_move_direction := Vector2.DOWN
var started_at := -INF
var origin := Vector2.ZERO
# Protected prefix of the current physics tick (dash plus end grace).
var protected_time := 0.0
var grace_remaining := 0.0
var corner_remaining := CORNER_LIMIT
var buffered_direction := Vector2.ZERO
var buffered_until := -INF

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
	clear_buffer()
	direction = movement.normalized()
	remaining = DURATION
	grace_remaining = 0.0
	corner_remaining = CORNER_LIMIT
	ready_at = clock + COOLDOWN
	started_at = clock
	origin = point
	return true

# Only a fresh press near the cooldown deadline can be queued.
func request(movement: Vector2, point: Vector2, clock: float) -> bool:
	if try_start(movement,point,clock):
		return true
	if movement.is_finite() and not movement.is_zero_approx() and remaining <= 0.0 and ready_at > clock and ready_at-clock <= INPUT_BUFFER+0.000001:
		buffered_direction=movement.normalized()
		buffered_until=clock+INPUT_BUFFER
	return false

func clear_buffer() -> void:
	buffered_direction=Vector2.ZERO
	buffered_until=-INF

func try_buffered(point: Vector2, clock: float, delta: float) -> bool:
	if buffered_direction==Vector2.ZERO:
		return false
	# A cooldown ending between ticks is serviced on the next physics tick.
	if ready_at>buffered_until+0.000001 or clock>buffered_until+delta+0.000001:
		clear_buffer()
		return false
	if clock<ready_at or remaining>0.0:
		return false
	return try_start(buffered_direction,point,clock)

func consume(delta: float) -> float:
	var step := minf(remaining, delta)
	remaining = maxf(0.0,remaining-step)
	if step>0.0 and remaining<=0.000001:
		remaining=0.0
		grace_remaining=END_GRACE
	var grace_step:=minf(grace_remaining,maxf(0.0,delta-step))
	grace_remaining=maxf(0.0,grace_remaining-grace_step)
	protected_time = step+grace_step
	return step

# A blocked dash keeps only the actual travelled protection in this tick.
func interrupt(travelled: float) -> void:
	cancel()
	protected_time=maxf(0.0,travelled)

func cancel() -> void:
	clear_buffer()
	protected_time = 0.0
	grace_remaining = 0.0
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
