extends "res://tests/engine6_resource_lifecycle_profile.gd"
# Controlled render cost, not real-time gameplay FPS. Same physics and
# visual clock schedule for every visit; reject mismatching traces.
const TICKS:=240
const WARMUP:=60
const FRAMES:=4
const SEED:=20261210
var fixed_rows: Array=[]
var pass_index:=0
var reverse_order:=false
var compact_mode:=false

func prepare_fixture_boss() -> void:
	# The authored map replaces BulletField during setup. Select the policy
	# on the active owner, before its phase-specific warmup.
	a.bullets.use_compact_render_capacity=compact_mode
	a.field_boss._pattern_rng.seed=SEED
	a.field_boss.blades.rng.seed=SEED+1

func ticks(n: int) -> void:
	for i in n:
		CombatEffects._profile_clock_usec+=16667
		a._physics_process(DT)

func distribution(values: PackedFloat64Array) -> Dictionary:
	values.sort()
	var total:=0.0
	for v in values:total+=v
	return {"samples":values.size(),"mean_ms":total/values.size(),"p99_ms":values[ceili(values.size()*.99)-1],"max_ms":values[-1]}

func snapshot(phase: int) -> Array:
	var native: Dictionary=a._engine6.statistics()
	var shield: PlayerShield=a.player_shield
	var boss_shield: PlayerShield=a.field_boss.personal_shield.shield if phase>0 else null
	return [native.checksum,native.snapshot_tick,a.battle.counts.x,a.battle.counts.y,
		a.player_hp,a.barriers.clock,a.bullets.count if phase>0 else a._engine6.bullet_count,
		a.field_boss.hp if phase>0 else 0.0,a.field_boss.phase if phase>0 else 0,
		shield.active,shield._ripples.size(),shield._purges.size(),
		boss_shield.active if boss_shield!=null else false,
		boss_shield._ripples.size() if boss_shield!=null else 0,
		boss_shield._purges.size() if boss_shield!=null else 0]

