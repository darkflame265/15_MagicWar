extends "res://tests/engine6_dynamic_retention_profile.gd"
# Fixed ticks and alternating mode order; each mode uses the same snapshot.
func configure_strokes(enabled:bool) -> void:
	a._battle_skill_bar.reuse_key_geometry=enabled
	a.skill_hud.queue_redraw()
	a._engine6.host.set_present_storage_optimizations(enabled)
	a._engine6.host.set_flame_multiline(enabled)
# Keep the original failed whole-scene comparison as evidence. This
# second test freezes every script layer: only native presentation changes,
# and a reference/reference control detects unrelated time-based visuals.
func pair(spec:Array) -> void:
	var label:String=spec[0]
	CombatEffects._profile_clock_usec=100000000
	if not check(setup_normal(spec[1],spec[2]),"setup "+label):return
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._combat_profile.enabled=false
	var h:IndependentBattleHost=a._engine6.host
	a._perf_render_fraction_override=.5
	for t in [30,120,90]:
		ticks(t)
		for j in 5:await paint()
		var checksum:String=h.statistics().checksum
		var view:Rect2=a._view_bounds()
		var images:Array[PackedByteArray]=[]
		# Force the existing info slot to reconstruct the AA geometry
		# in BOTH modes before capturing; no stale cached command.
		for enabled in [false,false,true,false]:
			h.set_present_storage_optimizations(enabled)
			h.set_flame_multiline(enabled)
			h.set_info_stroke_batch(false)
			h.present(.5,true,view)
			h.set_info_stroke_batch(true)
			h.present(.5,true,view)
			for j in 3:await drawn()
			images.append(root.get_texture().get_image().get_data())
		var control:bool=images[0]==images[1] and images[1]==images[3]
		var exact:bool=images[1]==images[2]
		print("NATIVE_FROZEN ",label," tick=",t," control=",control," exact=",exact)
		check(control,"repeat reference exact "+label)
		check(exact,"frozen native exact "+label)
		check(h.statistics().checksum==checksum,"frozen checksum "+label)
		pixels.append({"label":label,"advance":t,"control":control,"exact":exact})
	pairs.append({"label":label})
	h.set_present_storage_optimizations(true)
	h.set_flame_multiline(true)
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
	for spec in specs:await pair(spec)
	CombatEffects._profile_clock_usec=-1
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_native_frozen_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":pairs,"pixels":pixels,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("NATIVE_FROZEN_DONE checks=",checks," failed=",failed)
	quit(int(failed or pairs.size()!=8))
