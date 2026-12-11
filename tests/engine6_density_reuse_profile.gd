extends "res://tests/engine6_village_depth_profile.gd"
var reuse_rows: Array=[]
var density: Dictionary={}
func measure_frozen(label: String, enabled: bool, kind: String) -> void:
	a._perf_render_fraction_override=.5
	a._perf_force_inline_village=false
	if kind=="props":
		a._village_depth.reuse_dynamic_props=enabled
	else:
		a._engine6.host.set_body_attribute_reuse(enabled)
		a._perf_native_body_batch_override=1
	a._process(0.0)
	await drawn()
	await drawn()
	var checksum: String=a._engine6.statistics().checksum
	var before: Dictionary=a._village_depth.draw_counts.duplicate()
	a._combat_profile.begin(3.0)
	a._combat_profile.campaign_detail=true
	var start:=Time.get_ticks_usec()
	var last:=start
	while Time.get_ticks_usec()-start<5000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		a._process((now-last)/1000000.0)
		last=now
		a._combat_profile.render_sample(root.get_viewport_rid())
		a._combat_profile.frame(a.battle.counts.x+a.battle.counts.y,a._engine6.bullet_count,a.battle.counts.x,a.battle.counts.y,a.battle.clock)
	var m:=metrics()
	a._combat_profile.enabled=false
	var after: Dictionary=a._village_depth.draw_counts.duplicate()
	var draws: Dictionary={}
	for key in before: draws[key]=after[key]-before[key]
	reuse_rows.append({"label":label,"kind":kind,"enabled":enabled,"metrics":m,"checksum":checksum,"draws":draws})
	check(a._engine6.statistics().checksum==checksum,"frozen checksum "+label)
	print("REUSE ",label," fps=",1000.0/m.frame_interval.mean_ms," p99=",m.frame_interval.p99_ms," present=",m.engine6_present.total_ms/m.frame_interval.samples," draws=",draws)
	await capture("reuse_"+label)
func warm_frozen() -> void:
	a._perf_render_fraction_override=.5
	var start:=Time.get_ticks_usec()
	while Time.get_ticks_usec()-start<4000000:
		await process_frame
		a._process(0.0)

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
	if check(setup_normal(LOC.VILLAGE_A,0),"frozen native village"):
		await warm_frozen()
		await measure_frozen("props_control_a",false,"props")
		await measure_frozen("props_cached_a",true,"props")
		await measure_frozen("props_cached_b",true,"props")
		await measure_frozen("props_control_b",false,"props")
		check(reuse_rows[0].checksum==reuse_rows[1].checksum and reuse_rows[1].checksum==reuse_rows[2].checksum and reuse_rows[2].checksum==reuse_rows[3].checksum,"matched prop state")
		a._village_depth.reuse_dynamic_props=true
		a._pause_combat()
		await drawn()
		check(not a._village_depth.visible and paused,"rendered pause uses inline path")
		DisplayServer.window_set_size(Vector2i(1280,720))
		await drawn()
		await drawn()
		check(not a._village_depth.visible,"paused resize stays inline")
		a._resume_combat()
		a._process(0.0)
		await drawn()
		check(a._village_depth.visible and not paused,"rendered resume restores retained path")
		await capture("resized_resume")
		DisplayServer.window_set_size(Vector2i(2560,1440))
		await drawn()
		await drawn()
	a._stop_engine6()
	if check(setup_roster(5000),"frozen compact"):
		var field: Rect2=a.battle.field
		var disk_area:=0.0
		for u in a._engine6.records: disk_area+=PI*u.hit_radius*u.hit_radius
		density={"units":a._engine6.records.size(),"width":field.size.x,"height":field.size.y,"field_area":field.get_area(),"disk_area":disk_area,"ratio":disk_area/field.get_area()}
		print("DENSITY_CAPACITY ",JSON.stringify(density))
		await warm_frozen()
		await measure_frozen("attributes_control_a",false,"attributes")
		await measure_frozen("attributes_cached_a",true,"attributes")
		await measure_frozen("attributes_cached_b",true,"attributes")
		await measure_frozen("attributes_control_b",false,"attributes")
		check(reuse_rows[4].checksum==reuse_rows[5].checksum and reuse_rows[5].checksum==reuse_rows[6].checksum and reuse_rows[6].checksum==reuse_rows[7].checksum,"matched native batch state")
	a._stop_engine6()
	a._perf_render_fraction_override=-1.0
	a._perf_native_body_batch_override=-1
	for spec in [["village",LOC.VILLAGE_A,12.0,0],["compact5000",-1,30.0,0]]:
		if failed:break
		await run_sample(spec)
		a._stop_engine6()
		await drawn()
	a._reset_forest()
	await drawn()
	check(a._village_depth.village==null and not a._village_depth.visible,"depth cleanup")
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_density_reuse.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"reuse":reuse_rows,"rows":tail_rows,"density":density,"checks":checks,"failed":failed},"  "))
		f.close()
	else:
		failed=true
	print("ENGINE6_DENSITY_REUSE rows=",tail_rows.size()," frozen=",reuse_rows.size()," checks=",checks," failed=",failed)
	quit(int(failed or tail_rows.size()!=2 or reuse_rows.size()!=8))
