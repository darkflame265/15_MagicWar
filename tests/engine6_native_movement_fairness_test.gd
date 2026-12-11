extends "res://tests/engine6_civilian_budget_trace_test.gd"

# Fixture-only controlled evacuation targets on opposite sides of authored
# footprints. No change to map geometry, native AI ownership or input rules.
func setup_detours(a) -> Array:
	var cover: FormationCover=a.battle.cover
	var assigned: Array=[]
	for person in a.village.civilians:
		if assigned.size()>=3:break
		if not person.body.active or person.body.hp<=0.0:continue
		var radius: float=person.body.movement_clearance
		var field: Rect2=a.battle.field.grow(-maxf(24.0,radius))
		for box in cover._solid_bounds:
			var mid:=box.get_center()
			var pad:=radius+32.0
			var p:=Vector2(box.position.x-pad,mid.y)
			var q:=Vector2(box.end.x+pad,mid.y)
			if not field.has_point(p) or not field.has_point(q):continue
			if not a.village.safe_field.has_point(p) or not a.village.safe_field.has_point(q):continue
			if cover.outside_ruins(p,p,radius+1.0)!=p or cover.outside_ruins(q,q,radius+3.0)!=q:continue
			if cover.clear_travel(p,q,radius-0.2):continue
			var used:=false
			for entry in assigned:
				if p.distance_to(entry[1])<100.0:used=true
			if used:continue
			var path:=cover.route_to(p,PackedVector2Array([q]),radius,field)
			if path.size()<2:continue
			person.state=VillageA.State.EVACUATE
			person.goal=q
			person.body.position=p
			person.body.previous=p
			person.body.velocity=Vector2.ZERO
			person.body.travel=FormationCover.Travel.new()
			person.body.stun_until=-INF
			person.body.blink_until=-INF
			person.body.max_hp=10000.0
			person.body.hp=10000.0
			assigned.append([a.village.civilians.find(person),p,q])
			break
	cover._route_graphs.clear()
	return assigned

func controlled_visit(fair: bool) -> Dictionary:
	seed(20261210)
	CombatEffects._profile_clock_usec=100000000
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	a.rng.seed=20261210
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(LOC.VILLAGE_A)
	a.set_process(false)
	a.set_physics_process(false)
	a.combat_fx._rng.seed=20261210
	a.village.use_escape_operation_budget=true
	a.battle.cover.use_route_operation_budget=true
	a.battle.cover.use_fair_route_queue=fair
	a.player_target.max_hp=10000.0
	a.player_hp=10000.0
	for squad in a.battle.squads:
		for u in squad.soldiers:
			u.max_hp=10000.0
			u.hp=10000.0
	a._begin_entry_combat()
	var warmup:=0
	while not is_instance_valid(a._engine6) and warmup<120:
		CombatEffects._profile_clock_usec+=16667
		a._physics_process(1.0/60.0)
		warmup+=1
	if not check(is_instance_valid(a._engine6),"native owner ready"):
		a.free()
		return {}
	a.village.alerted=true
	var assigned:=setup_detours(a)
	check(assigned.size()==3,"three authored blocked movement targets")
	var cover: FormationCover=a.battle.cover
	var ledger:=Ledger.new()
	ledger.initialize(METRICS)
	cover.operation_ledger=ledger
	var trace: Array=[]
	var peak:=0
	var total:=0
	var active_ticks:=0
	var path_seen: Dictionary={}
	var first_path: Dictionary={}
	var previous_route_clock: float=cover._route_tick
	var progress: Dictionary={}
	for tick in 180:
		CombatEffects._profile_clock_usec+=16667
		a._physics_process(1.0/60.0)
		if not is_instance_valid(a._engine6):break
		# Native advance updates battle.clock after specialist decisions.
		# Only consume each route-clock allowance once, including idle ticks.
		var work:=0
		if cover._route_work!=null and cover._route_tick!=previous_route_clock:
			work=cover._route_work.spent
		previous_route_clock=cover._route_tick
		peak=maxi(peak,work)
		total+=work
		if work>0:active_ticks+=1
		var state: Array=[]
		for entry in assigned:
			var p=a.village.civilians[entry[0]]
			if not p.body.travel.path.is_empty():
				path_seen[entry[0]]=true
				if not first_path.has(entry[0]):first_path[entry[0]]=tick
			if p.body.position.distance_to(entry[1])>10.0:progress[entry[0]]=true
			state.append([p.state,p.body.position,p.body.hp,p.body.travel.path.duplicate(),p.body.travel.route_state])
		var stats: Dictionary=a._engine6.statistics()
		trace.append([stats.checksum,stats.snapshot_tick,a._engine6.host.campaign_roster(),state,work])
	check(trace.size()==180 and is_instance_valid(a._engine6),"native ticks complete")
	check(peak<=512 and total>0 and active_ticks>0,"active native specialist movement budget")
	check(path_seen.size()==assigned.size() and progress.size()==assigned.size(),"all controlled NPCs plan and move")
	check(a._engine6.statistics().legacy_ai_ticks==0,"no legacy AI takeover")
	var row={"fair":fair,"warmup":warmup,"assigned":assigned,"ticks":trace.size(),"peak":peak,"total":total,"active_ticks":active_ticks,"path_seen":path_seen.size(),"first_path":first_path.values(),"progress":progress.size(),"services":cover.fair_route_services,"waits":cover.fair_route_waits,"counts":ledger.snapshot(),"digest":digest(trace)}
	a.free()
	CombatEffects._profile_clock_usec=-1
	await process_frame
	return row

func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	for fair in [false,true]:
		var first:=await controlled_visit(fair)
		var second:=await controlled_visit(fair)
		rows.append([first,second])
		check(first==second,"independent arena repeat "+str(fair))
	var file:=FileAccess.open("user://engine6_native_movement_fairness.json",FileAccess.WRITE)
	if file==null:check(false,"evidence")
	else:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"rows":rows},"  "))
		file.close()
	print("NATIVE_MOVEMENT_FAIRNESS checks=",checks," failures=",failures," rows=",JSON.stringify(rows))
	quit(int(failures>0))
