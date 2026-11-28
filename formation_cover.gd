class_name FormationCover
extends RefCounted

const WARD_COOLDOWN := 8.0
const REAR_GAP := 92.0
const BODY_CLEARANCE := 18.0
const SHOT_CLEARANCE := BarrierSystem.HALF_WIDTH + 3.5

var barriers: BarrierSystem
var ruins: Array[BarrierSystem.Wall] = []
var occupied := {}

func _init(system: BarrierSystem, small_field: bool) -> void:
	barriers = system
	if small_field:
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

func firing_obstacle(from: Vector2, to: Vector2) -> int:
	var first := -1
	var nearest := INF
	for index in ruins.size():
		var edge := ruins[index].points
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

func walk_target(point: Vector2, goal: Vector2) -> Vector2:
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
		if point.distance_squared_to(near_corner) < 12.0 * 12.0 or (point - corner).dot(axis if corner == right else -axis) >= -2.0:
			return corner - normal * 21.0
		return near_corner
	return goal

func outside_ruins(point: Vector2, previous: Vector2) -> Vector2:
	for wall in ruins:
		var near := Geometry2D.get_closest_point_to_segment(point, wall.points[0], wall.points[1])
		if point.distance_squared_to(near) < BODY_CLEARANCE * BODY_CLEARANCE:
			var normal := near.direction_to(point)
			if normal == Vector2.ZERO:
				normal = wall.points[0].direction_to(wall.points[1]).orthogonal()
				if normal.dot(previous - near) < 0:
					normal = -normal
			point = near + normal * BODY_CLEARANCE
	return point

static func rear_point(guard: Vector2, threat: Vector2, depth: float) -> Vector2:
	return guard + threat.direction_to(guard) * depth

static func faces_shot(guard: Vector2, facing: Vector2, source: Vector2, target: Vector2) -> bool:
	return BulletSimulation.shield_contact(source, target, guard, facing) < INF