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
	var terrain_edges := PackedVector2Array()
	var has_terrain_snapshot := false
	var corridors: Dictionary[Vector4i, PackedVector2Array] = {}

# Shared work allowance for an incremental caller. These are logical
# selection/link/administrative slots, not equal-cost CPU instructions.
class RouteWorkBudget:
	var remaining: int
	var spent:=0
	func _init(limit: int) -> void:
		remaining=maxi(0,limit)
	func take(amount: int=1) -> bool:
		assert(amount>=0)
		if amount>remaining:return false
		remaining-=amount
		spent+=amount
		return true

class RouteQuery:
	var origin: Vector2
	var destinations: PackedVector2Array
	var clearance: float
	var area: Rect2
	var avoid: Vector2
	var graph: RouteGraph
	var nodes := PackedVector2Array()
	var goal_count := 0
	var costs := PackedFloat32Array()
	var parents := PackedInt32Array()
	var visited := PackedByteArray()
	var heuristic := PackedFloat32Array()
	var current := -1
	var next_link := 1
	var selection_cursor:=0
	var selection_best:=INF
	var selection_index:=-1
	var result := PackedVector2Array()
	var done := false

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
	var search: RouteQuery
	var plan_at := -INF
	var destination := Vector2.INF
	var next_step := Vector2.INF
	var route_state := RouteState.DIRECT
	var checked_at := -INF
	var contact := Vector2.INF
	var contact_at := -INF
	var stationary_position := Vector2.INF
	var stationary_clearance := -INF
	var stationary_field := Rect2()
	var stationary_cover := 0
	var stationary_revision := -1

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
var use_shared_navigation := false
const FOOTPRINT_GRID_PADDING := 48.0
const FOOTPRINT_GRID_MIN_SIZE := 6
const SHARED_CORRIDOR_CELL := 96.0
const SHARED_CORRIDOR_LIMIT := 128
var _footprint_points := BattleBoundsGrid.new()
var _footprint_sweeps := BattleBoundsGrid.new()
var _footprint_order := PackedInt32Array()
var route_profile: RefCounted
var operation_ledger: RefCounted
const ROUTE_DETAIL_METRICS=["detail.grid_queries","detail.extended_queries","detail.grid_cells","detail.grid_entries",
	"detail.native_sweeps","detail.footprint_bounds_tests","detail.footprint_bounds_passes","detail.polygon_tests","detail.segment_tests",
	"detail.graph_requests","detail.graph_wall_visits","detail.graph_invalidations","detail.graph_hits","detail.graph_builds",
	"detail.scope_wall_visits","detail.scope_snapshot_checks","detail.scope_snapshot_items","detail.scope_rebuilds","detail.point_bounds_tests","detail.point_pushes","detail.standalone_segment_tests","detail.prepared_edge_uses","detail.edge_length_calculations","detail.exact_sweep_repeats","detail.exact_sweep_unique","detail.exact_sweep_resets"]
var route_detail_ledger: RefCounted
var use_extended_sweep_grid:=false # Candidate only: rendered-review timing rejected.
const EXTENDED_SWEEP_MIN_FOOTPRINTS:=24
var reuse_navigation_wall_list:=true
var _navigation_source: Array[BarrierSystem.Wall]=[]
var _navigation_source_valid:=false
var use_precise_route_deadline := true
# Native arithmetic only; visibility and deterministic work allowance remain
# owned by the existing route query. Small/real-time-deadline scans stay direct.
var use_native_route_scan:=true
const NATIVE_ROUTE_SCAN_MIN:=32
var route_native_selection_slots:=0
var route_native_link_slots:=0
var route_native_link_candidates:=0
var shared_corridor_hits := 0
var use_shot_cache := false
var use_native_screened := false
var use_empty_navigation := false
var use_group_open_navigation := false
var campaign_fast_geometry := false
var use_native_footprint_sweep := true
var _prepared_footprint_edges: Array[PackedVector4Array]=[]
# Retain the diagnostic candidate, without its setup or storage cost in play.
var use_prepared_footprint_edges:=false:
	set(enabled):
		if use_prepared_footprint_edges==enabled:return
		use_prepared_footprint_edges=enabled
		_prepared_footprint_edges.clear()
		if enabled:
			for closed in _closed_footprints:
				_prepared_footprint_edges.append(BulletSimulation.prepare_footprint_edges(closed))