func fixed_sample(spec: Array) -> void:
	var label: String=spec[0]
	var phase: int=spec[3]
	CombatEffects._profile_clock_usec=100000000
	var setup_begin:=Time.get_ticks_usec()
	if not check(setup_normal(spec[1],phase),"setup "+label):return
	a.combat_fx._rng.seed=SEED
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._perf_render_fraction_override=0.0
	a._process(0.0)
	await drawn()
	await drawn()
	var setup_ms: float=(Time.get_ticks_usec()-setup_begin)/1000.0
	var begin:=Time.get_unix_time_from_system()
	print("FIXED_BEGIN ",JSON.stringify({"label":label,"pass":pass_index,"unix":begin}))
	var target:=Vector2.INF
	for u in a._engine6.records:
		if u.team==1:
			target=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])[1]
			break
	check(a.bullets.use_compact_render_capacity==compact_mode,"active bullet owner policy")
	a.bullets._simulation.set_work_profiling(true)
	var initial_resizes: int=a.bullets.render_capacity_resizes
	var start_state:=snapshot(phase)
	var trace: Array=[]
	var frames:=PackedFloat64Array()
	var cpu:=PackedFloat64Array()
	var gpu:=PackedFloat64Array()
	var physics:=PackedFloat64Array()
	var calls:=PackedFloat64Array()
	var peak:=0
	var min_units: int=a.battle.counts.x+a.battle.counts.y
	var shots:=0
	a._combat_profile.begin(120.0)
	a._combat_profile.campaign_detail=true
	a._combat_profile.start_usec=Time.get_ticks_usec()-2000000
	for tick in TICKS:
		if tick==90:a.player_shield.press(a.barriers.mana[0])
		if tick==150:a.player_shield.release()
		if phase==0 and target.is_finite() and tick%36==0 and a.barriers.clock>=a.fire_at:
			a.weapons.selected=BattleWeapons.Weapon.LASER
			a._engine6_fire_weapon(a.bodies[0].direction_to(target))
			shots+=1
		var started:=Time.get_ticks_usec()
		ticks(1)
		var physics_ms: float=(Time.get_ticks_usec()-started)/1000.0
		if not is_instance_valid(a._engine6) or a.player_hp<=0:
			check(false,"active native "+label)
			break
		var state:=snapshot(phase)
		trace.append(state)
		peak=maxi(peak,int(state[6]))
		min_units=mini(min_units,int(state[2])+int(state[3]))
		if tick>=WARMUP:physics.append(physics_ms)
		for f in FRAMES:
			a._perf_render_fraction_override=float(f)/FRAMES
			started=Time.get_ticks_usec()
			a._process(DT/FRAMES)
			await drawn()
			var elapsed: float=(Time.get_ticks_usec()-started)/1000.0
			if tick>=WARMUP:
				frames.append(elapsed)
				cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
				calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var finish:=Time.get_unix_time_from_system()
	a._combat_profile.enabled=false
	if not check(trace.size()==TICKS and frames.size()==(TICKS-WARMUP)*FRAMES,"complete fixed schedule "+label):return
	var native: Dictionary=a._engine6.statistics()
	var trace_hash:=JSON.stringify(trace).sha256_text()
	var row: Dictionary={"compact":compact_mode,"resize_count":a.bullets.render_capacity_resizes-initial_resizes,"work":a.bullets._simulation.work_statistics(),"label":label,"pass":pass_index,"start_unix":begin,"end_unix":finish,"setup_ms":setup_ms,
		"window":str(DisplayServer.window_get_size()),"physics_ticks":trace.size(),"warmup_ticks":WARMUP,"frames_per_tick":FRAMES,
		"start_state":start_state,"trace_sha256":trace_hash,"trace":trace,
		"peak_bullets":peak,"min_units":min_units,"shots":shots,"native":native,
		"frame":distribution(frames),"render_cpu":distribution(cpu),"render_gpu":distribution(gpu),
		"physics":distribution(physics),"draw_calls":distribution(calls),
		"memory":memory_state(label),"buffer_bytes":int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED))}
	fixed_rows.append(row)
	check(native.legacy_ai_ticks==0,"native ownership "+label)
	print("FIXED_END ",JSON.stringify({"label":label,"pass":pass_index,"unix":finish,"fps":1000.0/row.frame.mean_ms,"p99":row.frame.p99_ms,"trace":trace_hash,"peak":peak,"memory":row.memory.texture_bytes}))
	a._perf_render_fraction_override=-1.0
	a._hud_metrics_at=0
	a._stop_engine6()
	await drawn()

func run() -> void:
	reverse_order="--reverse-first" in OS.get_cmdline_user_args()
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
	# Alternate trial order and use fixed inputs/time, not elapsed gameplay.
	for round_index in 2:
		pass_index=round_index
		for phase in [1,2]:
			for mode in [round_index,1-round_index]:
				compact_mode=mode==1
				await fixed_sample(["boss"+str(phase),LOC.LORD_DUEL,8.0,phase])
				if failed:break
			if failed:break
		if failed:break
	for phase in [1,2]:
		var group: Array=fixed_rows.filter(func(row):return row.label=="boss"+str(phase))
		check(group.size()==4,"four matched visits")
		if group.size()==4:
			check(group[1].work.buffer_bytes<group[0].work.buffer_bytes and group[2].work.buffer_bytes<group[3].work.buffer_bytes,"candidate actually reduces payload")
		if group.size()==4:
			for row in group:
				check(row.trace_sha256==group[0].trace_sha256 and row.start_state==group[0].start_state,"exact fixed boss trace "+str(phase))
	CombatEffects._profile_clock_usec=-1
	a.free()
	await drawn()
	var result:=FileAccess.open("user://engine6_compact_buffer_render.json",FileAccess.WRITE)
	if result!=null:
		result.store_string(JSON.stringify({"rows":fixed_rows,"checks":checks,"failed":failed,"complete":not failed and fixed_rows.size()==8,"renderer":RenderingServer.get_current_rendering_method()+" "+RenderingServer.get_video_adapter_name(),"cap":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode(),"reverse_first":reverse_order},"  "))
		result.close()
	else:failed=true
	print("COMPACT_RENDER_TEST checks=",checks," failed=",failed," rows=",fixed_rows.size())
	quit(int(failed or fixed_rows.size()!=8))
