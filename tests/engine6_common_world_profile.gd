extends "res://tests/engine6_tail_profile.gd"
var packet_rows: Array=[]
func configure(enabled: bool) -> void:
	a._perf_retain_native_world=enabled
	a._village_depth.reuse_shield_packet=enabled

func verify_stage(loc: int,label: String) -> void:
	if not check(setup_normal(loc,0),"setup "+label):return
	CombatEffects.pause_clock()
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._perf_render_fraction_override=.5
	var gate: bool=a.village is LordGate
	var shield: PlayerShield=a.player_shield
	shield.press(20)
	shield._raised_at=CombatEffects.now()-.2
	# A controlled fixed player pose, with depth crossing in scenery owners.
	if gate and not a.village.scenery.is_empty():
		var item: Array=a.village.scenery[0]
		a.bodies[0]=item[0]-Vector2(0,ForestPath.FOOT_OFFSET)
		a.old_player=a.bodies[0]
	else:
		a.old_player=a.bodies[0]-Vector2(22,14)
	# Both modes must start at the same converged opacity, not at successive
	# points on a real-time fade (draw methods advance it).
	if gate:
		var player: Vector2=a.old_player.lerp(a.bodies[0],.5)
		var points:=PackedVector2Array([player])
		for item in a.village.scenery:
			a.village.prop_alpha[item[0]]=minf(a.village.desired_prop_alpha(item,points),a.village.prop_contact_alpha(item,player))
		if a.village.closed_gate!=null:
			var near:=Geometry2D.get_closest_point_to_segment(player,a.village.closed_gate.points[0],a.village.closed_gate.points[1])
			a.village._door_reveal=LordGate.BackgroundReveal.contact_strength(player.distance_to(near))
	a.player_pose.cast(Vector2.RIGHT,a.barriers.clock)
	for mode in [false,true]:
		configure(mode)
		for i in 10:
			a._process(0.0)
			await drawn()
		check(a._native_world_prefix.visible==(mode and gate),"world owner "+label)
		if gate and mode:
			var expected:=0
			for item in a.village.scenery:
				if float(item[0].y)<=a._native_world_point.y+ForestPath.FOOT_OFFSET:expected+=1
			check(a._native_world_prop_split==expected,"exact depth split "+label)
		if not gate:
			check(a._village_depth._shield_retained==mode,"village shield policy "+label)
		await capture("common_"+label+"_base_"+str(mode))
	shield.record_impact(Vector2.RIGHT,CombatEffects.now()-.04)
	shield.record_purge(a.bodies[0]+Vector2(45,10),Vector2.LEFT,CombatEffects.now()-.05)
	for mode in [false,true]:
		configure(mode)
		for i in 10:
			a._process(0.0)
			await drawn()
		await capture("common_"+label+"_impact_"+str(mode))
	configure(true)
	a._pause_combat()
	check(not a._native_world_prefix.visible,"paused prefix hidden "+label)
	a._resume_combat()
	a._process(0.0)
	check(a._native_world_prefix.visible==gate,"resumed correct owner "+label)
	CombatEffects.resume_clock()
	a._hud_metrics_at=0
	a._perf_render_fraction_override=-1.0
	a._stop_engine6()
	await drawn()

func run_sample(spec: Array) -> void:
	configure(spec[4])
	var before: Array=[a._native_world_player.draws,a._native_world_shield.base_draws,a._native_world_floor_draws]
	await super.run_sample(spec)
	var after: Array=[a._native_world_player.draws,a._native_world_shield.base_draws,a._native_world_floor_draws]
	var counts: Array=[]
	for i in before.size():counts.append(after[i]-before[i])
	packet_rows.append({"label":spec[0],"counts":counts})
	print("COMMON_PACKET ",spec[0]," ",counts)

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
	for pair in [[LOC.LORD_GATE,"gate"],[LOC.LORD_COURTYARD,"courtyard"],[LOC.LORD_HALL,"hall"],[LOC.VILLAGE_A,"village"],[LOC.VILLAGE_ENTRANCE,"entrance"]]:
		await verify_stage(pair[0],pair[1])
		if failed:break
	var specs: Array=[]
	for pair in [[LOC.LORD_GATE,"gate"],[LOC.LORD_COURTYARD,"courtyard"],[LOC.LORD_HALL,"hall"],[LOC.VILLAGE_A,"village"],[LOC.VILLAGE_ENTRANCE,"entrance"]]:
		specs.append([pair[1]+"_control",pair[0],4.0,0,false])
		specs.append([pair[1]+"_cached",pair[0],4.0,0,true])
	specs.append_array([["forest",LOC.FOREST_PATH,4.0,0,true],["boss1_final",LOC.LORD_DUEL,8.0,1,true],["boss2_final",LOC.LORD_DUEL,8.0,2,true]])
	for spec in specs:
		if failed:break
		await run_sample(spec)
		a._stop_engine6()
		await drawn()
	configure(true)
	a._reset_forest()
	a._process(0.0)
	check(a._native_world_owner==null and not a._native_world_prefix.visible,"reset releases prefix")
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_common_world_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":tail_rows,"counts":packet_rows,"checks":checks,"failed":failed,"captures":captures},"  "))
		f.close()
	else:failed=true
	print("COMMON_WORLD_PROFILE checks=",checks," failed=",failed," rows=",tail_rows.size())
	quit(int(failed or tail_rows.size()!=specs.size()))