# Only populated in diagnostic mode. Not a production result cache.
var _detail_seen_sweeps: Dictionary={}
var _navigation_scope := false
var _navigation_wall_count := -1
var _navigation_walls: Array[BarrierSystem.Wall] = []
var _closed_footprints: Array[PackedVector2Array] = []
var _shot_cache := {}
var _shot_cache_clock := -INF
var _shot_cache_walls := PackedVector2Array()
var _route_tick := -INF
var _route_requests := 0
var _route_time_left := 0
# Optional deterministic movement scheduler; shared by all incremental callers.
var use_route_operation_budget:=false
var route_operation_limit:=512
# Diagnostic candidate: FIFO admission rotates unfinished incremental
# requests, rather than giving the first callers every tick's allowance.
var use_fair_route_queue:=false
var _fair_route_queue: Array[Travel]=[]
var _fair_route_clock:=-INF
var _fair_route_seen: Dictionary={}
var _fair_route_served: Dictionary={}
var fair_route_services:=0
var fair_route_waits:=0
var fair_route_expired:=0
var _route_work: RouteWorkBudget
var _route_graphs := {}
var _graph_wall_points := PackedVector2Array()
var _flank_graph: RouteGraph
var _flank_area := Rect2()
var _flank_wall_points := PackedVector2Array()

func add_footprint(polygon: PackedVector2Array, background := false) -> void:
	if polygon.size() < 3:
		return
	_route_graphs.clear()
	_flank_graph = null
	solid_footprints.append(polygon)
	var closed := polygon.duplicate()
	closed.append(polygon[0])
	_closed_footprints.append(closed)
	if use_prepared_footprint_edges:_prepared_footprint_edges.append(BulletSimulation.prepare_footprint_edges(closed))
	_detail_seen_sweeps.clear()
	_navigation_scope = false
	_navigation_source_valid=false
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for vertex in polygon:
		bounds = bounds.expand(vertex)
	_solid_bounds.append(bounds)
	var index := _footprint_order.size()
	_footprint_order.append(index)
	var padded := bounds.grow(FOOTPRINT_GRID_PADDING)
	_footprint_points.insert(index, padded.position, padded.end)
	_footprint_sweeps.insert(index, bounds.position, bounds.end)
	for i in polygon.size():
		var wall := barriers.add_ruin(polygon[i], polygon[(i + 1) % polygon.size()], background)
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
	if (use_empty_navigation or use_group_open_navigation) and ruins.is_empty() and solid_footprints.is_empty():
		return proposed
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
	if use_empty_query_skip and barriers.walls.is_empty():
		return false
	var sweep := Rect2(source,Vector2.ZERO).expand(point).grow(SHOT_CLEARANCE+0.1)
	for wall in barriers.walls:
		if wall.team != team and not wall.terrain:
			continue
		if wall.hp <= 0 or wall.deploy_at > barriers.clock or wall.expires_at <= barriers.clock:
			continue
		if campaign_fast_geometry and wall.terrain and not sweep.intersects(wall.terrain_bounds,true):
			continue
		if use_native_screened and wall.points.size() > 2:
			# One native call for the whole live wall instead of one per segment.
			if BulletSimulation.polyline_contact(source,point,wall.points,SHOT_CLEARANCE) < INF:
				return true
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

# Cache only exact endpoint pairs; snapshot all obstacle endpoints before use.
# Changed terrain (including opening gates) invalidates the cache immediately.
# Share the navigation snapshot across movement-only and combat batches.
# Nested callers must not end a scope they did not open.
func begin_navigation_queries() -> bool:
	if _navigation_scope or not campaign_fast_geometry:
		return false
	_navigation_scope = true
	if _navigation_scope:
		var reuse:=false
		if reuse_navigation_wall_list and _navigation_source_valid:
			if route_detail_ledger!=null:
				route_detail_ledger.add("detail.scope_snapshot_checks")
				# Upper bound on identity comparisons, not engine inner count.
				route_detail_ledger.add("detail.scope_snapshot_items",ruins.size())
			reuse=ruins==_navigation_source
		if not reuse:
			_navigation_walls.clear()
			if route_detail_ledger!=null:
				route_detail_ledger.add("detail.scope_rebuilds")
				route_detail_ledger.add("detail.scope_wall_visits",ruins.size())
			for wall in ruins:
				if not _solid_edges.has(wall):
					_navigation_walls.append(wall)
			if reuse_navigation_wall_list:
				_navigation_source=ruins.duplicate()
				_navigation_source_valid=true
			else:
				_navigation_source.clear()
				_navigation_source_valid=false
		_navigation_wall_count = ruins.size()
	return true

func end_navigation_queries() -> void:
	_navigation_scope = false

func begin_shot_queries(clock: float) -> void:
	_navigation_scope = false
	begin_navigation_queries()
	_shot_cache.clear()
	_shot_cache_clock = clock
	_shot_cache_walls.clear()
	if not use_shot_cache:
		return
	for wall in ruins:
		_shot_cache_walls.append(wall.points[0])
		_shot_cache_walls.append(wall.points[1])

func end_shot_queries() -> void:
	end_navigation_queries()
	_shot_cache_clock = -INF
	_shot_cache.clear()

