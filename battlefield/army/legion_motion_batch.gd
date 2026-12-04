extends RefCounted

const MIN_SQUAD_SIZE := 12

var _solver := LegionMovement.new()
var _squad: BattalionBattle.Squad
var _orders: Dictionary[BattalionBattle.Soldier, Vector4] = {}

func begin(squad: BattalionBattle.Squad) -> void:
	_squad = squad
	_orders.clear()

func request(unit: BattalionBattle.Soldier, waypoint: Vector2, speed: float, clock: float) -> void:
	_orders[unit] = Vector4(waypoint.x, waypoint.y, speed * unit.movement_factor(clock), unit.skeleton.spacing)

func finish(battle: BattalionBattle, delta: float) -> void:
	if _orders.is_empty():
		_squad = null
		return
	var positions := PackedVector2Array()
	var velocities := PackedVector2Array()
	var requests := PackedVector4Array()
	var participants: Array[BattalionBattle.Soldier] = []
	for unit in _squad.soldiers:
		if not unit.active or unit.hp <= 0.0 or unit.deployment_pending:
			continue
		participants.append(unit)
		positions.append(unit.position)
		velocities.append(unit.velocity)
		requests.append(_orders.get(unit, Vector4.ZERO))
	var integrated := _solver.solve(positions, velocities, requests, delta)
	for index in participants.size():
		if requests[index].w <= 0.0:
			continue
		var unit := participants[index]
		unit.velocity = integrated[index]
		battle.move_unit_step(unit, delta)
		if unit.velocity.length_squared() > 30.0 ** 2:
			unit.skeleton.facing = unit.velocity.normalized()
	_orders.clear()
	_squad = null
