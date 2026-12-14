extends "res://tests/engine6_tail_profile.gd"
var pairs: Array=[]
func configure(enabled: bool) -> void:
	a._perf_retain_lord_overlay=enabled
	a._perf_retain_hit_marker=enabled
	a._lord_presentation.reuse_uniforms=enabled

func verify_pair(phase: int) -> void:
	if not check(setup_normal(LOC.LORD_DUEL,phase),"pair setup"):return
	var boss=a.field_boss
	var shield: PlayerShield=boss.personal_shield.shield
	CombatEffects.pause_clock()
	shield.press(20)
	shield._raised_at=CombatEffects.now()-0.2
	a._perf_render_fraction_override=.5
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a.show_battle_debug=false
	for mode in [false,true]:
		configure(mode)
		for i in 8:
			a._process(0.0)
			await drawn()
		await capture("boss%d_base_%s"%[phase,str(mode)])
		if mode:
			var before: Array=[a._lord_marker_draws,a._lord_shield_draws,a._hud_hit_draws,a._lord_presentation.uniform_updates]
			for i in 8:
				a._process(0.0)
				await drawn()
			check(before==[a._lord_marker_draws,a._lord_shield_draws,a._hud_hit_draws,a._lord_presentation.uniform_updates],"unchanged frame retains overlay")
	shield.record_impact(Vector2.RIGHT,CombatEffects.now()-0.04)
	shield.record_purge(boss.position+Vector2(45,10),Vector2.LEFT,CombatEffects.now()-0.05)
	for mode in [false,true]:
		configure(mode)
		for i in 5:
			a._process(0.0)
			await drawn()
		await capture("boss%d_impact_%s"%[phase,str(mode)])
	shield.deplete(boss.attack_center())
	for mode in [false,true]:
		configure(mode)
		for i in 5:
			a._process(0.0)
			await drawn()
		await capture("boss%d_break_%s"%[phase,str(mode)])
	CombatEffects.resume_clock()
	a._hud_metrics_at=0
	a._perf_render_fraction_override=-1.0
	a._stop_engine6()
	await drawn()

func run_sample(spec: Array) -> void:
	configure(spec[4])
	var before: Array=[a._lord_marker_draws,a._lord_shield_draws,a._hud_hit_draws,a._lord_presentation.uniform_updates,a._hud_motion_draws]
	await super.run_sample(spec)
	var after: Array=[a._lord_marker_draws,a._lord_shield_draws,a._hud_hit_draws,a._lord_presentation.uniform_updates,a._hud_motion_draws]
	var counts: Array=[]
	for i in before.size():counts.append(after[i]-before[i])
	pairs.append({"label":spec[0],"counts":counts})
	print("OVERLAY_COUNTS ",spec[0]," ",counts)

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
	for phase in [1,2]:
		await verify_pair(phase)
	for spec in [["boss1_control_a",LOC.LORD_DUEL,5.0,1,false],["boss1_cached_a",LOC.LORD_DUEL,5.0,1,true],["boss2_control_a",LOC.LORD_DUEL,5.0,2,false],["boss2_cached_a",LOC.LORD_DUEL,5.0,2,true],["boss2_cached_b",LOC.LORD_DUEL,5.0,2,true],["boss2_control_b",LOC.LORD_DUEL,5.0,2,false],["boss1_cached_b",LOC.LORD_DUEL,5.0,1,true],["boss1_control_b",LOC.LORD_DUEL,5.0,1,false]]:
		if failed:break
		await run_sample(spec)
		a._stop_engine6()
		await drawn()
	configure(true)
	a._reset_forest()
	a._process(0.0)
	check(not a._lord_marker.visible and a._hud_hit_marker.visible,"transition clears boss overlay and keeps player marker")
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_boss_overlay_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":tail_rows,"counts":pairs,"checks":checks,"failed":failed,"captures":captures},"  "))
		f.close()
	else:failed=true
	print("BOSS_OVERLAY_PROFILE checks=",checks," failed=",failed," rows=",tail_rows.size())
	quit(int(failed or tail_rows.size()!=8))
