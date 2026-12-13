extends "res://tests/engine6_run_progression_test.gd"
const LOC=DevelopmentMapMenu.Location
func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	if not check(a._development_maps!=null,"practice menu available"):
		a.free()
		quit(1)
		return
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._development_maps.map_selected.emit(LOC.LORD_HALL)
	check(a._practice and a._development_location==LOC.LORD_HALL,"actual menu practice hall")
	check(a._run_progression_active() and a.upgrade_menu.read_only,"practice current progression")
	check(not a.unlocks.saves_enabled and a.unlocks!=a._campaign_unlocks,"practice isolated profile")
	check(not a._exchange_portal_available(),"uncleared hall no portal")
	a.player_hp=10000
	a.player_target.max_hp=10000
	if defeat_current():
		check(a._exchange_portal_available(),"cleared practice hall portal available")
		var source:BattleStage=a._entry_map()
		var balance:int=a._souls.balance
		var army:PackedInt32Array=a.battle.legion_total_counts().duplicate()
		a.bodies[0]=a.EXCHANGE_PORTAL_CENTER
		check(not a._advance_stage_exit(.15),"short dwell")
		check(not a._advance_stage_exit(.11) and a.run_exchange.visible and a.run_exchange.mode=="reward","same hall reward")
		a._close_run_exchange()
		check(not paused and not a.exchange_room.visible,"reward closes")
		check(a._advance_stage_exit(.26) and a.exchange_room.visible and paused,"automatic practice portal entry")
		check(a._entry_map()==source and a._souls.balance==balance,"source and wallet retained")
		a.exchange_room.point=a.exchange_room.POINTS.merchant
		a.run_items.random.seed=pick_seed_for("beam_1",4)
		a.exchange_room._input(key(KEY_G))
		check(a.run_exchange.visible and a.run_exchange.mode=="shop" and a.run_exchange.ids.has("beam_1"),"practice merchant stock")
		a._exchange_option("beam_1")
		check(a.run_items.owned.has("beam_1") and a.weapons.volley.beam_rank==1 and a._souls.balance==balance-25,"practice actual purchase")
		a._close_run_exchange()
		check(paused and a.exchange_room.visible,"shop close stays in room")
		a.exchange_room.point=a.exchange_room.POINTS.exit
		a.exchange_room._input(key(KEY_G))
		check(a.field_boss!=null and not paused and not a.exchange_room.visible,"practice room to boss")
		check(a.battle.legion_total_counts()==army and a.weapons.volley.beam_rank==1 and a._souls.balance==balance-25,"practice army and purchase carried")
		check(not a._exchange_portal_available(),"boss has no portal")
	a._start_development_map(LOC.LORD_HALL,true)
	check(not a._run_progression_active(),"explicit fixed work opt-out")
	a.player_hp=10000
	a.player_target.max_hp=10000
	if defeat_current():
		check(not a._exchange_portal_available() and not a._open_run_exchange(),"fixed work clear no modal or portal")
	a._development_maps.map_selected.emit(LOC.LORD_HALL)
	check(a._run_progression_active() and not a._fixed_work_progression_disabled,"new practice resets fixture flag")
	check(a.run_items.owned.is_empty(),"new practice items reset")
	a._development_maps.map_selected.emit(LOC.VILLAGE_A)
	check(a._run_progression_active() and not a._exchange_portal_available(),"early practice progression but no portal")
	a._development_maps.map_selected.emit(LOC.CAMPAIGN)
	check(a._run_progression_active() and not a._practice and a.unlocks==a._campaign_unlocks,"campaign restored")
	a.free()
	await process_frame
	print("PRACTICE_EXCHANGE checks=",checks," failures=",failures)
	quit(int(failures>0))
