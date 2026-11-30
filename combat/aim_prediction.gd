class_name AimPrediction
extends RefCounted

# Intersect the observed linear motion with the expanding projectile travel radius.
static func intercept(origin: Vector2, target: Vector2, velocity: Vector2, speed: float, delay: float, lifetime: float, muzzle_offset: float, bounds := Rect2()) -> Vector2:
	var relative := target + velocity * delay - origin
	if relative.length_squared() < 0.0001:
		return Vector2.INF
	var a := velocity.length_squared() - speed * speed
	var b := 2.0 * (relative.dot(velocity) - speed * muzzle_offset)
	var c := relative.length_squared() - muzzle_offset * muzzle_offset
	var travel := INF
	if absf(a) <= 0.001:
		if b < -0.001:
			travel = -c / b
	else:
		var discriminant := b * b - 4.0 * a * c
		if discriminant >= 0.0:
			var root := sqrt(discriminant)
			var first := (-b - root) / (2.0 * a)
			var second := (-b + root) / (2.0 * a)
			if first >= 0.0:
				travel = first
			if second >= 0.0:
				travel = minf(travel, second)
	if travel <= lifetime:
		var predicted := target + velocity * (delay + travel)
		if (not bounds.has_area() or bounds.has_point(predicted)) and origin.distance_squared_to(predicted) >= (2.0 * muzzle_offset) ** 2:
			return predicted
	if not bounds.has_area() and muzzle_offset == 0.0:
		return Vector2.INF
	if velocity.length_squared() >= speed * speed:
		return Vector2.INF
	# At an arena edge a target stops along the blocked axis. The shorter muzzle
	# offset used at point-blank range also needs the actual predicted distance.
	var low := 0.0
	var high := lifetime
	var last := _at_time(target, velocity, delay + high, bounds)
	var distance := last.distance_to(origin)
	if distance - minf(muzzle_offset, distance * 0.5) > speed * high:
		return Vector2.INF
	for step in 12:
		var mid := (low + high) * 0.5
		var point := _at_time(target, velocity, delay + mid, bounds)
		distance = point.distance_to(origin)
		if distance - minf(muzzle_offset, distance * 0.5) > speed * mid:
			low = mid
		else:
			high = mid
	return _at_time(target, velocity, delay + high, bounds)

static func _at_time(target: Vector2, velocity: Vector2, time: float, bounds: Rect2) -> Vector2:
	var point := target + velocity * time
	return point.clamp(bounds.position, bounds.end) if bounds.has_area() else point
