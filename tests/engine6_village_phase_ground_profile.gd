extends "res://tests/engine6_tail_profile.gd"
var phase_rows: Array=[]
func set_cache(enabled: bool) -> void:
	a._village_depth.reuse_ground_details=enabled
	a._process(0.0)

func phase_sample(label: String,enabled: bool) -> void:
	set_cache(enabled)
	for i in 8:await drawn()
	check((a._peaceful_ground_owner==a.village)==enabled,"phase owner "+label)
	var before: int=a._peaceful_ground_draws
	var clock: float=a.battle.clock
	var last:=Time.get_ticks_usec()
	var start:=last
	a._combat_profile.begin(3.0)
	a._combat_profile.campaign_detail=true
	while Time.get_ticks_usec()-start<5000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		a._process((now-last)/1000000.0)
		last=now
		a._combat_profile.render_sample(root.get_viewport_rid())
		a._combat_profile.frame(a.battle.counts.x+a.battle.counts.y,a.bullets.count,a.battle.counts.x,a.battle.counts.y,a.battle.clock)
	var m:=metrics()
	a._combat_profile.enabled=false
	var row: Dictionary={"label":label,"enabled":enabled,"metrics":m,"draws":a._peaceful_ground_draws-before}
	phase_rows.append(row)
	check(a.battle.clock==clock,"fixed simulation "+label)
	check(row.draws==0,"retained or disabled unchanged detail "+label)
	print("PHASE_GROUND ",label," fps=",1000/m.frame_interval.mean_ms," p99=",m.frame_interval.p99_ms," draw_delta=",row.draws)
	await capture(label)

func verify_key(v: VillageA) -> void:
	for station in v.workstations:
		var before:=v.ground_detail_key()
		match station.kind:
			Workstation.Kind.TILL_SOIL:
				station.worked_ground.append(Vector2(901,403))
				check(v.ground_detail_key()!=before,"soil invalidates")
				station.worked_ground.remove_at(station.worked_ground.size()-1)
			Workstation.Kind.CHOP_FIREWOOD:
				var old:=station.firewood_cargo
				station.firewood_cargo=2 if old!=2 else 0
				check(v.ground_detail_key()!=before,"cargo invalidates")
				station.firewood_cargo=old
			Workstation.Kind.HAY:
				station.carrying=not station.carrying
				check(v.ground_detail_key()!=before,"hay invalidates")
				station.carrying=not station.carrying
		check(v.ground_detail_key()==before,"restored ground snapshot")
	var station:=Workstation.new()
	station.active=true
	station.last_impact_at=1.0
	check(station.visual_impact_age(0.9)==INF,"future impact")
	check(is_equal_approx(station.visual_impact_age(1.1),0.1),"active impact")
	check(station.visual_impact_age(1.29)==INF,"expired impact")
	station.active=false
	check(station.visual_impact_age(1.1)==INF,"inactive impact")

func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	check(not a._perf_retain_peaceful_ground,"experimental peaceful cache disabled by default")
	a._perf_retain_peaceful_ground=true
	if a._development_maps==null:
		a.free()
		quit(2)
		return
	var rendered:=DisplayServer.get_name()!="headless"
	if rendered:
		await drawn()
		a._close_development_maps()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
		DisplayServer.window_set_size(Vector2i(2560,1440))
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps=0
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
		await drawn()
	for loc in [LOC.VILLAGE_A,LOC.VILLAGE_ENTRANCE]:
		var label: String="village" if loc==LOC.VILLAGE_A else "entrance"
		a._development_maps._campaign_ai.select(5)
		a._development_maps._campaign_record.button_pressed=false
		a._start_development_map(loc)
		a.set_process(false)
		a.set_physics_process(false)
		a._perf_render_fraction_override=.5
		a.player_target.max_hp=10000.0
		a.player_hp=10000.0
		set_cache(true)
		check(a._entry_preparing() and a._peaceful_ground_owner==a.village,"preparation cache "+label)
		verify_key(a.village)
		a._pause_combat()
		check(a._peaceful_ground_owner==null,"pause inline "+label)
		a._resume_combat()
		a._process(0.0)
		check(a._peaceful_ground_owner==a.village,"resume cache "+label)
		if rendered:
			await phase_sample(label+"_prep_original",false)
			await phase_sample(label+"_prep_retained",true)
		a._begin_entry_combat()
		if not check(wait_native(),"native active "+label):break
		a._process(0.0)
		check(a._peaceful_ground_owner==null and a._village_depth._ground_retained,"single active owner "+label)
		check(a._village_depth.player_node.position==a.old_player.lerp(a.bodies[0],.5),"player local packet "+label)
		var ids: Array[int]=[]
		for u in a._engine6.records:
			if u.team==1:ids.append(a._engine6.ids_by_unit[u])
		for id in ids:
			check(a._engine6.host.queue_command(1,id,100000,Vector2.RIGHT),"fixture defeat")
		ticks(1)
		a._process(0.0)
		check(not is_instance_valid(a._engine6) and a.battle.counts.y==0,"native handoff "+label)
		check(a._peaceful_ground_owner==a.village and a._village_depth.village==null,"single settle owner "+label)
		if rendered:
			await phase_sample(label+"_settle_original",false)
			await phase_sample(label+"_settle_retained",true)
	a._reset_forest()
	check(a._peaceful_ground_owner==null and not a._peaceful_ground_details.visible,"reset releases phase owner")
	a.free()
	await process_frame
	if rendered:
		var f:=FileAccess.open("user://engine6_village_phase_ground_profile.json",FileAccess.WRITE)
		if f!=null:
			f.store_string(JSON.stringify({"rows":phase_rows,"checks":checks,"failed":failed},"  "))
			f.close()
		else:failed=true
	print("PHASE_GROUND_TEST checks=",checks," failed=",failed," samples=",phase_rows.size())
	quit(int(failed or (rendered and phase_rows.size()!=8)))
