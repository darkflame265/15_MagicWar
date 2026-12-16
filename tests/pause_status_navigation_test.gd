extends SceneTree
const LOC=DevelopmentMapMenu.Location
var checks:=0
var failures:=0
var a
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func key(code:Key,alt:=false,echo:=false)->InputEventKey:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=true
	e.alt_pressed=alt
	e.echo=echo
	return e
func mouse(point:Vector2,down:bool)->InputEventMouseButton:
	var e:=InputEventMouseButton.new()
	e.button_index=MOUSE_BUTTON_LEFT
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	e.position=point
	e.global_position=point
	e.pressed=down
	return e
func click(point:Vector2)->void:
	var motion:=InputEventMouseMotion.new()
	motion.position=point
	motion.global_position=point
	root.push_input(motion,true)
	root.push_input(mouse(point,true),true)
	await process_frame
	root.push_input(mouse(point,false),true)
	await process_frame
func verify_route(label:String)->void:
	var menu:UpgradeMenu=a.upgrade_menu
	var pause=a.pause_menu
	var map:BattleStage=a._entry_map()
	var clock:float=a.barriers.clock
	var mana:float=a.barriers.mana[0]
	var bullets:int=a.bullets.count
	var before:int=menu.dashboard.refresh_count
	check(a._status_hud_visible(),label+" HUD available")
	var rect:Rect2=a._status_hud_rect(root.get_visible_rect().size)
	check(a._over_battle_hud(rect.get_center()),label+" HUD blocks inspection")
	a._input(key(KEY_ESCAPE))
	check(paused and pause.visible and pause._status.is_visible_in_tree(),label+" ESC status available")
	pause._input(key(KEY_TAB,true))
	check(paused and pause.visible and not menu.visible,label+" Alt Tab ignored")
	pause._input(key(KEY_TAB,false,true))
	check(paused and pause.visible and not menu.visible,label+" repeat ignored")
	await process_frame
	await process_frame
	# Actual GUI event through the root viewport, not a signal-only test.
	await click(pause._status.get_global_rect().get_center())
	check(paused and menu.visible and not pause.visible and a._status_from_pause and menu.dashboard.return_to_pause,label+" actual status button click")
	check(menu.dashboard.refresh_count==before+1,label+" one snapshot per open")
	menu._input(key(KEY_ESCAPE))
	check(paused and not menu.visible and pause.visible and not a._status_from_pause,label+" ESC returns to pause")
	pause._input(key(KEY_TAB))
	check(paused and menu.visible and not pause.visible,label+" Tab shortcut in pause")
	menu._input(key(KEY_TAB))
	check(paused and pause.visible and not menu.visible,label+" Tab returns to pause")
	pause._controls.pressed.emit()
	check(pause._control_grid.visible and not pause._status.visible,label+" controls page isolates status")
	pause._input(key(KEY_TAB))
	check(paused and pause._control_grid.visible and not menu.visible,label+" no status shortcut in controls")
	pause._input(key(KEY_ESCAPE))
	pause._settings.pressed.emit()
	check(pause._settings_menu.visible and not pause._main_center.visible,label+" settings page")
	pause._input(key(KEY_ESCAPE))
	check(pause._main_center.visible and not pause._settings_menu.visible,label+" settings Escape returns")
	pause._quit.pressed.emit()
	check(pause._confirm.visible and not pause._status.visible,label+" quit still confirms")
	pause._input(key(KEY_ESCAPE))
	pause._input(key(KEY_ESCAPE))
	check(not paused and not pause.visible and not menu.visible,label+" only final ESC resumes")
	a._input(key(KEY_TAB))
	check(paused and menu.visible and not a._status_from_pause and not menu.dashboard.return_to_pause,label+" direct Tab")
	menu._input(key(KEY_TAB))
	check(not paused and not menu.visible,label+" direct Tab resumes")
	await click(rect.get_center())
	check(paused and menu.visible and not pause.visible,label+" HUD click opens status")
	check(a._wait_for_attack_release and not a._attack_requested(),label+" HUD suppresses attack")
	check(a.bullets.count==bullets and a.barriers.mana[0]==mana and a.barriers.clock==clock and a._entry_map()==map,label+" menu flow preserves combat")
	menu._input(key(KEY_ESCAPE))
	check(not paused and not menu.visible and a._wait_for_attack_release,label+" HUD close resumes with release guard")

func run()->void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(LOC.CAMPAIGN)
	await process_frame
	await verify_route("F5")
	a._start_development_map(LOC.LORD_HALL)
	await process_frame
	await verify_route("F10")
	for resolution in [Vector2i(1920,1080),Vector2i(1280,720),Vector2i(960,540),Vector2i(1024,768),Vector2i(2560,1440)]:
		root.size=resolution
		await process_frame
		a._open_pause_menu()
		await process_frame
		await process_frame
		var pause=a.pause_menu
		var bounds:=root.get_visible_rect()
		check(bounds.encloses(pause._menu_scroll.get_global_rect()),"pause scroll fits "+str(resolution))
		check(pause._menu_scroll.get_global_rect().encloses(pause._status.get_global_rect()),"status button visible "+str(resolution))
		var row:Control=pause._status.get_child(0).get_child(0)
		for child in row.get_children():
			check(pause._status.get_global_rect().grow(.01).encloses(child.get_global_rect()),"status content fits "+str(resolution))
		pause._controls.pressed.emit()
		await process_frame
		check(pause._menu_scroll.get_global_rect().size.x>=pause._control_grid.get_combined_minimum_size().x,"controls width fits "+str(resolution))
		pause._input(key(KEY_ESCAPE))
		a._close_pause_menu()
	a.free()
	await process_frame
	print("PAUSE_STATUS_NAVIGATION checks=",checks," failures=",failures)
	quit(int(failures>0))
