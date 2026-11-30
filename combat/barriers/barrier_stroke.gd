class_name BarrierStroke
extends RefCounted

const SPACING := 4.0

var points := PackedVector2Array()
var length := 0.0

func _init(start: Vector2) -> void:
	points.append(start)

func sample(point: Vector2, final: bool = false) -> void:
	var available := BarrierSystem.MAX_LENGTH - length
	if available <= 0.001:
		return
	var last := points[-1]
	var distance := last.distance_to(point)
	if distance <= 0.001 or (not final and distance < SPACING and distance < available):
		return
	var traveled := minf(available, distance)
	points.append(last.lerp(point, traveled / distance))
	length += traveled
