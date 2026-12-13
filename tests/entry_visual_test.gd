extends SceneTree

var failures := 0
var arena

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)

func eliminate() -> void:
	for squad in arena.battle.squads:
		if squad.team != 1:
			continue
		squad.count = 0
		for soldier in squad.soldiers:
			soldier.hp = 0.0
	arena.battle.counts.y = 0

func _run() -> void:
	arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	await process_frame
	arena.set_physics_process(false)
	arena._reset_forest()
	eliminate()
	arena._entry_map().combat_started = true
	arena._auto_civilian_victory()
	arena.battle.clock += 2.0
	arena.battle._finish_resurrections()
	arena._activate_village_from(arena.forest.area, VillageA.new(), VillageA.ENTRY)
	var map: BattleStage = arena.village.area
	var start: Vector2 = arena.bodies[0]
	check(map.entry_safe_zone.size == Vector2(250,300), "exact preparation zone")
	check(map.entry_opacity(start) >= 0.7, "initial reveal")
	map.barriers.clock = map.entry_shown_at + 2.1
	check(is_equal_approx(map.entry_opacity(start), 0.12), "idle subtle boundary")
	check(map.entry_opacity(start + Vector2(70,0)) > 0.12, "approach brightens")
	check(map.entry_opacity(start + Vector2(110,0)) > 0.8, "near edge bright")
	var positions := PackedVector2Array()
	var x_values := {}
	for squad in map.battle.squads:
		if squad.team == 0:
			for unit in squad.soldiers:
				if unit.hp > 0.0:
					positions.append(unit.position)
					x_values[roundi(unit.position.x)] = true
	var gap := INF
	for i in positions.size():
		for j in range(i+1, positions.size()):
			gap = minf(gap, positions[i].distance_to(positions[j]))
	check(positions.size() == 5 and x_values.size() == 2 and gap >= 36.0, "five allies in two distinct rows")
	arena.bodies[0] = start + Vector2(115,0)
	check(arena._campaign_notice().contains("20") == false and map.entry_edge_distance(arena.bodies[0]) <= 20.0, "near-boundary hint condition")
	arena._begin_entry_combat()
	check(map.combat_started and map.entry_opacity(start) > 0.8, "battle starts with fade")
	map.barriers.clock += 0.25
	check(map.entry_opacity(start) > 0.0 and map.entry_opacity(start) < 0.5, "halfway fade")
	map.barriers.clock += 0.3
	check(map.entry_opacity(start) <= 0.001, "boundary disappears")
	eliminate()
	arena._entry_map().combat_started = true
	arena._auto_civilian_victory()
	arena.battle.clock += 2.0
	arena.battle._finish_resurrections()
	var g := InputEventKey.new()
	g.physical_keycode = KEY_G
	g.pressed = true
	arena.bodies[0] = start
	arena._input(g)
	check(arena._village_active and arena.battle.counts.x == 33, "entry cannot return to forest")
	arena.bodies[0] = VillageA.EXIT_GATE
	arena._advance_stage_exit(0.26)
	check(arena.village is LordGate and arena.battle.counts.x == 33, "village exit carries army to the lord's gate")
	arena._begin_entry_combat()
	var lord_gate := arena.village as LordGate
	lord_gate.advance(arena.bodies[0], 2.0)
	var village_map: BattleStage = arena.village.area
	arena._village_active = false
	var legacy: BattleStage = arena._new_map(BattleStage.Stage.MAP_A, false, false)
	arena.maps[BattleStage.Stage.MAP_A] = legacy
	arena._move_village_army(village_map, legacy, BattleStage.MAP_A_ALLY_START)
	arena._activate_area(legacy, BattleStage.STARTS[BattleStage.Stage.MAP_A], Vector2.RIGHT)
	eliminate()
	arena._practice = true
	arena._clear_current_map()
	var exit := BattleStage.link_center(BattleStage.Stage.MAP_A, legacy.battle.field)
	arena.barriers.clock = maxf(arena.barriers.clock, legacy.cleared_at + StageExitZone.OPEN_TIME + .01)
	arena.bodies[0] = arena._stage_exit_regions()[0].get_center()
	arena._advance_stage_exit(.26)
	check(arena.stage == BattleStage.Stage.MAP_B and arena._entry_preparing(), "boss gate opens directly into the boss stage")
	check(arena.battle.counts.x == 40 and not arena._can_switch_map(BattleStage.Stage.MAP_A), "army and seven recruits preserved with no previous stage return")
	print("ENTRY VISUAL TEST FAILURES: ", failures)
	quit(1 if failures else 0)
