extends "res://tests/engine6_tail_profile.gd"
# One bounded rendered process; paired native snapshots, four modes for
# retention and profiler overhead. No player-save or editor changes.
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
		a._perf_retain_dynamic_commands=enabled
		a._village_depth.retain_background_commands=enabled
		a._engine6.host.set_empty_fx_retention(enabled)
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
	a._perf_retain_dynamic_commands=true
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
	var times: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array(),PackedFloat64Array(),PackedFloat64Array()]
	var draws: Array=[Vector3i.ZERO,Vector3i.ZERO,Vector3i.ZERO,Vector3i.ZERO]
	var skips: Array[int]=[0,0,0,0]
	var village_background: Array[int]=[0,0,0,0]
	var peak:=0
	var prof=a._combat_profile
	prof.begin(120.0)
	prof.campaign_detail=true
	prof.start_usec=Time.get_ticks_usec()-3000000
	# 0 reference, 1 candidate, 2 candidate/frame-only, 3 candidate/detailed.
	# Rotate mode order by tick. Same snapshot, same fractions, identical
	# rendering settings. Detailed profiler callbacks/history are measured.
	for tick in 32:
		prof.enabled=false
		ticks(1)
		var checksum: String=a._engine6.statistics().checksum
		peak=maxi(peak,a.bullets.count if spec[2]>0 else a._engine6.bullet_count)
		for k in 4:
			var mode: int=(tick+k)%4
			a._perf_retain_dynamic_commands=mode!=0
			a._village_depth.retain_background_commands=mode!=0
			a._engine6.host.set_empty_fx_retention(mode!=0)
			prof.enabled=mode>=2
			prof.detailed=mode==3
			prof.last_frame_usec=0
			var b:=Vector3i(a._dynamic_draws[0],a._dynamic_draws[1],a._dynamic_draws[2])
			var before: int=a._engine6.statistics().fx_empty_layer_skips
			var bg: int=a._village_depth.background_command_draws
			for f in 5:
				a._perf_render_fraction_override=float(maxi(0,f-1))*.25
				var stamp:=Time.get_ticks_usec()
				a._process(0.0)
				if mode>=2:
					prof.render_sample(root.get_viewport_rid())
					prof.frame(a.battle.counts.x+a.battle.counts.y,a.bullets.count if spec[2]>0 else a._engine6.bullet_count,a.battle.counts.x,a.battle.counts.y,a.battle.clock)
				await drawn()
				var elapsed:=float(Time.get_ticks_usec()-stamp)/1000.0
				if f>=2:times[mode].append(elapsed)
			draws[mode]+=Vector3i(a._dynamic_draws[0],a._dynamic_draws[1],a._dynamic_draws[2])-b
			skips[mode]+=int(a._engine6.statistics().fx_empty_layer_skips)-before
			village_background[mode]+=a._village_depth.background_command_draws-bg
		check(checksum==a._engine6.statistics().checksum,"same snapshot "+label)
	prof.enabled=false
	var summaries: Array=[]
	for v in times:summaries.append(dist(v))
	var draw_counts: Array=[]
	for v in draws:draw_counts.append([v.x,v.y,v.z])
	var prep: Dictionary={}
	for key in ["engine6_present","village_depth_prop_prepare","village_depth_actor_prepare","process_cpu"]:
		if prof.samples.has(key) and not prof.samples[key].is_empty():
			prep[key]=dist(prof.samples[key].duplicate())
	var row: Dictionary={"label":label,"units":a._engine6.records.size(),"peak_bullets":peak,"modes":summaries,"draws":draw_counts,"native_empty_skips":skips,"village_background_draws":village_background,"detail_scopes":prep}
	pairs.append(row)
	print("DYNAMIC_PAIR ",JSON.stringify(row))
	check(a._engine6.statistics().legacy_ai_ticks==0,"native only "+label)
	if label=="hall":
		# Presentation fixture: exercise both activation and final empty clear
		# on existing player FX classes without changing the native snapshot.
		var point: Vector2=a.bodies[0]+Vector2(35,0)
		var clock: float=a.barriers.clock
		a.spells.lightning_fx.cast(point,Vector2.RIGHT,clock)
		a.spells.resurrection_fx.show_range(point,clock,true)
		a.arcane_fx.fire(point,Vector2.RIGHT,clock)
		a.combat_fx.emit_melee_impact(point,Vector2.RIGHT,false,CombatEffects.now())
		a.weapons.shell.flash(point,4,clock)
		a.weapons.chain_fx.depart(point,Vector2.RIGHT,Vector2.UP,clock)
		await pixel_pair("hall_active_fx")
		a._perf_retain_dynamic_commands=true
		var old: Array=a._dynamic_draws.duplicate()
		for j in 4:await paint()
		for i in 3:check(a._dynamic_draws[i]-old[i]==4,"active layer refresh "+str(i))
		a.barriers.clock=clock+3.0
		CombatEffects._profile_clock_usec+=3000000
		for j in 5:await paint()
		old=a._dynamic_draws.duplicate()
		for j in 4:await paint()
		# Arcane pending charge can still be active, so assert only the
		# fixture's expired skill/impact layer when no other FX remain.
		check(a._dynamic_draws[0]==old[0],"expired skill retained empty")
		check(a._dynamic_draws[2]==old[2],"expired impact retained empty")
		await pixel_pair("hall_expired_fx")
		a.barriers.clock=clock
	a._perf_retain_world_commands=true
	a._perf_retain_dynamic_commands=true
	a._village_depth.retain_background_commands=true
	a._engine6.host.set_empty_fx_retention(true)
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
	var live_only: bool="--live-only" in OS.get_cmdline_user_args()
	if not live_only:
		for spec in specs:await pair(spec)
	# Independent descriptive real-time runs, not matched traces. No
	# detailed instrumentation for the primary FPS number.
	var live: Array=[]
	var sample_usec:=30000000 if "--extended-live" in OS.get_cmdline_user_args() else (12000000 if "--endurance-live" in OS.get_cmdline_user_args() else (6000000 if "--long-live" in OS.get_cmdline_user_args() else 2000000))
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
			while Time.get_ticks_usec()-start<2000000+sample_usec:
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
			var native:Dictionary=a._engine6.statistics()
			var row: Dictionary={"label":label,"frame":dist(frames),"peak_bullets":peak,"ticks":tick,"measure_usec":sample_usec,"legacy":native.legacy_ai_ticks,"resident_requested":native.get("engine7_resident_requested",false),"resident_active":native.get("engine7_resident_active",false),"resident_accepted":native.get("engine7_resident_accepted_frames",0),"resident_fallbacks":native.get("engine7_resident_fallback_frames",0)}
			live.append(row)
			print("WORLD_LIVE ",JSON.stringify(row))
			check(tick>=int((2000000+sample_usec)*60/1000000)-8 and row.legacy==0,"live coverage "+label)
			a._stop_engine6()
			await drawn()
	CombatEffects._profile_clock_usec=-1
	# Stop looped boss audio while players are still in the scene tree.
	# Allow the audio server to retire playback references before freeing the
	# arena; teardown is outside every measured interval.
	if is_instance_valid(a._lord_presentation):
		a._lord_presentation.clear()
		await create_timer(0.15,true,false,true).timeout
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_live_fps.json" if live_only else "user://engine6_dynamic_retention_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":pairs,"pixels":pixels,"live":live,"checks":checks,"failed":failed,"renderer":RenderingServer.get_current_rendering_method(),"gpu":RenderingServer.get_video_adapter_name()},"  "))
		f.close()
	else:failed=true
	print("DYNAMIC_RETENTION_DONE rows=",pairs.size()," checks=",checks," failed=",failed)
	quit(int(failed or (not live_only and pairs.size()!=specs.size()) or live.size()!=specs.size()))
