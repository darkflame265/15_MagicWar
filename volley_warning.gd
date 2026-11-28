class_name VolleyWarning
extends RefCounted

var team: int
var source: Vector2
var launch_at: float
var lifetime: float
var rays := PackedVector4Array()
var spent := PackedByteArray()
var damage := PackedFloat32Array()
var released := false
var cancelled := false

func _init(source_team: int, origin: Vector2, time: float, flight_time: float) -> void:
	team = source_team
	source = origin
	launch_at = time
	lifetime = flight_time

func add_ray(origin: Vector2, velocity: Vector2, power: float) -> void:
	rays.append(Vector4(origin.x, origin.y, velocity.x, velocity.y))
	spent.append(0)
	damage.append(power)

func clear_rays() -> void:
	rays.clear()
	spent.clear()
	damage.clear()

func expired(clock: float) -> bool:
	return cancelled or clock >= launch_at + lifetime