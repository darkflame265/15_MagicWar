extends "res://tests/engine6_tail_profile.gd"
# One bounded rendered process; paired identical native snapshots, no profiling
# during timing. No player-save or editor changes.
var pairs: Array=[]
var pixels: Array=[]
var specs: Array=[
	["forest",LOC.FOREST_PATH,0],["entrance",LOC.VILLAGE_ENTRANCE,0],
	["village",LOC.VILLAGE_A,0],["gate",LOC.LORD_GATE,0],
	["courtyard",LOC.LORD_COURTYARD,0],["hall",LOC.LORD_HALL,0],
	["boss1",LOC.LORD_DUEL,1],["boss2",LOC.LORD_DUEL,2]]
func ticks(n: int) -> void:
	for i in n:
		CombatEffects._profile_clock_usec+=16667
		a._physics_process(DT)
func prepare_fixture_boss() -> void:
	a.field_boss._pattern_rng.seed=20261210
	a.field_boss.blades.rng.seed=20261211
func dist(v: PackedFloat64Array) -> Dictionary:
	v.sort()
	var total:=0.0
	for x in v:total+=x
	return {"n":v.size(),"mean_ms":total/v.size(),"p99_ms":v[ceili(v.size()*.99)-1],"max_ms":v[-1]}
func paint() -> void:
	a._process(0.0)
	await drawn()
func pixel_pair(label: String) -> void:
	var images: Array[PackedByteArray]=[]
	for enabled in [false,true]:
		a._perf_retain_world_commands=enabled
		for i in 5:await paint()
		images.append(root.get_texture().get_image().get_data())
	var same: bool=images[0]==images[1]
	var changed:=0
	var max_channel:=0
	if not same:
		for i in images[0].size():
			var delta:=absi(int(images[0][i])-int(images[1][i]))
			if delta>0:
				changed+=1
				max_channel=maxi(max_channel,delta)
	pixels.append({"label":label,"exact":same,"changed_channels":changed,"max_channel":max_channel})
	print("WORLD_PIXELS ",JSON.stringify(pixels[-1]))
	check(same,"exact pixels "+label)
func pair(spec: Array) -> void:
	var label: String=spec[0]
	CombatEffects._profile_clock_usec=100000000
	a._perf_retain_world_commands=true
	if not check(setup_normal(spec[1],spec[2]),"setup "+label):return
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._perf_render_fraction_override=.5
	a._combat_profile.enabled=false
	await paint()
	await paint()
	# Existing forest prop fade is driven by real process delta, not the
	# fixture clock. Match its converged state before comparing pixels.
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
	await pixel_pair(label)
	var times: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var cpu: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var gpu: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var calls: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var background: Array[int]=[0,0]
	var ground: Array[int]=[0,0]
	var peak:=0
	for tick in 48:
		ticks(1)
		var checksum: String=a._engine6.statistics().checksum
		peak=maxi(peak,a.bullets.count if spec[2]>0 else a._engine6.bullet_count)
		for k in 2:
			var mode: int=(tick+k)%2
			a._perf_retain_world_commands=mode==1
			var b: int=a._native_world_background_draws
			var g: int=a._common_ground_callbacks
			for f in 5:
				a._perf_render_fraction_override=float(maxi(0,f-1))*.25
				var stamp:=Time.get_ticks_usec()
				await paint()
				var elapsed:=float(Time.get_ticks_usec()-stamp)/1000.0
				if f>=2:
					times[mode].append(elapsed)
					cpu[mode].append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
					gpu[mode].append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
					calls[mode].append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			background[mode]+=a._native_world_background_draws-b
			ground[mode]+=a._common_ground_callbacks-g
		check(checksum==a._engine6.statistics().checksum,"same snapshot "+label)
	var row: Dictionary={"label":label,"units":a._engine6.records.size(),"peak_bullets":peak,"window":str(DisplayServer.window_get_size()),"reference":dist(times[0]),"candidate":dist(times[1]),"cpu":[dist(cpu[0]),dist(cpu[1])],"gpu":[dist(gpu[0]),dist(gpu[1])],"calls":[dist(calls[0]),dist(calls[1])],"background_callbacks":background,"common_ground_callbacks":ground}
	pairs.append(row)
	print("WORLD_PAIR ",JSON.stringify(row))
	check(a._engine6.statistics().legacy_ai_ticks==0,"native only "+label)
	if label=="hall":
		var map: BattleStage=a._entry_map()
		var cleared: bool=map.cleared
		var cleared_at: float=map.cleared_at
		map.cleared=true
		map.cleared_at=a.barriers.clock-.3
		await pixel_pair("hall_opening")
		map.cleared_at=a.barriers.clock-1.0
		await pixel_pair("hall_open")
		map.cleared=cleared
		map.cleared_at=cleared_at
		await pixel_pair("hall_reclosed")
	a._perf_retain_world_commands=true
	a._perf_render_fraction_override=-1.0
	a._hud_metrics_at=0
	CombatEffects._profile_clock_usec=-1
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
	check(DisplayServer.window_get_size()==Vector2i(2560,1440),"actual resolution")
	for spec in specs:await pair(spec)
	# Independent descriptive real-time runs, not matched traces. No
	# detailed instrumentation for the primary FPS number.
	var live: Array=[]
	if not failed:
		for spec in specs:
			var label: String=spec[0]
			a._perf_retain_world_commands=true
			CombatEffects._profile_clock_usec=100000000
			if not check(setup_normal(spec[1],spec[2]),"live setup "+label):continue
			a._combat_profile.enabled=false
			a._perf_render_fraction_override=-1.0
			await paint()
			await paint()
			var target:=Vector2.INF
			for u in a._engine6.records:
				if u.team==1:
					target=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])[1]
					break
			var start:=Time.get_ticks_usec()
			var last:=start
			var acc:=0.0
			var tick:=0
			var frames:=PackedFloat64Array()
			var peak:=0
			while Time.get_ticks_usec()-start<4000000:
				await process_frame
				var now:=Time.get_ticks_usec()
				var dt:=minf(.25,float(now-last)/1000000.0)
				last=now
				acc+=dt
				while acc>=DT:
					if spec[2]==0 and target.is_finite() and tick%36==0 and a.barriers.clock>=a.fire_at:
						a.weapons.selected=BattleWeapons.Weapon.LASER
						a._engine6_fire_weapon(a.bodies[0].direction_to(target))
					if tick%180==90:a.player_shield.press(a.barriers.mana[0])
					if tick%180==150:a.player_shield.release()
					ticks(1)
					tick+=1
					acc-=DT
				a._process(dt)
				if now-start>=2000000:
					frames.append(dt*1000.0)
					peak=maxi(peak,a.bullets.count if spec[2]>0 else a._engine6.bullet_count)
			var row: Dictionary={"label":label,"frame":dist(frames),"peak_bullets":peak,"ticks":tick,"legacy":a._engine6.statistics().legacy_ai_ticks}
			live.append(row)
			print("WORLD_LIVE ",JSON.stringify(row))
			check(tick>=232 and row.legacy==0,"live coverage "+label)
			a._stop_engine6()
			await drawn()
	CombatEffects._profile_clock_usec=-1
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_world_retention_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":pairs,"pixels":pixels,"live":live,"checks":checks,"failed":failed,"renderer":RenderingServer.get_current_rendering_method(),"gpu":RenderingServer.get_video_adapter_name()},"  "))
		f.close()
	else:failed=true
	print("WORLD_RETENTION_DONE rows=",pairs.size()," checks=",checks," failed=",failed)
	quit(int(failed or pairs.size()!=specs.size() or live.size()!=specs.size()))
