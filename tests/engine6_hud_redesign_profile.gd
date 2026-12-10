extends SceneTree
# Four alternating samples within one rendered Godot process.
# The real F10 hall roster is made durable to keep the workload comparable.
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
	for legacy in [true,false,false,true]:
		seed(20261210)
		a._development_maps._campaign_ai.select(5)
		a._development_maps._campaign_record.button_pressed=false
		a._start_development_map(DevelopmentMapMenu.Location.LORD_HALL)
		a._perf_force_full_hud=false
		a._perf_legacy_hud=legacy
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
			printerr("hall import failed")
			failed=true
			break
		var initial: int=a.battle.counts.x+a.battle.counts.y
		for i in 60:
			a._physics_process(DT)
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
			a._combat_profile.frame(a.battle.counts.x+a.battle.counts.y,a._engine6.bullet_count,a.battle.counts.x,a.battle.counts.y,a.battle.clock)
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
		var row: Dictionary={"legacy_hud":legacy,"units":initial,"min_units":a._combat_profile.min_units,"peak_bullets":a._combat_profile.peak_bullets,"metadata":m,"metrics":metrics,"engine6":stats}
		results.append(row)
		print("HUD_REDESIGN "+JSON.stringify(row))
		a._combat_profile.enabled=false
		if not legacy and DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
			var shot:=root.get_texture().get_image()
			shot.resize(960,540,Image.INTERPOLATE_LANCZOS)
			shot.save_jpg("user://engine6_hud_redesign_preview.jpg",0.9)
			# Preview actual HUD states, not gameplay balance. Native fixture HP
			# is restored by the next independent phase.
			a.player_hp=1500.0
			a._update_resource_hud(0.016)
			await process_frame
			await RenderingServer.frame_post_draw
			var danger:=root.get_texture().get_image()
			danger.resize(960,540,Image.INTERPOLATE_LANCZOS)
			danger.save_jpg("user://engine6_hud_redesign_danger.jpg",0.9)
		a._stop_engine6()
		await process_frame
	a.free()
	var f:=FileAccess.open("user://engine6_hud_redesign_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify(results,"  "))
		f.close()
	else:
		failed=true
	print("HUD_REDESIGN_DONE samples=",results.size()," failed=",failed)
	quit(int(failed or results.size()!=4))
