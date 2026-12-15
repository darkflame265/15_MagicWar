extends "res://tests/engine6_run_progression_test.gd"
const D=preload("res://battlefield/legion_deployment.gd")
const LOC=DevelopmentMapMenu.Location

func schedule_sample(n:int,reference:bool)->Dictionary:
	var b:=BattalionBattle.new()
	b.setup_gate_room(Rect2(0,0,1600,960),BarrierSystem.new(),BattleSpells.new())
	b.squads.clear()
	b.counts=Vector2i.ZERO
	b._add_squad(0,BattalionBattle.Role.SKELETON,Vector2(200,480),Vector2.ZERO,n,true)
	var d:=D.new()
	d.use_live_portal_release=true
	d.use_reference_timing=reference
	var player:=Vector2(500,480)
	d.stage(b,player,PackedVector2Array([Vector2(225,340),Vector2(225,620)]))
	d.start(0)
	var first:=-1
	var last:=-1
	var waves:=0
	var seen: Dictionary={}
	for i in range(1,1801):
		var t:=i/60.0
		var wave:=d.propose_live_wave(b,player,t,PackedVector3Array())
		if wave.is_empty():continue
		if first<0:first=i
		last=i
		waves+=1
		check(wave.size()<=d.portals.size()*D.LANES,"bounded wave")
		for j in wave.size():
			var unit: BattalionBattle.Soldier=wave[j][0]
			check(unit==d.queue[d.index+j] and unit.deployment_pending and not seen.has(unit),"unique pending queue member")
			seen[unit]=true
		check(d.commit_live_wave(wave,wave.size(),t,b),"commit unique prefix")
		if d.pending()==0:break
	check(d.pending()==0 and d.arrival_count==n and seen.size()==n,"unobstructed queue drains exactly once")
	return {"n":n,"first_ticks":first,"finish_ticks":last,"waves":waves,"probes":d.live_probes}

func actual_sample(loc:int,reference:bool)->Dictionary:
	a._start_development_map(loc)
	var map:BattleStage=a._entry_map()
	var d=map.deployment
	d.use_reference_timing=reference
	var staged:int=d.pending()
	a.player_hp=10000
	a.player_target.max_hp=10000
	for squad in a.battle.squads:
		for u in squad.soldiers:
			u.hp=10000
			u.max_hp=10000
	a.bodies[0]=Vector2(map.entry_safe_zone.end.x+32,map.entry_safe_zone.get_center().y)
	a.old_player=a.bodies[0]
	a._begin_entry_combat()
	var counts:Array[int]=[]
	var first:=-1
	var finished:=-1
	for i in range(1,301):
		a._physics_process(1.0/60.0)
		if first<0 and d.arrival_count>0:first=i
		if finished<0 and d.pending()==0:finished=i
		if i%60==0:counts.append(d.arrival_count)
	check(is_instance_valid(a._engine6) and a._engine6.statistics().legacy_ai_ticks==0,"same native owner throughout")
	check(d.arrival_count+d.pending()==staged and not d.march_enabled,"live queue accounting no muster")
	return {"staged":staged,"first_ticks":first,"finish_ticks":finished,"per_second":counts,"probes":d.live_probes,"blocked":d.live_blocked_probes,"yields":d.live_yield_requests}

func early_clear(loc:int)->void:
	a._start_development_map(loc)
	var map:BattleStage=a._entry_map()
	var d=map.deployment
	var staged:int=d.pending()
	a.player_hp=10000
	a.player_target.max_hp=10000
	a._input(key(KEY_4))
	check(a.weapons.volley.beam_rank==4,"actual key4")
	a._begin_entry_combat()
	a._physics_process(1.0/60.0)
	if not check(is_instance_valid(a._engine6) and not d.use_reference_timing,"production fast native owner"):return
	# Deterministic earliest-possible defeat: kill through C++ command queue,
	# before all allies emerge. Separate from the real beam firing fixture.
	for u in a._engine6.records:
		if u.team==1:
			check(a._engine6.host.queue_command(1,a._engine6.ids_by_unit[u],100000,Vector2.RIGHT),"queued lethal contact")
	# A human cleric can escape the first contact. A second actual
	# contact in the same tick tests reserve handoff without disabling escape.
	for u in a._engine6.records:
		if u.team==1 and u.field_role==BattalionBattle.Role.CLERIC:
			check(a._engine6.host.queue_command(1,a._engine6.ids_by_unit[u],100000,Vector2.RIGHT),"queued followup after cleric escape")
	a._physics_process(1.0/60.0)
	var start:float=a.battle.clock
	check(a.battle.counts.y==0,"actual enemy zero")
	check(not map.cleared and d.pending()>0,"has reserves at last kill")
	var ticks:=0
	while not map.cleared and ticks<60:
		a._physics_process(1.0/60.0)
		ticks+=1
	check(map.cleared and not is_instance_valid(a._engine6),"clear with pending reserve")
	check(a.battle.clock-start<=.5+1.0/60.0+.00001,"clear within half second plus tick")
	check(d.pending()==0 and d.arrival_count+d.live_carried_reserve==staged and d.live_carried_reserve>0,"every reserve preserved")
	var living:=0
	for squad in a.battle.squads:
		if squad.team==0:
			for u in squad.soldiers:
				if u.hp>0:living+=1
	check(living==staged+map.victory_recruits,"no reserve lost or duplicated")
	check(a._engine6_last_stats.get("exports",0)==1,"single export")
	print("FAST_EARLY_CLEAR ",loc," ticks=",ticks," staged=",staged," emerged=",d.arrival_count," carried=",d.live_carried_reserve," total=",living)

