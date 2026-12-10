extends SceneTree
# Four alternating samples within one rendered Godot process.
# F10 duel, durable roster and player, real boss spells. Two samples per phase.
# No player fire; this isolates the idle/mixed-army scene.
var a
var results: Array=[]
var failed:=false
const DT:=1.0/60.0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	if DisplayServer.get_name()!="headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
		DisplayServer.window_set_size(Vector2i(1920,1080))
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0 if DisplayServer.get_name()!="headless" else 120
	for variant in [[1,true,true],[1,false,true],[1,false,false],[2,false,false],[2,false,true],[2,true,true]]:
		var phase: int=variant[0]
		var full_rate: bool=variant[1]
		var full_warning: bool=variant[2]
		seed(20261210)
		a._development_maps._campaign_ai.select(5)
		a._development_maps._campaign_record.button_pressed=false
		a._start_development_map(DevelopmentMapMenu.Location.LORD_DUEL)
		a._perf_force_full_hud=full_rate
		a._perf_force_warning_sync=full_warning
		a._perf_legacy_hud=false
		a.set_process(false)
		a.set_physics_process(false)
		a.unlocks.saves_enabled=false
		a.player_hp=10000.0
		a.player_target.max_hp=10000.0
		for squad in a.battle.squads:
			for unit in squad.soldiers:
				unit.hp=10000.0
				unit.max_hp=10000.0
		a._begin_entry_combat()
		for i in 720:
			if is_instance_valid(a._engine6) or a._engine6_failed:
				break
			a._physics_process(DT)
		if not is_instance_valid(a._engine6):
			printerr("duel import failed")
			failed=true
			break
		var initial: int=a.battle.counts.x+a.battle.counts.y
		if phase==2:
			a.field_boss.personal_shield.interrupt(a.barriers.clock,a.field_boss.attack_center())
			a.bullets.spawn(a.field_boss.attack_center()+Vector2(0,8),Vector2.UP*500,0,1000,1.0,0,true)
			for i in 165:
				a._physics_process(DT)
		else:
			for i in 60:
				a._physics_process(DT)
		if a.field_boss.phase!=phase:
			printerr("wrong starting phase ",a.field_boss.phase)
			failed=true
			break
		var start_hp: float=a.field_boss.hp
		var start_info: int=a._hud_info_draws
		var start_motion: int=a._hud_motion_draws
		var start_warning: int=a._warning_syncs
		a._combat_profile.begin(5.0)
		a._combat_profile.campaign_detail=true
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
		var last:=Time.get_ticks_usec()
		var acc:=0.0
		while Time.get_ticks_usec()-a._combat_profile.start_usec<7000000:
			await process_frame
			var now:=Time.get_ticks_usec()
			var delta:=minf(0.1,(now-last)/1000000.0)
			last=now
			acc+=delta
			while acc>=DT:
				a._physics_process(DT)
				acc-=DT
			a._process(delta)
			a._combat_profile.render_sample(root.get_viewport_rid())
			if not is_instance_valid(a._engine6):
				failed=true
				break
			a._combat_profile.frame(a.battle.counts.x+a.battle.counts.y,a.bullets.count,a.battle.counts.x,a.battle.counts.y,a.battle.clock)
		if failed:
			break
		var stats: Dictionary=a._engine6.statistics()
		var metrics: Dictionary={}
		for label in a._combat_profile.samples:
			var values: PackedFloat64Array=a._combat_profile.samples[label]
			if values.is_empty():
				continue
			values.sort()
			var total:=0.0
			for v in values:
				total+=v
			metrics[label]={"mean_ms":total/values.size(),"total_ms":total,"samples":values.size(),"p99_ms":values[ceili(values.size()*.99)-1],"max_ms":values[-1]}
		var m: Dictionary=a._combat_profile.initial_metadata.duplicate()
		m["window"]=str(DisplayServer.window_get_size())
		m["fps_cap"]=Engine.max_fps
		var row: Dictionary={"full_rate_hud":full_rate,"full_warning_sync":full_warning,"warning_syncs":a._warning_syncs-start_warning,"phase":phase,"end_phase":a.field_boss.phase,"boss_start_hp":start_hp,"boss_end_hp":a.field_boss.hp,"info_draws":a._hud_info_draws-start_info,"motion_draws":a._hud_motion_draws-start_motion,"units":initial,"min_units":a._combat_profile.min_units,"peak_bullets":a._combat_profile.peak_bullets,"metadata":m,"metrics":metrics,"engine6":stats}
		results.append(row)
		print("BOSS_HUD "+JSON.stringify(row))
		a._combat_profile.enabled=false
		if not full_rate and not full_warning and DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var shot:=root.get_texture().get_image()
			shot.resize(960,540,Image.INTERPOLATE_LANCZOS)
			shot.save_jpg("user://engine6_boss_hud_phase%d.jpg"%phase,0.9)
		a._stop_engine6()
		await process_frame
	# Capture status window after timing, in the same graphical process.
	if not failed and DisplayServer.get_name()!="headless":
		a._open_upgrade_menu()
		for resolution in [Vector2i(1920,1080),Vector2i(1280,720)]:
			DisplayServer.window_set_size(resolution)
			await process_frame
			await process_frame
			a.upgrade_menu._fit_layout()
			for tab in UpgradeMenu.TAB_ORDER:
				a.upgrade_menu.active_tab=tab
				a.upgrade_menu._sync_preview()
				a.upgrade_menu.self_modulate.a=1.0
				a.upgrade_menu.queue_redraw()
				await process_frame
				await RenderingServer.frame_post_draw
				var shot:=root.get_texture().get_image()
				shot.resize(960,540,Image.INTERPOLATE_LANCZOS)
				shot.save_jpg("user://engine6_tab_%d_%d.jpg"%[resolution.x,tab],0.88)
		a._close_upgrade_menu()
	a.free()
	var f:=FileAccess.open("user://engine6_boss_hud_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify(results,"  "))
		f.close()
	else:
		failed=true
	print("BOSS_HUD_DONE samples=",results.size()," failed=",failed)
	quit(int(failed or results.size()!=6))
