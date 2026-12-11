extends SceneTree
const DT:=1.0/60.0
const LOC=DevelopmentMapMenu.Location
var checks:=0
var failures:=0
var a
var results: Array=[]
var state_rows: Array=[]
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		if failures<=12:printerr("FAIL ",label)
	return ok
func ticks(n: int) -> void:
	for i in n:a._physics_process(DT)
func native_ready() -> bool:
	for i in 720:
		if is_instance_valid(a._engine6):return true
		ticks(1)
	return false
func snapshot() -> Array:
	var b: BattalionBattle=a.battle
	var map: BattleStage=a._entry_map()
	var rows: Array=[b.clock,b.preparation_time,b._tick,str(b.counts),a.player_hp,a.barriers.mana[0],a.barriers.clock,map.deployment.pending(),b._rising.size(),b.resurrection_queue.running(),map.cleared,a._souls.balance,a.bullets.count,str(a.bodies[0]),a.field_boss.hp if a.field_boss!=null else -1]
	for order in b.squads:
		rows.append([order.team,order.role,order.count,order.state,str(order.center)])
		for u in order.soldiers:
			rows.append([u.hp,u.active,u.deployment_pending,str(u.position),str(u.previous),str(u.velocity),str(u.attack_direction),u.personal_plan_at,str(u.personal_goal),u.rise_until,str(u.skeleton.facing) if u.skeleton!=null else "",u.skeleton.swing_at if u.skeleton!=null else -INF])
	return rows
func trace_step(trace: Array,n: int) -> void:
	for i in n:
		ticks(1)
		var state:=snapshot()
		state_rows.append(state)
		trace.append(var_to_str(state).sha256_text())
func fixture(loc: int,control: bool) -> Dictionary:
	state_rows=[]
	a.transition_control=control
	a.phases.clear()
	a.entry_ticks=0
	a.script_army_ticks=0
	a.script_ticks_with_native=0
	a.shared_preparation_ticks=0
	a.test_move=Vector2.ZERO
	a.test_fire=false
	seed(61124)
	a.rng.seed=61124
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(loc)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	seed(61124)
	a.rng.seed=61124
	var trace: Array=[]
	var b: BattalionBattle=a.battle
	check(b.native_world._world_storage==null and b.native_skeletons._runtime_storage==null and b._legion_motion._solver==null,"no eager legacy solver allocation")
	check(b.can_advance_campaign_transition(),"ordinary transition eligible")
	# Deliberate diagnostic opt-in must not silently select the reduced path.
	b.native_skeletons.enabled=true
	check(not b.can_advance_campaign_transition(),"diagnostic excluded")
	b.native_skeletons.enabled=false
	if loc==LOC.LORD_DUEL:
		a.field_boss._pattern_rng.seed=422
		a.field_boss.blades.rng.seed=423
		var ready:=false
		for i in 720:
			if is_instance_valid(a._engine6):
				ready=true
				break
			trace_step(trace,1)
		check(ready,"duel staged arrival completes")
		if ready:
			a.field_boss.hp=0.0
			ticks(1)
			check(a._entry_map().cleared and not is_instance_valid(a._engine6),"duel terminal")
			trace_step(trace,60)
		check(a.phases.get("duel_deployment",0)>0 and a.phases.get("duel_settle",0)>0,"duel transition owners")
	else:
		trace_step(trace,20)
		a._begin_entry_combat()
		if check(native_ready(),"civilian native owner"):
			for u in a._engine6.records:
				if u.team==1:a._engine6.host.queue_command(1,a._engine6.ids_by_unit[u],100000,Vector2.RIGHT)
			ticks(1)
			check(not is_instance_valid(a._engine6) and a.battle.counts.y==0,"civilian handoff")
			trace_step(trace,30)
			var e:=InputEventKey.new()
			e.keycode=KEY_E
			e.physical_keycode=KEY_E
			e.pressed=true
			a._input(e)
			trace_step(trace,90)
			check(a._entry_map().cleared,"civilian E recruitment")
			a.test_move=Vector2.RIGHT
			trace_step(trace,30)
			a.test_move=Vector2.ZERO
		check(a.phases.get("civilian_follow",0)>0,"civilian transition owner")
	check(a.script_army_ticks==0 and a.script_ticks_with_native==0,"no rollback dispatcher")
	check(b.native_world._world_storage==null and b.native_skeletons._runtime_storage==null,"legacy runtime never allocated")
	var row: Dictionary={"states":state_rows,"location":loc,"control":control,"phases":a.phases.duplicate(),"entry_ticks":a.entry_ticks,"trace":trace,"counts":str(a.battle.counts),"hp":a.player_hp,"souls":a._souls.balance}
	b=null
	return row
func run() -> void:
	a=load("res://tests/engine6_transition_probe.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	await process_frame
	if a._development_maps==null:
		a.free()
		quit(2)
		return
	for loc in [LOC.FOREST_PATH,LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A,LOC.LORD_DUEL]:
		var control:=fixture(loc,true)
		var transition:=fixture(loc,false)
		var same: bool=control.trace==transition.trace
		var first_diff:=-1
		for i in mini(control.trace.size(),transition.trace.size()):
			if control.trace[i]!=transition.trace[i]:
				first_diff=i
				break
		print("TRANSITION_COMPARE ",loc," frames=",control.trace.size(),"/",transition.trace.size()," identical=",same," first_diff=",first_diff," phases=",transition.phases," entry_ticks=",transition.entry_ticks)
		var exact_prefix: int=control.trace.size() if loc==LOC.LORD_DUEL else 50
		check(control.trace.slice(0,exact_prefix)==transition.trace.slice(0,exact_prefix),"exact changed-phase trace "+str(loc))
		var aa: Dictionary={}
		if loc in [LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A]:
			aa=fixture(loc,true)
			var aa_diff:=-1
			for i in mini(aa.trace.size(),control.trace.size()):
				if aa.trace[i]!=control.trace[i]:
					aa_diff=i
					break
			print("CONTROL_REPEAT ",loc," first_diff=",aa_diff)
			check(aa.trace.slice(0,exact_prefix)==control.trace.slice(0,exact_prefix),"control exact prefix")
			if first_diff>=0:
				var c: Array=control.states[first_diff]
				var n: Array=transition.states[first_diff]
				for j in mini(c.size(),n.size()):
					if c[j]!=n[j]:
						print("FIRST_STATE_DIFF ",j," control=",c[j]," transition=",n[j])
						break
			check(aa.counts==control.counts and aa.hp==control.hp and aa.souls==control.souls,"control final invariants")
			aa.erase("states")
		check(control.counts==transition.counts and control.hp==transition.hp and control.souls==transition.souls,"terminal invariants")
		control.erase("states")
		transition.erase("states")
		results.append({"control":control,"transition":transition,"control_repeat":aa,"same":same,"first_diff":first_diff,"exact_prefix":exact_prefix})
	a.free()
	await process_frame
	var f:=FileAccess.open("user://engine6_transition_parity.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"results":results,"checks":checks,"failures":failures},"  "))
		f.close()
	else:failures+=1
	print("TRANSITION_PARITY checks=",checks," failures=",failures)
	quit(int(failures>0))
