class_name ArcaneTargeting
extends RefCounted

const FLIGHT_MARGIN := 0.55

static func pick(point: Vector2, candidates: Array[CombatTarget],
		range_origin := Vector2.ZERO, preferred_range := INF, require_in_range := false,
		remaining_travel := INF) -> CombatTarget:
	var best: CombatTarget
	var best_in_range := false
	var best_edge := INF
	var best_center := INF
	var range_squared := preferred_range * preferred_range
	var travel_squared := remaining_travel * remaining_travel
	for target in candidates:
		if not target.can_be_targeted_by(0):
			continue
		var in_range := range_origin.distance_squared_to(target.attack_center()) <= range_squared
		if (require_in_range or best_in_range) and not in_range:
			continue
		var center := point.distance_squared_to(target.attack_center())
		if center > travel_squared:
			continue
		var edge := maxf(0.0, sqrt(center) - target.attack_radius())
		var nearer := center < best_center if is_equal_approx(edge, best_edge) else edge < best_edge
		if (in_range and not best_in_range) or nearer:
			best = target
			best_in_range = in_range
			best_edge = edge
			best_center = center
	return best

static func guided_lifetime(origin: Vector2, destination: Vector2, speed: float, bounds: Rect2) -> float:
	return minf(origin.distance_to(destination), bounds.size.length()) / maxf(1.0, speed) + FLIGHT_MARGIN
