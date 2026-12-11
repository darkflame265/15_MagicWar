extends "res://tests/engine6_resident_render_profile.gd"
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
	if "--final-default" in OS.get_cmdline_user_args():
		for spec in [["village",LOC.VILLAGE_A,5.0,0],["entrance",LOC.VILLAGE_ENTRANCE,4.0,0],["forest",LOC.FOREST_PATH,4.0,0],["gate",LOC.LORD_GATE,4.0,0],["courtyard",LOC.LORD_COURTYARD,4.0,0],["hall",LOC.LORD_HALL,4.0,0],["boss1",LOC.LORD_DUEL,5.0,1],["boss2",LOC.LORD_DUEL,5.0,2]]:
			if failed:break
			await run_sample(spec)
			var depth=a._village_depth
			check((depth.prop_atlas.texture!=null)==(spec[1]==LOC.VILLAGE_A),"default atlas eligibility "+spec[0])
			a._stop_engine6()
			await drawn()
		a._reset_forest()
		await drawn()
		check(a._village_depth.prop_atlas.texture==null,"atlas released on reset")
		a.free()
		await drawn()
		var final_file:=FileAccess.open("user://engine6_prop_final_profile.json",FileAccess.WRITE)
		if final_file!=null:
			final_file.store_string(JSON.stringify({"rows":tail_rows,"checks":checks,"failed":failed},"  "))
			final_file.close()
		else:failed=true
		print("PROP_FINAL_PROFILE checks=",checks," failed=",failed," active=",tail_rows.size())
		quit(int(failed or tail_rows.size()!=8))
		return
	for loc in [LOC.VILLAGE_A,LOC.VILLAGE_ENTRANCE]:
		var label: String="village" if loc==LOC.VILLAGE_A else "entrance"
		a._village_depth.reuse_prop_atlas=true
		if not check(setup_normal(loc,0),"setup "+label):break
		if not check(a._village_depth.prepare_prop_atlas(a.village),"atlas built "+label):break
		print("PROP_ATLAS ",label," bytes=",a._village_depth.prop_atlas.bytes," build_ms=",a._village_depth.prop_atlas.build_ms," regions=",a._village_depth.prop_atlas.regions.size())
		a._village_depth.reuse_prop_atlas=false
		await frozen(label+"_original",4,true)
		a._village_depth.reuse_prop_atlas=true
		await frozen(label+"_atlas",4,true)
		a._stop_engine6()
		await drawn()
	a._perf_render_fraction_override=-1.0
	for spec in [["village_control_a",LOC.VILLAGE_A,5.0,0],["village_atlas_a",LOC.VILLAGE_A,5.0,0],["village_atlas_b",LOC.VILLAGE_A,5.0,0],["village_control_b",LOC.VILLAGE_A,5.0,0]]:
		if failed:break
		a._village_depth.reuse_prop_atlas="atlas" in spec[0]
		await run_sample(spec)
		a._stop_engine6()
		await drawn()
	a._reset_forest()
	await drawn()
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_prop_atlas_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"comparisons":comparisons,"rows":tail_rows,"checks":checks,"failed":failed,"captures":captures},"  "))
		f.close()
	else:failed=true
	print("PROP_ATLAS_PROFILE checks=",checks," failed=",failed," frozen=",comparisons.size()," active=",tail_rows.size())
	quit(int(failed or comparisons.size()!=4 or tail_rows.size()!=4))
