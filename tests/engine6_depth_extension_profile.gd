extends "res://tests/engine6_duel_buffer_profile.gd"
var depth_pairs: Array=[]
var depth_pixels: Array=[]
var bucket_probe:=false

func configure_forest_mode(enabled: bool) -> void:
	a._perf_retain_forest_player=true if bucket_probe else enabled
	a._perf_bucket_forest_party=bucket_probe and enabled

func verify_coverage() -> void:
	var excluded: Array=[LOC.CAMPAIGN,LOC.WAR_TEST,LOC.WAR_TEST_BASELINE]
	for location in LOC.values():
		if location in excluded:continue
		var phases: Array=[]
		for spec in case_specs:
			if spec[1]==location:phases.append(spec[3])
		check(phases==([1,2] if location==LOC.LORD_DUEL else [0]),"campaign scenario coverage "+str(location))

func settle_frame() -> void:
	a._process(0.0)
	await drawn()

func verify_forest_depth() -> void:
	if not check(setup_normal(LOC.FOREST_PATH,0),"forest depth setup"):return
	if not check(a._forest_can_split_player(),"authored forest eligible"):return
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._perf_render_fraction_override=.5
	CombatEffects.pause_clock()
	var original: Vector2=a.bodies[0]
	for point in [Vector2(505,219),Vector2(755,323),Vector2(156,385),Vector2(1045,455),original]:
		a.old_player=point
		a.bodies[0]=point
		var images: Array=[]
		for enabled in [false,true]:
			configure_forest_mode(enabled)
			var depths: Array[float]=[ForestPath.ROOT_DEPTHS[1],ForestPath.TREE_DEPTH,ForestPath.CART_DEPTH,ForestPath.GRAVE_DEPTH,ForestPath.ROOT_DEPTHS[2],ForestPath.ROOT_DEPTHS[0]]
			var props: Array[Sprite2D]=[a._forest_roots[1],a._chopping_tree,a._trade_cart,a._wake_grave,a._forest_roots[2],a._forest_roots[0]]
			var indices: Array[int]=[4,1,0,2,5,3]
			var actors: PackedVector2Array=a._scenery_actor_points(point,.5)
			for i in props.size():
				var target: float=a._forest_prop_target_alpha(props[i],actors,depths[i])
				var distance: float=FormationCover.footprint_distance(point,a.battle.cover.solid_footprints[indices[i]])
				a._forest_prop_alpha[props[i]]=minf(target,lerpf(.4,1.0,smoothstep(19.0,58.0,distance)))
			for i in 8:await settle_frame()
			check(a._forest_player_split_active==(bucket_probe or enabled),"forest depth path ownership")
			if enabled:
				check(a._native_world_player.visible,"forest player packet visible")
				var split: int=a._forest_split_index
				var back: float=depths[split-1] if split>0 else -INF
				var front: float=depths[split] if split<depths.size() else INF
				check(ForestPath.in_depth_slice(point,back,front),"exact foot slice")
				var before: int=a._native_world_player.draws
				for i in 4:await settle_frame()
				check(a._native_world_player.draws==before,"unchanged player retained")
			images.append(root.get_texture().get_image())
		var x: PackedByteArray=images[0].get_data()
		var y: PackedByteArray=images[1].get_data()
		var changed:=0
		var max_channel:=0
		var sum_error:=0
		for i in x.size():
			var diff:=absi(int(x[i])-int(y[i]))
			if diff>0:changed+=1
			max_channel=maxi(max_channel,diff)
			sum_error+=diff
		var row: Dictionary={"point":str(point),"changed_channels":changed,"max_channel":max_channel,"mean_channel_error":float(sum_error)/x.size()}
		depth_pixels.append(row)
		print("FOREST_DEPTH_PIXELS ",JSON.stringify(row))
		check(max_channel<=1,"forest depth pixel parity")
	a._perf_bucket_forest_party=false
	a._perf_retain_forest_player=true
	a.bodies[0]=original
	a.old_player=original
	a._perf_render_fraction_override=-1.0
	CombatEffects.resume_clock()
	a._hud_metrics_at=0
	a._stop_engine6()
	await drawn()

