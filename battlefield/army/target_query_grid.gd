extends RefCounted
const CELL := 160.0
var use_native := true
var share_cell_queries := false
var shared_query_hits := 0
var shared_query_misses := 0
var _cell_queries: Array[Dictionary] = [{},{}]
var _native: RefCounted
var _ordered: Array[CombatTarget] = []
var _indices := {}
var _points := PackedVector2Array()
var _teams := PackedInt32Array()

func _init() -> void:
	if ClassDB.class_exists("ArmySpatialGrid"):
		_native = ClassDB.instantiate("ArmySpatialGrid") as RefCounted

var buckets: Array[Dictionary] = [{},{}]
var entries: Dictionary = {}
var sequence: Dictionary = {}

static func cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x/CELL),floori(point.y/CELL))

func clear() -> void:
	_ordered.clear()
	_indices.clear()
	_points.clear()
	_teams.clear()
	entries.clear()
	sequence.clear()
	for team in 2:
		buckets[team].clear()
		_cell_queries[team].clear()

func rebuild(targets: Array[Array]) -> void:
	clear()
	if use_native and _native != null:
		for team in 2:
			for target: CombatTarget in targets[team]:
				_indices[target] = _ordered.size()
				_ordered.append(target)
				_points.append(target.position)
				_teams.append(team)
		_native.rebuild(_points,_teams)
		return
	for team in 2:
		var index := 0
		for target: CombatTarget in targets[team]:
			var key := cell(target.position)
			if not buckets[team].has(key):
				buckets[team][key] = {}
			buckets[team][key][target] = true
			entries[target] = key
			sequence[target] = index
			index += 1

func moved(target: CombatTarget) -> void:
	if use_native and _native != null:
		if _indices.has(target):
			var index := int(_indices[target])
			if share_cell_queries:
				if cell(_points[index]) != cell(target.position):
					_cell_queries[_teams[index]].clear()
				_points[index] = target.position
			_native.move_index(index,target.position)
		return
	if not entries.has(target):
		return
	var old: Vector2i = entries[target]
	var key := cell(target.position)
	if key == old:
		return
	var team := target.team
	if share_cell_queries:
		_cell_queries[team].clear()
	buckets[team][old].erase(target)
	if buckets[team][old].is_empty():
		buckets[team].erase(old)
	if not buckets[team].has(key):
		buckets[team][key] = {}
	buckets[team][key][target] = true
	entries[target] = key

func within(team: int, point: Vector2, radius: float) -> Array[CombatTarget]:
	if not share_cell_queries:
		return _within_exact(team,point,radius)
	var origin_cell := cell(point)
	var key := Vector3(origin_cell.x,origin_cell.y,radius)
	var cache := _cell_queries[team]
	if not cache.has(key):
		var center := (Vector2(origin_cell)+Vector2(0.5,0.5))*CELL
		# Query centers move by half a diagonal and a target can move
		# by a full diagonal before leaving its cell and clearing this cache.
		cache[key] = _within_exact(team,center,radius+CELL*sqrt(4.5)+0.01)
		shared_query_misses += 1
	else:
		shared_query_hits += 1
	var found: Array[CombatTarget] = []
	var radius_sq := radius*radius
	for target: CombatTarget in cache[key]:
		if target.position.distance_squared_to(point) <= radius_sq:
			found.append(target)
	return found

func _within_exact(team: int, point: Vector2, radius: float) -> Array[CombatTarget]:
	var found: Array[CombatTarget] = []
	if use_native and _native != null:
		if _ordered.is_empty():
			return found
		var indices: PackedInt32Array = _native.within(team,point,radius)
		for index in indices:
			var target := _ordered[index]
			if target.position.distance_squared_to(point) <= radius*radius:
				found.append(target)
		return found
	var low := cell(point-Vector2.ONE*radius)
	var high := cell(point+Vector2.ONE*radius)
	var radius_sq := radius*radius
	for y in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			var key := Vector2i(x,y)
			if not buckets[team].has(key):
				continue
			for target: CombatTarget in buckets[team][key]:
				if target.position.distance_squared_to(point) <= radius_sq:
					found.append(target)
	found.sort_custom(func(a: CombatTarget,b: CombatTarget) -> bool: return int(sequence[a]) < int(sequence[b]))
	return found
