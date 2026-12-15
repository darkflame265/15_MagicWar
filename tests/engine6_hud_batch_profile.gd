extends "res://tests/engine6_draw_attribution.gd"
# Matched HUD batching at fixed simulation ticks. Also compare the older
# whole-layer unit-info path (diagnostic only) on the same frozen geometry.
func configure_hud(enabled: bool) -> void:
	a._battle_skill_bar.group_disjoint_slots=enabled
	a._hud_icon_base.queue_redraw()
	a.skill_hud.queue_redraw()

func pair(spec: Array) -> void:
	var label: String=spec[0]
	CombatEffects._profile_clock_usec=100000000
	if not check(setup_normal(spec[1],spec[2]),"setup "+label):return
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._combat_profile.enabled=false
	a._perf_render_fraction_override=.5
	var h: IndependentBattleHost=a._engine6.host
	for i in (90 if spec[2]==1 else 150):ticks(1)
	for j in 5:await paint()
	var checksum: String=h.statistics().checksum
	var reference: PackedByteArray
	var info_rows: Array=[]
	for local in [true,false,true]:
		h.set_local_info_retention(local)
		var fraction:=.5
		a._engine6.present(fraction,a._view_bounds(),false,a.old_player.lerp(a.bodies[0],fraction),a.player_shield.radius if a.player_shield.is_protecting() else 0.0,2 if a.field_boss!=null and a.field_boss.aiming else 4)
		var measured:=await collect()
		var pixels_now:=root.get_texture().get_image().get_data()
		if info_rows.is_empty():reference=pixels_now
		measured["exact"]=reference==pixels_now
		info_rows.append(measured)
	check(h.statistics().checksum==checksum,"frozen info checksum "+label)
	print("INFO_COMPARE ",label," ",JSON.stringify(info_rows))
	var frames: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var calls: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var cpu: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	for tick in 120:
		ticks(1)
		checksum=h.statistics().checksum
		for k in 2:
			var mode_index: int=(tick+k)%2
			configure_hud(mode_index==1)
			for f in 5:
				a._perf_render_fraction_override=float(maxi(0,f-1))*.25
				var stamp:=Time.get_ticks_usec()
				await paint()
				if f>=2:
					frames[mode_index].append(float(Time.get_ticks_usec()-stamp)/1000.0)
					calls[mode_index].append(RenderingServer.viewport_get_render_info(root.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
					cpu[mode_index].append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
		check(h.statistics().checksum==checksum,"same simulation "+label)
	var row: Dictionary={"label":label,"reference":dist(frames[0]),"candidate":dist(frames[1]),"reference_calls":dist(calls[0]),"candidate_calls":dist(calls[1]),"reference_cpu":dist(cpu[0]),"candidate_cpu":dist(cpu[1]),"info":info_rows}
	pairs.append(row)
	print("HUD_BATCH_MATCHED ",JSON.stringify(row))
	check(row.candidate_calls.mean_ms<row.reference_calls.mean_ms,"integrated actual calls "+label)
	configure_hud(true)
	a._perf_render_fraction_override=-1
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
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	await drawn()
	await drawn()
	for spec in specs.slice(5):await pair(spec)
	CombatEffects._profile_clock_usec=-1
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_hud_batch_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":pairs,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("HUD_BATCH_MATCHED_DONE checks=",checks," failed=",failed)
	quit(int(failed or pairs.size()!=3))
