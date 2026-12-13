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
		check(menu == null and arena.forest_start and not paused, "standard startup goes directly to the forest")
		arena._input(key(KEY_F10))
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
	var expected := [Vector2i(0, 5), Vector2i(5, 8), Vector2i(13, 28), Vector2i(41, 9), Vector2i(50, 12)]
	for i in expected.size():
		if not menu.visible:
			arena._input(key(KEY_F10))
		menu._select(i + 1)
		check(not paused and not menu.visible and arena.battle.counts == expected[i], "map %d boots with its expected army" % i)
		check(arena.unlocks != player_profile and not arena.unlocks.saves_enabled and arena._practice,
			"map %d is isolated from the campaign profile" % i)
		var map: BattleStage = arena._entry_map()
		var initial := placement()
		arena.player_hp = 1.0
		arena._input(key(KEY_R))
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
	check(courtyard.pending_deployment() == 50 and initial_units.size() == 50 and queued == {role.SKELETON: 39, role.RANGED: 8, role.SHIELD: 2, role.MAGE: 1},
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
	check(courtyard.pending_deployment() == 0 and deployment.arrival_count == 50 and all_released,
		"direct courtyard releases every queued unit, including subsequent casualties")

	arena._input(key(KEY_F10))
	menu._select(DevelopmentMapMenu.Location.LORD_HALL)
	var hall := arena.village as LordGate
	check(hall != null and hall.hall and arena.battle.counts == Vector2i(62, 15),
		"direct hall start includes the complete post-courtyard roster")
	var hall_map: BattleStage = arena._entry_map()
	arena._input(key(KEY_R))
	check(arena._entry_map() != hall_map and arena.battle.counts == Vector2i(62, 15), "R resets the hall")
	check(DevelopmentMapMenu.CHOICES.size() == 8 and menu._buttons.size() == 8, "one duel menu entry")
	arena._input(key(KEY_F10))
	menu._select(DevelopmentMapMenu.Location.LORD_DUEL)
	check(arena.battle.counts == Vector2i(77,0), "duel receives complete post-hall roster")
	var duel_roles := {}
	for group in arena._entry_map().deployed_roster:
		duel_roles[group.role] = int(duel_roles.get(group.role,0)) + group.health.size()
	check(duel_roles == {role.SKELETON:39,role.RANGED:20,role.SHIELD:9,role.MAGE:5,role.CLERIC:3,role.KNIGHT:1}, "duel preserves all recruited roles")
	var duel_map: BattleStage = arena._entry_map()
	arena.field_boss.take_damage(600.0,arena.barriers.clock)
	arena._input(key(KEY_R))
	check(arena._entry_map() != duel_map and arena.battle.counts == Vector2i(77,0) and arena.field_boss.hp == 600.0 and arena.field_boss.phase == 1,"R restores duel entry roster and phase one")
	arena._input(key(KEY_F10))
	menu._select(DevelopmentMapMenu.Location.LORD_HALL)
	var temporary: BattleUnlocks = arena.unlocks
	temporary.path = "user://development_profile_test_" + unique + ".cfg"
	temporary.gold = 42
	check(temporary.save_profile() and not FileAccess.file_exists(temporary.path), "practice cannot write a battle profile")
	arena._input(key(KEY_F10))
	check(menu._buttons[DevelopmentMapMenu.Location.LORD_HALL].has_focus(), "F10 focuses the last map")
	menu._input(key(KEY_ESCAPE))
	check(not paused and arena.village is LordGate and arena.village.inside, "Esc resumes the current map")
	arena._input(key(KEY_F10))
	menu._select(DevelopmentMapMenu.Location.CAMPAIGN)
	check(arena.forest_start and arena.unlocks == player_profile and not arena._practice, "normal story restores the real profile")
	DirAccess.remove_absolute(menu.preferences_path)
	print("DEVELOPMENT MENU FAILURES: ", failures)
	quit(int(failures > 0))
