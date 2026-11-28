class_name BarrierSystem
extends RefCounted

const REACH := 140.0
const MIN_LENGTH := 40.0
const MAX_LENGTH := 280.0
const HALF_WIDTH := 4.0
const DEPLOY_DELAY := 0.12
const LIFETIME := 1.8
const COOLDOWN := 0.35
const FOCUS_COST := 8.0
class Wall:
	var points: PackedVector2Array
	var terrain := false
	var squad_ward := false
	var marked_absorbed := 0.0
	var length := 0.0
	var team: int
	var hp: float
	var max_hp: float
	var deploy_at: float
	var expires_at: float

	func midpoint() -> Vector2:
		var remaining := length * 0.5
		for i in range(1, points.size()):
			var segment := points[i - 1].distance_to(points[i])
			if remaining <= segment:
				return points[i - 1].lerp(points[i], remaining / maxf(segment, 0.001))
			remaining -= segment
		return points[-1]


var walls: Array[Wall] = []
var mana := PackedFloat32Array([100.0, 100.0])
var ready_at := PackedFloat32Array([0.0, 0.0])
var clock := 0.0

func advance(delta: float) -> void:
	clock += delta
	for team in 2:
		mana[team] = minf(100.0, mana[team] + delta * 14.0)
	for i in range(walls.size() - 1, -1, -1):
		if walls[i].hp <= 0.0 or walls[i].expires_at <= clock:
			walls.remove_at(i)

func cost(length: float) -> float:
	return lerpf(12.0, 34.0, _length_ratio(length))

func health(length: float) -> float:
	return lerpf(100.0, 38.0, _length_ratio(length))

func can_place(team: int, center: Vector2, start: Vector2, finish: Vector2, bodies: PackedVector2Array, reserve: float = 0.0) -> bool:
	var length := start.distance_to(finish)
	if length < MIN_LENGTH or length > MAX_LENGTH + 0.001 or not _can_commit(team, cost(length) + reserve):
		return false
	if center.distance_squared_to(start) > REACH * REACH or center.distance_squared_to(finish) > REACH * REACH:
		return false
	for body in bodies:
		if body.distance_squared_to(Geometry2D.get_closest_point_to_segment(body, start, finish)) < pow(14.0 + HALF_WIDTH, 2):
			return false
	return true

func place(team: int, center: Vector2, start: Vector2, finish: Vector2, bodies: PackedVector2Array) -> bool:
	if not can_place(team, center, start, finish, bodies):
		return false
	var length := start.distance_to(finish)
	_commit(team, PackedVector2Array([start, finish]), cost(length), health(length), DEPLOY_DELAY, LIFETIME)
	return true

func path_length(points: PackedVector2Array) -> float:
	var length := 0.0
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
	return length

func can_place_path(points: PackedVector2Array, field: Rect2, reserve: float = 0.0) -> bool:
	var length := path_length(points)
	if length < MIN_LENGTH or length > MAX_LENGTH + 0.002 or not _can_commit(0, cost(length) + reserve):
		return false
	var bounds := field.grow(0.001)
	for point in points:
		if not bounds.has_point(point):
			return false
	return true

func place_path(points: PackedVector2Array, field: Rect2) -> bool:
	if not can_place_path(points, field):
		return false
	var length := path_length(points)
	_commit(0, points, cost(length), health(length), DEPLOY_DELAY, LIFETIME)
	return true

func _can_commit(team: int, price: float) -> bool:
	if mana[team] < price or clock < ready_at[team]:
		return false
	var count := 0
	for wall in walls:
		if wall.team == team and not wall.squad_ward and wall.hp > 0.0:
			count += 1
	return count < 2

func _commit(team: int, points: PackedVector2Array, price: float, hp: float, delay: float, duration: float) -> void:
	_add_wall(team, points, hp, delay, duration)
	mana[team] -= price
	ready_at[team] = clock + COOLDOWN

func add_ruin(a: Vector2, b: Vector2) -> Wall:
	var wall := _add_wall(-1, PackedVector2Array([a, b]), INF, 0.0, INF)
	wall.terrain = true
	return wall

func cast_ward(team: int, center: Vector2, threat: Vector2) -> void:
	var side := center.direction_to(threat).orthogonal() * 74.0
	var wall := _add_wall(team, PackedVector2Array([center - side, center + side]), 48.0, 0.0, 1.2)
	wall.squad_ward = true

func _add_wall(team: int, points: PackedVector2Array, hp: float, delay: float, duration: float) -> Wall:
	var wall := Wall.new()
	wall.points = points.duplicate()
	wall.length = path_length(points)
	wall.team = team
	wall.hp = hp
	wall.max_hp = hp
	wall.deploy_at = clock + delay
	wall.expires_at = wall.deploy_at + duration
	walls.append(wall)
	return wall

func _length_ratio(length: float) -> float:
	return clampf(inverse_lerp(MIN_LENGTH, MAX_LENGTH, length), 0.0, 1.0)
