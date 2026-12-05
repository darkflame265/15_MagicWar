class_name FormationCover
extends RefCounted

const WARD_COOLDOWN := 8.0
const REAR_GAP := 92.0
const BODY_CLEARANCE := 18.0
const DEBUG_COLLISION := Color(1.0, 0.72, 0.39, 0.95)
const DEBUG_CLEARANCE := Color(0.40, 0.86, 0.95, 0.8)
const SHOT_CLEARANCE := BarrierSystem.HALF_WIDTH + 3.5

enum RouteState { DIRECT, DETOUR, WAITING, NO_ROUTE, QUEUE }

class RouteGraph:
	var points := PackedVector2Array()
	# 0 = unchecked, 1 = blocked, 2 = clear.
	var links := PackedByteArray()

# Tracks progress toward an actual waypoint while the unit has a movement order.
class Travel:
	const STALL_TIME := 0.40
	const MIN_PROGRESS := 8.0
	var waypoint := Vector2.INF
	var best_gap := INF
	var progress_at := -INF
	var blocked := Vector2.INF
	var retry_at := -INF
	var path := PackedVector2Array()
	var path_goal := Vector2.INF
	var plan_at := -INF
	var destination := Vector2.INF
	var next_step := Vector2.INF
	var route_state := RouteState.DIRECT
	var checked_at := -INF
	var contact := Vector2.INF
	var contact_at := -INF

	func record_step(point: Vector2, state: RouteState) -> Vector2:
		next_step = point
		route_state = state
		return point

	func avoid_point(clock: float) -> Vector2:
		return blocked if clock < retry_at else Vector2.INF

	func avoids(point: Vector2, clock: float) -> bool:
		return point.distance_squared_to(avoid_point(clock)) <= 22.0 ** 2

	func advance(origin: Vector2, goal: Vector2, clock: float, arrival: float) -> bool:
		var gap := origin.distance_to(goal)
		if gap <= arrival:
			progress_at = -INF
			return false
		if progress_at == -INF or waypoint.distance_squared_to(goal) > 24.0 ** 2 or gap <= best_gap - MIN_PROGRESS:
			waypoint = goal
			best_gap = gap
			progress_at = clock
			return false
		if clock - progress_at < STALL_TIME:
			return false
		blocked = goal
		retry_at = clock + 0.95
		progress_at = -INF
		return true

var barriers: BarrierSystem
var ruins: Array[BarrierSystem.Wall] = []
var occupied := {}
# Closed convex ground footprints share the same perimeter with the projectile system.
var solid_footprints: Array[PackedVector2Array] = []
var _solid_bounds: Array[Rect2] = []
var _solid_edges := {}
var _route_tick := -INF
var _route_requests := 0
var _route_graphs := {}
var _graph_wall_points := PackedVector2Array()
var _flank_graph: RouteGraph
var _flank_area := Rect2()
var _flank_wall_points := PackedVector2Array()

func add_footprint(polygon: PackedVector2Array) -> void:
	if polygon.size() < 3:
		return
	_route_graphs.clear()
	_flank_graph = null
	solid_footprints.append(polygon)
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for vertex in polygon:
		bounds = bounds.expand(vertex)
	_solid_bounds.append(bounds)
	for i in polygon.size():
		var wall := barriers.add_ruin(polygon[i], polygon[(i + 1) % polygon.size()])
		ruins.append(wall)
		_solid_edges[wall] = true

static func footprint_distance(point: Vector2, polygon: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(point, polygon):
		return 0.0
	var distance := INF
	for i in polygon.size():
		var closest := Geometry2D.get_closest_point_to_segment(point, polygon[i], polygon[(i + 1) % polygon.size()])
		distance = minf(distance, point.distance_to(closest))
	return distance

static func footprint_outside(point: Vector2, polygon: PackedVector2Array, clearance: float) -> Vector2:
	var inside := Geometry2D.is_point_in_polygon(point, polygon)
	var near := Vector2.ZERO
	var edge_normal := Vector2.ZERO
	var best := INF
	var center := Vector2.ZERO
	for vertex in polygon:
		center += vertex
	center /= polygon.size()
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i + 1) % polygon.size()]
		var candidate := Geometry2D.get_closest_point_to_segment(point, a, b)
		var gap := candidate.distance_squared_to(point)
		if gap < best:
			best = gap
			near = candidate
			edge_normal = a.direction_to(b).orthogonal()
			if edge_normal.dot(center - a) > 0.0:
				edge_normal = -edge_normal
	if not inside and best >= clearance * clearance:
		return point
	var normal := point.direction_to(near) if inside else near.direction_to(point)
	if normal == Vector2.ZERO:
		normal = edge_normal
	return near + normal * (clearance + 0.05)

