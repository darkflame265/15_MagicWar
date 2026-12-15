extends "res://tests/engine6_bounded_gpu_scale.gd"
# Fixed active workload, same production roster and skill schedule as live scale.
# One presentation per physics tick; NOT a measurement of live 60Hz FPS.
const N:=420
const WARM:=120
const COUNT:=1000
var checks:=0
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failed=true;printerr("FAIL "+label)
	return ok
func drawn()->void:
	await process_frame
	await RenderingServer.frame_post_draw
func dist(v:PackedFloat64Array)->Dictionary:
	v.sort()
	var total:=0.0
	for x in v:total+=x
	return {"samples":v.size(),"mean_ms":total/v.size(),"p99_ms":v[ceili(v.size()*.99)-1],"max_ms":v[-1]}
func state()->Array:
	var s:Dictionary=a._engine6.host.statistics()
	return [s.checksum,s.snapshot_tick,a.battle.counts.x,a.battle.counts.y,a.player_hp,a.barriers.clock,a._engine6.bullet_count,a.player_shield.active,s.event_counts]
func visit(mode:String,pass_index:int,switch:String)->void:
	CombatEffects._profile_clock_usec=100000000
	a._recruitment_session_seed=20261210
	if not check(setup_roster(COUNT),"dense setup"):return
	a._perf_native_body_batch_override=1
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a.combat_fx._rng.seed=20261210
	var h:IndependentBattleHost=a._engine6.host
	var enabled:=mode=="B"
	if switch!="gpu-info":h.set_gpu_info(false)
	if switch=="hud-outer":a._battle_skill_bar.batch_outer_slot_strokes=enabled
	elif switch=="pose-optimizations":
		h.set_overwritten_pose_skip(enabled)
		h.set_info_background_reuse(enabled)
	elif switch=="profile":h.set_work_profiling(enabled)
	elif switch=="profile-sections":
		h.set_work_profiling(true)
		h.set_present_sections(enabled)
		h.set_unit_sections(enabled)
	elif switch=="info-circle":h.set_info_circle_batch(enabled)
	elif switch=="air-batch":h.set_air_circle_stroke_batch(enabled)
	elif switch=="layer-retention":h.set_combat_layer_retention(enabled)
	elif switch=="local-info":h.set_local_info_retention(enabled)
	elif switch=="gpu-info":h.set_gpu_info(enabled)
	var ids:Array[int]=[]
	var enemy:=Vector2.INF
	for u in a._engine6.records:
		if u.team==1 and not enemy.is_finite():enemy=h.campaign_unit(a._engine6.ids_by_unit[u])[1]
		if ids.size()<40 and u.team==0 and u.undead:ids.append(a._engine6.ids_by_unit[u])
	if not check(ids.size()==40 and enemy.is_finite(),"active input coverage"):return
	a._perf_render_fraction_override=.5
	a._process(0.0)
	for i in 4:await drawn()
	var start_state:=state()
	var trace:Array=[]
	var times:=PackedFloat64Array()
	var cpu:=PackedFloat64Array()
	var gpu:=PackedFloat64Array()
	var calls:=PackedFloat64Array()
	var physics:=PackedFloat64Array()
	var shots:=0
	var min_allies:int=a._engine6.counts.x
	var min_presented:=COUNT
	var max_culled:=0
	var revived:=false
	var start:=Time.get_unix_time_from_system()
	var work_before:Dictionary={}
	for t in N:
		if t==WARM and switch=="profile-sections":work_before=h.work_statistics()
		if t==140:
			for id in ids:h.queue_command(1,id,100000,Vector2.RIGHT)
		if t==175:a._engine6_raise()
		if t==195:a.player_shield.press(a.barriers.mana[0])
		if t==255:a.player_shield.release()
		if t==220:a._engine6_lightning_input(true,enemy)
		if t>=130 and t%12==0:
			var origin:Vector2=a.bodies[0]
			a._engine6.weapon(1,origin,origin.direction_to(enemy),2.0,1280.0,1.5)
			shots+=1
		CombatEffects._profile_clock_usec+=16667
		var stamp:=Time.get_ticks_usec()
		a._physics_process(DT)
		var phys:=Time.get_ticks_usec()-stamp
		if not is_instance_valid(a._engine6):check(false,"native active");return
		min_allies=mini(min_allies,a._engine6.counts.x)
		if t>175 and a._engine6.counts.x>min_allies:revived=true
		trace.append(state())
		a._perf_render_fraction_override=.25 if t%2==0 else .75
		stamp=Time.get_ticks_usec()
		a._process(DT)
		await drawn()
		var elapsed:=Time.get_ticks_usec()-stamp
		if t>=WARM:
			times.append(float(elapsed)/1000.0)
			physics.append(float(phys)/1000.0)
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
			calls.append(RenderingServer.viewport_get_render_info(root.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		var stats:=h.statistics()
		min_presented=mini(min_presented,int(stats.presented_bodies))
		max_culled=maxi(max_culled,int(stats.culled_bodies))
	var finish:=Time.get_unix_time_from_system()
	var sections:Dictionary={}
	if switch=="gpu-info":
		var gpu_work:=h.work_statistics()
		for k in ["gpu_info_frames","gpu_info_styles","gpu_info_style_builds","gpu_info_style_hits","gpu_info_texture_uploads","gpu_info_texture_bytes","gpu_info_background_uploads","gpu_info_background_bytes"]:
			sections[k]=gpu_work[k]
		check(not h.statistics().fx_gpu_info_failed and (int(gpu_work.gpu_info_frames)>0)==enabled,"GPU info path coverage")
	if switch=="profile-sections":
		var work_after:=h.work_statistics()
		for k in ["present","present_setup","present_units","present_underlay_rings_warnings","present_attacks","present_finish","unit_pose","unit_body","unit_info","unit_live_fx","attack_traces","attack_bullets"]:
			var samples:=int(work_after[k+"_samples"])-int(work_before[k+"_samples"])
			var cycles:=int(work_after[k+"_cycles"])-int(work_before[k+"_cycles"])
			sections[k]={"samples":samples,"cycles":cycles}
	var stats:=h.statistics()
	check(trace.size()==N and times.size()==N-WARM,"complete schedule")
	check(min_presented==COUNT and max_culled==0,"all visible")
	check(revived and int(stats.event_counts[12])>0 and shots>=10,"actual revive and shots")
	var legacy:int=a._engine6.statistics().legacy_ai_ticks
	check(legacy==0,"native only")
	rows.append({"label":"dense1000","pass":pass_index,"mode":mode,"switch":switch,"start_unix":start,"end_unix":finish,"native_build":h.native_build_id(),"start_state":start_state,"trace":trace,"trace_sha256":JSON.stringify(trace).sha256_text(),"physics_ticks":N,"warmup_ticks":WARM,"frames_per_tick":1,"window":str(DisplayServer.window_get_size()),"shots":shots,"min_presented":min_presented,"max_culled":max_culled,"revived":revived,"legacy_ai_ticks":legacy,"frame":dist(times),"physics":dist(physics),"render_cpu":dist(cpu),"render_gpu":dist(gpu),"draw_calls":dist(calls),"native_sections":sections})
	print("DENSE_FIXED ",mode," pass=",pass_index," frame=",rows[-1].frame.mean_ms," p99=",rows[-1].frame.p99_ms," trace=",rows[-1].trace_sha256)
	h.set_unit_sections(false)
	h.set_present_sections(false)
	h.set_work_profiling(false)
	a._stop_engine6()
	await drawn()
func run()->void:
	var switch:="control"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--switch="):switch=arg.trim_prefix("--switch=")
	if not switch in ["control","hud-outer","pose-optimizations","profile","profile-sections","info-circle","air-batch","layer-retention","local-info","gpu-info"] or DisplayServer.get_name()=="headless":quit(2);return
	set_physics_interpolation_enabled(false)
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(2560,1440))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	await drawn()
	for i in 4:
		await visit("ABBA".substr(i,1),i,switch)
		if failed:break
	CombatEffects._profile_clock_usec=-1
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_ai_dense_matched.json",FileAccess.WRITE)
	if f==null:quit(1);return
	f.store_string(JSON.stringify({"rows":rows,"checks":checks,"complete":not failed and rows.size()==4,"renderer":RenderingServer.get_current_rendering_method()+"/"+RenderingServer.get_video_adapter_name(),"machine":OS.get_processor_name(),"profile_schema":"dense_fixed_v1","cap":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode()}))
	f.close()
	print("DENSE_FIXED_DONE checks=",checks," failed=",failed)
	quit(int(failed or rows.size()!=4))
