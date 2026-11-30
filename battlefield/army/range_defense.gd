class_name RangeDefense
extends RefCounted

const MIN_DISTANCE := 470.0
const LOCAL_RADIUS := 270.0
const HIT_INTERVAL := 0.14
const HIT_WINDOW := 1.15
const HOLD_TIME := 2.10
const WATCH_REACH := 690.0
const MOVE_REACH := 116.0

class Pressure:
	var first_hit := 0.0
	var last_hit := 0.0
	var until := -INF
	var source := Vector2.ZERO
	var next_plan := 0.0

var _groups: Dictionary[BattalionBattle.Squad, Pressure] = {}
var _posts: Dictionary[BattalionBattle.Soldier, Vector2] = {}
var _watchers: Dictionary[BattalionBattle.Soldier, bool] = {}

func note_hit(battle: BattalionBattle, point: Vector2, attacker: Vector2) -> void:
	if point.distance_squared_to(attacker) < MIN_DISTANCE ** 2:
		return
	for squad in battle.squads:
		if squad.team != 1 or squad.count == 0 or (squad.role != BattalionBattle.Role.RANGED and squad.role != BattalionBattle.Role.MAGE):
			continue
		if squad.center.distance_squared_to(point) > LOCAL_RADIUS ** 2:
			continue
		var pressure: Pressure = _groups.get(squad)
		if pressure == null:
			pressure = Pressure.new()
			pressure.first_hit = battle.clock
			_groups[squad] = pressure
		elif battle.clock - pressure.last_hit > HIT_WINDOW:
			pressure.first_hit = battle.clock
		elif battle.clock - pressure.first_hit >= HIT_INTERVAL:
			pressure.until = battle.clock + HOLD_TIME
		var direction_changed := pressure.source.distance_squared_to(attacker) > 85.0 ** 2
		if direction_changed:
			pressure.source = attacker
			pressure.next_plan = minf(pressure.next_plan, battle.clock)
		pressure.last_hit = battle.clock

func advance(battle: BattalionBattle) -> void:
	for squad in _groups.keys():
		var pressure := _groups[squad]
		if squad.count == 0 or battle.clock >= maxf(pressure.until, pressure.last_hit + HIT_WINDOW):
			for soldier in squad.soldiers:
				_posts.erase(soldier)
				_watchers.erase(soldier)
			_groups.erase(squad)
		elif battle.clock < pressure.until and battle.clock >= pressure.next_plan:
			_reposition(battle, squad, pressure)
			pressure.next_plan = battle.clock + 0.25
		elif battle.clock >= pressure.until:
			for soldier in squad.soldiers:
				_posts.erase(soldier)
				_watchers.erase(soldier)

func destination(soldier: BattalionBattle.Soldier, normal: Vector2) -> Vector2:
	return _posts.get(soldier, normal)

func watches(soldier: BattalionBattle.Soldier, player: Vector2) -> bool:
	if not _watchers.has(soldier):
		return false
	var post := _posts[soldier]
	return soldier.position.distance_squared_to(post) <= 42.0 ** 2 and soldier.position.distance_squared_to(player) <= WATCH_REACH ** 2

func _reposition(battle: BattalionBattle, squad: BattalionBattle.Squad, pressure: Pressure) -> void:
	var facing := squad.center.direction_to(pressure.source)
	if facing.is_zero_approx():
		facing = squad.facing
	var side := facing.orthogonal()
	for soldier in squad.soldiers:
		if soldier.hp <= 0.0 or soldier.pursuit_assigned:
			_posts.erase(soldier)
			_watchers.erase(soldier)
			continue
		var slot := squad.center + battle._slot_offset(squad, soldier)
		if squad.escort >= 0 and battle.squads[squad.escort].count > 0:
			slot = battle._rear_slot(squad, soldier)
		var wing := -1.0 if soldier.formation_index % 2 == 0 else 1.0
		var watches_flank := soldier.formation_index % 4 < 2
		var side_step := wing * (66.0 + (soldier.formation_index % 3) * 14.0)
		var step := side * side_step + facing * (53.0 if watches_flank else -37.0)
		var first := battle._within_field(slot + step.limit_length(MOVE_REACH))
		var best := first
		if battle.cover != null:
			var best_score := INF
			var behind := battle._within_field(slot + side * side_step - facing * 45.0)
			var inside := battle._within_field(slot + side * side_step * 0.55 - facing * 30.0)
			for position in [first, behind, inside]:
				var point := battle.cover.outside_ruins(position, soldier.position)
				var screened := battle._is_screened(squad, point, pressure.source)
				var score := soldier.position.distance_to(point) * 0.25 + point.distance_to(first) * 0.4
				if not screened and not watches_flank:
					score += 60.0
				if watches_flank and battle.cover.firing_obstacle(point, pressure.source) >= 0:
					score += 50.0
				if score < best_score:
					best = point
					best_score = score
		_posts[soldier] = battle._within_field(best)
		if watches_flank:
			_watchers[soldier] = true

func clear() -> void:
	_groups.clear()
	_posts.clear()
	_watchers.clear()
