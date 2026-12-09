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

func tap(arena) -> void:
	arena._handle_inspection_key(key(KEY_ALT),true)
	arena._handle_inspection_key(key(KEY_ALT,false),true)

func run() -> void:
	var settings = root.get_node("GameSettings")
	var saved: Dictionary = settings.values.duplicate()
	settings.values["inspection_mode"] = "toggle"
	var arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.set_process(false)
	arena._reset(false,true)
	var cursor := Vector2(500,500)
	check(not arena._inspection_toggled,"starts off")
	arena._handle_inspection_key(key(KEY_ALT),true)
	check(not arena._inspection_toggled and arena._inspection_alt_pending,"toggle waits for clean release")
	arena._handle_inspection_key(key(KEY_ALT,true,true),true)
	check(not arena._inspection_toggled,"echo ignored")
	arena._handle_inspection_key(key(KEY_ALT,false),true)
	arena._update_inspection(cursor,1.0,true)
	check(arena._inspection_toggled and arena._inspection_visible,"toggle on after release")
	check(arena._inspection_hint().contains("[Alt]"),"toggle hint")
	arena._handle_inspection_key(key(KEY_ALT,false),true)
	check(arena._inspection_toggled,"extra release ignored")
	tap(arena)
	check(not arena._inspection_toggled and not arena._inspection_visible and arena._inspected_target==null,"toggle off clears HUD")
	arena._handle_inspection_key(key(KEY_ALT),true)
	check(arena._handle_inspection_key(key(KEY_TAB,true,false,true),true),"Alt Tab not upgrade shortcut")
	arena._lose_focus()
	arena._handle_inspection_key(key(KEY_ALT,false),true)
	check(not arena._inspection_toggled,"Alt Tab focus loss cancels pending toggle")
	arena._handle_inspection_key(key(KEY_ALT),true)
	arena._handle_inspection_key(key(KEY_SHIFT),true)
	arena._handle_inspection_key(key(KEY_ALT,false),true)
	check(not arena._inspection_toggled,"other key chord does not toggle")
	tap(arena)
	arena._lose_focus()
	arena._update_inspection(cursor,1.0,false)
	check(arena._inspection_toggled and not arena._inspection_visible,"focus loss suspends existing toggle")
	arena._update_inspection(cursor,1.0,true)
	check(arena._inspection_visible,"refocus restores toggle")
	arena._open_pause_menu()
	arena._update_inspection(cursor,1.0,true)
	check(arena._inspection_toggled and not arena._inspection_visible,"pause suspends toggle")
	arena._close_pause_menu()
	arena._update_inspection(cursor,1.0,true)
	check(arena._inspection_visible,"resume restores toggle")
	arena._activate_area(arena._entry_map(),arena.bodies[0])
	check(arena._inspection_toggled and arena._inspected_target==null,"map activation preserves toggle clears old target")
	# Use the existing target picker and actual canvas transform.
	var soldier: BattalionBattle.Soldier = arena.battle.squads[0].soldiers[0]
	var screen: Vector2 = arena.get_canvas_transform()*soldier.position
	arena._update_inspection(screen,1.0,true)
	check(arena._inspected_target==soldier,"actual living soldier hover")
	var health: float = soldier.hp
	soldier.hp = 0.0
	arena._update_inspection(screen,1.0,true)
	check(arena._inspected_target!=soldier,"dead soldier excluded")
	soldier.hp = health
	var original_boss = arena.field_boss
	var boss = preload("res://battlefield/encounters/lord_mage.gd").new(arena.bodies[0]+Vector2(150,0),0.0)
	boss.active = true
	boss.previous = boss.position
	arena.field_boss = boss
	var boss_screen: Vector2 = arena.get_canvas_transform()*boss.attack_center()
	arena._update_inspection(boss_screen,1.0,true)
	check(arena._inspected_target==boss,"actual lord mage hover")
	boss.hp = 0.0
	arena._update_inspection(boss_screen,1.0,true)
	check(arena._inspected_target!=boss,"dead boss excluded")
	arena.field_boss = original_boss
	arena._update_inspection(Vector2(-10,-10),1.0,true)
	check(arena._inspected_target==null and arena._inspection_visible,"empty screen clears tooltip but keeps hint")
	arena._campaign_profile = true
	arena._update_inspection(screen,1.0,true)
	check(not arena._inspection_visible and arena._inspected_target==null,"campaign performance test excludes inspection")
	arena._campaign_profile = false
	arena._active_map().cleared = true
	arena._switch_map(BattleStage.Stage.MAP_B)
	check(arena.stage==BattleStage.Stage.MAP_B and arena._inspection_toggled and arena._inspected_target==null,"real stage switch retains toggle")
	settings.values["inspection_mode"] = "hold"
	settings.changed.emit()
	check(not arena._inspection_toggled,"preference change clears toggle")
	arena._handle_inspection_key(key(KEY_ALT),true)
	arena._update_inspection(cursor,1.0,true)
	check(arena._inspection_visible and arena._inspection_hint().contains("떼면"),"hold mode active and hint")
	arena._handle_inspection_key(key(KEY_ALT,false),true)
	arena._update_inspection(cursor,1.0,true)
	check(not arena._inspection_visible,"hold mode release")
	arena._handle_inspection_key(key(KEY_ALT),true)
	arena._lose_focus()
	arena._update_inspection(cursor,1.0,true)
	check(not arena._inspection_visible,"hold focus loss clears held state")
	settings.values["inspection_mode"] = "toggle"
	settings.changed.emit()
	tap(arena)
	settings.changed.emit()
	check(arena._inspection_toggled,"unrelated setting signal preserves toggle")
	arena._reset(false,true)
	check(not arena._inspection_toggled,"new run resets toggle")
	for size in [Vector2(1280,720),Vector2(1920,1080),Vector2(2560,1440)]:
		var frame: Rect2 = arena._inspection_banner_rect(size)
		check(frame.get_center().x==size.x*0.5 and frame.position.y>=arena.HUD_MARGIN+116 and frame.end.x<=size.x,"banner below boss status "+str(size))
	var menu = load("res://ui/settings/settings_menu.gd").new()
	root.add_child(menu)
	settings.values["inspection_mode"] = "hold"
	menu.open()
	check(menu._inspection_mode.selected==1 and menu._collect()["inspection_mode"]=="hold","menu loads hold")
	menu._reset_defaults()
	check(menu._collect()["inspection_mode"]=="toggle","menu reset toggle")
	menu._locked = true
	menu._update_controls()
	check(menu._inspection_mode.disabled,"benchmark lock")
	menu.free()
	settings.values = saved
	settings.changed.emit()
	arena.free()
	print("UNIT_INSPECTION checks=",checks," failures=",failures)
	quit(int(failures>0))
