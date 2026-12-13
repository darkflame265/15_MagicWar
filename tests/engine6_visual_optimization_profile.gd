extends "res://tests/engine6_depth_extension_profile.gd"
# Exact same physics snapshot and interpolation schedule per candidate.
# mode0 reference, mode1 common exact arc cache, mode2 arc + boss tick plan.
var optimization_rows: Array=[]
var pixel_checks: Array=[]
const TICKS=120
const WARM=20
const FRAMES=7

func mode(host: IndependentBattleHost, index: int) -> void:
	host.set_exact_arc_cache(index>=1)
	a._perf_reuse_lord_layer_plan=index==2

func boss_pixels(host: IndependentBattleHost,label: String) -> void:
	CombatEffects.pause_clock()
	a._perf_render_fraction_override=.5
	var images: Array[PackedByteArray]=[]
	for index in [1,2]:
		mode(host,index)
		for j in 4:await settle_frame()
		images.append(root.get_texture().get_image().get_data())
	var same: bool=images[0]==images[1]
	var changed:=0
	var maximum:=0
	if not same:
		for i in images[0].size():
			var diff:=absi(int(images[0][i])-int(images[1][i]))
			changed+=int(diff>0)
			maximum=maxi(maximum,diff)
	var row: Dictionary={"label":label,"exact":same,"changed_channels":changed,"max_channel":maximum}
	pixel_checks.append(row)
	print("VISUAL_OPT_PIXELS ",JSON.stringify(row))
	check(same,"boss tick plan exact pixels "+label)
	mode(host,0)
	CombatEffects.resume_clock()

func paired(location: int,phase: int,label: String) -> void:
	if not check(setup_normal(location,phase),"setup "+label):return
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	var host: IndependentBattleHost=a._engine6.host
	var count:=3 if phase>0 else 2
	var frames: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array(),PackedFloat64Array()]
	var presents: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array(),PackedFloat64Array()]
	var lord: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array(),PackedFloat64Array()]
	var calls: Array[int]=[0,0,0]
	var hits: Array[int]=[0,0,0]
	var reuses: Array[int]=[0,0,0]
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
				var before: Dictionary=host.statistics()
				var old_reuses: int=a._lord_plan_reuses
				var start:=Time.get_ticks_usec()
				a._process(0.0)
				await drawn()
				var elapsed:=float(Time.get_ticks_usec()-start)/1000.0
				var after: Dictionary=host.statistics()
				if tick>=WARM and f>=2:
					frames[index].append(elapsed)
					presents[index].append(a._combat_profile.samples["engine6_present"][-1])
					lord[index].append(a._combat_profile.samples["lord_visual_sync"][-1])
					calls[index]+=after.fx_arc_calls-before.fx_arc_calls
					hits[index]+=after.fx_arc_hits-before.fx_arc_hits
					reuses[index]+=a._lord_plan_reuses-old_reuses
		check(state==[host.statistics().checksum,a.barriers.clock,a.player_hp,a.bullets.count if phase>0 else a._engine6.bullet_count,a.field_boss.hp if phase>0 else 0],"identical active workload "+label)
		CombatEffects.resume_clock()
		if tick==60 and phase>0:await boss_pixels(host,label)
	a._combat_profile.enabled=false
	var modes: Array=[]
	for index in count:
		check(frames[index].size()==(TICKS-WARM)*(FRAMES-2),"matched sample count "+label)
		modes.append({"mode":index,"frame":summarize_frames(frames[index]),"present":summarize_frames(presents[index]),"lord_sync":summarize_frames(lord[index]),"arc_calls":calls[index],"arc_hits":hits[index],"plan_reuses":reuses[index]})
	check(calls[0]==calls[1] and (count==2 or calls[0]==calls[2]),"identical arc workload "+label)
	if phase>0:check(reuses[2]>0,"boss plan exercised "+label)
	var row: Dictionary={"label":label,"modes":modes}
	optimization_rows.append(row)
	print("VISUAL_OPT_PAIR ",JSON.stringify(row))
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
	var specs: Array=case_specs.duplicate()
	specs.append(["hall_repeat",LOC.LORD_HALL,4.0,0])
	specs.append(["boss1_repeat",LOC.LORD_DUEL,8.0,1])
	for spec in specs:
		await paired(spec[1],spec[3],spec[0])
		if failed:break
	a.free()
	await drawn()
	var file:=FileAccess.open("user://engine6_visual_optimization_pair.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify({"rows":optimization_rows,"pixels":pixel_checks,"checks":checks,"failed":failed,"complete":optimization_rows.size()==specs.size() and not failed},"  "))
		file.close()
	else:failed=true
	print("VISUAL_OPT_TEST checks=",checks," failed=",failed," rows=",optimization_rows.size())
	quit(int(failed or optimization_rows.size()!=specs.size()))
