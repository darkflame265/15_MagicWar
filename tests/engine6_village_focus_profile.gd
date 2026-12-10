extends "res://tests/engine6_tail_profile.gd"
# One rendered window: compare static ground ownership at the same frozen
# combat state, then measure active village A twice plus entrance/5000.
var ground_rows: Array=[]
func frozen_ground(label: String,force_full: bool) -> void:
	a._perf_force_full_ground=force_full
	a._perf_render_fraction_override=.5
	a._process(0.0)
	await drawn()
	await drawn()
	var checksum: String=a._engine6.statistics().checksum
	var draws: int=a._retained_ground_draws
	a._combat_profile.begin(4.0)
	a._combat_profile.campaign_detail=true
	var start:=Time.get_ticks_usec()
	var last:=start
	while Time.get_ticks_usec()-start<6000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		a._process((now-last)/1000000.0)
		last=now
		a._combat_profile.render_sample(root.get_viewport_rid())
		a._combat_profile.frame(a.battle.counts.x+a.battle.counts.y,a._engine6.bullet_count,a.battle.counts.x,a.battle.counts.y,a.battle.clock)
	var m:=metrics()
	a._combat_profile.enabled=false
	var row: Dictionary={"label":label,"full":force_full,"metrics":m,"checksum":checksum,"retained_draws_during":a._retained_ground_draws-draws,"visible":a._retained_ground.visible}
	ground_rows.append(row)
	check(a._engine6.statistics().checksum==checksum,"frozen checksum "+label)
	check(a._retained_ground.visible!=force_full,"single ground owner "+label)
	check(a._retained_ground_draws==draws,"static draw commands reused "+label)
	print("VILLAGE_GROUND ",label," fps=",1000.0/m.frame_interval.mean_ms," p99=",m.frame_interval.p99_ms," ground_per_frame=",m.village_ground_cpu.total_ms/m.frame_interval.samples," world_per_frame=",m.world_draw_cpu.total_ms/m.frame_interval.samples)
	await capture("ground_"+label)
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
	if check(setup_normal(LOC.VILLAGE_A,0),"frozen native village"):
		await frozen_ground("full_a",true)
		await frozen_ground("retained",false)
		await frozen_ground("full_b",true)
		check(ground_rows[0].checksum==ground_rows[1].checksum and ground_rows[1].checksum==ground_rows[2].checksum,"all frozen checksums identical")
	a._perf_force_full_ground=false
	a._perf_render_fraction_override=-1.0
	a._stop_engine6()
	case_specs=[
		["entrance",LOC.VILLAGE_ENTRANCE,8.0,0],
		["village_a1",LOC.VILLAGE_A,12.0,0],
		["village_a2",LOC.VILLAGE_A,12.0,0],
		["hall",LOC.LORD_HALL,8.0,0],
		["boss2",LOC.LORD_DUEL,12.0,2],
		["compact5000",-1,20.0,0]
	]
	for spec in case_specs:
		if failed:
			break
		await run_sample(spec)
		check(a._retained_ground.visible==(spec[3]==0),"static ground owner for current scene "+str(spec[0]))
		a._stop_engine6()
		await drawn()
	a._reset_forest()
	await drawn()
	check(not a._retained_ground.visible and a._retained_ground_map==null,"ground invalidated on reset")
	memory_sample("reset")
	a.free()
	await drawn()
	await drawn()
	memory_sample("free")
	var f:=FileAccess.open("user://engine6_village_focus.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"ground":ground_rows,"rows":tail_rows,"checks":checks,"failed":failed,"memory":memory},"  "))
		f.close()
	else:
		failed=true
	print("ENGINE6_VILLAGE_FOCUS rows=",tail_rows.size()," ground=",ground_rows.size()," checks=",checks," failed=",failed)
	quit(int(failed or tail_rows.size()!=case_specs.size() or ground_rows.size()!=3))
