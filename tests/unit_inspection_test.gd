extends SceneTree
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)

func key(code: Key, pressed := true, echo := false, alt := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	event.alt_pressed = alt
	return event

func hover(arena, target: CombatTarget, stamp:float) -> void:
	var screen:Vector2=arena.get_canvas_transform()*target.attack_center()
	arena._update_inspection(screen,1.0,true,stamp)

func run() -> void:
	var arena=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.set_process(false)
	arena.unlocks.saves_enabled=false
	if arena._development_maps!=null:arena._close_development_maps()
	arena._reset_forest()
	check(arena._entry_preparing(),"forest preparation")
	var target:BattalionBattle.Soldier=arena.battle.squads[0].soldiers[0]
	arena.camera.position=target.position
	arena.camera.force_update_scroll()
	hover(arena,target,1.0)
	check(arena._inspection_visible and arena._inspected_target==null,"automatic mode; delay starts")
	hover(arena,target,1.19)
	check(arena._inspected_target==null,"under 0.2 seconds")
	hover(arena,target,1.2)
	check(arena._inspected_target==target,"hover after 0.2 seconds")
	var screen:Vector2=arena.get_canvas_transform()*target.position
	arena._update_inspection(Vector2(-10,-10),1.0,true,1.21)
	check(arena._inspected_target==null and arena._inspection_visible,"leave clears immediately")
	hover(arena,target,1.22)
	check(arena._inspected_target==null,"reenter waits again")
	hover(arena,target,1.42)
	check(arena._inspected_target==target,"reenter tooltip")
	arena._update_inspection(screen,1.0,false,2.0)
	check(not arena._inspection_visible and arena._inspected_target==null,"focus loss clears")
	hover(arena,target,2.1)
	check(arena._inspection_visible and arena._inspected_target==null,"focus restore waits again")
	arena._open_pause_menu()
	hover(arena,target,2.5)
	check(not arena._inspection_visible and arena._inspected_target==null,"pause hides")
	arena._close_pause_menu()
	hover(arena,target,3.0)
	hover(arena,target,3.2)
	check(arena._inspected_target==target,"resume auto restores")
	arena._input(key(KEY_TAB,true,false,true))
	check(not arena.upgrade_menu.visible,"Alt Tab still belongs to OS")
	arena._begin_entry_combat()
	check(not arena._inspection_visible and arena._inspected_target==null,"combat start clears tooltip")
	arena._input(key(KEY_ALT))
	arena._input(key(KEY_ALT,false))
	hover(arena,target,4.0)
	hover(arena,target,4.2)
	check(not arena._inspection_visible and arena._inspected_target==null,"Alt cannot enable in combat")
	arena._start_development_map(DevelopmentMapMenu.Location.LORD_DUEL)
	arena.set_physics_process(false)
	arena.set_process(false)
	var boss=arena.field_boss
	check(arena._entry_preparing() and not boss.active,"F10 boss starts in preparation")
	var p:Vector2=boss.position
	var hp:float=arena.player_hp
	for i in 240:
		arena._physics_process(1.0/60.0)
	check(arena._entry_preparing() and not boss.active and boss.position==p and arena.player_hp==hp and arena.bullets.count==0 and not is_instance_valid(arena._engine6),"boss idle for four seconds")
	hover(arena,boss,5.0)
	hover(arena,boss,5.2)
	check(arena._inspection_visible and arena._inspected_target==boss,"inactive preparation boss inspectable")
	check(arena._inspection_info(boss).max_hp==boss.max_hp,"boss real stats")
	arena._open_upgrade_menu()
	hover(arena,boss,5.5)
	check(not arena._inspection_visible and arena._inspected_target==null,"Tab hides world tooltip")
	arena._close_upgrade_menu()
	hover(arena,boss,6.0)
	hover(arena,boss,6.2)
	check(arena._inspected_target==boss,"Tab close restores preparation hover")
	# Use real Q skill entry. The first hit can target the newly active boss.
	var clock:float=arena.barriers.clock
	arena._handle_lightning_input(true,boss.attack_center())
	arena._handle_lightning_input(false,boss.attack_center())
	check(not arena._entry_preparing() and boss.active and not arena._inspection_visible and arena._inspected_target==null,"boss attack starts combat")
	check(boss.next_at>=clock+2.15-0.001 and boss.opening_at>=clock+1.5-0.001,"opening timers relative to combat start")
	arena._restart_lord_duel()
	check(arena._entry_preparing() and not arena.field_boss.active and arena.field_boss!=boss,"manual R retry prepares fresh boss")
	arena.bodies[0]=arena._entry_map().entry_safe_zone.end+Vector2(5,0)
	arena._check_entry_boundary()
	check(not arena._entry_preparing() and arena.field_boss.active,"safe zone exit starts boss")
	var menu=load("res://ui/settings/settings_menu.gd").new()
	root.add_child(menu)
	menu.open()
	check(not menu._collect().has("inspection_mode"),"settings option retired")
	menu.free()
	arena.free()
	print("UNIT_INSPECTION checks=",checks," failures=",failures)
	quit(int(failures>0))
