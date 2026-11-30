class_name BattleSteering
extends RefCounted

static func seek(position: Vector2, destination: Vector2, speed: float, arrival_radius: float) -> Vector2:
	var offset := destination - position
	return offset.normalized() * speed * clampf(offset.length() / arrival_radius, 0.0, 1.0)

static func accelerate(current: Vector2, desired: Vector2, acceleration: float, delta: float) -> Vector2:
	return current.move_toward(desired, acceleration * delta)

static func keep_range(position: Vector2, target: Vector2, ideal: float, tolerance: float) -> Vector2:
	var offset := target - position
	var error := offset.length() - ideal
	if absf(error) <= tolerance:
		return Vector2.ZERO
	return offset.normalized() * clampf((error - signf(error) * tolerance) / 110.0, -1.0, 1.0)