func firing_obstacle(from: Vector2, to: Vector2) -> int:
	if not use_shot_cache or _shot_cache_clock == -INF or _shot_cache_walls.size() != ruins.size()*2:
		return _firing_obstacle_uncached(from,to)
	# Terrain may change in the middle of the tick; do not reuse stale results.
	var key := Vector4(from.x,from.y,to.x,to.y)
	if _shot_cache.has(key):
		for index in ruins.size():
			if ruins[index].points[0] != _shot_cache_walls[index*2] or ruins[index].points[1] != _shot_cache_walls[index*2+1]:
				end_shot_queries()
				return _firing_obstacle_uncached(from,to)
		return int(_shot_cache[key])
	var result := _firing_obstacle_uncached(from,to)
	if _shot_cache.size() < 4096:
		_shot_cache[key] = result
	return result

var use_empty_query_skip := false

func _firing_obstacle_uncached(from: Vector2, to: Vector2) -> int:
	if use_empty_query_skip and ruins.is_empty():
		return -1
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
	if use_empty_query_skip and ruins.is_empty():
		return goal
	var sweep := Rect2(point,Vector2.ZERO).expand(goal).grow(BODY_CLEARANCE+0.1)
	for wall in ruins:
		if campaign_fast_geometry and wall.terrain and not sweep.intersects(wall.terrain_bounds,true):
			continue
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

func _corridor_key(start: Vector2, destination: Vector2) -> Vector4i:
	var entry := (start / SHARED_CORRIDOR_CELL).floor()
	var exit := (destination / SHARED_CORRIDOR_CELL).floor()
	return Vector4i(int(entry.x), int(entry.y), int(exit.x), int(exit.y))

func _shared_corridor(graph: RouteGraph, start: Vector2, destination: Vector2, clearance: float) -> PackedVector2Array:
	var key := _corridor_key(start, destination)
	var path: PackedVector2Array = graph.corridors.get(key, PackedVector2Array())
	if path.is_empty() or not clear_travel(start, path[0], clearance, graph) or not clear_travel(path[-1], destination, clearance, graph):
		return PackedVector2Array()
	path.append(destination)
	shared_corridor_hits += 1
	return path

func _fair_route_begin_tick() -> void:
	# A removed/dead/direct caller may stop requesting without notice.
	# Drop requests not observed in the preceding routing tick.
	for index in range(_fair_route_queue.size()-1,-1,-1):
		if not _fair_route_seen.has(_fair_route_queue[index]):
			_fair_route_queue.remove_at(index)
			fair_route_expired+=1
	_fair_route_seen.clear()
	_fair_route_served.clear()

func _fair_route_admit(travel: Travel) -> bool:
	_fair_route_seen[travel]=true
	if not _fair_route_queue.has(travel):_fair_route_queue.append(travel)
	if _fair_route_queue[0]!=travel or _fair_route_served.has(travel):
		fair_route_waits+=1
		return false
	return true

func _fair_route_finish(travel: Travel, ready: bool) -> void:
	_fair_route_served[travel]=true
	fair_route_services+=1
	_fair_route_queue.erase(travel)
	if not ready:_fair_route_queue.append(travel)

func _fair_route_cancel(travel: Travel) -> void:
	_fair_route_queue.erase(travel)
	_fair_route_seen.erase(travel)

