extends "res://tests/engine6_post_operation_matched.gd"
# CPU-only replay, no operation ledgers or per-frame renderer. Each isolated
# feature is compared with all other accepted features enabled.
var disabled_feature:=""
var cpu_rows: Array=[]

func configure_algorithms() -> void:
	super.configure_algorithms()
	match disabled_feature:
		"extended":a.battle.cover.use_extended_sweep_grid=false
		"scope":a.battle.cover.reuse_navigation_wall_list=false
		"prepared":a.battle.cover.use_prepared_footprint_edges=false
		"wall":a.bullets._simulation.set_wall_filtering(false)
		"touched":a.bullets._simulation.set_touched_grid(false)
		"sparse":a.bullets._simulation.set_sparse_grid(false)
		"all":
			a.battle.cover.use_extended_sweep_grid=false
			a.battle.cover.reuse_navigation_wall_list=false
			a.battle.cover.use_prepared_footprint_edges=false
			a.bullets._simulation.set_wall_filtering(false)
			a.bullets._simulation.set_touched_grid(false)
			a.bullets._simulation.set_sparse_grid(false)

func cpu_sample(spec: Array,mode: String,round_index: int) -> void:
	disabled_feature=mode
	CombatEffects._profile_clock_usec=100000000
	if not check(setup_normal(spec[1],spec[2]),"setup "+str(spec[0])+" "+mode):return
	var phase: int=spec[2]
	var target:=Vector2.INF
	for u in a._engine6.records:
		if u.team==1:
			target=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])[1]
			break
	var trace: Array=[]
	var values:=PackedFloat64Array()
	var peak:=0
	var start:=snapshot(phase)
	for tick in TICKS:
		if tick==90:a.player_shield.press(a.barriers.mana[0])
		if tick==150:a.player_shield.release()
		if phase==0 and target.is_finite() and tick%36==0 and a.barriers.clock>=a.fire_at:
			a.weapons.selected=BattleWeapons.Weapon.LASER
			a._engine6_fire_weapon(a.bodies[0].direction_to(target))
		var stamp:=Time.get_ticks_usec()
		ticks(1)
		values.append((Time.get_ticks_usec()-stamp)/1000.0)
		if not is_instance_valid(a._engine6) or a.player_hp<=0:break
		trace.append(snapshot(phase))
		peak=maxi(peak,a.bullets.count if phase>0 else a._engine6.bullet_count)
	check(trace.size()==TICKS and values.size()==TICKS,"complete cpu replay")
	check(a._engine6.statistics().legacy_ai_ticks==0,"native ownership")
	var row={"label":spec[0],"disabled":mode,"round":round_index,"trace":JSON.stringify([start,trace]).sha256_text(),"physics":distribution(values),"peak_bullets":peak}
	cpu_rows.append(row)
	print("CPU_REPLAY ",JSON.stringify(row))
	a._stop_engine6()

func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	await process_frame
	a._close_development_maps()
	var scenarios: Array=[
		["forest",LOC.FOREST_PATH,0,["","scope","prepared","all"]],
		["entrance",LOC.VILLAGE_ENTRANCE,0,["","scope","prepared","all"]],
		["village",LOC.VILLAGE_A,0,["","extended","scope","prepared","all"]],
		["boss1",LOC.LORD_DUEL,1,["","wall","touched","sparse","all"]],
		["boss2",LOC.LORD_DUEL,2,["","wall","touched","sparse","all"]]]
	for round_index in 2:
		var order:=scenarios.duplicate()
		if round_index==1:order.reverse()
		for spec in order:
			var modes: Array=spec[3].duplicate()
			if round_index==1:modes.reverse()
			for mode in modes:
				await cpu_sample(spec,mode,round_index)
				if failed:break
			if failed:break
		if failed:break
	CombatEffects._profile_clock_usec=-1
	a.free()
	await process_frame
	var file:=FileAccess.open("user://engine6_post_operation_cpu.json",FileAccess.WRITE)
	if file==null:failed=true
	else:
		file.store_string(JSON.stringify({"checks":checks,"failed":failed,"rows":cpu_rows},"  "))
		file.close()
	print("CPU_REPLAY_DONE checks=",checks," failed=",failed," rows=",cpu_rows.size())
	quit(int(failed or cpu_rows.size()!=46))
