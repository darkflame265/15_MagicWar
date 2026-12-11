extends "res://tests/engine6_duel_buffer_profile.gd"
var results: Array=[]
var candidate_cache_probe:=false
var native_shield_probe:=false
var shield_mesh_probe:=false

func summarize(values: PackedFloat64Array) -> Dictionary:
	values.sort()
	var total:=0.0
	for value in values:total+=value
	return {"samples":values.size(),"mean_ms":total/values.size(),"p99_ms":values[ceili(values.size()*.99)-1],"fps":1000.0*values.size()/total}

func paired(location: int,phase: int,label: String) -> void:
	if not check(setup_normal(location,phase),"paired setup "+label):return
	var frames: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var same:=true
	var peak:=0
	var skipped_props:=0
	var sample_props:=0
	var cache_hits:=0
	var cache_misses:=0
	var live_shield_ticks:=0
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	for tick in 180:
		a._physics_process(DT)
		var checksum: String=a._engine6.statistics().checksum
		var clock: float=a.barriers.clock
		var count: int=a.bullets.count
		peak=maxi(peak,count)
		CombatEffects.pause_clock()
		if tick>=20 and native_shield_probe:
			for ripple in a.player_shield._ripples:
				if CombatEffects.now()-ripple.z<PlayerShield.RIPPLE_LIFE:
					live_shield_ticks+=1
					break
		for k in 2:
			var mode: int=(tick+k)%2
			if phase==0:
				a._village_depth.reuse_batch_visibility=true if candidate_cache_probe or native_shield_probe else mode==1
				a._village_depth.reuse_exact_candidate_batch=candidate_cache_probe and mode==1
			else:
				a._perf_native_body_batch_override=mode
			if native_shield_probe:
				BarrierCastFx.use_native_impact_commands=shield_mesh_probe or mode==1
				BarrierCastFx.use_impact_meshes=shield_mesh_probe and mode==1
			for f in 6:
				a._perf_render_fraction_override=float(maxi(0,f-2))/4.0
				var hits_before: int=a._village_depth._candidate_batch_cache.hits if candidate_cache_probe else 0
				var misses_before: int=a._village_depth._candidate_batch_cache.misses if candidate_cache_probe else 0
				var start:=Time.get_ticks_usec()
				a._process(0.0)
				await drawn()
				var ms: float=(Time.get_ticks_usec()-start)/1000.0
				if tick>=20 and f>=2:
					frames[mode].append(ms)
					if phase==0 and mode==1:
						skipped_props+=a._village_depth._batch_visible.count(0)
						sample_props+=a._village_depth._batch_visible.size()
						if candidate_cache_probe:
							cache_hits+=a._village_depth._candidate_batch_cache.hits-hits_before
							cache_misses+=a._village_depth._candidate_batch_cache.misses-misses_before
		same=same and checksum==a._engine6.statistics().checksum and clock==a.barriers.clock and count==a.bullets.count
		CombatEffects.resume_clock()
	check(same,"paired simulation parity "+label)
	for mode in 2:
		var row: Dictionary={"label":label,"optimized":mode==1,"frame":summarize(frames[mode]),"same_state":same,"peak_bullets":peak,"skipped_prop_fraction":float(skipped_props)/maxi(1,sample_props),"candidate_cache_probe":candidate_cache_probe,"native_shield_probe":native_shield_probe,"shield_mesh_probe":shield_mesh_probe,"live_shield_ticks":live_shield_ticks,"cache_hits":cache_hits if mode==1 else 0,"cache_misses":cache_misses if mode==1 else 0}
		results.append(row)
		print("STORAGE_PERF_PAIR ",JSON.stringify(row))
	a._perf_native_body_batch_override=-1
	BarrierCastFx.use_native_impact_commands=true
	BarrierCastFx.use_impact_meshes=true
	a._village_depth.reuse_batch_visibility=true
	a._village_depth.reuse_exact_candidate_batch=false
	a._perf_render_fraction_override=-1.0
	a._hud_metrics_at=0
	a._stop_engine6()
	await drawn()

func run() -> void:
	candidate_cache_probe="--exact-candidate-cache" in OS.get_cmdline_user_args()
	shield_mesh_probe="--shield-mesh-negative-control" in OS.get_cmdline_user_args()
	native_shield_probe=shield_mesh_probe or "--native-shield-negative-control" in OS.get_cmdline_user_args()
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
	if native_shield_probe:
		await paired(LOC.VILLAGE_ENTRANCE,0,"entrance_native_shield")
		await paired(LOC.VILLAGE_A,0,"village_native_shield")
	elif candidate_cache_probe:
		await paired(LOC.VILLAGE_ENTRANCE,0,"entrance_exact_candidates")
		await paired(LOC.VILLAGE_A,0,"village_exact_candidates")
	else:
		await paired(LOC.LORD_DUEL,1,"boss1_body_batch")
		await paired(LOC.LORD_DUEL,2,"boss2_body_batch")
		await paired(LOC.VILLAGE_A,0,"village_visible_candidates")
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_shield_mesh_negative_control.json" if shield_mesh_probe else "user://engine6_native_shield_negative_control.json" if native_shield_probe else ("user://engine6_exact_candidate_cache.json" if candidate_cache_probe else "user://engine6_storage_perf.json"),FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":results,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("STORAGE_PERF_TEST checks=",checks," failed=",failed)
	quit(int(failed or results.size()!=(4 if candidate_cache_probe or native_shield_probe else 6)))
