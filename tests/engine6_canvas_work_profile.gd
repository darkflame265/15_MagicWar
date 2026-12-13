extends "res://tests/engine6_fixed_trace_profile.gd"
# Lightweight optional real-GPU canvas inventory, not an FPS benchmark.
# Headless operation gate remains the background-resistant primary gate.
var canvas_rows: Array=[]
const SAMPLE_TICKS:=60
const SAMPLE_FRACTIONS=[0.25,0.75]

func canvas_visit(spec: Array) -> void:
	CombatEffects._profile_clock_usec=100000000
	if not check(setup_normal(spec[1],spec[3]),"canvas setup "+str(spec[0])):return
	Engine.max_fps=120
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	if spec[0] in ["entrance","village"]:
		a.village.use_escape_operation_budget=true
		a.battle.cover.use_route_operation_budget=true
	a._engine6.host.set_work_profiling(true)
	var samples: Array=[]
	var hashes: Array=[]
	for tick in SAMPLE_TICKS:
		ticks(1)
		if not check(is_instance_valid(a._engine6),"canvas native "+str(spec[0])):return
		hashes.append(snapshot(spec[3]))
		for fraction: float in SAMPLE_FRACTIONS:
			a._perf_render_fraction_override=fraction
			a._process(0.0)
			await drawn()
			var objects:=root.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_OBJECTS_IN_FRAME)
			var primitives:=root.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
			var calls:=root.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			samples.append([objects,primitives,calls])
	var totals: Array[int]=[0,0,0]
	var nonzero:=0
	for sample: Array in samples:
		for k in 3:totals[k]+=sample[k]
		if sample[1]>0 and sample[2]>0:nonzero+=1
	check(samples.size()==SAMPLE_TICKS*SAMPLE_FRACTIONS.size() and nonzero==samples.size(),"real canvas metrics "+str(spec[0]))
	var row: Dictionary={"label":spec[0],"ticks":SAMPLE_TICKS,"samples":samples.size(),"objects":totals[0],"primitives":totals[1],"draw_calls":totals[2],"counts_per_frame":samples,"trace_sha256":JSON.stringify(hashes).sha256_text(),"native_work":a._engine6.host.work_statistics()}
	canvas_rows.append(row)
	print("CANVAS_WORK ",JSON.stringify({"label":row.label,"samples":row.samples,"objects":row.objects,"primitives":row.primitives,"draw_calls":row.draw_calls}))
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
	Engine.max_fps=120
	await drawn()
	for spec in case_specs:
		await canvas_visit(spec)
		if failed:break
	CombatEffects._profile_clock_usec=-1
	a.free()
	await drawn()
	var file:=FileAccess.open("user://engine6_canvas_work.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify({"rows":canvas_rows,"checks":checks,"failed":failed,"complete":not failed and canvas_rows.size()==8,"window":"2560x1440","cap":120,"route_policy":"fixed_operations_after_setup","fractions":SAMPLE_FRACTIONS},"  "))
		file.close()
	else:failed=true
	print("CANVAS_WORK_TEST checks=",checks," failed=",failed," rows=",canvas_rows.size())
	quit(int(failed or canvas_rows.size()!=8))
