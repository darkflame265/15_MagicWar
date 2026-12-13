extends "res://tests/engine6_depth_extension_profile.gd"
# Same physics state and draw interpolation; only portal command retention differs.
var results: Array=[]
var pixel_results: Array=[]

func pixel_pair(label: String,expect_visible: bool) -> void:
	var images: Array[PackedByteArray]=[]
	for enabled in [false,true]:
		a._perf_retain_native_portal=enabled
		for j in 4:await settle_frame()
		check(a._native_world_portal.visible==(enabled and expect_visible),"portal visibility "+label)
		var before: int=a._native_world_portal_draws
		for j in 4:await settle_frame()
		check(a._native_world_portal_draws==before,"unchanged portal commands retained "+label)
		images.append(root.get_texture().get_image().get_data())
	var same: bool=images[0]==images[1]
	pixel_results.append({"label":label,"exact":same})
	check(same,"exact portal pixels "+label)

func measure(location: int,label: String) -> void:
	if not check(setup_normal(location,0),"setup "+label):return
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._perf_render_fraction_override=.5
	var dep=a._entry_map().deployment
	var active_ticks:=0
	var frames: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var redraws:=0
	var retained_frames:=0
	for tick in 180:
		a._physics_process(DT)
		var checksum: String=a._engine6.statistics().checksum
		var clock: float=a.battle.clock
		var active: bool=not dep.rift_render_key(clock,a._view_bounds()).is_empty()
		if active:active_ticks+=1
		CombatEffects.pause_clock()
		for k in 2:
			var mode: int=(tick+k)%2
			a._perf_retain_native_portal=mode==1
			for f in 8:
				a._perf_render_fraction_override=float(maxi(0,f-2))/6.0
				var before: int=a._native_world_portal_draws
				var stamp:=Time.get_ticks_usec()
				a._process(0.0)
				await drawn()
				var ms:=float(Time.get_ticks_usec()-stamp)/1000.0
				if mode==1 and active:
					redraws+=a._native_world_portal_draws-before
					retained_frames+=1
				if tick>=15 and f>=2 and (active or location!=LOC.LORD_HALL):
					frames[mode].append(ms)
		check(checksum==a._engine6.statistics().checksum and clock==a.battle.clock,"same native state "+label)
		CombatEffects.resume_clock()
	check(frames[0].size()>0 and frames[0].size()==frames[1].size(),"matched samples "+label)
	if frames[0].is_empty():return
	var row: Dictionary={"label":label,"reference":summarize_frames(frames[0]),"retained":summarize_frames(frames[1]),"active_ticks":active_ticks,"redraws":redraws,"retained_frames":retained_frames}
	results.append(row)
	print("PORTAL_RETAINED "+JSON.stringify(row))
	a._perf_retain_native_portal=false
	a._perf_render_fraction_override=-1.0
	a._hud_metrics_at=0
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
	if check(setup_normal(LOC.LORD_HALL,0),"Hall pixel setup"):
		a._hud_metrics_at=Time.get_ticks_usec()+100000000
		a._perf_render_fraction_override=.5
		CombatEffects.pause_clock()
		var dep=a._entry_map().deployment
		var saved_started: float=dep.started
		var saved_finished: float=dep.finished
		var clock: float=a.battle.clock
		check(not dep.rift_render_key(clock,a._view_bounds()).is_empty(),"actual Hall rifts visible")
		await pixel_pair("actual",true)
		dep.started=clock-.12
		dep.finished=INF
		await pixel_pair("opening",true)
		dep.started=saved_started
		dep.finished=clock-.14
		await pixel_pair("closing",true)
		dep.finished=clock-1.0
		await pixel_pair("closed",false)
		dep.finished=saved_finished
		await pixel_pair("reopen",true)
		a._perf_retain_native_portal=false
		a._perf_render_fraction_override=-1.0
		a._hud_metrics_at=0
		CombatEffects.resume_clock()
		a._stop_engine6()
		await drawn()
	if not failed:
		for i in 2:
			await measure(LOC.LORD_HALL,"hall_"+str(i))
		await measure(LOC.LORD_COURTYARD,"courtyard")
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_portal_retained.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":results,"pixels":pixel_results,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("PORTAL_RETAINED_DONE checks=",checks," failed=",failed," rows=",results.size())
	quit(int(failed or results.size()!=3))
