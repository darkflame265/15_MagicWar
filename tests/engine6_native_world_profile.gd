extends "res://tests/engine6_boss_overlay_profile.gd"
func configure(enabled: bool) -> void:
	super.configure(true)
	a._perf_retain_native_world=enabled

func verify_pair(phase: int) -> void:
	if not check(setup_normal(LOC.LORD_DUEL,phase),"world pair setup"):return
	CombatEffects.pause_clock()
	a._perf_render_fraction_override=.5
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	var shield: PlayerShield=a.player_shield
	shield.press(20)
	shield._raised_at=CombatEffects.now()-.2
	a.old_player=a.bodies[0]-Vector2(22,14)
	a.player_pose.cast(Vector2.RIGHT,a.barriers.clock)
	for mode in [false,true]:
		configure(mode)
		for i in 6:
			a._process(0.0)
			await drawn()
		check(a._native_world_prefix.visible==mode,"prefix policy")
		await capture("world%d_base_%s"%[phase,str(mode)])
		if mode:
			var before: Array=[a._native_world_player.draws,a._native_world_shield.base_draws,a._native_world_floor_draws]
			for i in 8:
				a._process(0.0)
				await drawn()
			check(before==[a._native_world_player.draws,a._native_world_shield.base_draws,a._native_world_floor_draws],"unchanged world retains packets")
			check(a._native_world_player.position==a.old_player.lerp(a.bodies[0],.5),"interpolated player")
			check(a._native_world_shield.base.position==a._native_world_player.position,"interpolated shield")
	shield.record_impact(Vector2.RIGHT,CombatEffects.now()-.04)
	shield.record_purge(a.bodies[0]+Vector2(45,10),Vector2.LEFT,CombatEffects.now()-.05)
	for mode in [false,true]:
		configure(mode)
		for i in 5:
			a._process(0.0)
			await drawn()
		await capture("world%d_impact_%s"%[phase,str(mode)])
	shield.deplete(a.bodies[0])
	for mode in [false,true]:
		configure(mode)
		for i in 5:
			a._process(0.0)
			await drawn()
		await capture("world%d_break_%s"%[phase,str(mode)])
	a._pause_combat()
	check(not a._native_world_prefix.visible,"paused inline world")
	a._resume_combat()
	a._process(0.0)
	check(a._native_world_prefix.visible,"resume retained world")
	CombatEffects.resume_clock()
	a._hud_metrics_at=0
	a._perf_render_fraction_override=-1.0
	a._stop_engine6()
	await drawn()

func run_sample(spec: Array) -> void:
	configure(spec[4])
	var before: Array=[a._native_world_player.draws,a._native_world_shield.base_draws,a._native_world_shield.effect_draws,a._native_world_floor_draws]
	await super.run_sample(spec)
	var after: Array=[a._native_world_player.draws,a._native_world_shield.base_draws,a._native_world_shield.effect_draws,a._native_world_floor_draws]
	var counts: Array=[]
	for i in before.size():counts.append(after[i]-before[i])
	pairs.append({"label":spec[0]+"_world","counts":counts})
	print("WORLD_COUNTS ",spec[0]," ",counts)
