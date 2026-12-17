extends "res://tests/engine6_b_validation.gd"
# Rendered active timing: normal roster sizes except explicit dense stress.
# Durable HP prevents early terminal states; these are not balance tests.
var tail_rows: Array=[]
var case_specs: Array=[
 ["forest",LOC.FOREST_PATH,8.0,0],
 ["entrance",LOC.VILLAGE_ENTRANCE,8.0,0],
 ["village",LOC.VILLAGE_A,8.0,0],
 ["gate",LOC.LORD_GATE,8.0,0],
 ["courtyard",LOC.LORD_COURTYARD,12.0,0],
 ["hall",LOC.LORD_HALL,12.0,0],
 ["boss1",LOC.LORD_DUEL,20.0,1],
 ["boss2",LOC.LORD_DUEL,20.0,2],
 ["compact5000",-1,30.0,0]
]

func prepare_fixture_boss() -> void:
	pass

func prepare_fixture_run() -> void:
	pass

func prepare_fixture_entry(_location: int, _phase: int) -> void:
	pass

func setup_normal(location: int,phase: int) -> bool:
	seed(20261210)
	a.rng.seed=20261210
	prepare_fixture_run()
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(location)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	# Forest arrival advances in _process, not the manually driven physics.
	# Finish the authored arrival outside the timed combat fixture.
	for i in 180:
		if a._reaper_presentation.arrival_remaining<=0.0:break
		a._advance_reaper_arrival(DT)
	if a._reaper_presentation.arrival_remaining>0.0:return false
	a.player_target.max_hp=10000.0
	a.player_hp=10000.0
	for squad in a.battle.squads:
		for u in squad.soldiers:
			u.max_hp=10000.0
			u.hp=10000.0
	prepare_fixture_entry(location,phase)
	a._begin_entry_combat()
	if not wait_native():
		return false
	if phase>0:
		prepare_fixture_boss()
		a.field_boss.max_hp=20000.0
		a.field_boss.hp=20000.0
		if phase==2:
			a.field_boss.begin_awakening(a.barriers.clock)
			ticks(165)
		else:
			ticks(60)
		return a.field_boss.phase==phase and not a.field_boss.awakening
	ticks(60)
	return is_instance_valid(a._engine6)