func routed_step(travel: Travel, origin: Vector2, goal: Vector2, clock: float, clearance: float, area: Rect2, incremental := false) -> Vector2:
	var fair:=incremental and use_route_operation_budget and use_fair_route_queue
	if fair and _fair_route_clock!=clock:
		_fair_route_begin_tick()
		_fair_route_clock=clock
	var destination := goal.clamp(area.position + Vector2.ONE, area.end - Vector2.ONE)
	if (use_empty_navigation or use_group_open_navigation) and ruins.is_empty() and solid_footprints.is_empty() and area.has_point(destination):
		travel.destination = destination
		travel.checked_at = clock
		travel.path.clear()
		travel.search = null
		travel.progress_at = -INF
		if fair:_fair_route_cancel(travel)
		return travel.record_step(destination,RouteState.DIRECT)
	destination = outside_ruins(destination, origin, clearance + 3.0)
	var sweep_radius := clearance - 0.2
	travel.destination = destination
	travel.checked_at = clock
	if area.has_point(destination) and clear_travel(origin, destination, sweep_radius):
		travel.path.clear()
		travel.search = null
		travel.progress_at = -INF
		if fair:_fair_route_cancel(travel)
		return travel.record_step(destination, RouteState.DIRECT)

	# A unit can start inside the planning radius after being displaced.
	# Check the route from the same corrected position used by the solver.
	var start := outside_ruins(origin, origin, clearance + 1.0)
	if solid_footprints.is_empty() and travel.path.is_empty() and travel.search == null and not travel.avoid_point(clock).is_finite():
		var shortcut := travel_step(travel, origin, destination, clock, 12.0)
		if shortcut != origin and area.has_point(shortcut) and not travel.avoid_point(clock).is_finite() and clear_travel(start, shortcut, sweep_radius):
			if fair:_fair_route_cancel(travel)
			return travel.record_step(shortcut, RouteState.DETOUR)

	while not travel.path.is_empty() and origin.distance_squared_to(travel.path[0]) < 9.0 ** 2:
		if travel.path.size() > 1 and not clear_travel(start, travel.path[1], sweep_radius):
			break
		travel.path.remove_at(0)
	if not travel.path.is_empty():
		if not area.has_point(travel.path[0]) or not clear_travel(start, travel.path[0], sweep_radius) or travel.advance(origin, travel.path[0], clock, 9.0):
			travel.path.clear()
			travel.search = null
			travel.plan_at = clock
			travel.progress_at = -INF
	if _route_tick != clock:
		_route_tick = clock
		_route_requests = 0
		_route_time_left = 1250
		_route_work=RouteWorkBudget.new(route_operation_limit) if use_route_operation_budget else null
	if travel.search != null and (travel.search.area != area or travel.search.clearance != clearance
			or start.distance_squared_to(travel.search.origin) > 26.0 ** 2
			or destination.distance_squared_to(travel.path_goal) > 44.0 ** 2):
		travel.search = null
		travel.plan_at = clock
	var needs_route := travel.search != null or (clock >= travel.plan_at
		and (travel.path.is_empty() or travel.path_goal.distance_squared_to(destination) > 44.0 ** 2))
	if needs_route:
		if use_shared_navigation and travel.search == null and not travel.avoid_point(clock).is_finite():
			var shared := _shared_corridor(_route_graph(clearance, area), start, destination, clearance)
			if not shared.is_empty():
				travel.path = shared
				travel.path_goal = destination
				travel.plan_at = clock + 0.38
				if fair:_fair_route_cancel(travel)
				return travel.record_step(shared[0], RouteState.DETOUR)
		var budget: RouteWorkBudget=_route_work if incremental and use_route_operation_budget else null
		if fair and not _fair_route_admit(travel):
			return travel.record_step(origin,RouteState.WAITING) if travel.path.is_empty() else travel.record_step(travel.path[0],RouteState.DETOUR)
		if _route_requests >= 2 or (incremental and ((budget!=null and budget.remaining==0) or (budget==null and _route_time_left<=0))):
			return travel.record_step(origin, RouteState.WAITING) if travel.path.is_empty() else travel.record_step(travel.path[0], RouteState.DETOUR)
		_route_requests += 1
		var started := Time.get_ticks_usec() if budget==null else 0
		if travel.search == null:
			if budget!=null:budget.take()
			travel.path_goal = destination
			travel.search = begin_route(start, PackedVector2Array([destination]), clearance, area, travel.avoid_point(clock))
		var ready := advance_route(travel.search,started+_route_time_left if incremental and budget==null else -1,budget)
		if fair:_fair_route_finish(travel,ready)
		if budget==null:_route_time_left-=Time.get_ticks_usec()-started
		if ready:
			var query := travel.search
			var path := query.result
			travel.search = null
			if use_shared_navigation and query.graph != null and not query.avoid.is_finite() and path.size() > 1:
				var key := _corridor_key(query.origin, query.destinations[0])
				if query.graph.corridors.size() < SHARED_CORRIDOR_LIMIT or query.graph.corridors.has(key):
					query.graph.corridors[key] = path.slice(0, path.size() - 1)
			travel.plan_at = clock + 0.38
			if not path.is_empty():
				if not incremental or clear_travel(start, path[0], sweep_radius):
					travel.path = path
		elif travel.path.is_empty():
			return travel.record_step(origin, RouteState.WAITING)
	if fair and not needs_route:_fair_route_cancel(travel)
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

# Candidate generation is cheap; actual graph routing stays in routed_step,
# which already limits expensive route requests per simulation tick.
func expanded_firing_positions(origin: Vector2, aim: Vector2, obstacle: int,
		limit: float, clearance: float, area: Rect2, reach: float) -> PackedVector2Array:
	var points := firing_positions(origin, origin, aim, obstacle)
	var forward := origin.direction_to(aim)
	for radius: float in [112.0, 240.0, 480.0]:
		if radius > limit:
			continue
		for angle: float in [-PI * 0.5, PI * 0.5, -0.8, 0.8, -2.1, 2.1, 0.0]:
			points.append(origin + forward.rotated(angle) * radius)
	if limit >= 240.0:
		for point in _route_graph(clearance, area).points:
			if origin.distance_squared_to(point) <= limit * limit:
				points.append(point)
	if limit >= 480.0:
		var rear := aim.direction_to(origin)
		for angle: float in [-1.6, 1.6, -2.4, 2.4, PI, -0.8, 0.8]:
			points.append(aim + rear.rotated(angle) * reach * 0.66)
	return points

func guard_station(station: Vector2, facing: Vector2) -> Vector2:
	if outside_ruins(station, station).is_equal_approx(station):
		return station
	for offset in [facing * -26.0, facing * -46.0, facing.orthogonal() * 26.0, facing.orthogonal() * -26.0]:
		var candidate: Vector2 = station + offset
		if outside_ruins(candidate, candidate).is_equal_approx(candidate):
			return candidate
	return station

