extends "res://tests/engine6_residual_render_audit.gd"
var isolated:SubViewport
var native_canvas:Node2D
func prepare_fixture_entry(_location:int,phase:int)->void:
	a.battle.cover.use_route_operation_budget=true
	if a._village_active and a._engine6_civilian_map():a.village.use_escape_operation_budget=true
	if phase>0:
		a.field_boss._pattern_rng.seed=20261210
		a.field_boss.blades.rng.seed=20261211

func configure_candidate(h:IndependentBattleHost,enabled:bool)->void:
	h.set_air_circle_stroke_batch(enabled)

func work_keys()->Array:
	return ["air_circle_stroke_batches","present_cycles","render_draw_commands","render_clears","render_property_sets","render_creates"]

func capture_native()->PackedByteArray:
	for i in 3:await drawn()
	return isolated.get_texture().get_image().get_data()

func measure_native(n:int)->Dictionary:
	var cpu:=PackedFloat64Array()
	var gpu:=PackedFloat64Array()
	var calls:=PackedFloat64Array()
	for i in 3:await drawn()
	for i in n:
		await drawn()
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(isolated.get_viewport_rid()))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(isolated.get_viewport_rid()))
		calls.append(RenderingServer.viewport_get_render_info(isolated.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	return {"cpu":dist(cpu),"gpu":dist(gpu),"calls":dist(calls)}

func audit(label:String,batch:bool)->void:
	var h:IndependentBattleHost=a._engine6.host
	isolated=SubViewport.new()
	isolated.size=Vector2i(2560,1440)
	isolated.world_2d=World2D.new()
	isolated.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(isolated)
	native_canvas=Node2D.new()
	native_canvas.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	isolated.add_child(native_canvas)
	var view:Rect2=a._view_bounds()
	native_canvas.scale=Vector2(isolated.size)/view.size
	native_canvas.position=-view.position*native_canvas.scale
	RenderingServer.viewport_set_measure_render_time(isolated.get_viewport_rid(),true)
	var parent:RID=h.diagnostic_move_render_root(native_canvas.get_canvas_item())
	check(parent.is_valid(),"native root moved")
	a.hide()
	configure_candidate(h,false)
	h.present(.5,true,view,batch)
	var original:=await capture_native()
	check(original==await capture_native(),"passive isolated A/A "+label)
	h.present(.5,true,view,batch)
	check(original==await capture_native(),"active isolated A/A "+label)
	var baseline:=await measure_native(30)
	check(baseline.calls.mean_ms>0 or h.statistics().presented_bodies==0,"native raster coverage "+label)
	var hidden:Dictionary={}
	var groups:Dictionary=h.diagnostic_visible_canvas_items()
	for key in groups:
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,false)
		hidden[key]=await measure_native(30)
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,true)
		check(original==await capture_native(),"native layer restore "+label+" "+key)
	# Multiple real snapshots and two fractions, candidate first and last.
	for advance in [0,30,90]:
		ticks(advance)
		for fraction in [.37,.83]:
			var checksum:String=h.statistics().checksum
			var images:Array[PackedByteArray]=[]
			for enabled in [false,false,true,false]:
				configure_candidate(h,enabled)
				h.present(fraction,true,view,batch)
				images.append(await capture_native())
			check(images[0]==images[1] and images[1]==images[3],"isolated repeat "+label+" "+str(advance)+" "+str(fraction)+" first="+str(images[0]==images[1])+" last="+str(images[1]==images[3]))
			check(images[1]==images[2],"candidate exact pixels "+label)
			check(h.statistics().checksum==checksum,"same state")
	var times:Array=[PackedFloat64Array(),PackedFloat64Array()]
	var cpu:Array=[PackedFloat64Array(),PackedFloat64Array()]
	var gpu:Array=[PackedFloat64Array(),PackedFloat64Array()]
	var calls:Array=[PackedFloat64Array(),PackedFloat64Array()]
	var work:Array=[{},{}]
	for t in 36:
		ticks(1)
		var checksum:String=h.statistics().checksum
		for k in 2:
			var mode:int=(t+k)%2
			configure_candidate(h,mode==1)
			# Warm mode transition outside measurement.
			h.present(0.0,true,view,batch)
			h.set_work_profiling(true)
			var old:=h.work_statistics()
			for f in 4:h.present(float(f)*.25,true,view,batch)
			var next:=h.work_statistics()
			h.set_work_profiling(false)
			for key in work_keys():
				work[mode][key]=int(work[mode].get(key,0))+int(next[key])-int(old[key])
			for f in 2:
				var stamp:=Time.get_ticks_usec()
				h.present(float(f)*.5,true,view,batch)
				await drawn()
				times[mode].append((Time.get_ticks_usec()-stamp)/1000.0)
				cpu[mode].append(RenderingServer.viewport_get_measured_render_time_cpu(isolated.get_viewport_rid()))
				gpu[mode].append(RenderingServer.viewport_get_measured_render_time_gpu(isolated.get_viewport_rid()))
				calls[mode].append(RenderingServer.viewport_get_render_info(isolated.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		check(h.statistics().checksum==checksum,"matched isolated state")
	var modes:Array=[]
	for mode in 2:modes.append({"time":dist(times[mode]),"cpu":dist(cpu[mode]),"gpu":dist(gpu[mode]),"calls":dist(calls[mode]),"work":work[mode]})
	var row:Dictionary={"label":label,"baseline":baseline,"hidden":hidden,"modes":modes}
	pairs.append(row)
	print("ISOLATED_NATIVE ",JSON.stringify(row))
	configure_candidate(h,false)
	h.diagnostic_move_render_root(parent)
	a.show()
	isolated.free()


func run()->void:
	# Manual native presentation supplies explicit fractions. Disable the
	# engine's independent wall-clock interpolation only in this process.
	set_physics_interpolation_enabled(false)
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
	await drawn()
	a._close_development_maps()
	for spec in [["forest",LOC.FOREST_PATH,0],["entrance",LOC.VILLAGE_ENTRANCE,0],["village",LOC.VILLAGE_A,0],["gate",LOC.LORD_GATE,0],["courtyard",LOC.LORD_COURTYARD,0],["hall",LOC.LORD_HALL,0],["boss1",LOC.LORD_DUEL,1],["boss2",LOC.LORD_DUEL,2]]:
		CombatEffects._profile_clock_usec=100000000
		if not check(setup_normal(spec[1],spec[2]),"setup "+spec[0]):break
		ticks(240)
		await audit(spec[0],false)
		a._stop_engine6()
		await drawn()
	for count in [500,1000]:
		CombatEffects._profile_clock_usec=100000000
		seed(20261210)
		if not check(setup_roster(count),"dense setup"):break
		ticks(120)
		await audit("dense"+str(count),count>=1000)
		a._stop_engine6()
		await drawn()
	CombatEffects._profile_clock_usec=-1
	a.free()
	var file:=FileAccess.open("user://engine6_isolated_native_profile.json",FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify({"rows":pairs,"checks":checks,"failed":failed},"  "));file.close()
	else:failed=true
	print("ISOLATED_NATIVE_DONE checks=",checks," failed=",failed)
	quit(int(failed or pairs.size()!=10))
