extends RefCounted

const Grid = preload("res://battlefield/army/landing_grid.gd")
const BUDGET_USEC := 1500
const MAX_PER_TICK := 20
var pending: Array[BattalionBattle.Soldier] = []
var index := 0
var raised := 0
var requested := 0
var peak_usec := 0
var origin := Vector2.ZERO
var _wave_started_at := 0.0
var landed_graves := PackedVector2Array()

func running() -> bool:
	return index < pending.size()

func start(battle: BattalionBattle, point: Vector2, clock: float) -> bool:
	if running():
		return false
	pending.clear()
	index = 0
	raised = 0
	peak_usec = 0
	origin = point
	_wave_started_at = clock
	for squad in battle.squads:
		if squad.team != 0:
			continue
		for soldier in squad.soldiers:
			if battle.has_grave(soldier) and soldier.position.distance_squared_to(origin) <= BattleSpells.RESURRECTION_RADIUS ** 2:
				pending.append(soldier)
				soldier.resurrection_pending = true
				battle.grave_priests.release_grave(soldier)
	pending.sort_custom(func(a: BattalionBattle.Soldier, b: BattalionBattle.Soldier) -> bool:
		return a.position.distance_squared_to(origin) < b.position.distance_squared_to(origin))
	requested = pending.size()
	return running()

func wave_has_reached_next(clock: float) -> bool:
	if not running():
		return false
	var distance := pending[index].position.distance_to(origin)
	var travel_time := distance * ResurrectionFx.LOCAL_WAVE_DURATION / BattleSpells.RESURRECTION_RADIUS
	return clock + 0.00001 >= _wave_started_at + travel_time

func advance(battle: BattalionBattle, occupied: PackedVector3Array, clock: float) -> PackedVector2Array:
	landed_graves.clear()
	var result := PackedVector2Array()
	if not wave_has_reached_next(clock):
		return result
	var started := Time.get_ticks_usec()
	# Refresh living positions each tick. Earlier revived units are included,
	# even while rising, and new landings are inserted immediately.
	var grid := Grid.new(occupied)
	var processed := 0
	while processed < MAX_PER_TICK and wave_has_reached_next(clock):
		if processed > 0 and Time.get_ticks_usec() - started >= BUDGET_USEC:
			break
		var soldier := pending[index]
		index += 1
		processed += 1
		soldier.resurrection_pending = false
		if not battle.has_grave(soldier):
			continue
		var grave := soldier.position
		var landing := BattleSpells.nearby_landing_grid(grave, grid, battle.field, battle.cover, soldier.hit_radius)
		if landing.is_finite() and battle.resurrect(soldier, landing):
			grid.add(landing, soldier.hit_radius)
			soldier.player_raised = true
			landed_graves.append(grave)
			result.append(landing)
			raised += 1
	peak_usec = maxi(peak_usec, Time.get_ticks_usec() - started)
	if not running():
		pending.clear()
		index = 0
	return result

func cancel() -> void:
	for i in range(index, pending.size()):
		pending[i].resurrection_pending = false
	pending.clear()
	index = 0