func clear_travel(from: Vector2, to: Vector2, clearance: float, graph: RouteGraph = null) -> bool:
	if operation_ledger!=null:operation_ledger.add("route.clear_travel_calls")
	if use_empty_query_skip and graph == null and ruins.is_empty() and solid_footprints.is_empty():
		return true
	var sweep := Rect2(from, Vector2.ZERO).expand(to).grow(clearance + 0.1)
	var keys := _footprint_order
	if use_shared_navigation and _footprint_order.size() >= FOOTPRINT_GRID_MIN_SIZE:
		var small:=sweep.size.x<=BattleBoundsGrid.CELL_SIZE and sweep.size.y<=BattleBoundsGrid.CELL_SIZE
		var extended:=false
		if use_extended_sweep_grid and _footprint_order.size()>=EXTENDED_SWEEP_MIN_FOOTPRINTS and not small and sweep.position.is_finite() and sweep.end.is_finite() and clearance>=0.0:
			var first:=_footprint_sweeps._cell(sweep.position)
			var last:=_footprint_sweeps._cell(sweep.end)
			var span:=last-first+Vector2i.ONE
			# Bound dictionary traversal; retain dense scan for large ranges.
			extended=span.x>0 and span.y>0 and span.x<=16 and span.y<=16 and span.x*span.y*2<=_footprint_order.size()
		if small or extended:
			keys=_footprint_sweeps.overlapping(sweep.position,sweep.end,route_detail_ledger)
			if route_detail_ledger!=null:
				route_detail_ledger.add("detail.grid_queries")
				if extended:route_detail_ledger.add("detail.extended_queries")
	if campaign_fast_geometry and use_native_footprint_sweep and _closed_footprints.size() == solid_footprints.size():
		var prepared:=use_prepared_footprint_edges and _prepared_footprint_edges.size()==_closed_footprints.size()
		if route_detail_ledger!=null:
			var sweep_key: Array=[from,to,clearance]
			if _detail_seen_sweeps.has(sweep_key):
				route_detail_ledger.add("detail.exact_sweep_repeats")
			else:
				if _detail_seen_sweeps.size()>=8192:
					_detail_seen_sweeps.clear()
					route_detail_ledger.add("detail.exact_sweep_resets")
				_detail_seen_sweeps[sweep_key]=true
				route_detail_ledger.add("detail.exact_sweep_unique")
			var result: PackedInt64Array
			if prepared:
				result=BulletSimulation.profile_prepared_footprint_sweep(from,to,clearance,sweep,keys,_solid_bounds,solid_footprints,_closed_footprints,_prepared_footprint_edges)
				route_detail_ledger.add("detail.prepared_edge_uses",result[5])
			else:
				result=BulletSimulation.profile_footprint_sweep(from,to,clearance,sweep,keys,_solid_bounds,solid_footprints,_closed_footprints)
				route_detail_ledger.add("detail.edge_length_calculations",result[4])
			route_detail_ledger.add("detail.native_sweeps")
			route_detail_ledger.add("detail.footprint_bounds_tests",result[1])
			route_detail_ledger.add("detail.footprint_bounds_passes",result[2])
			route_detail_ledger.add("detail.polygon_tests",result[3])
			route_detail_ledger.add("detail.segment_tests",result[4])
			if result[0]==0:return false
		elif prepared:
			if not BulletSimulation.clear_prepared_footprint_sweep(from,to,clearance,sweep,keys,_solid_bounds,solid_footprints,_closed_footprints,_prepared_footprint_edges):return false
		elif not BulletSimulation.clear_footprint_sweep(from,to,clearance,sweep,keys,_solid_bounds,solid_footprints,_closed_footprints):
			return false
	else:
		for i in keys:
			if not sweep.intersects(_solid_bounds[i]):
				continue
			var polygon := solid_footprints[i]
			if (_solid_bounds[i].has_point(from) and Geometry2D.is_point_in_polygon(from, polygon)) or (_solid_bounds[i].has_point(to) and Geometry2D.is_point_in_polygon(to, polygon)):
				return false
			if campaign_fast_geometry and _closed_footprints.size() == solid_footprints.size():
				if BulletSimulation.polyline_contact(from,to,_closed_footprints[i],clearance) < INF:
					return false
			else:
				for edge in polygon.size():
					if BulletSimulation.screen_contact(from, to, polygon[edge], polygon[(edge + 1) % polygon.size()], clearance) < INF:
						return false
	if graph != null and graph.has_terrain_snapshot:
		var edges := graph.terrain_edges
		for index in range(0, edges.size(), 2):
			if route_detail_ledger!=null:route_detail_ledger.add("detail.standalone_segment_tests")
			if BulletSimulation.screen_contact(from, to, edges[index], edges[index + 1], clearance) < INF:
				return false
		return true
	var scoped := _navigation_scope and _navigation_wall_count == ruins.size()
	var walls := _navigation_walls if scoped else ruins
	for wall in walls:
		if (not scoped and _solid_edges.has(wall)) or (wall.terrain and not sweep.intersects(wall.terrain_bounds, true)):
			continue
		if route_detail_ledger!=null:route_detail_ledger.add("detail.standalone_segment_tests")
		if BulletSimulation.screen_contact(from, to, wall.points[0], wall.points[1], clearance) < INF:
			return false
	return true

