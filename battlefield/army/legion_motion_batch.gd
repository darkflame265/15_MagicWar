extends RefCounted

const MIN_SQUAD_SIZE := 12

var _solver: LegionMovement
var _squad: BattalionBattle.Squad
var _orders: Dictionary[BattalionBattle.Soldier, Vector4] = {}
var _positions := PackedVector2Array()
var _velocities := PackedVector2Array()
var _requests := PackedVector4Array()
var _participants: Array[BattalionBattle.Soldier] = []

func begin(squad: BattalionBattle.Squad) -> void:
	_squad = squad
	_orders.clear()

func request(unit: BattalionBattle.Soldier, waypoint: Vector2, speed: float, clock: float) -> void:
	_orders[unit] = Vector4(waypoint.x, waypoint.y, speed * unit.movement_factor(clock), unit.skeleton.spacing)

func finish(battle: BattalionBattle, delta: float) -> void:
	if _orders.is_empty():
		_squad = null
		return
	_positions.clear()
	_velocities.clear()
	_requests.clear()
	_participants.clear()
	for unit in _squad.soldiers:
		if not unit.active or unit.hp <= 0.0 or unit.deployment_pending:
			continue
		_participants.append(unit)
		_positions.append(unit.position)
		_velocities.append(unit.velocity)
		_requests.append(_orders.get(unit, Vector4.ZERO))
	if _solver==null:
		_solver=LegionMovement.new()
	var integrated := _solver.solve(_positions, _velocities, _requests, delta)
	for index in _participants.size():
		if _requests[index].w <= 0.0:
			continue
		var unit := _participants[index]
		unit.velocity = integrated[index]
		battle.move_unit_step(unit, delta)
		if unit.velocity.length_squared() > 30.0 ** 2:
			unit.skeleton.facing = unit.velocity.normalized()
			unit.skeleton.mark_native_dirty()
	_orders.clear()
	_participants.clear()
	_squad = null