func summarize_frames(values: PackedFloat64Array) -> Dictionary:
	values.sort()
	var total:=0.0
	for v in values:total+=v
	return {"samples":values.size(),"mean_ms":total/values.size(),"p99_ms":values[ceili(values.size()*.99)-1],"fps":1000.0*values.size()/total}

func compare_forest_depth() -> void:
	if not check(setup_normal(LOC.FOREST_PATH,0),"forest paired setup"):return
	if not check(a._forest_can_split_player(),"paired forest eligible"):return
	var frames: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var same:=true
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	for tick in 180:
		a._physics_process(DT)
		var checksum: String=a._engine6.statistics().checksum
		var clock: float=a.barriers.clock
		CombatEffects.pause_clock()
		for k in 2:
			var mode: int=(tick+k)%2
			configure_forest_mode(mode==1)
			for f in 6:
				a._perf_render_fraction_override=float(maxi(0,f-2))/4.0
				var start:=Time.get_ticks_usec()
				a._process(0.0)
				await drawn()
				var ms: float=(Time.get_ticks_usec()-start)/1000.0
				if tick>=20 and f>=2:
					frames[mode].append(ms)
					check(a._forest_player_split_active==(bucket_probe or mode==1),"paired forest owner")
		same=same and checksum==a._engine6.statistics().checksum and clock==a.barriers.clock
		CombatEffects.resume_clock()
	check(same,"forest identical paired simulation")
	for mode in 2:
		var row: Dictionary={"retained":a._perf_retain_forest_player if bucket_probe else mode==1,"bucket_probe":bucket_probe,"bucketed":bucket_probe and mode==1,"frame":summarize_frames(frames[mode]),"same_state":same}
		depth_pairs.append(row)
		print("FOREST_DEPTH_MATCHED ",JSON.stringify(row))
	a._perf_retain_forest_player=true
	a._perf_bucket_forest_party=false
	a._perf_render_fraction_override=-1.0
	a._hud_metrics_at=0
	a._stop_engine6()
	await drawn()

func verify_vignette() -> void:
	if not check(setup_normal(LOC.LORD_DUEL,2),"vignette setup"):return
	var p=a._lord_presentation
	ticks(45)
	await settle_frame()
	var previous: int=p.vignette_updates
	var key: Array=p._vignette_key.duplicate()
	for i in 5:await settle_frame()
	check(p.vignette_updates==previous,"steady vignette retained")
	check(key==p._vignette_key and key==[1.0,0.0],"steady vignette values")
	p.reuse_uniforms=false
	await settle_frame()
	check(p.vignette_updates>previous,"vignette diagnostic force sync")
	p.reuse_uniforms=true
	a._stop_engine6()
	await drawn()

func run() -> void:
	bucket_probe="--forest-party-buckets" in OS.get_cmdline_user_args()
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
	verify_coverage()
	await verify_forest_depth()
	if not failed:await compare_forest_depth()
	if not bucket_probe:await verify_vignette()
	if not failed and not bucket_probe:
		for spec in case_specs:
			await run_sample(spec)
			a._stop_engine6()
			await drawn()
			if failed:break
	a._reset_forest()
	await drawn()
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_forest_party_buckets.json" if bucket_probe else "user://engine6_depth_extension.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"renderer":"GL Compatibility RTX 3060 Ti" if RenderingServer.get_current_rendering_method()=="gl_compatibility" and RenderingServer.get_video_adapter_name().contains("RTX 3060 Ti") else RenderingServer.get_current_rendering_method()+" "+RenderingServer.get_video_adapter_name(),"cap":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode(),"rendered_failed":failed,"complete":(not failed and depth_pairs.size()==2 and depth_pixels.size()==5) if bucket_probe else tail_rows.size()==case_specs.size(),"bucket_probe":bucket_probe,"rows":tail_rows,"pairs":depth_pairs,"pixels":depth_pixels,"checks":checks},"  "))
		f.close()
	else:failed=true
	print("DEPTH_EXTENSION_TEST rows=",tail_rows.size()," checks=",checks," failed=",failed)
	quit(int(failed or (depth_pairs.size()!=2 or depth_pixels.size()!=5 if bucket_probe else tail_rows.size()!=case_specs.size())))
