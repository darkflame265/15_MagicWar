extends "res://tests/engine6_render_scale_test.gd"
# Single rendered process: reproduce old resource lifetime and verify real scale.
# The private pool reproduces the prior stage-owned renderer without reverting code.
const LOC=DevelopmentMapMenu.Location
var probes: Array=[]
var boss_rows: Array=[]

func drawn() -> void:
	await process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw

func transition_probe(label: String, private_pool: bool, landings: bool) -> void:
	print("TRANSITION_BEGIN ",label)
	if not setup_roster(200):
		failed=true
		return
	if private_pool:
		a.spells.resurrection_fx.set_render_pool(ResurrectionFx.RenderPool.new())
	if landings:
		var p: Vector2=a.bodies[0]
		a.spells.resurrection_fx.cast_global(p,PackedVector2Array([p+Vector2(32,0),p+Vector2(60,0)]),a.battle.field,a.barriers.clock)
	a._process(DT)
	await drawn()
	var mesh_ref: WeakRef
	if landings:
		var pool: ResurrectionFx.RenderPool=a.spells.resurrection_fx._render_pool
		if pool.landing_rings==null or pool.landing_rings.mesh.visible_instance_count!=2:
			printerr("FAIL probe did not draw two landings")
			failed=true
			return
		mesh_ref=weakref(pool.landing_rings.mesh)
		pool=null
	# Separate the native host release from the old spell resource release.
	a._stop_engine6()
	await drawn()
	print("HOST_STOPPED ",label)
	a._reset_forest()
	var retained: bool=mesh_ref!=null and mesh_ref.get_ref()!=null
	print("RESET_MESH_RETAINED ",label," ",retained)
	if landings and retained==private_pool:
		printerr("FAIL unexpected mesh lifetime ",label)
		failed=true
	# Render once with the previously retained world command list, as in the
	# original multi-roster harness. Then submit a normal new-stage redraw.
	await drawn()
	a._process(DT)
	await drawn()
	probes.append({"label":label,"private_pool":private_pool,"landings":landings,"retained_after_reset":retained})
	print("TRANSITION_END ",label)

func actual_boss(phase: int) -> void:
	seed(20261210)
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(LOC.LORD_DUEL)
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
		failed=true
		return
	if phase==2:
		a.field_boss.personal_shield.interrupt(a.barriers.clock,a.field_boss.attack_center())
		a.bullets.spawn(a.field_boss.attack_center()+Vector2(0,8),Vector2.UP*500,0,1000,1.0,0,true)
		for i in 165:
			a._physics_process(DT)
	else:
		for i in 60:
			a._physics_process(DT)
	if a.field_boss.phase!=phase:
		printerr("FAIL boss phase ",phase)
		failed=true
		return
	a._perf_native_body_batch_override=-1
	var start_hp: float=a.field_boss.hp
	a._combat_profile.begin(5.0)
	a._combat_profile.campaign_detail=true
	var last:=Time.get_ticks_usec()
	var acc:=0.0
	var ticks:=0
	while Time.get_ticks_usec()-a._combat_profile.start_usec<7000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		var delta:=minf(0.1,(now-last)/1000000.0)
		last=now
		acc+=delta
		while acc>=DT:
			a._physics_process(DT)
			acc-=DT
			ticks+=1
		if not is_instance_valid(a._engine6):
			failed=true
			return
		a._process(delta)
		a._combat_profile.render_sample(root.get_viewport_rid())
		a._combat_profile.frame(a.battle.counts.x+a.battle.counts.y,a.bullets.count,a.battle.counts.x,a.battle.counts.y,a.battle.clock)
	var m:=metrics()
	var stats: Dictionary=a._engine6.statistics()
	boss_rows.append({"phase":phase,"end_phase":a.field_boss.phase,"start_hp":start_hp,"end_hp":a.field_boss.hp,"ticks":ticks,"metrics":m,"peak_bullets":a._combat_profile.peak_bullets,"native":stats})
	print("BOSS_FINAL phase=",phase," fps=",1000.0/m.frame_interval.mean_ms," p99=",m.frame_interval.p99_ms," max=",m.frame_interval.max_ms," ticks=",ticks)
	a._combat_profile.enabled=false
	if stats.legacy_ai_ticks!=0 or ticks<350:
		failed=true

func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	if DisplayServer.get_name()=="headless":
		print("RENDER_LIFETIME requires a rendered viewport")
		a.free()
		quit(2)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(1920,1080))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	if not OS.get_cmdline_user_args().has("--fixed-only"):
		await transition_probe("control_no_fx",true,false)
		await transition_probe("baseline_private_fx",true,true)
	await transition_probe("fixed_arena_pool",false,true)
	print("FIXED_RUN_BEGIN")
	for count in [200,500,1000,2000,5000]:
		if failed or not setup_roster(count):
			failed=true
			break
		rows.append(await profile(count,true,false,"active_final",count>=1000))
		a._stop_engine6()
		await drawn()
	if not failed:
		for phase in [1,2]:
			await actual_boss(phase)
			if failed:
				break
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_render_lifetime_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"probes":probes,"scale":rows,"boss":boss_rows,"failed":failed},"  "))
		f.close()
	else:
		failed=true
	print("FIXED_RUN_END")
	print("ENGINE6_RENDER_LIFETIME failed=",failed," probes=",probes.size()," scale=",rows.size()," boss=",boss_rows.size())
	quit(int(failed or probes.size()!=(1 if OS.get_cmdline_user_args().has("--fixed-only") else 3) or rows.size()!=5 or boss_rows.size()!=2))
