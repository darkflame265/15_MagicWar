extends "res://tests/engine6_dynamic_retention_profile.gd"
# Bounded frozen raster controls and marginal layer costs. No gameplay or
# production visibility changes. Exact reference restoration is mandatory.
func prepare_fixture_run()->void:
	a._recruitment_session_seed=20261210

func measures(n:int)->Dictionary:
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

func audit(label:String,batch:bool)->void:
	var h:IndependentBattleHost=a._engine6.host
	var before:String=h.statistics().checksum
	var view:Rect2=a._view_bounds()
	a._perf_render_fraction_override=.5
	a._perf_native_body_batch_override=int(batch)
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._combat_profile.enabled=false
	a._process(0)
	for i in 5:await drawn()
	h.present(.5,true,view,batch)
	for i in 3:await drawn()
	var original:PackedByteArray=root.get_texture().get_image().get_data()
	# First separate raster repeat without submitting anything, then
	# identical native present. No other clock or draw callback is advanced.
	for i in 3:await drawn()
	var passive:bool=original==root.get_texture().get_image().get_data()
	h.present(.5,true,view,batch)
	for i in 3:await drawn()
	var repeated:bool=original==root.get_texture().get_image().get_data()
	check(passive and repeated,"frozen A/A "+label)
	var baseline:=await measures(36)
	var groups:Dictionary=h.diagnostic_visible_canvas_items()
	var marginal:Dictionary={}
	for key in groups:
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,false)
		marginal[key]=await measures(36)
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,true)
		for i in 3:await drawn()
		check(original==root.get_texture().get_image().get_data(),"restore "+label+" "+key)
	var restored:=await measures(36)
	check(baseline.calls.mean_ms==restored.calls.mean_ms and h.statistics().checksum==before,"stable coverage "+label)
	var row:Dictionary={"label":label,"passive":passive,"repeat":repeated,"baseline":baseline,"restored":restored,"hidden":marginal}
	print("RESIDUAL_RENDER ",JSON.stringify(row))
	pairs.append(row)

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
	a._close_development_maps()
	for spec in [["gate",LOC.LORD_GATE],["hall",LOC.LORD_HALL]]:
		CombatEffects._profile_clock_usec=100000000
		if not check(setup_normal(spec[1],0),"setup "+spec[0]):break
		ticks(240)
		await audit(spec[0],false)
		a._stop_engine6()
		await drawn()
	CombatEffects._profile_clock_usec=100000000
	seed(20261210)
	if check(setup_roster(1000),"dense setup"):
		ticks(120)
		await audit("dense1000",true)
		a._stop_engine6()
	CombatEffects._profile_clock_usec=-1
	a.free()
	var file:=FileAccess.open("user://engine6_residual_render_audit.json",FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify({"rows":pairs,"checks":checks,"failed":failed},"  "));file.close()
	else:failed=true
	print("RESIDUAL_RENDER_DONE checks=",checks," failed=",failed)
	quit(int(failed or pairs.size()!=3))
