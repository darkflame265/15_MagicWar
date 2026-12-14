extends SceneTree
# Small, isolated input and profile regression fixture; never touches live saves.
const DT:=1.0/60.0
var checks:=0
var failures:=0
var a

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func key(code: Key,alt:=false,echo:=false) -> InputEventKey:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=true
	e.alt_pressed=alt
	e.echo=echo
	return e

func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	check(a.forest_start and a._engine6_selected,"normal F5 native forest")
	var settings=root.get_node("GameSettings")
	var saved_fps: bool=settings.values.get("show_fps",false)
	var debug: bool=a.show_battle_debug
	var f9:=key(KEY_F9)
	f9.ctrl_pressed=true
	a._input(f9)
	check(a.show_battle_debug!=debug and settings.values.get("show_fps",false)==saved_fps,"native Ctrl+F9 changes only battle debug")
	a._input(f9)
	check(a.show_battle_debug==debug,"native Ctrl+F9 toggles back")
	f9.ctrl_pressed=false
	f9.shift_pressed=true
	a._input(f9)
	check(settings.values.get("show_fps",false)==saved_fps and a.show_battle_debug==debug,"Shift+F9 changes neither setting")
	a._input(key(KEY_TAB,true))
	check(not a.upgrade_menu.visible and not paused,"Alt+Tab does not open status")
	if a.upgrade_menu.visible:
		a._close_upgrade_menu()
	a._input(key(KEY_TAB))
	check(a.upgrade_menu.visible and paused,"plain TAB opens status")
	a.upgrade_menu._input(key(KEY_TAB,true))
	check(a.upgrade_menu.visible and paused,"Alt+Tab does not close status")
	if a.upgrade_menu.visible:
		a.upgrade_menu._input(key(KEY_TAB))
	check(not a.upgrade_menu.visible and not paused,"plain TAB closes status")
	a._begin_entry_combat()
	for i in 180:
		if is_instance_valid(a._engine6) or a._engine6_failed:
			break
		a._physics_process(DT)
	check(is_instance_valid(a._engine6),"forest native owner before restart")
	if is_instance_valid(a._engine6):
		var rhs:=InputEventMouseButton.new()
		rhs.button_index=MOUSE_BUTTON_RIGHT
		rhs.pressed=true
		a.barriers.mana[0]=80.0
		a._input(rhs)
		check(a.player_shield.active,"native shield pressed")
		rhs.pressed=false
		a._input(rhs)
		check(not a.player_shield.active and a.player_shield.is_protecting(),"native RMB release grace")
		for i in 3:
			a._physics_process(DT)
			check(a.player_shield.is_protecting() and is_equal_approx(a._engine6.shield_mana,a.barriers.mana[0]),"native grace and mana mirror "+str(i))
		check(a.barriers.mana[0]<=79.41,"native grace pays upkeep")
		a._physics_process(DT)
		check(not a.player_shield.is_protecting(),"native grace expires")
		a._input(rhs)
		check(not a.player_shield.is_protecting(),"extra release cannot restart grace")
	var old_id: int=a.forest.area.get_instance_id()
	var old_host: WeakRef=weakref(a._engine6) if is_instance_valid(a._engine6) else null
	a.player_hp=0.0
	a._physics_process(DT)
	check(a._stage_exit_regions().is_empty(),"defeat blocks exits")
	a._input(key(KEY_R,false,true))
	check(a.forest.area.get_instance_id()==old_id and a.player_hp==0.0 and a._campaign_defeat_frozen,"defeat frozen and repeat R ignored")
	a._input(key(KEY_R))
	check(a.forest.area.get_instance_id()!=old_id and a.forest_start and a.player_hp==a.player_target.max_hp,"R after native defeat starts fresh forest")
	check(not is_instance_valid(a._engine6) and a._engine6_selected and not a._practice,"native owner released and default preserved")
	check(a._souls.balance==0 and a.battle.counts==Vector2i(0,5),"new run resets souls and initial roster")
	await process_frame
	if old_host!=null:
		check(old_host.get_ref()==null,"old native node freed")
	# Normal route, not F10: a tiny gate fixture through ordinary stage activation.
	a._activate_village_from(a.forest.area,LordGate.new(),LordGate.APPROACH_START)
	var gate_id: int=a._entry_map().get_instance_id()
	check(a._stage_exit_regions().is_empty(),"uncleared gate cannot leave")
	a.player_hp=0.0
	a._input(key(KEY_R))
	check(a._village_active and a.village is LordGate and a._entry_map().get_instance_id()!=gate_id and a.player_hp==a.player_target.max_hp and a._entry_preparing(),"dead gate retries its own checkpoint")
	# Legacy input path still uses the same full-run shortcut.
	a._engine6_selected=false
	old_id=a._entry_map().get_instance_id()
	a._input(key(KEY_R))
	check(a.forest.area.get_instance_id()!=old_id and not a._engine6_selected,"legacy rollback restart unchanged")
	a._input(key(KEY_TAB,true))
	check(not a.upgrade_menu.visible and not paused,"legacy Alt+Tab also ignored")
	if a.upgrade_menu.visible:
		a._close_upgrade_menu()
	a.free()
	await process_frame
	# Persist only a unique test profile, including replacement and practice guard.
	var p:=BattleUnlocks.new()
	p.path="user://engine6_profile_fixture_%s.cfg"%Time.get_ticks_usec()
	p.gold=25
	p.owned=BattleUnlocks.STARTING_WEAPON_BIT
	p.starting_weapon=2
	check(p.save_profile(),"isolated profile first save")
	p.gold=31
	check(p.save_profile(),"isolated profile overwrite")
	var q:=BattleUnlocks.new()
	q.path=p.path
	q.load_profile()
	check(q.gold==31 and q.starting_weapon==2,"profile roundtrip")
	p.saves_enabled=false
	p.gold=99
	check(p.save_profile(),"practice save returns without writing")
	q.load_profile()
	check(q.gold==31,"practice leaves saved profile unchanged")
	check(not FileAccess.file_exists(p.path+".tmp"),"no pending save after success")
	DirAccess.remove_absolute(p.path)
	if FileAccess.file_exists(p.path+".tmp"):
		DirAccess.remove_absolute(p.path+".tmp")
	print("CAMPAIGN_INPUT_PROFILE checks=",checks," failures=",failures)
	quit(int(failures>0))
