extends "res://tests/engine6_run_progression_test.gd"
const LOC=DevelopmentMapMenu.Location

func verify_loadout(label:String)->void:
	var v:ArcaneVolley=a.weapons.volley
	check(v.beam_rank==4 and v.shell_rank==0 and v.projectile_type()==ArcaneVolley.Projectile.BEAM,label+" max beam")
	check(v.rank==ArcaneVolley.CONSTELLATION and is_equal_approx(v.cast_speed,1.4) and v.auto_tracking,label+" max circles speed tracking")
	check(a.weapons.selected==BattleWeapons.Weapon.VOLLEY,label+" selected slot 2")
	for family in ["beam","circles","speed"]:
		check(a.run_items.rank_of(family)==4,label+" rank "+family)
		for i in range(1,5):
			check(a.run_items.owned.has("%s_%d" % [family,i]),label+" real item "+family+str(i))
	check(not a.run_items.eligible("shell_1"),label+" inventory exclusion")
	for id: String in a.run_items.SINGLE:
		check(a.run_items.rank_of(id)==1 and a.run_items.owned.has(id),label+" single item "+id)
	check(v.ricochet and v.slow_sigil and a.responsive_flight and a.lightning_field_enabled and a._recruitment_override_percent==100,label+" applied effects")
	var unique:Dictionary={}
	for id in a.run_items.owned:unique[id]=true
	check(unique.size()==a.run_items.owned.size(),label+" no duplicate items")

func run()->void:
	if DisplayServer.get_name()!="headless":quit(2);return
	a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a._input(key(KEY_4))
	check(a.run_items.owned.is_empty() and a.weapons.volley.beam_rank==0,"ordinary F5 key blocked")
	a._practice=true
	a._input(key(KEY_4))
	check(a.run_items.owned.is_empty(),"campaign retry flag not sufficient")
	a._practice=false
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._development_maps.map_selected.emit(LOC.LORD_HALL)
	check(a._practice and a._entry_preparing(),"actual Practice preparation")
	a._open_pause_menu()
	a._input(key(KEY_4))
	check(a.run_items.owned.is_empty(),"paused input blocked")
	a._close_pause_menu()
	var echo:=key(KEY_4)
	echo.echo=true
	a._input(echo)
	check(a.run_items.owned.is_empty(),"echo ignored")
	for id in ["shell_1","shell_2","circles_1","health"]:
		check(a.run_items.acquire(id),"existing catalog item "+id)
		a._apply_run_item(id)
	var wallet:int=a._souls.balance
	var hp:float=a.player_hp
	var max_hp:float=a.player_target.max_hp
	var state:int=a.run_items.random.state
	var visit:Dictionary=a.run_items.visit(-12,true,false)
	visit.reward=["speed_1","health","lightning"]
	state=a.run_items.random.state
	a._input(key(KEY_4))
	verify_loadout("preparation")
	check(a.run_items.owned.size()==12+a.run_items.SINGLE.size() and not a.run_items.owned.has("shell_1") and not a.run_items.owned.has("shell_2") and a.run_items.rank_of("shell")==0,"replace shell only")
	check(a.run_items.owned.has("health") and a.player_hp==hp and a.player_target.max_hp==max_hp,"other items and HP preserved")
	check(a._souls.balance==wallet and a.run_items.random.state==state,"free no RNG mutation")
	check(visit.reward.is_empty() and visit.claimed,"newly ineligible reward removed without reroll")
	check(a._campaign_notice().contains("FULL BUILD"),"activation feedback")
	var owned:Array=a.run_items.owned.duplicate()
	a._input(key(KEY_1))
	a._input(key(KEY_4))
	check(a.run_items.owned==owned and a.weapons.selected==BattleWeapons.Weapon.VOLLEY and a.player_hp==hp and a.player_target.max_hp==max_hp,"repeat selects without duplication")
	a._open_upgrade_menu()
	check(a.upgrade_menu.status_weapon_rows[2].contains("4 / 4") and a.upgrade_menu.status_weapon_rows[4].contains("4 / 4") and a.upgrade_menu.status_weapon_rows[5].contains("4 / 4"),"status shows real ranks")
	a.upgrade_menu._input(key(KEY_TAB))
	var previous=a._entry_map()
	var restart:=key(KEY_R)
	a._input(restart)
	check(a._restart_hold_started>=0 and a.run_items.owned==owned,"start protected restart without clearing items")
	a._advance_restart_hold(a._restart_hold_started+800000,true)
	restart.pressed=false
	a._input(restart)
	check(a._entry_map()!=previous and a.run_items.owned==owned,"retry preserves current build")
	a._input(key(KEY_5))
	a._development_maps._select(LOC.LORD_HALL)
	check(a.run_items.owned.is_empty() and a.weapons.volley.beam_rank==0,"new practice reset")
	a.player_hp=10000
	a.player_target.max_hp=10000
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:break
		a._physics_process(1.0/60)
	if check(is_instance_valid(a._engine6),"native active before shortcut"):
		var owner=a._engine6
		var native_hp:float=owner.player_hp
		var native_max:float=a.player_target.max_hp
		a._input(key(KEY_4))
		check(a.player_target.max_hp==native_max+5.0 and a.player_hp==native_hp+5.0,"health applied once during native combat")
		verify_loadout("active combat")
		check(a._engine6==owner,"same native combat owner")
		a.test_aim=a.bodies[0]+Vector2(400,0)
		a.test_fire=false
		a._physics_process(1.0/60)
		check(is_equal_approx(owner.player_hp,native_hp+5.0) and is_equal_approx(a.player_hp,owner.player_hp),"native HP retains health grant")
		a.test_fire=true
		for i in 90:
			if not is_instance_valid(a._engine6):break
			a._physics_process(1.0/60)
		a.test_fire=false
		check(a.weapons.growth._shots.count(BattleWeapons.Weapon.VOLLEY)>0,"actual attack accepted by native owner")
		check(is_instance_valid(a._engine6) and a._engine6==owner,"native owner remains after firing")
		if is_instance_valid(a._engine6):
			for u in a._engine6.records:
				if u.team==1:a._engine6.host.queue_command(1,a._engine6.ids_by_unit[u],100000,Vector2.RIGHT)
			for i in 720:
				a._physics_process(1.0/60)
				if a._entry_map().cleared:break
			check(a._entry_map().cleared,"settles after native test")
			for i in 180:a._physics_process(1.0/60)
			var exits:Array[Rect2]=a._stage_exit_regions()
			if check(exits.size()==1,"boss exit available"):
				a.bodies[0]=exits[0].get_center()
				a._advance_stage_exit(.26)
				if a.run_exchange.visible:
					a._close_run_exchange()
					a._advance_stage_exit(.26)
				check(a.field_boss!=null,"actual next map")
				verify_loadout("carried to boss")
	a._start_development_map(LOC.LORD_HALL,true)
	a._input(key(KEY_4))
	check(a.run_items.owned.is_empty() and a.weapons.volley.beam_rank==0,"fixed work fixture blocked")
	a._development_maps.map_selected.emit(LOC.CAMPAIGN)
	a._input(key(KEY_4))
	check(a.run_items.owned.is_empty() and a.weapons.volley.beam_rank==0 and not a._practice,"campaign reset isolated")
	a.free()
	await process_frame
	print("PRACTICE_MAX_WEAPON checks=",checks," failures=",failures)
	quit(int(failures>0))