func route_to(from: Vector2, destinations: PackedVector2Array, clearance: float, area: Rect2,
		avoid := Vector2.INF) -> PackedVector2Array:
	var query := begin_route(from, destinations, clearance, area, avoid)
	advance_route(query)
	return query.result

func begin_route(from: Vector2, destinations: PackedVector2Array, clearance: float, area: Rect2,
		avoid := Vector2.INF) -> RouteQuery:
	var query := RouteQuery.new()
	query.origin = from
	query.destinations = destinations
	query.clearance = clearance
	query.area = area
	query.avoid = avoid
	_initialize_route(query)
	return query

func _initialize_route(query: RouteQuery) -> void:
	var started: int=route_profile.stamp() if route_profile!=null else 0
	_initialize_route_impl(query)
	if started!=0:
		route_profile.record("specialist_route_initialize",started)

func _initialize_route_impl(query: RouteQuery) -> void:
	if operation_ledger!=null:operation_ledger.add("route.initializations")
	query.selection_cursor=0
	query.selection_best=INF
	query.selection_index=-1
	query.nodes = PackedVector2Array([query.origin])
	for point in query.destinations:
		if _valid_route_point(point, query.area, query.clearance, query.avoid):
			query.nodes.append(point)
	query.goal_count = query.nodes.size()
	if query.goal_count == 1:
		query.done = true
		return
	var direct := Vector2.INF
	var best_gap := INF
	for index in range(1, query.goal_count):
		var goal := query.nodes[index]
		var gap := query.origin.distance_squared_to(goal)
		if gap < best_gap and clear_travel(query.origin, goal, query.clearance):
			direct = goal
			best_gap = gap
	if direct != Vector2.INF:
		query.result = PackedVector2Array([direct])
		query.done = true
		return
	query.graph = _route_graph(query.clearance, query.area)
	query.nodes.append_array(query.graph.points)
	var count := query.nodes.size()
	query.costs.resize(count)
	query.costs.fill(INF)
	query.parents.resize(count)
	query.parents.fill(-1)
	query.visited.resize(count)
	query.visited.fill(0)
	query.heuristic.resize(count)
	query.heuristic.fill(0.0)
	query.current = -1
	query.next_link = 1
	# A single destination can use a straight-line lower bound to skip irrelevant detours.
	if query.goal_count == 2:
		for index in count:
			query.heuristic[index] = query.nodes[index].distance_to(query.nodes[1])
	if query.avoid.is_finite():
		for index in range(query.goal_count, count):
			if query.nodes[index].distance_squared_to(query.avoid) <= 22.0 ** 2:
				query.visited[index] = 1
	query.costs[0] = 0.0

func advance_route(query: RouteQuery, deadline_usec := -1, budget: RouteWorkBudget=null) -> bool:
	assert(budget==null or deadline_usec<0)
	var started: int=route_profile.stamp() if route_profile!=null else 0
	var result:=_advance_route_impl(query,deadline_usec,budget)
	if started!=0:
		route_profile.record("specialist_route_advance",started)
	return result

