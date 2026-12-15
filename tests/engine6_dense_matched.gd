extends "res://tests/engine6_dense_render_profile.gd"
func configure(h:IndependentBattleHost,mode:int)->void:
	h.set_underlay_arc_batch(mode==1 or mode==3)
	h.set_cast_sigil_batch(mode==2 or mode==3)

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
	for count in [200,500,1000]:
		seed(20261210)
		CombatEffects._profile_clock_usec=100000000
		if not setup_roster(count):failed=true;break
		var batch:bool=count>=1000
		a._perf_native_body_batch_override=int(batch)
		a._perf_render_fraction_override=.5
		a._hud_metrics_at=Time.get_ticks_usec()+100000000
		var h:IndependentBattleHost=a._engine6.host
		var exact:Array=[]
		for t in [30,90,60]:
			for j in t:
				CombatEffects._profile_clock_usec+=16667
				a._physics_process(DT)
			a._process(0.0)
			for j in 3:await drawn()
			var view:Rect2=a._view_bounds()
			var before:String=h.statistics().checksum
			var ref:PackedByteArray
			for mode in [0,0,1,2,3,0]:
				configure(h,mode)
				h.present(.5,true,view,batch)
				for j in 3:await drawn()
				var img:PackedByteArray=root.get_texture().get_image().get_data()
				if ref.is_empty():ref=img
				else:
					exact.append([t,mode,ref==img])
					failed=failed or ref!=img
				failed=failed or before!=h.statistics().checksum
			print("DENSE_PIXELS units=",count," rows=",exact.slice(-5))
		var totals:Array=[{},{},{},{}]
		var times:Array=[]
		var calls:Array=[]
		for mode in 4:
			times.append(PackedFloat64Array())
			calls.append(PackedFloat64Array())
		for t in 36:
			CombatEffects._profile_clock_usec+=16667
			a._physics_process(DT)
			var view:Rect2=a._view_bounds()
			var before:String=h.statistics().checksum
			for k in 4:
				var mode:int=(t+k)%4
				configure(h,mode)
				h.set_work_profiling(true)
				var old:=h.work_statistics()
				for f in 2:h.present(float(f)*.5,true,view,batch)
				var new:=h.work_statistics()
				h.set_work_profiling(false)
				for key in ["present_cycles","render_draw_commands","underlay_arc_batches"]:
					totals[mode][key]=int(totals[mode].get(key,0))+int(new[key])-int(old[key])
				for f in 2:
					var stamp:=Time.get_ticks_usec()
					h.present(float(f)*.5,true,view,batch)
					await drawn()
					times[mode].append((Time.get_ticks_usec()-stamp)/1000.0)
					calls[mode].append(RenderingServer.viewport_get_render_info(root.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
			failed=failed or before!=h.statistics().checksum
		var modes:Array=[]
		for mode in 4:modes.append({"mode":mode,"work":totals[mode],"time":dist(times[mode]),"calls":dist(calls[mode])})
		var row:Dictionary={"units":count,"pixels":exact,"modes":modes}
		rows.append(row)
		print("DENSE_MATCHED ",JSON.stringify(row))
		configure(h,0)
		a._stop_engine6()
		await drawn()
	CombatEffects._profile_clock_usec=-1
	a.free()
	var f:=FileAccess.open("user://engine6_dense_matched.json",FileAccess.WRITE)
	if f!=null:f.store_string(JSON.stringify(rows,"  "));f.close()
	else:failed=true
	print("DENSE_MATCHED_DONE rows=",rows.size()," failed=",failed)
	quit(int(failed or rows.size()!=3))
