extends SceneTree

var failures := 0
var arena: Node2D

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	if condition:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)

func key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	return event

func hold_restart() -> void:
	var entry: BattleStage = arena._entry_map()
	var event := key(KEY_R)
	arena._input(event)
	var start: int = arena._restart_hold_started
	check(start >= 0 and arena._entry_map() == entry, "R begins hold without immediate retry")
	arena._advance_restart_hold(start + 800000, true)
	event.pressed = false
	arena._input(event)

func placement() -> PackedVector2Array:
	var points := PackedVector2Array()
	for squad in arena.battle.squads:
		for soldier in squad.soldiers:
			points.append(soldier.position)
	return points

func run() -> void:
	arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	var menu: DevelopmentMapMenu = arena._development_maps
	if not "--dev-maps" in OS.get_cmdline_user_args():
		check(menu == null and arena._reaper_corridor!=null and not paused, "standard startup enters the corridor")
		arena._input(key(KEY_5))
		check(not paused, "normal sessions ignore the development shortcut")
		quit(int(failures > 0))
		return

	check(menu != null and menu.visible and paused, "editor-launch flag opens a paused map selector")
	if menu == null:
		quit(1)
		return
	var unique := str(Time.get_ticks_usec())
	menu.preferences_path = "user://development_map_test_" + unique + ".cfg"
	var player_profile: BattleUnlocks = arena.unlocks
	var expected := [Vector2i(0, 5), Vector2i(5, 7), Vector2i(12, 28), Vector2i(40, 14), Vector2i(54, 12)]
	for i in expected.size():
		if not menu.visible:
			arena._input(key(KEY_5))
		menu._select(i + 1)
		check(not paused and not menu.visible and arena.battle.counts == expected[i], "map %d boots with its expected army" % i)
		check(arena.unlocks != player_profile and not arena.unlocks.saves_enabled and arena._practice,
			"map %d is isolated from the campaign profile" % i)
		var map: BattleStage = arena._entry_map()
		var initial := placement()
		arena.player_hp = 1.0
		hold_restart()
		check(arena._entry_map() != map and arena.battle.counts == expected[i] and initial == placement() and arena.player_hp > 1.0,
			"R resets map %d with the same deployment" % i)

	var courtyard := arena.village as LordGate
	var deployment = arena._entry_map().deployment
	var role := BattalionBattle.Role
	var queued := {}
	var initial_units: Array[BattalionBattle.Soldier] = []
	for squad in arena.battle.squads:
		if squad.team == 0:
			for soldier in squad.soldiers:
				if soldier.deployment_pending and soldier.undead and soldier.hp > 0.0:
					queued[squad.role] = int(queued.get(squad.role, 0)) + 1
					initial_units.append(soldier)
	check(courtyard.pending_deployment() == 54 and initial_units.size() == 54 and queued == {role.SKELETON: 38, role.RANGED: 8, role.WARRIOR: 8},
		"direct courtyard start queues every post-gate role")
	arena._begin_entry_combat()
	# Live portal release allows combat while later waves are still arriving.
	# Validate actual arrivals, not a survivor count after several seconds of combat.
	for i in 720:
		if courtyard.pending_deployment()==0:
			break
		arena._physics_process(1.0/60.0)
	var all_released := true
	for soldier in initial_units:
		if soldier.deployment_pending:
			all_released = false
	check(courtyard.pending_deployment() == 0 and deployment.arrival_count == 54 and all_released,
		"direct courtyard releases every queued unit, including subsequent casualties")

	arena._input(key(KEY_5))
	menu._select(DevelopmentMapMenu.Location.LORD_HALL)
	var hall := arena.village as LordGate
	check(hall != null and hall.hall and arena.battle.counts == Vector2i(66, 15),
		"direct hall start includes the complete post-courtyard roster")
	var hall_map: BattleStage = arena._entry_map()
	hold_restart()
	check(arena._entry_map() != hall_map and arena.battle.counts == Vector2i(66, 15), "R resets the hall")
	var locations := DevelopmentMapMenu.CHOICE_LOCATIONS
	check(DevelopmentMapMenu.CHOICES.size() == locations.size() and menu._buttons.size() == locations.size()
		and locations.count(DevelopmentMapMenu.Location.LORD_DUEL) == 1, "one duel menu entry with matching buttons")
	arena._input(key(KEY_5))
	menu._select(DevelopmentMapMenu.Location.LORD_DUEL)
	check(arena.battle.counts == Vector2i(81,0), "duel receives complete post-hall roster")
	var duel_roles := {}
	for group in arena._entry_map().deployed_roster:
		duel_roles[group.role] = int(duel_roles.get(group.role,0)) + group.health.size()
	check(duel_roles == {role.SKELETON:38,role.RANGED:20,role.WARRIOR:15,role.MAGE:4,role.CLERIC:3,role.KNIGHT:1}, "duel preserves all recruited roles")
	var duel_map: BattleStage = arena._entry_map()
	arena.field_boss.take_damage(600.0,arena.barriers.clock)
	hold_restart()
	check(arena._entry_map() != duel_map and arena.battle.counts == Vector2i(81,0) and arena.field_boss.hp == 600.0 and arena.field_boss.phase == 1,"R restores duel entry roster and phase one")
	arena._input(key(KEY_5))
	menu._select(DevelopmentMapMenu.Location.LORD_HALL)
	var temporary: BattleUnlocks = arena.unlocks
	temporary.path = "user://development_profile_test_" + unique + ".cfg"
	temporary.gold = 42
	check(temporary.save_profile() and not FileAccess.file_exists(temporary.path), "practice cannot write a battle profile")
	arena._input(key(KEY_5))
	check(menu._buttons[DevelopmentMapMenu.Location.LORD_HALL].has_focus(), "5 focuses the last map")
	menu._input(key(KEY_ESCAPE))
	check(not paused and arena.village is LordGate and arena.village.inside, "Esc resumes the current map")
	arena._input(key(KEY_5))
	menu._select(DevelopmentMapMenu.Location.CAMPAIGN)
	check(arena._reaper_corridor!=null and arena.unlocks == player_profile and not arena._practice, "normal story restores the real profile and prefix")
	DirAccess.remove_absolute(menu.preferences_path)
	print("DEVELOPMENT MENU FAILURES: ", failures)
	quit(int(failures > 0))