func _advance_route_impl(query: RouteQuery, deadline_usec: int, budget: RouteWorkBudget=null) -> bool:
	if query.done:
		return true
	if budget!=null and budget.remaining==0:return false
	if use_precise_route_deadline and deadline_usec >= 0 and Time.get_ticks_usec() >= deadline_usec:
		return false
	if (deadline_usec >= 0 or budget!=null or query.selection_cursor>0) and query.graph != _route_graph(query.clearance, query.area):
		# A gate or footprint can change while an incremental query is paused.
		_initialize_route(query)
		if query.done:
			return true
	var checked := 0
	var count := query.nodes.size()
	var native_minimum:=campaign_fast_geometry and use_native_route_scan and count>=NATIVE_ROUTE_SCAN_MIN
	var native_scan:=native_minimum and deadline_usec<0
	while true:
		if deadline_usec >= 0 and checked % 12 == 0 and Time.get_ticks_usec() >= deadline_usec:
			return false
		if query.current < 0:
			if budget==null and query.selection_cursor==0:
				var best := INF
				if operation_ledger!=null:operation_ledger.add("route.selection_slots",count)
				if native_minimum:
					query.current=BulletSimulation.route_minimum_index(query.costs,query.heuristic,query.visited,0,count,best)
					if operation_ledger!=null:route_native_selection_slots+=count
				else:
					for index in count:
						if query.visited[index] != 0:
							continue
						var priority := query.costs[index] + query.heuristic[index]
						if priority < best:
							best = priority
							query.current = index
			else:
				# Resume a partial minimum scan, retaining the original strict
				# comparison and index order (including equal-priority ties).
				var end:=count if budget==null else mini(count,query.selection_cursor+budget.remaining)
				var slots:=end-query.selection_cursor
				if budget!=null:budget.take(slots)
				if operation_ledger!=null:operation_ledger.add("route.selection_slots",slots)
				if native_minimum and slots>=NATIVE_ROUTE_SCAN_MIN:
					var index:=BulletSimulation.route_minimum_index(query.costs,query.heuristic,query.visited,query.selection_cursor,end,query.selection_best)
					if index>=0:
						query.selection_best=query.costs[index]+query.heuristic[index]
						query.selection_index=index
					if operation_ledger!=null:route_native_selection_slots+=slots
				else:
					for index in range(query.selection_cursor,end):
						if query.visited[index]!=0:continue
						var priority:=query.costs[index]+query.heuristic[index]
						if priority<query.selection_best:
							query.selection_best=priority
							query.selection_index=index
				query.selection_cursor=end
				if end<count:return false
				query.current=query.selection_index
				query.selection_cursor=0
				query.selection_best=INF
				query.selection_index=-1
			if query.current < 0 or (query.current > 0 and query.current < query.goal_count):
				var node := query.current
				while node > 0:
					query.result.append(query.nodes[node])
					node = query.parents[node]
				query.result.reverse()
				query.done = true
				return true
			if operation_ledger!=null:operation_ledger.add("route.expansions")
			query.visited[query.current] = 1
		var current := query.current
		while query.next_link < count:
			# Candidate costs for different destination indices are independent
			# during this expansion. Preserve original link order and charge
			# every skipped slot, even when no candidate improves a cost.
			if native_scan:
				var batch_end:=mini(count,query.next_link+128)
				if budget!=null:batch_end=mini(batch_end,query.next_link+budget.remaining)
				var batch_slots:=batch_end-query.next_link
				if batch_slots>=NATIVE_ROUTE_SCAN_MIN:
					var candidates:=BulletSimulation.route_link_candidates(query.nodes,query.costs,query.visited,current,query.next_link,batch_end)
					if budget!=null:budget.take(batch_slots)
					if operation_ledger!=null:
						operation_ledger.add("route.link_slots",batch_slots)
						route_native_link_slots+=batch_slots
						route_native_link_candidates+=candidates.size() >> 1
					query.next_link=batch_end
					for candidate in range(0,candidates.size(),2):
						var next:=int(candidates[candidate])
						if operation_ledger!=null:operation_ledger.add("route.visibility_requests")
						var clear:bool
						if current>=query.goal_count and next>=query.goal_count:
							clear=static_route_link(query.graph,current-query.goal_count,next-query.goal_count,query.clearance)
						else:
							clear=clear_travel(query.nodes[current],query.nodes[next],query.clearance,query.graph)
						if clear:
							query.costs[next]=candidates[candidate+1]
							query.parents[next]=current
					continue
			if deadline_usec >= 0 and checked % 12 == 0 and Time.get_ticks_usec() >= deadline_usec:
				return false
			if budget!=null and not budget.take():return false
			checked += 1
			if operation_ledger!=null:operation_ledger.add("route.link_slots")
			var next := query.next_link
			query.next_link += 1
			if query.visited[next] != 0:
				continue
			var cost := query.costs[current] + query.nodes[current].distance_to(query.nodes[next])
			if cost >= query.costs[next]:
				continue
			# Visibility checks may cross many footprints. Do not start a
			# new expensive check after the shared deadline; resume this
			# exact candidate next tick. Synchronous routes are unchanged.
			if use_precise_route_deadline and deadline_usec >= 0 and Time.get_ticks_usec() >= deadline_usec:
				query.next_link -= 1
				return false
			if operation_ledger!=null:operation_ledger.add("route.visibility_requests")
			var clear: bool
			if current >= query.goal_count and next >= query.goal_count:
				clear = static_route_link(query.graph, current - query.goal_count, next - query.goal_count, query.clearance)
			else:
				clear = clear_travel(query.nodes[current], query.nodes[next], query.clearance, query.graph)
			if clear:
				query.costs[next] = cost
				query.parents[next] = current
		query.current = -1
		query.next_link = 1
	return false

