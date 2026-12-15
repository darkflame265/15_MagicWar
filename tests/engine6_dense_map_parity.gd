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
		if t==90:a.camera.zoom*=1.13
		for j in 5:await paint()
		var checksum:String=h.statistics().checksum
		var view:Rect2=a._view_bounds()
		var images:Array[PackedByteArray]=[]
		# Original semantic commands and candidate circle runs share the
		# same retained overlay. A/A/A verifies stable raster inputs.
		for enabled in [false,false,true,false]:
			h.set_attack_runs(true)
			h.set_mage_circle_batch(true)
			h.set_underlay_arc_batch(enabled)
			h.set_cast_sigil_batch(enabled)
			h.present(.37 if t==90 else .5,true,view)
			for j in 3:await drawn()
			images.append(root.get_texture().get_image().get_data())
		var control:bool=images[0]==images[1] and images[1]==images[3]
		var exact:bool=images[1]==images[2]
		print("DENSE_MAP_PARITY_FROZEN ",label," tick=",t," control=",control," exact=",exact)
		check(control,"repeat reference exact "+label)
		check(exact,"frozen native exact "+label)
		check(h.statistics().checksum==checksum,"frozen checksum "+label)
		pixels.append({"label":label,"advance":t,"control":control,"exact":exact})
	# Same immutable snapshot and fractions in alternate mode order. No
	# script frame update or HUD redraw inside the timed native calls.
	var totals:Array=[{},{}]
	var frames:Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var drawcalls:Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	h.set_work_profiling(true)
	h.set_present_sections(true)
	for tick in 60:
		ticks(1)
		var checksum:String=h.statistics().checksum
		var view:Rect2=a._view_bounds()
		for k in 2:
			var mode:int=(tick+k)%2
			h.set_attack_runs(true)
			h.set_mage_circle_batch(true)
			h.set_underlay_arc_batch(mode==1)
			h.set_cast_sigil_batch(mode==1)
			var before:Dictionary=h.work_statistics()
			for f in 4:h.present(float(f)*.25,true,view)
			var after:Dictionary=h.work_statistics()
			for key in ["present_cycles","present_cycle_samples","present_setup_cycles","present_units_cycles","present_underlay_rings_warnings_cycles","present_attacks_cycles","attack_traces_cycles","attack_bullets_cycles","attack_texture_visits","attack_mage_visits","attack_line_visits","attack_trace_visits","attack_resets_saved","attack_line_batches","attack_circle_batches","render_draw_commands","render_transforms"]:
				totals[mode][key]=int(totals[mode].get(key,0))+int(after[key])-int(before[key])
		check(h.statistics().checksum==checksum,"same native snapshot "+label)
	h.set_present_sections(false)
	h.set_work_profiling(false)
	for tick in 90:
		ticks(1)
		var view:Rect2=a._view_bounds()
		for k in 2:
			var mode:int=(tick+k)%2
			h.set_attack_runs(true)
			h.set_mage_circle_batch(true)
			h.set_underlay_arc_batch(mode==1)
			h.set_cast_sigil_batch(mode==1)
			for f in 4:
				var stamp:=Time.get_ticks_usec()
				h.present(float(f)*.25,true,view)
				await drawn()
				frames[mode].append((Time.get_ticks_usec()-stamp)/1000.0)
				drawcalls[mode].append(RenderingServer.viewport_get_render_info(root.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	var row:Dictionary={"label":label,"sections":totals,"reference":dist(frames[0]),"candidate":dist(frames[1]),"reference_calls":dist(drawcalls[0]),"candidate_calls":dist(drawcalls[1])}
	print("DENSE_MAP_PARITY_MAP ",JSON.stringify(row))
	pairs.append(row)
	h.set_attack_runs(true)
	h.set_mage_circle_batch(true)
	h.set_underlay_arc_batch(true)
	h.set_cast_sigil_batch(true)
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
	var f:=FileAccess.open("user://engine6_dense_map_parity.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":pairs,"pixels":pixels,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("DENSE_MAP_PARITY_FROZEN_DONE checks=",checks," failed=",failed)
	quit(int(failed or pairs.size()!=8))
