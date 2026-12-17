extends SceneTree
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)
func key(down:bool,echo:=false)->InputEventKey:
	var e:=InputEventKey.new();e.physical_keycode=KEY_R;e.pressed=down;e.echo=echo;return e
func hold(a:Node,ms:int)->void:
	a._advance_restart_hold(a._restart_hold_started+ms*1000,true)
func exercise(a:Node,loc:int)->void:
	a._start_campaign_run(loc,false,true)
	a._campaign_unlocks.saves_enabled=false
	a.unlocks.saves_enabled=false
	var map:BattleStage=a._entry_map()
	var souls:int=a._souls.balance
	a._input(key(true));hold(a,799)
	check(a._entry_map()==map and a._restart_hold_progress<1.0,"799ms no retry")
	a._input(key(false));check(a._restart_hold_started<0 and a._restart_hold_progress==0.0,"release cancels")
	a._input(key(true));hold(a,300);a._lose_focus();hold(a,1000)
	check(a._entry_map()==map and a._restart_hold_started<0,"focus loss cancels")
	a._input(key(false));a._input(key(true));hold(a,300);a._open_pause_menu()
	check(a._restart_hold_started<0 and a.pause_menu.visible,"pause cancels")
	a._close_pause_menu();a._input(key(false));a._input(key(true));hold(a,800)
	check(a._entry_map()!=map and a._entry_preparing() and a._souls.balance==souls,"hold retries same stage")
	map=a._entry_map()
	a._input(key(true));a._input(key(true,true));check(a._restart_hold_started<0 and a._entry_map()==map,"held key cannot restart again")
	a._input(key(false));a._input(key(true));hold(a,300);a.player_hp=0.0;a._freeze_campaign_defeat();hold(a,1000)
	check(a.player_hp==0.0 and a._entry_map()==map and a._restart_hold_started<0,"death cancels in-flight hold")
	a._input(key(true,true));a._input(key(true));check(a._entry_map()==map,"death requires fresh press")
	a._input(key(false));a._input(key(true));check(a._entry_map()!=map and a.player_hp==a.player_target.max_hp,"fresh dead R immediately retries")
	a._input(key(false))
func run()->void:
	if DisplayServer.get_name()!="headless" or OS.get_environment("MAGICWAR_TEST_USER_DIR").is_empty():quit(2);return
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate();root.add_child(a);a.set_process(false);a.set_physics_process(false)
	exercise(a,DevelopmentMapMenu.Location.CAMPAIGN)
	exercise(a,DevelopmentMapMenu.Location.FOREST_PATH)
	a._start_campaign_run(DevelopmentMapMenu.Location.CAMPAIGN,false,true)
	var map:BattleStage=a._entry_map();map.cleared=true
	a._input(key(true));hold(a,800)
	check(a._entry_map()==map and a.pause_menu.visible and a.pause_menu._action==a.pause_menu.Action.NEW_RUN,"cleared R confirms, never silently resets")
	a.pause_menu._back_to_menu();a._close_pause_menu();a._input(key(false))
	check(a._entry_map()==map,"cancel preserves completed stage")
	a._open_pause_menu();a.pause_menu.confirm_new_run();a.pause_menu._confirm_action()
	check(a._entry_map()!=map and a.forest_start and not a.pause_menu.visible,"explicit new run works")
	a.free();print("RESTART_HOLD checks=",checks," failures=",failures);quit(int(failures>0))
