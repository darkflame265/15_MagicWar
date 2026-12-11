extends "res://tests/engine6_resident_render_profile.gd"
var packets: Array=[]
func configure(mode: int) -> void:
	var d=a._village_depth
	d.reuse_player_packet=bool(mode&1)
	d.reuse_ground_details=bool(mode&2)
	d.reuse_idle_impact=bool(mode&4)
	d.dynamic_prop_keys.clear()

func frozen_packet(label: String,mode: int) -> void:
	configure(mode)
	var d=a._village_depth
	a._perf_render_fraction_override=.5
	for i in 12:
		a._process(0.0)
		await drawn()
	var before: Array=[d.player_draws,d.ground_detail_draws,d.draw_counts.dynamic_prop]
	await frozen(label,4,true)
	var after: Array=[d.player_draws,d.ground_detail_draws,d.draw_counts.dynamic_prop]
	packets.append({"label":label,"mode":mode,"player_draws":after[0]-before[0],"ground_draws":after[1]-before[1],"dynamic_draws":after[2]-before[2]})
	print("PACKET_DRAWS ",JSON.stringify(packets.back()))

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
	for loc in [LOC.VILLAGE_A,LOC.VILLAGE_ENTRANCE]:
		var label: String="village" if loc==LOC.VILLAGE_A else "entrance"
		if not check(setup_normal(loc,0),"setup "+label):break
		await frozen_packet(label+"_original",0)
		await frozen_packet(label+"_retained",7)
		# Same fixed player move and cast pose in both modes.
		a.old_player+=Vector2(32,17)
		a.bodies[0]=a.old_player
		a.player_pose.cast(Vector2.RIGHT,a.barriers.clock)
		a.combat_fx.player_hit_direction=Vector2.LEFT
		# Freeze hit clock out of the pixel comparison; moving cast remains.
		a.combat_fx.player_hit_at=-INF
		configure(0)
		await capture(label+"_moved_original")
		configure(7)
		await capture(label+"_moved_retained")
		a._stop_engine6()
		await drawn()
	a._perf_render_fraction_override=-1.0
	for spec in [["village_control_a",LOC.VILLAGE_A,5.0,0,0],["village_player",LOC.VILLAGE_A,5.0,0,1],["village_ground",LOC.VILLAGE_A,5.0,0,2],["village_all_a",LOC.VILLAGE_A,5.0,0,7],["village_all_b",LOC.VILLAGE_A,5.0,0,7],["village_control_b",LOC.VILLAGE_A,5.0,0,0],["entrance_control",LOC.VILLAGE_ENTRANCE,4.0,0,0],["entrance_all",LOC.VILLAGE_ENTRANCE,4.0,0,7]]:
		if failed:break
		configure(spec[4])
		var d=a._village_depth
		var before: Array=[d.player_draws,d.ground_detail_draws,d.draw_counts.dynamic_prop]
		await run_sample(spec)
		var after: Array=[d.player_draws,d.ground_detail_draws,d.draw_counts.dynamic_prop]
		packets.append({"label":spec[0],"mode":spec[4],"player_draws":after[0]-before[0],"ground_draws":after[1]-before[1],"dynamic_draws":after[2]-before[2]})
		print("PACKET_DRAWS ",JSON.stringify(packets.back()))
		a._stop_engine6()
		await drawn()
	configure(7)
	a._reset_forest()
	await drawn()
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_village_packet_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"comparisons":comparisons,"rows":tail_rows,"packets":packets,"checks":checks,"failed":failed,"captures":captures},"  "))
		f.close()
	else:failed=true
	print("VILLAGE_PACKET_PROFILE checks=",checks," failed=",failed," frozen=",comparisons.size()," active=",tail_rows.size())
	quit(int(failed or comparisons.size()!=4 or tail_rows.size()!=8))