func run_sample(spec: Array) -> void:
	var label: String=spec[0]
	var phase: int=spec[3]
	var seconds: float=spec[2]
	if not check(setup_roster(5000) if spec[1]<0 else setup_normal(spec[1],phase),"setup "+label):
		return
	a._perf_native_body_batch_override=-1
	# Settle asynchronous window sizing and render one full frame before warmup.
	DisplayServer.window_set_size(Vector2i(2560,1440))
	await drawn()
	await drawn()
	var h: IndependentBattleHost=a._engine6.host
	var initial: Dictionary=a._engine6.statistics()
	var target:=Vector2.INF
	var ids: Array[int]=[]
	for u in a._engine6.records:
		if u.team==1 and not target.is_finite():
			target=h.campaign_unit(a._engine6.ids_by_unit[u])[1]
		if spec[1]<0 and u.team==0 and u.undead and ids.size()<40:
			ids.append(a._engine6.ids_by_unit[u])
	var tick:=0
	var fired:=0
	var phase_ticks: Dictionary={}
	var start_units: int=a.battle.counts.x+a.battle.counts.y
	var start_hp: float=a.player_hp
	var start_boss: float=a.field_boss.hp if phase>0 else 0.0
	a._combat_profile.begin(seconds)
	a._combat_profile.campaign_detail=true
	var last:=Time.get_ticks_usec()
	var acc:=0.0
	var start:=last
	var duration_usec:=int((seconds+2.0)*1000000.0)
	while Time.get_ticks_usec()-start<duration_usec:
		await process_frame
		var now:=Time.get_ticks_usec()
		var delta:=minf(.25,(now-last)/1000000.0)
		last=now
		acc+=delta
		while acc>=DT:
			if spec[1]<0 and tick==140:
				for id in ids:
					h.queue_command(1,id,100000,Vector2.RIGHT)
			if spec[1]<0 and tick==175:
				a._engine6_raise()
			if tick%360==195:
				a.player_shield.press(a.barriers.mana[0])
			if tick%360==255:
				a.player_shield.release()
			if phase==0 and target.is_finite() and tick%36==0 and a.barriers.clock>=a.fire_at:
				a.weapons.selected=BattleWeapons.Weapon.LASER
				a._engine6_fire_weapon(a.bodies[0].direction_to(target))
				fired+=1
			a._physics_process(DT)
			tick+=1
			acc-=DT
			if not is_instance_valid(a._engine6) or a.player_hp<=0.0:
				break
			if phase>0:
				var key:=str(a.field_boss.phase)
				phase_ticks[key]=int(phase_ticks.get(key,0))+1
		if not is_instance_valid(a._engine6) or a.player_hp<=0.0:
			break
		a._process(delta)
		a._combat_profile.render_sample(root.get_viewport_rid())
		a._combat_profile.frame(a.battle.counts.x+a.battle.counts.y,(a.bullets.count if phase>0 else a._engine6.bullet_count),a.battle.counts.x,a.battle.counts.y,a.battle.clock)
	if not check(is_instance_valid(a._engine6),"native remains active "+label):
		return
	var m:=metrics()
	var native: Dictionary=a._engine6.statistics()
	var frames: Array=a._combat_profile.frame_rows.duplicate()
	frames.sort_custom(func(x,y):return x.frame_ms>y.frame_ms)
	var bins: Dictionary={}
	var over8:=0
	var over16:=0
	var over33:=0
	for item in frames:
		over8+=int(item.frame_ms>8.3333)
		over16+=int(item.frame_ms>16.6667)
		over33+=int(item.frame_ms>33.3333)
		var sec:=str(int(item.elapsed_s/5)*5)
		if not bins.has(sec):
			bins[sec]={"samples":0,"total_ms":0.0,"max_ms":0.0,"over16":0}
		var v: Dictionary=bins[sec]
		v.samples+=1
		v.total_ms+=item.frame_ms
		v.max_ms=maxf(v.max_ms,item.frame_ms)
		v.over16+=int(item.frame_ms>16.6667)
	var row: Dictionary={"label":label,"requested_s":seconds,"sample_s":m.frame_interval.total_ms/1000.0,"physics_ticks":tick,"start_units":start_units,"min_units":a._combat_profile.min_units,"end_units":a.battle.counts.x+a.battle.counts.y,"start_hp":start_hp,"end_hp":a.player_hp,"boss_start_hp":start_boss,"boss_end_hp":a.field_boss.hp if phase>0 else 0.0,"phase_ticks":phase_ticks,"start_checksum":initial.checksum,"native":native,"metrics":m,"over8":over8,"over16":over16,"over33":over33,"peak_bullets":a._combat_profile.peak_bullets,"shots":fired,"top":frames.slice(0,mini(15,frames.size())),"bins":bins,"window":str(DisplayServer.window_get_size())}
	tail_rows.append(row)
	a._combat_profile.enabled=false
	check(native.legacy_ai_ticks==0,"native only "+label)
	check(tick>=int((seconds+2.0)*60.0)-8,"sample duration "+label)
	check(DisplayServer.window_get_size()==Vector2i(2560,1440),"actual resolution "+label)
	if spec[1]<0:
		check(native.event_counts[12]>0,"E queue completed")
	if phase>0:
		check(phase_ticks.size()==1 and phase_ticks.has(str(phase)),"phase preserved "+label)
	print("TAIL ",label," fps=",1000.0/m.frame_interval.mean_ms," p99=",m.frame_interval.p99_ms," max=",m.frame_interval.max_ms," over16=",over16," over33=",over33," ticks=",tick," bullets=",row.peak_bullets)
	await capture("tail_"+label)
	memory_sample(label)

func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	if DisplayServer.get_name()=="headless" or a._development_maps==null:
		a.free()
		quit(2)
		return
	await drawn()
	a._close_development_maps()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(2560,1440))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	await drawn()
	await drawn()
	memory_sample("boot")
	for spec in case_specs:
		await run_sample(spec)
		a._stop_engine6()
		await drawn()
		if failed:
			break
	a._reset_forest()
	await drawn()
	memory_sample("reset")
	a.free()
	await drawn()
	await drawn()
	memory_sample("free")
	var f:=FileAccess.open("user://engine6_tail_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":tail_rows,"checks":checks,"failed":failed,"memory":memory},"  "))
		f.close()
	else:
		failed=true
	print("ENGINE6_TAIL rows=",tail_rows.size()," checks=",checks," failed=",failed)
	quit(int(failed or tail_rows.size()!=case_specs.size()))
