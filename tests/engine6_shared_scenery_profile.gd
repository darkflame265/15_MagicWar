extends "res://tests/engine6_tail_profile.gd"
var comparisons: Array=[]
var frozen_images: Dictionary={}
func toggle(enabled: bool) -> void:
	a._perf_shared_scenery_queries=enabled
	a._village_depth.reuse_presentation_state=enabled
	a._village_depth.reuse_static_runs=enabled
func frozen(label: String,enabled: bool,group: String) -> void:
	toggle(enabled)
	a._perf_render_fraction_override=.5
	var warm:=Time.get_ticks_usec()
	while Time.get_ticks_usec()-warm<2000000:
		await process_frame
		a._process(0.0)
	var checksum: String=a._engine6.statistics().checksum
	var counts: Dictionary=a._village_depth.draw_counts.duplicate()
	a._combat_profile.begin(3.0)
	a._combat_profile.campaign_detail=true
	var last:=Time.get_ticks_usec()
	var start:=last
	while Time.get_ticks_usec()-start<5000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		a._process((now-last)/1000000.0)
		last=now
		a._combat_profile.render_sample(root.get_viewport_rid())
		a._combat_profile.frame(a.battle.counts.x+a.battle.counts.y,a._engine6.bullet_count,a.battle.counts.x,a.battle.counts.y,a.battle.clock)
	var m:=metrics()
	a._combat_profile.enabled=false
	var total_calls:=0.0
	for r in a._combat_profile.frame_rows:total_calls+=r.draw_calls
	var avg_calls:=total_calls/maxi(1,a._combat_profile.frame_rows.size())
	var props:=0
	var presented:=0
	if a._village_depth.visible:
		for i in a._village_depth.props.size():
			props+=int(a._village_depth.props[i].visible)
			presented+=int(a._village_depth.prop_is_presented(i))
	check(a._engine6.statistics().checksum==checksum,"frozen simulation "+label)
	await capture("shared_"+label)
	var im:=root.get_texture().get_image()
	var hash_context:=HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(im.get_data())
	var digest:=hash_context.finish().hex_encode()
	if frozen_images.has(group):
		check(frozen_images[group]==digest,"identical pixels "+label)
	else:frozen_images[group]=digest
	var row: Dictionary={"label":label,"group":group,"enabled":enabled,"checksum":checksum,"image_hash":digest,"metrics":m,"draw_calls":avg_calls,"prop_nodes_visible":props,"props_presented":presented,"draw_counts_before":counts,"draw_counts_after":a._village_depth.draw_counts.duplicate()}
	comparisons.append(row)
	print("SHARED_FROZEN ",label," fps=",1000.0/m.frame_interval.mean_ms," p99=",m.frame_interval.p99_ms," calls=",avg_calls," prop_nodes=",props," presented=",presented," hash=",digest)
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
	for pair in [["village",LOC.VILLAGE_A],["entrance",LOC.VILLAGE_ENTRANCE],["forest",LOC.FOREST_PATH],["gate",LOC.LORD_GATE]]:
		if not check(setup_normal(pair[1],0),"frozen "+pair[0]):break
		await frozen(pair[0]+"_control_a",false,pair[0])
		await frozen(pair[0]+"_optimized_a",true,pair[0])
		if pair[0]=="village":
			await frozen(pair[0]+"_optimized_b",true,pair[0])
			await frozen(pair[0]+"_control_b",false,pair[0])
		a._stop_engine6()
		await drawn()
	a._perf_render_fraction_override=-1.0
	if not failed:
		toggle(false)
		await run_sample(["village_control",LOC.VILLAGE_A,10.0,0])
		a._stop_engine6()
		await drawn()
		toggle(true)
		for spec in [["village",LOC.VILLAGE_A,10.0,0],["entrance",LOC.VILLAGE_ENTRANCE,6.0,0],["forest",LOC.FOREST_PATH,6.0,0],["gate",LOC.LORD_GATE,6.0,0],["courtyard",LOC.LORD_COURTYARD,6.0,0],["hall",LOC.LORD_HALL,6.0,0],["boss1",LOC.LORD_DUEL,8.0,1],["boss2",LOC.LORD_DUEL,8.0,2],["compact5000",-1,12.0,0]]:
			if failed:break
			await run_sample(spec)
			a._stop_engine6()
			await drawn()
	toggle(true)
	a._reset_forest()
	await drawn()
	check(a._village_depth.village==null,"retained scenery released")
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_shared_scenery_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"comparisons":comparisons,"rows":tail_rows,"memory":memory,"checks":checks,"failed":failed,"captures":captures},"  "))
		f.close()
	else:failed=true
	print("SHARED_SCENERY_PROFILE frozen=",comparisons.size()," active=",tail_rows.size()," checks=",checks," failed=",failed)
	quit(int(failed or comparisons.size()!=10 or tail_rows.size()!=10))
