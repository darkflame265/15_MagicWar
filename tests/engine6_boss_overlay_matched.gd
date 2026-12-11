extends "res://tests/engine6_boss_overlay_profile.gd"
var matched: Array=[]
func stats_for(values: PackedFloat64Array) -> Dictionary:
	values.sort()
	var total:=0.0
	for v in values:total+=v
	return {"samples":values.size(),"mean_ms":total/values.size(),"p99_ms":values[ceili(values.size()*.99)-1],"max_ms":values[-1]}

func compare_phase(phase: int) -> void:
	if not check(setup_normal(LOC.LORD_DUEL,phase),"matched setup"):return
	var frames: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var scope_rows: Array[Dictionary]=[{},{}]
	var scopes: Array[String]=["lord_draw_cpu","lord_shield_base_cpu","lord_marker_cpu","lord_visual_sync","hud_motion_draw_cpu","world_draw_cpu","player_draw_cpu","lord_layer_draw_cpu"]
	var peak:=0
	var start_hp: float=a.field_boss.hp
	var same:=true
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._combat_profile.begin(120.0)
	a._combat_profile.campaign_detail=true
	a._combat_profile.start_usec=Time.get_ticks_usec()-2000000
	for tick in 90:
		a._physics_process(DT)
		peak=maxi(peak,a.bullets.count)
		var checksum: String=a._engine6.statistics().checksum
		var hp: float=a.field_boss.hp
		var count: int=a.bullets.count
		var clock: float=a.barriers.clock
		CombatEffects.pause_clock()
		for k in 2:
			var mode: int=(tick+k)%2
			configure(mode==1)
			for f in 6:
				a._perf_render_fraction_override=float(maxi(0,f-2))/4.0
				var offsets: Array[int]=[]
				for scope in scopes:offsets.append(a._combat_profile.samples.get(scope,PackedFloat64Array()).size())
				var started:=Time.get_ticks_usec()
				a._process(0.0)
				await drawn()
				var elapsed: float=(Time.get_ticks_usec()-started)/1000.0
				if tick>=15 and f>=2:
					frames[mode].append(elapsed)
					for i in scopes.size():
						var values: PackedFloat64Array=a._combat_profile.samples.get(scopes[i],PackedFloat64Array())
						var total:=0.0
						for n in range(offsets[i],values.size()):total+=values[n]
						scope_rows[mode][scopes[i]]=float(scope_rows[mode].get(scopes[i],0.0))+total
		same=same and checksum==a._engine6.statistics().checksum and hp==a.field_boss.hp and clock==a.barriers.clock and count==a.bullets.count
		CombatEffects.resume_clock()
	a._combat_profile.enabled=false
	a._perf_render_fraction_override=-1.0
	a._hud_metrics_at=0
	check(same,"identical paired simulation state")
	for mode in 2:
		var m:=stats_for(frames[mode])
		var costs:=scope_rows[mode]
		for k in costs:costs[k]/=m.samples
		var row: Dictionary={"phase":phase,"cached":mode==1,"frame":m,"scopes":costs,"peak_bullets":peak,"start_hp":start_hp,"end_hp":a.field_boss.hp,"same_state":same}
		matched.append(row)
		print("BOSS_MATCHED ",JSON.stringify(row))
	a._stop_engine6()
	await drawn()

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
	await drawn()
	for phase in [1,2]:
		await verify_pair(phase)
		await compare_phase(phase)
	configure(true)
	a._reset_forest()
	a._process(0.0)
	check(not a._lord_marker.visible and not a._hud_hit_marker.visible,"transition clears")
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_boss_overlay_matched.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"matched":matched,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("BOSS_MATCHED_TEST checks=",checks," failed=",failed)
	quit(int(failed or matched.size()!=4))
