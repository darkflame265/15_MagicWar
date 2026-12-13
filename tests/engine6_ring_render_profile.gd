extends "res://tests/engine6_depth_extension_profile.gd"
# Exact same physics snapshot and interpolation schedule per candidate.
# mode0 reference, mode1 common exact arc cache, mode2 arc + boss tick plan.
var optimization_rows: Array=[]
var pixel_checks: Array=[]
const TICKS=120
const WARM=20
const FRAMES=6

func safe_summary(values: PackedFloat64Array) -> Dictionary:
	values.sort()
	var total:=0.0
	for x in values:total+=x
	return {"samples":values.size(),"mean":total/values.size(),"p99":values[ceili(values.size()*.99)-1]}

func mode(host: IndependentBattleHost,index: int) -> void:
	host.set_exact_arc_cache(false)
	a._perf_reuse_lord_layer_plan=false
	host.set_lazy_ring_writes(index==1)

func paired(location: int,phase: int,label: String) -> void:
	if not check(setup_normal(location,phase),"setup "+label):return
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	var host: IndependentBattleHost=a._engine6.host
	host.set_work_profiling(true)
	var count:=2
	var frames: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array(),PackedFloat64Array()]
	var presents: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array(),PackedFloat64Array()]
	var lord: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array(),PackedFloat64Array()]
	var calls: Array[int]=[0,0,0]
	var hits: Array[int]=[0,0,0]
	var reuses: Array[int]=[0,0,0]
	var gpu: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var cpu: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var canvas_calls: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	a._combat_profile.begin(120.0)
	a._combat_profile.start_usec=Time.get_ticks_usec()-2100000
	for tick in TICKS:
		a._physics_process(DT)
		if not check(is_instance_valid(a._engine6),"native remains "+label):return
		var checksum: String=host.statistics().checksum
		var state: Array=[checksum,a.barriers.clock,a.player_hp,a.bullets.count if phase>0 else a._engine6.bullet_count,a.field_boss.hp if phase>0 else 0]
		CombatEffects.pause_clock()
		for k in count:
			var index: int=(tick+k)%count
			mode(host,index)
			for f in FRAMES:
				a._perf_render_fraction_override=float(maxi(0,f-1))/(FRAMES-1)
				var before: Dictionary=host.work_statistics()
				var ring_before: Dictionary=host.statistics()
				var old_reuses: int=a._lord_plan_reuses
				var start:=Time.get_ticks_usec()
				a._process(0.0)
				await drawn()
				var elapsed:=float(Time.get_ticks_usec()-start)/1000.0
				var after: Dictionary=host.work_statistics()
				var ring_after: Dictionary=host.statistics()
				if tick>=WARM and f>=2:
					frames[index].append(elapsed)
					presents[index].append(a._combat_profile.samples["engine6_present"][-1])
					lord[index].append(a._combat_profile.samples["lord_visual_sync"][-1])
					calls[index]+=ring_after.ring_component_tests-ring_before.ring_component_tests
					hits[index]+=ring_after.ring_write_acquires-ring_before.ring_write_acquires
					reuses[index]+=after.present_cycles-before.present_cycles
					gpu[index].append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
					cpu[index].append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
					canvas_calls[index].append(root.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		check(state==[host.statistics().checksum,a.barriers.clock,a.player_hp,a.bullets.count if phase>0 else a._engine6.bullet_count,a.field_boss.hp if phase>0 else 0],"identical active workload "+label)
		CombatEffects.resume_clock()
	a._combat_profile.enabled=false
	var modes: Array=[]
	for index in count:
		check(frames[index].size()==(TICKS-WARM)*(FRAMES-2),"matched sample count "+label)
		modes.append({"mode":index,"frame":summarize_frames(frames[index]),"present":summarize_frames(presents[index]),"lord_sync":summarize_frames(lord[index]),"component_tests":calls[index],"writable_acquires":hits[index],"cycles":reuses[index],"render_cpu":safe_summary(cpu[index]),"render_gpu":safe_summary(gpu[index]),"canvas_draw_calls":safe_summary(canvas_calls[index])})
	check(calls[1]*2==calls[0] and hits[1]<=hits[0],"ring comparisons and writable accesses reduced "+label)
	var row: Dictionary={"label":label,"modes":modes}
	optimization_rows.append(row)
	print("RING_RENDER_PAIR ",JSON.stringify(row))
	mode(host,0)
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
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var specs: Array=[["village",LOC.VILLAGE_A,4.0,0],["courtyard",LOC.LORD_COURTYARD,4.0,0],["hall",LOC.LORD_HALL,4.0,0],["boss1",LOC.LORD_DUEL,8.0,1],["boss2",LOC.LORD_DUEL,8.0,2]]
	specs.append(["hall_repeat",LOC.LORD_HALL,4.0,0])
	specs.append(["boss1_repeat",LOC.LORD_DUEL,8.0,1])
	specs.append(["boss2_repeat",LOC.LORD_DUEL,8.0,2])
	for spec in specs:
		await paired(spec[1],spec[3],spec[0])
		if failed:break
	a.free()
	await drawn()
	var file:=FileAccess.open("user://engine6_ring_render_pair.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify({"rows":optimization_rows,"pixels":pixel_checks,"checks":checks,"failed":failed,"complete":optimization_rows.size()==specs.size() and not failed},"  "))
		file.close()
	else:failed=true
	print("RING_RENDER_TEST checks=",checks," failed=",failed," rows=",optimization_rows.size())
	quit(int(failed or optimization_rows.size()!=specs.size()))