func _route_graph(clearance: float, area: Rect2) -> RouteGraph:
	if route_detail_ledger!=null:route_detail_ledger.add("detail.graph_requests")
	# Standalone walls can be updated directly; footprints change through add_footprint.
	var wall_points := PackedVector2Array()
	var scoped := _navigation_scope and _navigation_wall_count == ruins.size()
	var walls := _navigation_walls if scoped else ruins
	if route_detail_ledger!=null:route_detail_ledger.add("detail.graph_wall_visits",walls.size())
	for wall in walls:
		if scoped or not _solid_edges.has(wall):
			wall_points.append_array(wall.points)
	if wall_points != _graph_wall_points:
		if route_detail_ledger!=null:route_detail_ledger.add("detail.graph_invalidations")
		_route_graphs.clear()
		_graph_wall_points = wall_points
	var key := [clearance, area]
	if _route_graphs.has(key):
		if route_detail_ledger!=null:route_detail_ledger.add("detail.graph_hits")
		return _route_graphs[key]
	var started: int=route_profile.stamp() if route_profile!=null else 0
	if route_detail_ledger!=null:route_detail_ledger.add("detail.graph_builds")
	var graph := RouteGraph.new()
	graph.terrain_edges = wall_points
	graph.has_terrain_snapshot = true
	for i in range(0, wall_points.size(), 2):
		var a := wall_points[i]
		var b := wall_points[i + 1]
		var axis := a.direction_to(b)
		var offset := axis * (clearance + 7.0)
		var flank := axis.orthogonal() * (clearance + 7.0)
		for tip in [a - offset, b + offset]:
			for point: Vector2 in [tip + flank, tip - flank]:
				if _valid_route_point(point, area, clearance, Vector2.INF, graph):
					graph.points.append(point)
	# One outward routing node per vertex avoids four duplicate nodes per wall segment.
	for polygon in solid_footprints:
		var center := Vector2.ZERO
		for vertex in polygon:
			center += vertex
		center /= polygon.size()
		for vertex in polygon:
			var point := vertex + center.direction_to(vertex) * (clearance * 1.8 + 9.0)
			point = outside_ruins(point, point, clearance + 3.0, graph)
			if _valid_route_point(point, area, clearance, Vector2.INF, graph):
				graph.points.append(point)
	graph.links.resize(graph.points.size() * graph.points.size())
	_route_graphs[key] = graph
	if started!=0:
		route_profile.record("specialist_route_graph_build",started)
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
	if operation_ledger!=null:operation_ledger.add("route.static_link_requests")
	if graph.links[index] == 0:
		if operation_ledger!=null:operation_ledger.add("route.static_link_misses")
		var state := 2 if clear_travel(graph.points[from], graph.points[to], clearance, graph) else 1
		graph.links[index] = state
		graph.links[to * count + from] = state
	return graph.links[index] == 2

func _valid_route_point(point: Vector2, area: Rect2, clearance: float, avoid: Vector2, graph: RouteGraph = null) -> bool:
	return area.has_point(point) and point.distance_squared_to(avoid) > 22.0 ** 2 and outside_ruins(point, point, clearance, graph).is_equal_approx(point)

func outside_ruins(point: Vector2, previous: Vector2, clearance := BODY_CLEARANCE, graph: RouteGraph = null) -> Vector2:
	if graph != null and graph.has_terrain_snapshot:
		for i in range(0, graph.terrain_edges.size(), 2):
			point = _push_outside_edge(point, previous, graph.terrain_edges[i], graph.terrain_edges[i + 1], clearance)
	else:
		var scoped := _navigation_scope and _navigation_wall_count == ruins.size()
		var walls := _navigation_walls if scoped else ruins
		for wall in walls:
			if scoped or not _solid_edges.has(wall):
				point = _push_outside_edge(point, previous, wall.points[0], wall.points[1], clearance)
	for i in 3:
		var before := point
		var candidates := _footprint_order
		if use_shared_navigation and candidates.size() >= FOOTPRINT_GRID_MIN_SIZE and clearance + 0.1 <= FOOTPRINT_GRID_PADDING:
			candidates = _footprint_points.at(before)
		for index in candidates:
			if route_detail_ledger!=null:route_detail_ledger.add("detail.point_bounds_tests")
			if not _solid_bounds[index].grow(clearance + 0.1).has_point(point):
				continue
			if route_detail_ledger!=null:route_detail_ledger.add("detail.point_pushes")
			point = footprint_outside(point, solid_footprints[index], clearance)
			if candidates.size() != _footprint_order.size() and point != before:
				# A push can enter another footprint's cell. Preserve original
				# collision order for the remaining checks in this pass.
				for following in range(index + 1, _footprint_order.size()):
					if route_detail_ledger!=null:route_detail_ledger.add("detail.point_bounds_tests")
					if _solid_bounds[following].grow(clearance + 0.1).has_point(point):
						if route_detail_ledger!=null:route_detail_ledger.add("detail.point_pushes")
						point = footprint_outside(point, solid_footprints[following], clearance)
				break
		if point.is_equal_approx(before):
			break
	return point

static func _push_outside_edge(point: Vector2, previous: Vector2, start: Vector2, end: Vector2, clearance: float) -> Vector2:
	var near := Geometry2D.get_closest_point_to_segment(point, start, end)
	if point.distance_squared_to(near) >= clearance * clearance:
		return point
	var normal := near.direction_to(point)
	if normal == Vector2.ZERO:
		normal = start.direction_to(end).orthogonal()
		if normal.dot(previous - near) < 0:
			normal = -normal
	return near + normal * clearance

static func rear_point(guard: Vector2, threat: Vector2, depth: float) -> Vector2:
	return guard + threat.direction_to(guard) * depth

static func faces_shot(guard: Vector2, facing: Vector2, source: Vector2, target: Vector2) -> bool:
	return BulletSimulation.shield_contact(source, target, guard, facing) < INF
