extends "res://tests/engine6_depth_extension_profile.gd"
# Matched physics snapshots and interpolation; only exact underlay retention differs.
var underlay_rows: Array=[]
func paired(location: int,phase: int,label: String) -> void:
	if not check(setup_normal(location,phase),"setup "+label):return
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	var host: IndependentBattleHost=a._engine6.host
	var frames: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var builds: Array[int]=[0,0]
	var reused: Array[int]=[0,0]
	var nonempty_reused:=0
	var nonempty_frames:=0
	for tick in 120:
		a._physics_process(DT)
		if not check(is_instance_valid(a._engine6),"native remains "+label):return
		var checksum: String=host.statistics().checksum
		CombatEffects.pause_clock()
		for k in 2:
			var mode: int=(tick+k)%2
			host.set_unit_underlay_retention(mode==1)
			for f in 7:
				a._perf_render_fraction_override=float(maxi(0,f-1))/6.0
				var before: Dictionary=host.statistics()
				var start:=Time.get_ticks_usec()
				a._process(0.0)
				await drawn()
				var elapsed:=float(Time.get_ticks_usec()-start)/1000.0
				var after: Dictionary=host.statistics()
				if tick>=20 and f>=2:
					frames[mode].append(elapsed)
					builds[mode]+=after.fx_underlay_rebuilds-before.fx_underlay_rebuilds
					reused[mode]+=after.fx_underlay_reuses-before.fx_underlay_reuses
					if mode==1 and after.fx_underlay_packets>0:
						nonempty_frames+=1
						nonempty_reused+=after.fx_underlay_reuses-before.fx_underlay_reuses
		check(checksum==host.statistics().checksum,"identical physics "+label)
		CombatEffects.resume_clock()
	var row: Dictionary={"label":label,"reference":summarize_frames(frames[0]),"retained":summarize_frames(frames[1]),"builds":builds,"reused":reused,"nonempty_frames":nonempty_frames,"nonempty_reused":nonempty_reused}
	underlay_rows.append(row)
	print("UNIT_UNDERLAY_PAIR ",JSON.stringify(row))
	host.set_unit_underlay_retention(false)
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
	for spec in [[LOC.LORD_HALL,0,"hall_a"],[LOC.LORD_COURTYARD,0,"courtyard"],[LOC.LORD_DUEL,1,"boss1"],[LOC.VILLAGE_A,0,"village"],[LOC.LORD_HALL,0,"hall_b"]]:
		await paired(spec[0],spec[1],spec[2])
		if failed:break
	a.free()
	await drawn()
	var file:=FileAccess.open("user://engine6_unit_underlay_pair.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify({"rows":underlay_rows,"checks":checks,"failed":failed,"complete":underlay_rows.size()==5 and not failed},"  "))
		file.close()
	else:failed=true
	print("UNIT_UNDERLAY_TEST checks=",checks," failed=",failed," underlay_rows=",underlay_rows.size())
	quit(int(failed or underlay_rows.size()!=5))
