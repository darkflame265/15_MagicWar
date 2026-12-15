extends "res://tests/engine6_fixed_trace_profile.gd"
# Diagnostic only: same native campaign and 60 Hz physics, no sleeping
# between ticks. No time_scale, skipped physics or duplicate combat code.
# The inherited rendered fixture requires real VSync. Headless uses
# the same canonical stage setup and deterministic entry budget instead.
func setup_normal(location:int,phase:int)->bool:
	seed(SEED)
	a.rng.seed=SEED
	prepare_fixture_run()
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(location,true)
	a._entry_map().deployment.use_reference_timing=true
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a.player_target.max_hp=10000.0
	a.player_hp=10000.0
	for squad in a.battle.squads:
		for u in squad.soldiers:
			u.max_hp=10000.0
			u.hp=10000.0
	prepare_fixture_entry(location,phase)
	a._begin_entry_combat()
	if not wait_native():return false
	if phase>0:
		prepare_fixture_boss()
		a.field_boss.max_hp=20000.0
		a.field_boss.hp=20000.0
		if phase==2:a.field_boss.begin_awakening(a.barriers.clock)
	ticks(165 if phase==2 else 60)
	return is_instance_valid(a._engine6) and (phase==0 or (a.field_boss.phase==phase and not a.field_boss.awakening))

func run()->void:
	var args:=OS.get_cmdline_user_args()
	var count:=600
	var selected:="all"
	for arg in args:
		if arg.begins_with("--ticks="):count=int(arg.trim_prefix("--ticks="))
		if arg.begins_with("--stage="):selected=arg.trim_prefix("--stage=")
	if DisplayServer.get_name()!="headless" or count<60 or count>3600:
		quit(2);return
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	await process_frame
	a._close_development_maps()
	var results:Array=[]
	var begin:=Time.get_ticks_usec()
	var build_id:=""
	var order:Array=case_specs.slice(0,8)
	if "--reverse-first" in args:order.reverse()
	for spec in order:
		var label:String=spec[0]
		if selected!="all" and selected!=label:continue
		CombatEffects._profile_clock_usec=100000000
		var setup_start:=Time.get_ticks_usec()
		var phase:int=spec[3]
		if not check(setup_normal(spec[1],phase),"setup "+label):break
		a.combat_fx._rng.seed=SEED
		a._combat_profile.enabled=false
		var h:IndependentBattleHost=a._engine6.host
		build_id=h.native_build_id()
		var target:=Vector2.INF
		for u in a._engine6.records:
			if u.team==1:
				target=h.campaign_unit(a._engine6.ids_by_unit[u])[1]
				break
		var start_state:=snapshot(phase)
		var trace:Array=[]
		var shots:=0
		var peak:=0
		var setup_usec:=Time.get_ticks_usec()-setup_start
		var tick_start:=Time.get_ticks_usec()
		for tick in count:
			if tick%180==90:a.player_shield.press(a.barriers.mana[0])
			if tick%180==150:a.player_shield.release()
			if phase==0 and target.is_finite() and tick%36==0 and a.barriers.clock>=a.fire_at:
				a.weapons.selected=BattleWeapons.Weapon.LASER
				a._engine6_fire_weapon(a.bodies[0].direction_to(target))
				shots+=1
			ticks(1)
			if not is_instance_valid(a._engine6) or a.player_hp<=0:
				check(false,"terminal state "+label);break
			var state:=snapshot(phase)
			trace.append(state)
			peak=maxi(peak,int(state[6]))
		var elapsed:=Time.get_ticks_usec()-tick_start
		check(trace.size()==count,"exact tick coverage "+label)
		check(a._engine6.statistics().legacy_ai_ticks==0,"native only "+label)
		if phase>0:check(a.field_boss.phase==phase,"boss phase "+label)
		results.append({"label":label,"ticks":trace.size(),"game_seconds":trace.size()*DT,"setup_usec":setup_usec,"elapsed_usec":elapsed,"trace":trace,"trace_sha256":JSON.stringify(trace).sha256_text(),"start_state":start_state,"shots":shots,"peak_bullets":peak,"native_build":build_id})
		a._stop_engine6()
		await process_frame
		if failed:break
	CombatEffects._profile_clock_usec=-1
	a.free()
	var complete:=not failed and results.size()==(8 if selected=="all" else 1)
	var file:=FileAccess.open("user://engine6_ai_accelerated.json",FileAccess.WRITE)
	if file==null:quit(1);return
	file.store_string(JSON.stringify({"schema":1,"complete":complete,"checks":checks,"rows":results,"elapsed_usec":Time.get_ticks_usec()-begin,"tick_hz":60,"rendered":false,"durable_hp":true,"native_build":build_id}))
	file.close()
	print("AI_ACCELERATED checks=",checks," complete=",complete," rows=",results.size())
	quit(int(not complete))
