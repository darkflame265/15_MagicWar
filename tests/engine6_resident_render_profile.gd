extends "res://tests/engine6_tail_profile.gd"
var comparisons: Array=[]
var atlas_info: Dictionary={}
func toggle(mode: int,reuse: bool) -> void:
	a._village_depth.use_native_actor_packet=false # Historical actor-preparation comparison.
	a._village_depth.resident_render_mode=mode
	a._village_depth.reuse_actor_prepare=reuse
	a._village_depth.keys.clear()
func frozen(label: String,mode: int,reuse: bool) -> void:
	toggle(mode,reuse)
	a._perf_render_fraction_override=.5
	for i in 12:
		a._process(0.0)
		await drawn()
	var initial: String=a._engine6.statistics().checksum
	var draws: int=a._village_depth.draw_counts.actor
	a._combat_profile.begin(4.0)
	a._combat_profile.campaign_detail=true
	var last:=Time.get_ticks_usec()
	var start:=last
	while Time.get_ticks_usec()-start<6000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		a._process((now-last)/1000000.0)
		last=now
		a._combat_profile.render_sample(root.get_viewport_rid())
		a._combat_profile.frame(a.battle.counts.x+a.battle.counts.y,a._engine6.bullet_count,a.battle.counts.x,a.battle.counts.y,a.battle.clock)
	var m:=metrics()
	a._combat_profile.enabled=false
	var calls:=0.0
	for row in a._combat_profile.frame_rows:calls+=row.draw_calls
	calls/=maxi(1,a._combat_profile.frame_rows.size())
	check(initial==a._engine6.statistics().checksum,"fixed sim "+label)
	await capture("resident_"+label)
	var row: Dictionary={"label":label,"mode":mode,"reuse":reuse,"calls":calls,"metrics":m,"checksum":initial,"actor_draws":a._village_depth.draw_counts.actor-draws}
	comparisons.append(row)
	print("RESIDENT_FROZEN ",label," fps=",1000.0/m.frame_interval.mean_ms," p99=",m.frame_interval.p99_ms," calls=",calls," actor_draws=",row.actor_draws," prep=",m.village_depth_actor_prepare.mean_ms)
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
	if check(setup_normal(LOC.VILLAGE_A,0),"village fixed fixture"):
		a._process(0.0)
		await drawn()
		check(a._village_depth.prepare_resident_atlas(),"resident atlas prepared")
		atlas_info={"bytes":a._village_depth.resident_atlas.bytes,"build_ms":a._village_depth.resident_atlas.build_ms,"radii":a._village_depth.resident_atlas.rings.keys(),"body_textures":a._village_depth.resident_atlas.bodies.size()}
		print("RESIDENT_ATLAS ",JSON.stringify(atlas_info))
		var specs: Array=[["control_a",0,false],["no_rings",1,false],["rings_only",2,false],["cache_a",0,true],["body_atlas",3,true],["both_atlas_a",4,true],["both_atlas_b",4,true],["cache_b",0,true],["control_b",0,false]]
		if "--final" in OS.get_cmdline_user_args():specs=[["control_a",0,false],["cache_a",0,true],["body_atlas",3,true],["both_atlas_a",4,true],["both_atlas_b",4,true],["control_b",0,false]]
		for spec in specs:
			await frozen(spec[0],spec[1],spec[2])
		a._stop_engine6()
		await drawn()
	a._perf_render_fraction_override=-1.0
	# A/B/B/A active tests. Mode 4 is experimental, not the production default.
	for spec in [["village_control_a",0,false],["village_cache",0,true],["village_atlas_a",4,true],["village_atlas_b",4,true],["village_control_b",0,false]]:
		toggle(spec[1],spec[2])
		await run_sample([spec[0],LOC.VILLAGE_A,7.0,0])
		a._stop_engine6()
		await drawn()
	# Check the same shared atlas on a smaller authored resident map.
	if "--final" in OS.get_cmdline_user_args():
		if check(setup_normal(LOC.VILLAGE_ENTRANCE,0),"entrance fixture"):
			check(a._village_depth.prepare_resident_atlas(),"shared atlas reused")
			await frozen("entrance_control",0,false)
			await frozen("entrance_optimized",4,true)
			a._stop_engine6()
			await drawn()
		a._perf_render_fraction_override=-1.0
		for spec in [["entrance",LOC.VILLAGE_ENTRANCE,5.0,0],["forest",LOC.FOREST_PATH,5.0,0],["gate",LOC.LORD_GATE,5.0,0],["courtyard",LOC.LORD_COURTYARD,5.0,0],["hall",LOC.LORD_HALL,5.0,0],["boss1",LOC.LORD_DUEL,6.0,1],["boss2",LOC.LORD_DUEL,6.0,2]]:
			toggle(4,true)
			await run_sample(spec)
			a._stop_engine6()
			await drawn()
	toggle(4,true)
	a._reset_forest()
	await drawn()
	check(a._village_depth.village==null,"resident stage release")
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_resident_render_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"atlas":atlas_info,"comparisons":comparisons,"rows":tail_rows,"checks":checks,"failed":failed,"captures":captures},"  "))
		f.close()
	else:failed=true
	print("RESIDENT_PROFILE checks=",checks," failed=",failed," frozen=",comparisons.size()," active=",tail_rows.size())
	quit(int(failed))
