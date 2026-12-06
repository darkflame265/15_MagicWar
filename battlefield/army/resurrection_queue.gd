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

func running() -> bool:
	return index < pending.size()

func start(battle: BattalionBattle, point: Vector2) -> bool:
	if running():
		return false
	pending.clear()
	index = 0
	raised = 0
	peak_usec = 0
	origin = point
	for squad in battle.squads:
		if squad.team != 0:
			continue
		for soldier in squad.soldiers:
			if battle.has_grave(soldier):
				pending.append(soldier)
				soldier.resurrection_pending = true
				battle.grave_priests.release_grave(soldier)
	requested = pending.size()
	return running()

func advance(battle: BattalionBattle, occupied: PackedVector3Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	if not running():
		return result
	var started := Time.get_ticks_usec()
	# Refresh living positions each tick. Earlier revived units are included,
	# even while rising, and new landings are inserted immediately.
	var grid := Grid.new(occupied)
	var processed := 0
	while running() and processed < MAX_PER_TICK:
		if processed > 0 and Time.get_ticks_usec() - started >= BUDGET_USEC:
			break
		var soldier := pending[index]
		index += 1
		processed += 1
		soldier.resurrection_pending = false
		if not battle.has_grave(soldier):
			continue
		var landing := BattleSpells.nearby_landing_grid(soldier.position, grid, battle.field, battle.cover, soldier.hit_radius)
		if landing.is_finite() and battle.resurrect(soldier, landing):
			grid.add(landing, soldier.hit_radius)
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
