class_name GiantSkeleton
extends SkeletonInfantry

const MAX_HEALTH := 80.0
const HIT_RADIUS := 26.0
const MOVEMENT_CLEARANCE := 24.0
const SWEEP_DAMAGE := 4.0

var walk_distance := 0.0

func _init() -> void:
	speed = 132.0
	hand_reach = 22.0
	windup_time = 0.43
	recovery_time = 0.32
	attack_interval = 1.85
	contact_dot = 0.56
	lunge_time = 0.19
	spacing = HIT_RADIUS * 2.0

func reset_for_resurrection(clock: float) -> void:
	super.reset_for_resurrection(clock)
	walk_distance = 0.0

func advance(battle: BattalionBattle, unit: BattalionBattle.Soldier, delta: float) -> void:
	var origin := unit.position
	super.advance(battle, unit, delta)
	walk_distance += origin.distance_to(unit.position)

func advance_victory_walk(step: Vector2) -> void:
	walk_distance += step.length()
	if step.length_squared() > 0.05 ** 2:
		facing = step.normalized()

func _resolve_swing(battle: BattalionBattle, unit: BattalionBattle.Soldier, _target_body: CombatTarget) -> void:
	for enemy in battle.living_targets(1 - unit.team):
		_strike_in_reach(battle, unit, enemy, SWEEP_DAMAGE)

func _approach(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget, _enemies: Array[CombatTarget]) -> Vector2:
	var outward := target.position.direction_to(unit.position)
	if outward == Vector2.ZERO:
		outward = -facing
	var reach := unit.hit_radius + target.hit_radius + hand_reach * 0.55
	var candidates := PackedVector2Array()
	for step in 8:
		var candidate := target.position + outward.rotated(step * TAU / 8.0) * reach
		if not battle.cover.screened(candidate, target.position, target.team):
			candidates.append(candidate)
	var area := battle.field.grow(-unit.movement_clearance)
	var origin := battle.cover.outside_ruins(unit.position, unit.position, unit.movement_clearance + 3.0)
	_route = battle.cover.route_to(origin, candidates, unit.movement_clearance + 2.0, area, _travel.avoid_point(battle.clock))
	return _route[-1] if not _route.is_empty() else unit.position

func _waypoint(battle: BattalionBattle, unit: BattalionBattle.Soldier, clock: float) -> Vector2:
	if _route.size() > 1 and unit.position.distance_squared_to(_route[0]) < 13.0 ** 2:
		_route.remove_at(0)
	if not battle.cover.solid_footprints.is_empty() and not _route.is_empty() and _travel.advance(unit.position, _route[0], clock, 11.0):
		_next_plan = clock
	return _route[0] if not _route.is_empty() else unit.position
