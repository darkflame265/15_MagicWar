extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", message)
	else:
		print("PASS ", message)

func key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	return event

func visible_buttons(node: Node) -> int:
	var result := 1 if node is BaseButton and node.is_visible_in_tree() else 0
	for child in node.get_children():
		result += visible_buttons(child)
	return result

func run() -> void:
	var arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_process(false)
	arena.set_physics_process(false)
	var menu: DevelopmentMapMenu = arena._development_maps
	if menu == null:
		check(false, "dev maps enabled")
		quit(1)
		return
	check(menu.visible and paused, "5 opens paused")
	check(menu._buttons.size() == 8 and visible_buttons(menu) == 9, "only eight map buttons and one performance button")
	check(menu._performance_button.get_node(menu._performance_button.focus_neighbor_bottom) == menu._buttons[0], "keyboard focus wraps")
	check(menu._buttons[7].get_node(menu._buttons[7].focus_neighbor_bottom) == menu._performance_button, "keyboard includes performance")
	var original_profile = arena.unlocks
	var original_cap := Engine.max_fps
	menu._performance_button.pressed.emit()
	check(not menu.visible and not paused, "performance button closes menu")
	check(arena._interactive_engine6_performance and arena._campaign_profile and arena._campaign_profile_mode == "engine6", "Engine 6 native campaign fixture")
	check(arena._combat_profile.initial_units == 200 and arena._combat_profile.duration == 20.0 and arena.battle.counts == Vector2i(100,100), "100 versus 100, twenty seconds")
	check(arena.unlocks != original_profile and not arena.unlocks.saves_enabled and arena._practice, "isolated practice profile")
	check(arena._campaign_durable_roster, "durable native roster")
	for i in 8:
		arena._physics_process(1.0/60.0)
	check(is_instance_valid(arena._engine6), "native engine instantiated")
	if is_instance_valid(arena._engine6):
		var stats: Dictionary = arena._engine6.statistics()
		check(int(stats.get("completed", 0)) > 0 and int(stats.get("legacy_ai_ticks", -1)) == 0, "native ticks with no legacy AI")
	# Exercise normal completion without a real uncapped benchmark or 20-second wait.
	arena._combat_profile.report_directory = ProjectSettings.globalize_path("user://f10_test_reports")
	arena._combat_profile.start_usec = Time.get_ticks_usec() - 30000000
	arena._combat_profile.last_frame_usec = Time.get_ticks_usec() - 16000
	arena._process(1.0/60.0)
	check(menu.visible and paused and not arena._combat_profile.enabled, "completion returns to paused menu")
	check(arena._combat_profile.saved and FileAccess.file_exists(arena._combat_profile.output_path), "report saved")
	check(menu._performance_result.visible and "FPS" in menu._performance_result.text, "result displayed")
	check(Engine.max_fps == original_cap, "FPS setting restored")
	menu._input(key(KEY_5))
	check(not menu.visible and not paused, "5 closes and resumes")
	arena._input(key(KEY_R))
	check(arena._combat_profile.enabled and arena._interactive_engine6_performance and arena.battle.counts == Vector2i(100,100), "R repeats same fixture")
	arena._input(key(KEY_F10))
	check(not menu.visible and arena._combat_profile.enabled,"old F10 ignored")
	arena._input(key(KEY_5))
	check(menu.visible and paused and not arena._combat_profile.enabled and Engine.max_fps == original_cap, "5 cancels and restores cap")
	menu._select(DevelopmentMapMenu.Location.LORD_DUEL)
	check(arena._engine6_selected and arena._practice and not arena._campaign_profile and not arena._interactive_engine6_performance, "boss practice stays Engine 6")
	arena._input(key(KEY_5))
	check(menu.visible and menu._buttons[7].has_focus(), "last map remains focused")
	menu._select(DevelopmentMapMenu.Location.CAMPAIGN)
	check(arena.unlocks == original_profile and arena.forest_start and not arena._practice, "campaign profile restored")
	print("F10_ENGINE6_MENU checks=", checks, " failures=", failures)
	quit(int(failures > 0))
