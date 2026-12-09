class_name PreparationConversation
extends RefCounted

# A preparation-only group. No dialogue text, UI or combat logic.
var participants: Array[BattalionBattle.Soldier] = []
var positions := PackedVector2Array()
var active := false
var started_at := -INF
var ended_at := -INF

func begin(units: Array[BattalionBattle.Soldier], clock: float) -> void:
	participants = units.duplicate()
	positions.clear()
	for unit in participants:
		positions.append(unit.position)
	started_at = clock
	ended_at = -INF
	active = participants.size() >= 2
	advance(clock, true)

func advance(clock: float, preparing: bool) -> void:
	if not active:
		return
	if not preparing:
		stop(clock)
		return
	for i in participants.size():
		var unit := participants[i]
		if unit.hp <= 0.0 or not unit.active or clock < maxf(unit.stun_until,unit.blink_until) or unit.position.distance_squared_to(positions[i]) > 0.01:
			stop(clock)
			return
	var center := Vector2.ZERO
	for point in positions:
		center += point
	center /= float(positions.size())
	for unit in participants:
		unit.previous = unit.position
		unit.velocity = Vector2.ZERO
		var facing := unit.position.direction_to(center)
		if facing == Vector2.ZERO:
			continue
		unit.attack_direction = facing
		unit.ranged_facing = facing
		if unit.skeleton != null:
			unit.skeleton.facing = facing
			unit.skeleton.mark_native_dirty()

func stop(clock: float) -> void:
	if not active:
		return
	active = false
	ended_at = clock
