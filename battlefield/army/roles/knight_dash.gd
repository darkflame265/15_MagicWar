extends RefCounted
# Pursuit dash and its pause are independent of projectile dodge.
const SPEED := 1000.0
const DURATION := 0.18
const REACH := SPEED * DURATION
const COOLDOWN := 0.80
var remaining := 0.0
var started_at := -INF
var ready_at := 0.0
var origin := Vector2.ZERO
var axis := Vector2.ZERO

func stop(clock: float) -> void:
	if remaining > 0.001:
		ready_at = maxf(ready_at, clock + COOLDOWN)
	remaining = 0.0
	started_at = -INF

func step(from: Vector2, goal: Vector2, delta: float, clock: float) -> Vector2:
	var gap := from.distance_to(goal)
	if delta <= 0.0:
		return from
	if gap <= 0.01:
		stop(clock)
		return from
	if remaining <= 0.001:
		if clock + 0.000001 < ready_at:
			return from
		origin = from
		started_at = clock
		remaining = REACH
	axis = from.direction_to(goal)
	var distance := minf(gap, minf(remaining, SPEED * delta))
	remaining -= distance
	if remaining <= 0.001 or distance >= gap - 0.001:
		remaining = 0.0
		ready_at = clock + COOLDOWN
	return from + axis * distance
