extends RefCounted
# Cached world-space routes. Only the room boundary reflects; temporary walls
# truncate the live prefix, never alter the authored route or create a bounce.
const EPS := 0.0001
const SIDE_ANGLE := 0.50

static func boundary_hit(origin: Vector2, axis: Vector2, bounds: Rect2) -> Dictionary:
	var tx := INF
	var ty := INF
	if absf(axis.x)>EPS:
		tx = ((bounds.end.x if axis.x>0.0 else bounds.position.x)-origin.x)/axis.x
	if absf(axis.y)>EPS:
		ty = ((bounds.end.y if axis.y>0.0 else bounds.position.y)-origin.y)/axis.y
	var distance := maxf(0.0,minf(tx,ty))
	var reflected := axis
	# A corner is one reflection event: reverse both contacted components.
	if absf(tx-ty)<=EPS:
		reflected = -axis
	elif tx<ty:
		reflected.x = -axis.x
	else:
		reflected.y = -axis.y
	return {"point":(origin+axis*distance).clamp(bounds.position,bounds.end),"direction":reflected}

static func build(origin: Vector2, aim: Vector2, bounds: Rect2, count: int, bounce: bool) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	if not bounds.has_area():
		return result
	var start := origin.clamp(bounds.position,bounds.end)
	var direction := aim.normalized() if not aim.is_zero_approx() else Vector2.DOWN
	for i in count:
		var axis := direction.rotated(0.0 if i==0 else (-SIDE_ANGLE if i==1 else SIDE_ANGLE))
		var first := boundary_hit(start,axis,bounds)
		var hit: Vector2 = first.point
		var points := PackedVector2Array([start,hit])
		if bounce:
			var second := boundary_hit(hit,first.direction,bounds)
			points.append(second.point)
		result.append(points)
	return result

static func segments(paths: Array[PackedVector2Array]) -> PackedVector2Array:
	var result := PackedVector2Array()
	for path in paths:
		for i in range(1,path.size()):
			if path[i-1].distance_squared_to(path[i])>EPS:
				result.append(path[i-1])
				result.append(path[i])
	return result

static func touches(point: Vector2, reach: float, pairs: PackedVector2Array) -> bool:
	var reach_squared := reach*reach
	for i in range(0,pairs.size(),2):
		var nearest := Geometry2D.get_closest_point_to_segment(point,pairs[i],pairs[i+1])
		if point.distance_squared_to(nearest)<=reach_squared:
			return true
	return false

# Only dangerous units need search. Evaluate each candidate against every ray,
# then test the existing terrain travel predicate. No separate army simulation.
static func crosses_other_ray(from: Vector2, to: Vector2, reach: float, pairs: PackedVector2Array) -> bool:
	for i in range(0,pairs.size(),2):
		var a := pairs[i]
		var b := pairs[i+1]
		if from.distance_to(Geometry2D.get_closest_point_to_segment(from,a,b))<=reach:
			continue
		if Geometry2D.segment_intersects_segment(from,to,a,b)!=null:
			return true
		# The candidate endpoint is already safe; check the beam endpoints
		# against the moving body's swept corridor for near misses.
		if a.distance_to(Geometry2D.get_closest_point_to_segment(a,from,to))<=reach or b.distance_to(Geometry2D.get_closest_point_to_segment(b,from,to))<=reach:
			return true
	return false

static func escape_goal(point: Vector2, radius: float, width: float, pairs: PackedVector2Array, bounds: Rect2, cover: FormationCover=null) -> Vector2:
	var reach := width*0.5+radius
	if not touches(point,reach+12.0,pairs):
		return Vector2.INF
	var safe_bounds := bounds.grow(-radius)
	if not safe_bounds.has_area():
		return Vector2.INF
	var candidates := PackedVector2Array()
	var clearance := reach+24.0
	for i in range(0,pairs.size(),2):
		var a := pairs[i]
		var b := pairs[i+1]
		var nearest := Geometry2D.get_closest_point_to_segment(point,a,b)
		if point.distance_squared_to(nearest)>(reach+12.0)*(reach+12.0):
			continue
		var normal := a.direction_to(b).orthogonal()
		candidates.append(nearest+normal*clearance)
		candidates.append(nearest-normal*clearance)
		var away := nearest.direction_to(point)
		if not away.is_zero_approx():
			candidates.append(nearest+away*clearance)
	var best := Vector2.INF
	var score := INF
	for candidate in candidates:
		var p := candidate.clamp(safe_bounds.position,safe_bounds.end)
		var cost := point.distance_squared_to(p)
		if cost<score and not touches(p,reach+12.0,pairs) and (cover==null or cover.clear_travel(point,p,radius)):
			cost += 1000000.0 if crosses_other_ray(point,p,reach,pairs) else 0.0
			if cost<score:
				best=p
				score=cost
	# Crossings and corners can require moving farther than one normal offset.
	# Bounded angular search, early exit once a nearer shell has a solution.
	for scale in [1.0,2.0,3.0,4.0]:
		var distance := clearance*float(scale)
		if best.is_finite() and distance*distance>score:
			break
		for i in 16:
			var p := (point+Vector2.from_angle(TAU*i/16.0)*distance).clamp(safe_bounds.position,safe_bounds.end)
			var cost := point.distance_squared_to(p)
			if cost<score and not touches(p,reach+12.0,pairs) and (cover==null or cover.clear_travel(point,p,radius)):
				cost += 1000000.0 if crosses_other_ray(point,p,reach,pairs) else 0.0
				if cost<score:
					best=p
					score=cost
		if best.is_finite() and score<1000000.0:
			break
	return best
