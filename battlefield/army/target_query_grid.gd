extends RefCounted
const CELL := 160.0
var buckets: Array[Dictionary] = [{},{}]
var entries: Dictionary = {}
var sequence: Dictionary = {}

static func cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x/CELL),floori(point.y/CELL))

func clear() -> void:
	entries.clear()
	sequence.clear()
	for team in 2:
		buckets[team].clear()

func rebuild(targets: Array[Array]) -> void:
	clear()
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
	if not entries.has(target):
		return
	var old: Vector2i = entries[target]
	var key := cell(target.position)
	if key == old:
		return
	var team := target.team
	buckets[team][old].erase(target)
	if buckets[team][old].is_empty():
		buckets[team].erase(old)
	if not buckets[team].has(key):
		buckets[team][key] = {}
	buckets[team][key][target] = true
	entries[target] = key

func within(team: int, point: Vector2, radius: float) -> Array[CombatTarget]:
	var found: Array[CombatTarget] = []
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
