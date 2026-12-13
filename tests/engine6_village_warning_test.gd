extends "res://tests/engine6_campaign_practice_parity_test.gd"
# Intent/route behavior and actual production specialist ownership. No
# alternate mode or direct native pursuit flags are installed by the test.
const S=VillageA.State
const J=VillageA.Job

func open_fixture(points: Array[Vector2],jobs: Array) -> VillageA:
	var v:=VillageA.new()
	var m:=BattleStage.new()
	m.battle=BattalionBattle.new()
	m.barriers=BarrierSystem.new()
	m.spells=BattleSpells.new()
	v.area=m
	m.recruitment_seed=44321
	m.battle.setup_gate_room(Rect2(0,0,1920,1080),m.barriers,m.spells)
	m.battle.cover.use_shared_navigation=true
	m.battle.cover.use_route_operation_budget=true
	m.battle.cover.use_fair_route_queue=true
	for i in points.size():v._spawn(points[i],jobs[i])
	return v

func step(v: VillageA,player: Vector2,n: int) -> void:
	for i in n:
		v.area.battle.clock+=1.0/60.0
		v.advance(player,1.0/60.0)

func policy_case() -> void:
	var v:=open_fixture([Vector2(350,500),Vector2(850,500),Vector2(1350,500)],[J.RESIDENT,J.RESIDENT,J.FARMER])
	var p:=v.civilians[0]
	var receiver:=v.civilians[1]
	step(v,Vector2(150,500),1)
	check(p.state==S.STARTLED and receiver.state==S.WORK and v.civilians[2].state==S.WORK,"local discovery only")
	var start:=p.body.position
	step(v,Vector2(150,500),70)
	print("WARNING_FIRST state=",p.state," target=",p.warn_target," moved=",p.body.position.distance_to(start))
	check(p.state==S.WARN and p.warn_target>=0 and p.body.position.distance_to(start)>10.0,"runner physically moves to a chosen unaware resident")
	var old_target:=p.warn_target
	v.civilians[old_target].body.hp=0.0
	step(v,Vector2(150,500),40)
	check(p.warn_target!=old_target and not v._warn_reserved.has(old_target),"dead target released")
	step(v,Vector2(150,500),1100)
	check(v.civilians[3-old_target].state!=S.WORK and v.warning_runner_deliveries>0,"warning spreads by movement")
	check(p.shelter_slot==-1 and p.state in [S.FLEE,S.CAUTIOUS],"no fixed shelter assignment")
	var near:=p.body.position
	step(v,near+Vector2(-120,0),120)
	check(p.body.position.distance_to(near)>20.0,"new threat causes renewed flight")
	check(v.safe_field.grow(2.0).has_point(p.body.position),"flight remains in playable field")
	if is_instance_valid(v.area.bullets):v.area.bullets.free()

func trace_warning(a,practice: bool) -> Dictionary:
	setup_mode(a,LOC.VILLAGE_A,practice)
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:break
		ticks(a,1)
	check(is_instance_valid(a._engine6) and not a._engine6_failed,"actual Village A native start")
	if not is_instance_valid(a._engine6):return {}
	var frames: Array=[]
	var v: VillageA=a.village
	var peak_warn:=0
	var peak_flee:=0
	var max_budget:=0
	var no_shelter:=true
	var no_duplicates:=true
	var moved:=false
	var safe:=true
	var peace:=true
	for i in 420:
		if not is_instance_valid(a._engine6) or a.player_hp<=0.0 or paused:break
		# Actual arena player input at the authored entrance, not state injection.
		a.test_move=Vector2.RIGHT if i<100 else Vector2.ZERO
		ticks(a,1)
		var state: Array=[]
		var warn:=0
		var flee:=0
		var targets: Dictionary={}
		for p in v.civilians:
			state.append([p.state,p.body.position,p.body.hp,p.goal,p.warn_target,p.shelter_slot])
			if p.body.hp<=0.0:continue
			if p.warn_target>=0:
				if targets.has(p.warn_target):no_duplicates=false
				targets[p.warn_target]=true
			if p.state==S.WARN:
				warn+=1
				moved=moved or p.body.position.distance_to(p.home)>12.0
			if p.state in [S.FLEE,S.CAUTIOUS]:flee+=1
			if VillageA.is_evacuating_job(p.job):
				no_shelter=no_shelter and p.shelter_slot==-1 and p.state not in [S.EVACUATE,S.SHELTER,S.RESIST]
				peace=peace and not p.melee.attack_enabled and p.melee.power==1.0 and p.body.max_hp==1.0
			if p.state in [S.WARN,S.FLEE,S.CAUTIOUS]:
				safe=safe and v.safe_field.grow(2.0).has_point(p.body.position)
		peak_warn=maxi(peak_warn,warn)
		peak_flee=maxi(peak_flee,flee)
		max_budget=maxi(max_budget,v.last_escape_work)
		frames.append([state,v.warning_deliveries,v.warning_runner_deliveries,v.warning_plans,v.warning_flee_plans,a._engine6.statistics().checksum])
	print("VILLAGE_WARNING mode=",practice," ticks=",frames.size()," warn=",peak_warn," flee=",peak_flee," plans=",v.warning_plans," deliveries=",v.warning_deliveries," runner=",v.warning_runner_deliveries," budget=",max_budget," hp=",a.player_hp)
	check(peak_warn>0 and moved,"actual map runners move")
	check(peak_flee>0 and v.warning_deliveries>0,"actual map warning and flight")
	check(no_shelter and peace,"noncombatants never use shelters or resist")
	check(no_duplicates,"unique target reservations")
	check(safe,"actual flight stays inside field")
	check(max_budget<=v.escape_operation_limit,"shared route work bound")
	check(a._engine6.statistics().legacy_ai_ticks==0,"native combat owner maintained")
	a.test_move=Vector2.ZERO
	return {"frames":frames}

func run() -> void:
	policy_case()
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a._campaign_unlocks=BattleUnlocks.new()
	a._campaign_unlocks.saves_enabled=false
	var normal:=trace_warning(a,false)
	var practice:=trace_warning(a,true)
	if normal!=practice and normal.has("frames") and practice.has("frames"):
		for i in mini(normal.frames.size(),practice.frames.size()):
			if normal.frames[i]!=practice.frames[i]:
				print("WARNING_DIFF tick=",i," normal metrics=",normal.frames[i].slice(1)," practice metrics=",practice.frames[i].slice(1))
				for j in normal.frames[i][0].size():
					if normal.frames[i][0][j]!=practice.frames[i][0][j]:
						print("WARNING_DIFF person=",j," normal=",normal.frames[i][0][j]," practice=",practice.frames[i][0][j])
						break
				break
	check(not normal.is_empty() and normal==practice,"equal actual warning trace for canonical and Practice")
	a.free()
	print("ENGINE6_VILLAGE_WARNING checks=",checks," failures=",failures)
	quit(int(failures>0))
