class_name BarrierSystem
extends RefCounted

const REACH := 140.0
const MIN_LENGTH := 40.0
const MAX_LENGTH := 280.0
const WARD_HALF_SPAN := 74.0
const CURVED_WARD_HP := 19.2
const CURVED_WARD_DURATION := 3.0
const WARD_DURATION := 1.2
const HALF_WIDTH := 4.0
const DEPLOY_DELAY := 0.12
const LIFETIME := 3.0
const COOLDOWN := 0.35
const FOCUS_COST := 8.0
const BREAK_DURATION := 0.32
const MAX_BREAKS := 16
class Wall:
	# Invalidates the campaign's immutable sight geometry on terrain edits.
	# Moving combat wards are not part of FormationCover.ruins.
	static var terrain_revision := 0
	var points: PackedVector2Array:
		set(value):
			points = value
			if terrain:
				_update_terrain_bounds()
				terrain_revision += 1
	var background_terrain := false
	var terrain := false:
		set(value):
			if terrain != value:
				terrain_revision += 1
			terrain = value
			if terrain:
				_update_terrain_bounds()
	var terrain_bounds := Rect2()
	var squad_ward := false
	var marked_absorbed := 0.0
	var length := 0.0
	var team: int
	var hp: float
	var max_hp: float
	var deploy_at: float
	var expires_at: float
	var cast_origin := Vector2.INF
	var undead_ward := false
	var ward_anchor: WeakRef
	var ward_offsets := PackedVector2Array()
	var ward_hits: Array[Vector3] = []

	func _update_terrain_bounds() -> void:
		terrain_bounds = Rect2(points[0], Vector2.ZERO).expand(points[1]) if points.size() >= 2 else Rect2()

	func follow(target: CombatTarget) -> void:
		ward_anchor = weakref(target)
		for point in points:
			ward_offsets.append(point - target.position)

	func sync_ward() -> void:
		if ward_anchor == null:
			return
		var target := ward_anchor.get_ref() as CombatTarget
		if target == null or not target.active or target.hp <= 0.0:
			hp = 0.0
			return
		for i in points.size():
			points[i] = target.position + ward_offsets[i]

	func midpoint() -> Vector2:
		var remaining := length * 0.5
		for i in range(1, points.size()):
			var segment := points[i - 1].distance_to(points[i])
			if remaining <= segment:
				return points[i - 1].lerp(points[i], remaining / maxf(segment, 0.001))
			remaining -= segment
		return points[-1]


class WallBreak:
	var fragments := PackedVector4Array()
	var origin := Vector2.ZERO
	var started_at := 0.0
	var team := 0
	var curved_ward := false
	var ward_panel := false

var walls: Array[Wall] = []
var breaks: Array[WallBreak] = []
const MAX_MANA := 100.0
var item_max_mana := MAX_MANA
var item_wall_multiplier := 1.0
var mana := PackedFloat32Array([MAX_MANA, MAX_MANA])
var ready_at := PackedFloat32Array([0.0, 0.0])
var clock := 0.0

func advance(delta: float, restore_player_mana := true) -> void:
	clock += delta
	if not breaks.is_empty():
		var visual_time := CombatEffects.now()
		while not breaks.is_empty() and visual_time - breaks[0].started_at >= BREAK_DURATION:
			breaks.pop_front()
	for team in 2:
		if team != 0 or restore_player_mana:
			mana[team] = minf(item_max_mana if team == 0 else MAX_MANA, mana[team] + delta * 14.0)
	for i in range(walls.size() - 1, -1, -1):
		if walls[i].hp <= 0.0 or walls[i].expires_at <= clock:
			walls.remove_at(i)

func record_break(wall: Wall, impacts: PackedFloat32Array) -> void:
	var effect := WallBreak.new()
	effect.origin = wall.midpoint()
	effect.started_at = CombatEffects.now()
	effect.team = wall.team
	effect.curved_ward = wall.squad_ward
	effect.ward_panel = wall.ward_anchor != null
	for impact in range(impacts.size() - 6, -1, -6):
		if impacts[impact + 5] >= 0.0:
			continue
		var point := Vector2(impacts[impact], impacts[impact + 1])
		var on_wall := false
		for i in range(1, wall.points.size()):
			var closest := Geometry2D.get_closest_point_to_segment(point, wall.points[i - 1], wall.points[i])
			if point.distance_squared_to(closest) <= 1.5 ** 2:
				on_wall = true
				break
		if on_wall:
			effect.origin = point
			break
	for i in range(1, wall.points.size()):
		var a := wall.points[i - 1]
		var b := wall.points[i]
		var pieces := maxi(1, ceili(a.distance_to(b) / 20.0))
		for part in pieces:
			var from := a.lerp(b, float(part) / pieces)
			var to := a.lerp(b, float(part + 1) / pieces)
			effect.fragments.append(Vector4(from.x, from.y, to.x, to.y))
	if breaks.size() >= MAX_BREAKS:
		breaks.pop_front()
	breaks.append(effect)

