extends "res://tests/engine6_dynamic_retention_profile.gd"
# Fixed ticks and alternating mode order; each mode uses the same snapshot.
func configure_strokes(enabled:bool) -> void:
	a._exit_zone.use_stroke_batch=enabled
	a._engine6.host.set_info_stroke_batch(enabled)
	if a.field_boss != null and "use_sigil_stroke_batch" in a.field_boss:
		a.field_boss.use_sigil_stroke_batch=enabled
	a._native_world_background_key.clear()
	a._native_world_background.queue_redraw()
	a._world_ground_packet.queue_redraw()
	a._village_depth._background_command_key.clear()
	a.queue_redraw()
	# Invalidate retained boss commands only for a mode transition.
	a._lord_layer_owner=0
func pair(spec:Array) -> void:
	var label:String=spec[0]
	CombatEffects._profile_clock_usec=100000000
	if not check(setup_normal(spec[1],spec[2]),"setup "+label):return
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._combat_profile.enabled=false
	a._perf_render_fraction_override=.5
	if label=="forest":
		var point: Vector2=a.old_player.lerp(a.bodies[0],.5)
		var props: Array[Sprite2D]=[a._forest_roots[1],a._chopping_tree,a._trade_cart,a._wake_grave,a._forest_roots[2],a._forest_roots[0]]
		var depths: Array[float]=[ForestPath.ROOT_DEPTHS[1],ForestPath.TREE_DEPTH,ForestPath.CART_DEPTH,ForestPath.GRAVE_DEPTH,ForestPath.ROOT_DEPTHS[2],ForestPath.ROOT_DEPTHS[0]]
		var indices: Array[int]=[4,1,0,2,5,3]
		var actors: PackedVector2Array=a._scenery_actor_points(point,.5)
		for i in props.size():
			var target: float=a._forest_prop_target_alpha(props[i],actors,depths[i])
			var distance: float=FormationCover.footprint_distance(point,a.battle.cover.solid_footprints[indices[i]])
			a._forest_prop_alpha[props[i]]=minf(target,lerpf(.4,1.0,smoothstep(19.0,58.0,distance)))
	var h:IndependentBattleHost=a._engine6.host
	for j in (90 if spec[2]==1 else 30):ticks(1)
	var images:Array[PackedByteArray]=[]
	for enabled in [false,true]:
		configure_strokes(enabled)
		for j in 5:await paint()
		images.append(root.get_texture().get_image().get_data())
	var exact:bool=images[0]==images[1]
	var changed:=0
	var max_channel:=0
	if not exact:
		for j in images[0].size():
			var d:=absi(int(images[0][j])-int(images[1][j]))
			if d>0:changed+=1
			max_channel=maxi(max_channel,d)
	print("STROKE_WORLD_PIXELS ",label," exact=",exact," changed=",changed," max=",max_channel)
	pixels.append({"label":label,"exact":exact,"changed":changed,"max":max_channel})
	check(exact,"exact whole frame "+label)
	var frames:Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var calls:Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var cpu:Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var gpu:Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var peak:=0
	for tick in 72:
		ticks(1)
		peak=maxi(peak,a.bullets.count if spec[2]>0 else a._engine6.bullet_count)
		var checksum:String=h.statistics().checksum
		for k in 2:
			var mode:int=(tick+k)%2
			configure_strokes(mode==1)
			for f in 5:
				a._perf_render_fraction_override=float(maxi(0,f-1))*.25
				var stamp:=Time.get_ticks_usec()
				await paint()
				if f>=2:
					frames[mode].append(float(Time.get_ticks_usec()-stamp)/1000.0)
					calls[mode].append(RenderingServer.viewport_get_render_info(root.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
					cpu[mode].append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
					gpu[mode].append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		check(h.statistics().checksum==checksum,"same snapshot "+label)
	var row:Dictionary={"label":label,"reference":dist(frames[0]),"candidate":dist(frames[1]),"reference_calls":dist(calls[0]),"candidate_calls":dist(calls[1]),"reference_cpu":dist(cpu[0]),"candidate_cpu":dist(cpu[1]),"reference_gpu":dist(gpu[0]),"candidate_gpu":dist(gpu[1]),"peak_bullets":peak,"pixels_exact":exact}
	pairs.append(row)
	print("STROKE_WORLD ",JSON.stringify(row))
	check(row.candidate_calls.mean_ms<=row.reference_calls.mean_ms,"no extra draw calls "+label)
	configure_strokes(true)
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
	var f:=FileAccess.open("user://engine6_stroke_batch_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":pairs,"pixels":pixels,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("STROKE_WORLD_DONE checks=",checks," failed=",failed)
	quit(int(failed or pairs.size()!=8))
