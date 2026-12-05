extends RefCounted

const CELL := 72.0
var cells := {}
var max_radius := 0.0

func _init(occupied := PackedVector3Array()) -> void:
	for body in occupied:
		add(Vector2(body.x, body.y), body.z)

func _cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / CELL), floori(point.y / CELL))

func add(point: Vector2, radius: float) -> void:
	var key := _cell(point)
	if not cells.has(key):
		cells[key] = []
	cells[key].append(Vector3(point.x, point.y, radius))
	max_radius = maxf(max_radius, radius)

func is_free(point: Vector2, radius: float) -> bool:
	var reach := radius + max_radius
	var low := _cell(point - Vector2.ONE * reach)
	var high := _cell(point + Vector2.ONE * reach)
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var key := Vector2i(x, y)
			if not cells.has(key):
				continue
			for body: Vector3 in cells[key]:
				if point.distance_squared_to(Vector2(body.x, body.y)) < (radius + body.z) ** 2:
					return false
	return true