# Subdivide only actual movement, never navigation goal selection or blink landing.
func constrain_step(previous: Vector2, proposed: Vector2, clearance: float) -> Vector2:
	if solid_footprints.is_empty():
		return outside_ruins(proposed, previous, clearance)
	var count := maxi(1, ceili(previous.distance_to(proposed) / maxf(3.0, clearance * 0.45)))
	var step := (proposed - previous) / count
	var result := previous
	for i in count:
		result = outside_ruins(result + step, result, clearance)
	return result

func is_terrain_contact(point: Vector2) -> bool:
	for i in solid_footprints.size():
		if _solid_bounds[i].grow(18.0).has_point(point) and footprint_distance(point, solid_footprints[i]) <= 18.0:
			return true
	return false

func draw_footprint(canvas: CanvasItem, polygon: PackedVector2Array, player: Vector2, debug := false, force := false) -> void:
	if polygon.size() < 3:
		return
	var distance := footprint_distance(player, polygon)
	var opacity := 1.0 if debug else maxf(0.72 if force else 0.0, 1.0 - smoothstep(18.0, 90.0, distance))
	if opacity <= 0.01:
		return
	var closed := polygon.duplicate()
	closed.append(polygon[0])
	if debug:
		canvas.draw_colored_polygon(polygon, Color(0.95, 0.57, 0.27, 0.15))
		canvas.draw_polyline(closed, DEBUG_COLLISION, 2.0, true)
		# The body center stops one clearance radius outside the actual terrain.
		for outline in Geometry2D.offset_polygon(polygon, BODY_CLEARANCE, Geometry2D.JOIN_ROUND):
			if outline.size() < 3:
				continue
			outline.append(outline[0])
			canvas.draw_polyline(outline, DEBUG_CLEARANCE, 1.4, true)
	else:
		canvas.draw_polyline(closed, Color(0.16, 0.12, 0.16, opacity * 0.48), 4.0, true)
		canvas.draw_polyline(closed, Color(0.87, 0.79, 0.68, opacity * 0.8), 1.5, true)