func actual_beam_clear()->void:
	a._start_development_map(LOC.LORD_HALL)
	a.rng.seed=20261212
	a.player_hp=10000
	a.player_target.max_hp=10000
	var map:BattleStage=a._entry_map()
	var d=map.deployment
	var staged:int=d.pending()
	a._input(key(KEY_4))
	a.bodies[0]=Vector2(map.entry_safe_zone.end.x+32,map.entry_safe_zone.get_center().y)
	a.old_player=a.bodies[0]
	a._begin_entry_combat()
	a.test_fire=false
	a._physics_process(1.0/60.0)
	var zero_tick:=-1
	var clear_tick:=-1
	var pending_at_zero:=-1
	for i in range(1,1801):
		if not is_instance_valid(a._engine6):break
		var nearest:=Vector2.INF
		var distance:=INF
		for u in a._engine6.records:
			if u.team!=1:continue
			var row:Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])
			if float(row[4])<=0:continue
			var p:Vector2=row[1]
			var sq:float=a.bodies[0].distance_squared_to(p)
			if sq<distance:
				distance=sq
				nearest=p
		a.test_fire=nearest.is_finite()
		a.test_aim=nearest if nearest.is_finite() else a.bodies[0]+Vector2.RIGHT
		a.test_move=a.bodies[0].direction_to(nearest) if nearest.is_finite() and distance>350.0*350.0 else Vector2.ZERO
		a._physics_process(1.0/60.0)
		if zero_tick<0 and a.battle.counts.y==0:
			zero_tick=i
			pending_at_zero=d.pending()
		if map.cleared:
			clear_tick=i
			break
	a.test_move=Vector2.ZERO
	a.test_fire=false
	check(a.weapons.growth._shots.count(BattleWeapons.Weapon.VOLLEY)>0,"real max beam fired")
	check(map.cleared and zero_tick>0 and clear_tick>=zero_tick,"real damage clears Hall")
	check(clear_tick-zero_tick<=31,"real beam victory bounded")
	check(d.pending()==0 and d.arrival_count+d.live_carried_reserve==staged,"real beam reserve accounting")
	print("FAST_BEAM_CLEAR ",JSON.stringify({"zero_tick":zero_tick,"clear_tick":clear_tick,"pending_at_zero":pending_at_zero,"staged":staged,"emerged":d.arrival_count,"carried":d.live_carried_reserve}))

func run()->void:
	if DisplayServer.get_name()!="headless":quit(2);return
	check(D.FIRST_WAVE_DELAY==.10 and D.WAVE_INTERVAL==.06 and D.LIVE_RETRY_INTERVAL==.05 and D.LIVE_YIELD_DELAY==.15,"fast constants")
	var d:=D.new()
	d.use_live_portal_release=true
	var b:=BattalionBattle.new()
	b.setup_gate_room(Rect2(0,0,1600,960),BarrierSystem.new(),BattleSpells.new())
	b.squads.clear()
	b.counts=Vector2i.ZERO
	b._add_squad(0,BattalionBattle.Role.SKELETON,Vector2(200,480),Vector2.ZERO,1,true)
	var p:=Vector2(225,340)
	d.stage(b,Vector2(500,480),PackedVector2Array([p]))
	d.start(0)
	check(not d.live_wave_due(.099) and d.live_wave_due(.10),"new first deadline")
	var blocked:=PackedVector3Array([Vector3(p.x,p.y,100)])
	check(d.propose_live_wave(b,Vector2(500,480),.12,blocked).is_empty(),"blocked mouth")
	check(not d.live_wave_due(.169) and d.live_wave_due(.17),"new retry deadline")
	check(not d.live_clearance_due(.269) and d.live_clearance_due(.271),"new yield deadline")
	check(not d.should_carry_live_reserve(1,0) and not d.should_carry_live_reserve(1.499,0) and d.should_carry_live_reserve(1.5,0),"absolute half second deadline")
	check(not d.should_carry_live_reserve(2,1) and not d.should_carry_live_reserve(3,0) and d.should_carry_live_reserve(3.5,0),"reset if enemies return")
	var wave:=d.propose_live_wave(b,Vector2(500,480),.3,PackedVector3Array())
	check(not wave.is_empty(),"unblocked proposal")
	if not wave.is_empty():
		check(d.commit_live_wave(wave,0,.3,b) and d.pending()==1 and not d.live_clearance_points.is_empty(),"native rejection also requests clearance")
	for n in [30,70,100,200]:
		var old:=schedule_sample(n,true)
		var fast:=schedule_sample(n,false)
		check(fast.first_ticks<old.first_ticks and fast.finish_ticks<old.finish_ticks,"faster unobstructed schedule")
		print("FAST_SCHEDULE ",JSON.stringify({"old":old,"new":fast}))
	a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	for loc in [LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL]:
		var old:=actual_sample(loc,true)
		var fast:=actual_sample(loc,false)
		check(old.staged==fast.staged and fast.first_ticks<old.first_ticks,"same roster and earlier first release")
		print("FAST_ACTUAL ",JSON.stringify({"loc":loc,"old":old,"new":fast}))
		early_clear(loc)
	actual_beam_clear()
	a.free()
	await process_frame
	print("FAST_DEPLOYMENT checks=",checks," failures=",failures)
	quit(int(failures>0))
