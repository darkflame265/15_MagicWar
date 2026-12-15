extends "res://tests/engine6_bounded_gpu_scale.gd"
# Frozen layer attribution and matched active ticks. No production visibility changes.
func drawn() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func dist(v:PackedFloat64Array)->Dictionary:
	v.sort()
	var total:=0.0
	for x in v:total+=x
	return {"n":v.size(),"mean":total/v.size(),"p99":v[ceili(v.size()*.99)-1],"max":v[-1]}

func measure(n:int)->Dictionary:
	var calls:=PackedFloat64Array()
	var cpu:=PackedFloat64Array()
	var gpu:=PackedFloat64Array()
	for i in 3:await drawn()
	for i in n:
		await drawn()
		calls.append(RenderingServer.viewport_get_render_info(root.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	return {"calls":dist(calls),"cpu":dist(cpu),"gpu":dist(gpu)}

func run()->void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	if DisplayServer.get_name()=="headless":a.free();quit(2);return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(2560,1440))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	await drawn()
	var counts:Array=[1000] if "--only-1000" in OS.get_cmdline_user_args() else [200,500,1000]
	for count in counts:
		seed(20261210)
		CombatEffects._profile_clock_usec=100000000
		if not setup_roster(count):failed=true;break
		a._perf_native_body_batch_override=int(count>=1000)
		a._perf_render_fraction_override=.5
		a._hud_metrics_at=Time.get_ticks_usec()+100000000
		for t in 120:
			CombatEffects._profile_clock_usec+=16667
			a._physics_process(DT)
		a._process(0.0)
		for i in 5:await drawn()
		var h:IndependentBattleHost=a._engine6.host
		var before:String=h.statistics().checksum
		var groups:Dictionary=h.diagnostic_visible_canvas_items()
		var baseline:=await measure(24)
		var hidden:Dictionary={}
		var brackets:Dictionary={}
		for key in groups:
			var local_before:Dictionary=await measure(24) if "--bracket" in OS.get_cmdline_user_args() else {}
			for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,false)
			hidden[key]=await measure(24)
			for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,true)
			if "--bracket" in OS.get_cmdline_user_args():brackets[key]=[local_before,await measure(24)]
		var restored:=await measure(24)
		failed=failed or before!=h.statistics().checksum or baseline.calls.mean!=restored.calls.mean
		var stats:=h.statistics()
		var row:Dictionary={"units":count,"baseline":baseline,"hidden":hidden,"brackets":brackets,"restored":restored,"body_batches":stats.body_batches,"batch_sprites":stats.batch_sprites,"info_visible":stats.fx_info_visible,"checksum":before}
		rows.append(row)
		print("DENSE_ATTRIBUTION ",JSON.stringify(row))
		a._stop_engine6()
		await drawn()
	CombatEffects._profile_clock_usec=-1
	a.free()
	var f:=FileAccess.open("user://engine6_dense_render_profile.json",FileAccess.WRITE)
	if f!=null:f.store_string(JSON.stringify(rows,"  "));f.close()
	else:failed=true
	print("DENSE_ATTRIBUTION_DONE rows=",rows.size()," failed=",failed)
	quit(int(failed or rows.size()!=counts.size()))
