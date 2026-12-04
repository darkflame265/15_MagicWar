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
	check(courtyard.pending_deployment() == 50, "direct courtyard start queues the post-gate roster")
	arena._begin_entry_combat()
	courtyard.advance(arena.bodies[0], 2.0)
	var deployed := {}
	for squad in arena.battle.squads:
		if squad.team == 0:
			for soldier in squad.soldiers:
				if soldier.active and soldier.undead and soldier.hp > 0.0:
					deployed[squad.role] = int(deployed.get(squad.role, 0)) + 1
	var role := BattalionBattle.Role
	check(courtyard.pending_deployment() == 0 and deployed == {role.SKELETON: 39, role.RANGED: 8, role.SHIELD: 2, role.MAGE: 1},
		"direct courtyard deployment includes each surviving gate role")

	var temporary: BattleUnlocks = arena.unlocks
	temporary.path = "user://development_profile_test_" + unique + ".cfg"
	temporary.gold = 42
	check(temporary.save_profile() and not FileAccess.file_exists(temporary.path), "practice cannot write a battle profile")
	arena._input(key(KEY_F10))
	check(menu._buttons[DevelopmentMapMenu.Location.LORD_COURTYARD].has_focus(), "F10 focuses the last map")
	menu._input(key(KEY_ESCAPE))
	check(not paused and arena.village is LordGate and arena.village.inside, "Esc resumes the current map")
	arena._input(key(KEY_F10))
	menu._select(DevelopmentMapMenu.Location.CAMPAIGN)
	check(arena.forest_start and arena.unlocks == player_profile and not arena._practice, "normal story restores the real profile")
	DirAccess.remove_absolute(menu.preferences_path)
	print("DEVELOPMENT MENU FAILURES: ", failures)
	quit(int(failures > 0))