func set_item_stats(mana_multiplier: float, wall_multiplier: float) -> void:
	var ratio := mana[0]/maxf(1.0,item_max_mana)
	item_max_mana = MAX_MANA*mana_multiplier
	mana[0] = clampf(ratio*item_max_mana,0.0,item_max_mana)
	for wall in walls:
		if wall.team == 0 and not wall.terrain and not wall.squad_ward and wall.max_hp > 0.0:
			var health_ratio := wall.hp/wall.max_hp
			wall.max_hp = wall.max_hp/maxf(0.01,item_wall_multiplier)*wall_multiplier
			wall.hp = wall.max_hp*health_ratio
	item_wall_multiplier = wall_multiplier

func cost(length: float) -> float:
	return lerpf(12.0, 34.0, _length_ratio(length))

func health(length: float) -> float:
	return lerpf(20.0, 7.6, _length_ratio(length))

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

func place_path(points: PackedVector2Array, field: Rect2, cast_origin := Vector2.INF) -> bool:
	if not can_place_path(points, field):
		return false
	var length := path_length(points)
	var wall := _commit(0, points, cost(length), health(length), DEPLOY_DELAY, LIFETIME)
	wall.cast_origin = cast_origin
	return true

func _can_commit(team: int, price: float) -> bool:
	if mana[team] < price or clock < ready_at[team]:
		return false
	var count := 0
	for wall in walls:
		if wall.team == team and not wall.squad_ward and wall.hp > 0.0:
			count += 1
	return count < 2

func _commit(team: int, points: PackedVector2Array, price: float, hp: float, delay: float, duration: float) -> Wall:
	var wall := _add_wall(team, points, hp*(item_wall_multiplier if team == 0 else 1.0), delay, duration)
	mana[team] -= price
	ready_at[team] = clock + COOLDOWN
	return wall

func add_ruin(a: Vector2, b: Vector2, background := false) -> Wall:
	var wall := _add_wall(-1, PackedVector2Array([a, b]), INF, 0.0, INF)
	wall.terrain = true
	wall.background_terrain = background
	return wall

func cast_ward(team: int, center: Vector2, threat: Vector2) -> void:
	var side := center.direction_to(threat).orthogonal() * WARD_HALF_SPAN
	var wall := _add_wall(team, PackedVector2Array([center - side, center + side]), 9.6, 0.0, WARD_DURATION)
	wall.squad_ward = true

func cast_curved_ward(team: int, points: PackedVector2Array, cast_origin := Vector2.INF, target: CombatTarget = null, undead_ward := false) -> void:
	var wall := _add_wall(team, points, CURVED_WARD_HP, 0.0, CURVED_WARD_DURATION)
	wall.squad_ward = true
	wall.cast_origin = cast_origin
	wall.undead_ward = undead_ward
	if target != null:
		wall.follow(target)

func record_ward_impacts(impacts: PackedFloat32Array) -> void:
	if impacts.is_empty():
		return
	for wall in walls:
		if wall.ward_anchor == null or wall.hp <= 0.0:
			continue
		var center := wall.points[wall.points.size() >> 1]
		for i in range(0, impacts.size(), 6):
			if impacts[i + 5] >= 0.0 or not int(impacts[i + 4]) in [CombatEffects.WALL, CombatEffects.GUARD, BattleSpells.LIGHTNING_IMPACT]:
				continue
			var point := Vector2(impacts[i], impacts[i + 1])
			if point.distance_squared_to(center) > 85.0 ** 2:
				continue
			for j in range(1, wall.points.size()):
				if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point, wall.points[j - 1], wall.points[j])) <= 1.5 ** 2:
					if wall.ward_hits.size() >= 5:
						wall.ward_hits.pop_front()
					var offset := point - center
					wall.ward_hits.append(Vector3(offset.x, offset.y, clock))
					break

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