static func draw_segment_debug(canvas: CanvasItem, segment: PackedVector2Array) -> void:
	canvas.draw_polyline(segment, DEBUG_COLLISION, 2.0, true)
	for outline in Geometry2D.offset_polyline(segment, BODY_CLEARANCE, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
		if outline.size() < 3:
			continue
		outline.append(outline[0])
		canvas.draw_polyline(outline, DEBUG_CLEARANCE, 1.4, true)

func _init(system: BarrierSystem, small_field: bool, map_b := false, opening := false, empty := false) -> void:
	barriers = system
	if empty:
		return
	if map_b:
		for edge in BattleStage.MAP_B_COVER:
			ruins.append(system.add_ruin(Vector2(edge.x, edge.y), Vector2(edge.z, edge.w)))
	elif opening:
		ruins.append(system.add_ruin(Vector2(960, 545), Vector2(983, 625)))
		ruins.append(system.add_ruin(Vector2(965, 877), Vector2(942, 957)))
	elif small_field:
		ruins.append(system.add_ruin(Vector2(706, 671), Vector2(749, 719)))
		ruins.append(system.add_ruin(Vector2(1050, 405), Vector2(1065, 493)))
	else:
		for x in [1340, 1860]:
			for y in [856, 1160]:
				var slope := 19 if (x < 1600) == (y < 1000) else -19
				ruins.append(system.add_ruin(Vector2(x, y - 36), Vector2(x + slope, y + 36)))

# Every candidate is judged against the same faces used by the projectile simulation.
func screened(source: Vector2, point: Vector2, team: int) -> bool:
	for wall in barriers.walls:
		if wall.team != team and not wall.terrain:
			continue
		if wall.hp <= 0 or wall.deploy_at > barriers.clock or wall.expires_at <= barriers.clock:
			continue
		for i in range(1, wall.points.size()):
			if BulletSimulation.screen_contact(source, point, wall.points[i - 1], wall.points[i], SHOT_CLEARANCE) < INF:
				return true
	return false

func reserve(owner: int, seat: Vector2, threat: Vector2) -> int:
	var best := -1
	var score := 105.0 * 105.0
	for slot in ruins.size() * 2:
		if occupied.has(slot) and occupied[slot] != owner:
			continue
		var hide := cover_point(slot, threat, false)
		var distance := seat.distance_squared_to(hide)
		if distance < score and screened_by_ruin(slot, threat, hide):
			score = distance
			best = slot
	return best

func clip_weapon(from: Vector2, to: Vector2, radius: float) -> Vector2:
	var fraction := 1.0
	for wall in ruins:
		fraction = minf(fraction, BulletSimulation.screen_contact(from, to, wall.points[0], wall.points[1], radius + BarrierSystem.HALF_WIDTH))
	return from.lerp(to, fraction)

func firing_obstacle(from: Vector2, to: Vector2) -> int:
	var first := -1
	var nearest := INF
	var sweep := Rect2(from, Vector2.ZERO).expand(to).grow(SHOT_CLEARANCE + 0.01)
	for index in ruins.size():
		var wall := ruins[index]
		if wall.terrain and not sweep.intersects(wall.terrain_bounds, true):
			continue
		var edge := wall.points
		var contact := BulletSimulation.screen_contact(from, to, edge[0], edge[1], SHOT_CLEARANCE)
		if contact < nearest:
			first = index
			nearest = contact
	return first

func screened_by_ruin(slot: int, from: Vector2, to: Vector2) -> bool:
	var edge := ruins[slot >> 1].points
	return BulletSimulation.screen_contact(from, to, edge[0], edge[1], SHOT_CLEARANCE) < INF

func assign(owner: int, previous: int, seat: Vector2, threat: Vector2) -> int:
	if previous >= 0 and seat.distance_to(cover_point(previous, threat, false)) < 144.0 and screened_by_ruin(previous, threat, cover_point(previous, threat, false)):
		return previous
	release(previous, owner)
	var slot := reserve(owner, seat, threat)
	if slot >= 0:
		occupied[slot] = owner
	return slot

func release(slot: int, owner: int) -> void:
	if occupied.get(slot, -1) == owner:
		occupied.erase(slot)

func cover_point(slot: int, threat: Vector2, peek: bool) -> Vector2:
	var edge := ruins[slot >> 1].points
	var end := edge[slot % 2]
	var outward := edge[1 - slot % 2].direction_to(end)
	var away := threat.direction_to(end)
	if peek:
		# Project past the silhouette as seen by the target, including at oblique angles.
		var tangent := away.orthogonal()
		if tangent.dot(outward) < 0:
			tangent = -tangent
		return end + tangent * 30.0 + outward * 12.0
	return end - outward * 18.0 + away * 26.0

func walk_target(point: Vector2, goal: Vector2, avoid := Vector2.INF) -> Vector2:
	for wall in ruins:
		var a := wall.points[0]
		var b := wall.points[1]
		if BulletSimulation.screen_contact(point, goal, a, b, BODY_CLEARANCE - 1.0) == INF:
			continue
		var axis := a.direction_to(b)
		var left := a - axis * 26.0
		var right := b + axis * 26.0
		var corner := left if point.distance_to(left) + goal.distance_to(left) < point.distance_to(right) + goal.distance_to(right) else right
		var normal := axis.orthogonal()
		if (point - a).dot(normal) < 0:
			normal = -normal
		var near_corner := corner + normal * 21.0
		if near_corner.distance_squared_to(avoid) < 22.0 ** 2:
			corner = right if corner == left else left
			near_corner = corner + normal * 21.0
		if point.distance_squared_to(near_corner) < 12.0 * 12.0 or (point - corner).dot(axis if corner == right else -axis) >= -2.0:
			return corner - normal * 21.0
		return near_corner
	return goal

func travel_step(travel: Travel, origin: Vector2, goal: Vector2, clock: float, arrival: float) -> Vector2:
	var step := walk_target(origin, goal, travel.avoid_point(clock))
	if travel.avoids(step, clock):
		return origin
	if travel.advance(origin, step, clock, arrival):
		step = walk_target(origin, goal, travel.blocked)
	return origin if travel.avoids(step, clock) else step

func routed_step(travel: Travel, origin: Vector2, goal: Vector2, clock: float, clearance: float, area: Rect2) -> Vector2:
	var destination := goal.clamp(area.position + Vector2.ONE, area.end - Vector2.ONE)
	destination = outside_ruins(destination, origin, clearance + 3.0)
	var sweep_radius := clearance - 0.2
	travel.destination = destination
	travel.checked_at = clock
	if area.has_point(destination) and clear_travel(origin, destination, sweep_radius):
		travel.path.clear()
		travel.progress_at = -INF
		return travel.record_step(destination, RouteState.DIRECT)

	# A unit can start inside the planning radius after being displaced.
	# Check the route from the same corrected position used by the solver.
	var start := outside_ruins(origin, origin, clearance + 1.0)
	if solid_footprints.is_empty() and travel.path.is_empty() and not travel.avoid_point(clock).is_finite():
		var shortcut := travel_step(travel, origin, destination, clock, 12.0)
		if shortcut != origin and area.has_point(shortcut) and not travel.avoid_point(clock).is_finite() and clear_travel(start, shortcut, sweep_radius):
			return travel.record_step(shortcut, RouteState.DETOUR)

	while not travel.path.is_empty() and origin.distance_squared_to(travel.path[0]) < 9.0 ** 2:
		if travel.path.size() > 1 and not clear_travel(start, travel.path[1], sweep_radius):
			break
		travel.path.remove_at(0)
	if not travel.path.is_empty():
		if not area.has_point(travel.path[0]) or not clear_travel(start, travel.path[0], sweep_radius) or travel.advance(origin, travel.path[0], clock, 9.0):
			travel.path.clear()
			travel.plan_at = clock
			travel.progress_at = -INF
	if clock == _route_tick and _route_requests >= 2:
		if travel.path.is_empty():
			return travel.record_step(origin, RouteState.WAITING)
		return travel.record_step(travel.path[0], RouteState.DETOUR)

	if clock >= travel.plan_at and (travel.path.is_empty() or travel.path_goal.distance_squared_to(destination) > 44.0 ** 2):
		if _route_tick != clock:
			_route_tick = clock
			_route_requests = 0
		_route_requests += 1
		travel.plan_at = clock + 0.38
		travel.path_goal = destination
		var path := route_to(start, PackedVector2Array([destination]), clearance, area, travel.avoid_point(clock))
		if not path.is_empty():
			travel.path = path
	if travel.path.is_empty():
		return travel.record_step(origin, RouteState.NO_ROUTE)
	return travel.record_step(travel.path[0], RouteState.DETOUR)

func firing_positions(origin: Vector2, station: Vector2, aim: Vector2, obstacle: int) -> PackedVector2Array:
	var side := station.direction_to(aim).orthogonal()
	var points := PackedVector2Array([station, origin])
	for shift in [26.0, 52.0, 78.0]:
		points.append(station + side * shift)
		points.append(station - side * shift)
	if obstacle >= 0:
		var edge := ruins[obstacle].points
		var axis := edge[0].direction_to(edge[1])
		var back := axis.orthogonal()
		if back.dot(origin - edge[0]) < 0.0:
			back = -back
		points.append(edge[0] - axis * 34.0 + back * 26.0)
		points.append(edge[1] + axis * 34.0 + back * 26.0)
	return points

func guard_station(station: Vector2, facing: Vector2) -> Vector2:
	if outside_ruins(station, station).is_equal_approx(station):
		return station
	for offset in [facing * -26.0, facing * -46.0, facing.orthogonal() * 26.0, facing.orthogonal() * -26.0]:
		var candidate: Vector2 = station + offset
		if outside_ruins(candidate, candidate).is_equal_approx(candidate):
			return candidate
	return station

func clear_travel(from: Vector2, to: Vector2, clearance: float) -> bool:
	var sweep := Rect2(from, Vector2.ZERO).expand(to).grow(clearance + 0.1)
	for i in solid_footprints.size():
		if not sweep.intersects(_solid_bounds[i]):
			continue
		var polygon := solid_footprints[i]
		if (_solid_bounds[i].has_point(from) and Geometry2D.is_point_in_polygon(from, polygon)) or (_solid_bounds[i].has_point(to) and Geometry2D.is_point_in_polygon(to, polygon)):
			return false
		for edge in polygon.size():
			if BulletSimulation.screen_contact(from, to, polygon[edge], polygon[(edge + 1) % polygon.size()], clearance) < INF:
				return false
	for wall in ruins:
		if _solid_edges.has(wall) or (wall.terrain and not sweep.intersects(wall.terrain_bounds, true)):
			continue
		if BulletSimulation.screen_contact(from, to, wall.points[0], wall.points[1], clearance) < INF:
			return false
	return true

func route_to(from: Vector2, destinations: PackedVector2Array, clearance: float, area: Rect2,
		avoid := Vector2.INF) -> PackedVector2Array:
	var nodes := PackedVector2Array([from])
	for point in destinations:
		if _valid_route_point(point, area, clearance, avoid):
			nodes.append(point)
	var goal_count := nodes.size()
	if goal_count == 1:
		return PackedVector2Array()
	var direct := Vector2.INF
	var best_gap := INF
	for index in range(1, goal_count):
		var gap := from.distance_squared_to(nodes[index])
		if gap < best_gap and clear_travel(from, nodes[index], clearance):
			direct = nodes[index]
			best_gap = gap
	if direct != Vector2.INF:
		return PackedVector2Array([direct])
	var graph := _route_graph(clearance, area)
	nodes.append_array(graph.points)
	var costs := PackedFloat32Array()
	var parents := PackedInt32Array()
	var visited := PackedByteArray()
	costs.resize(nodes.size())
	costs.fill(INF)
	parents.resize(nodes.size())
	parents.fill(-1)
	visited.resize(nodes.size())
	if avoid.is_finite():
		for index in range(goal_count, nodes.size()):
			if nodes[index].distance_squared_to(avoid) <= 22.0 ** 2:
				visited[index] = 1
	costs[0] = 0.0
	for pass_index in nodes.size():
		var current := -1
		var best := INF
		for index in nodes.size():
			if visited[index] == 0 and costs[index] < best:
				current = index
				best = costs[index]
		if current < 0:
			break
		if current > 0 and current < goal_count:
			var result := PackedVector2Array()
			while current > 0:
				result.append(nodes[current])
				current = parents[current]
			result.reverse()
			return result
		visited[current] = 1
		for index in range(1, nodes.size()):
			if visited[index] != 0:
				continue
			var cost := best + nodes[current].distance_to(nodes[index])
			if cost >= costs[index]:
				continue
			var clear: bool
			if current >= goal_count and index >= goal_count:
				clear = static_route_link(graph, current - goal_count, index - goal_count, clearance)
			else:
				clear = clear_travel(nodes[current], nodes[index], clearance)
			if clear:
				costs[index] = cost
				parents[index] = current
	return PackedVector2Array()

func _route_graph(clearance: float, area: Rect2) -> RouteGraph:
	# Standalone walls can be updated directly; footprints change through add_footprint.
	var wall_points := PackedVector2Array()
	for wall in ruins:
		if not _solid_edges.has(wall):
			wall_points.append_array(wall.points)
	if wall_points != _graph_wall_points:
		_route_graphs.clear()
		_graph_wall_points = wall_points
	var key := [clearance, area]
	if _route_graphs.has(key):
		return _route_graphs[key]
	var graph := RouteGraph.new()
	for i in range(0, wall_points.size(), 2):
		var a := wall_points[i]
		var b := wall_points[i + 1]
		var axis := a.direction_to(b)
		var offset := axis * (clearance + 7.0)
		var flank := axis.orthogonal() * (clearance + 7.0)
		for tip in [a - offset, b + offset]:
			for point: Vector2 in [tip + flank, tip - flank]:
				if _valid_route_point(point, area, clearance, Vector2.INF):
					graph.points.append(point)
	# One outward routing node per vertex avoids four duplicate nodes per wall segment.
	for polygon in solid_footprints:
		var center := Vector2.ZERO
		for vertex in polygon:
			center += vertex
		center /= polygon.size()
		for vertex in polygon:
			var point := vertex + center.direction_to(vertex) * (clearance * 1.8 + 9.0)
			point = outside_ruins(point, point, clearance + 3.0)
			if _valid_route_point(point, area, clearance, Vector2.INF):
				graph.points.append(point)
	graph.links.resize(graph.points.size() * graph.points.size())
	_route_graphs[key] = graph
	return graph

# Knight approach candidates use a wider offset than ordinary movement routes.
func flank_route_graph(area: Rect2) -> RouteGraph:
	var wall_points := PackedVector2Array()
	for wall in ruins:
		wall_points.append_array(wall.points)
	if _flank_graph != null and _flank_area == area and _flank_wall_points == wall_points:
		return _flank_graph
	_flank_area = area
	_flank_wall_points = wall_points
	var graph := RouteGraph.new()
	var seen := {}
	for wall in ruins:
		var a := wall.points[0]
		var b := wall.points[1]
		var line := a.direction_to(b)
		var side := line.orthogonal() * 25.0
		for candidate: Vector2 in [a - line * 28.0 + side, a - line * 28.0 - side,
				b + line * 28.0 + side, b + line * 28.0 - side]:
			var point := candidate.clamp(area.position, area.end)
			if not seen.has(point):
				seen[point] = true
				graph.points.append(point)
	graph.links.resize(graph.points.size() * graph.points.size())
	_flank_graph = graph
	return graph

func static_route_link(graph: RouteGraph, from: int, to: int, clearance: float) -> bool:
	var count := graph.points.size()
	var index := from * count + to
	if graph.links[index] == 0:
		var state := 2 if clear_travel(graph.points[from], graph.points[to], clearance) else 1
		graph.links[index] = state
		graph.links[to * count + from] = state
	return graph.links[index] == 2

func _valid_route_point(point: Vector2, area: Rect2, clearance: float, avoid: Vector2) -> bool:
	return area.has_point(point) and point.distance_squared_to(avoid) > 22.0 ** 2 and outside_ruins(point, point, clearance).is_equal_approx(point)

func outside_ruins(point: Vector2, previous: Vector2, clearance := BODY_CLEARANCE) -> Vector2:
	for wall in ruins:
		if _solid_edges.has(wall):
			continue
		var near := Geometry2D.get_closest_point_to_segment(point, wall.points[0], wall.points[1])
		if point.distance_squared_to(near) < clearance * clearance:
			var normal := near.direction_to(point)
			if normal == Vector2.ZERO:
				normal = wall.points[0].direction_to(wall.points[1]).orthogonal()
				if normal.dot(previous - near) < 0:
					normal = -normal
			point = near + normal * clearance
	for i in 3:
		var before := point
		for index in solid_footprints.size():
			if _solid_bounds[index].grow(clearance + 0.1).has_point(point):
				point = footprint_outside(point, solid_footprints[index], clearance)
		if point.is_equal_approx(before):
			break
	return point

static func rear_point(guard: Vector2, threat: Vector2, depth: float) -> Vector2:
	return guard + threat.direction_to(guard) * depth

static func faces_shot(guard: Vector2, facing: Vector2, source: Vector2, target: Vector2) -> bool:
	return BulletSimulation.shield_contact(source, target, guard, facing) < INF
