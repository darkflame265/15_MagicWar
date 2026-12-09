extends SceneTree
const LOC=DevelopmentMapMenu.Location
const ROLE=BattalionBattle.Role
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func test_native() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3,4])
	var points:=PackedVector2Array([Vector2(120,120),Vector2(700,120),Vector2(120,300),Vector2(700,300)])
	var facings:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.RIGHT,Vector2.LEFT])
	# Current HP must not be reset on upload, and all normal roles include
	# the two newly supported melee archetypes.
	var meta:=PackedFloat64Array([0,ROLE.GIANT_SKELETON,0,0,1,80,26,37,1,1,1,ROLE.KNIGHT,1,0,0,96,20,96,1,1,0,ROLE.CLERIC,2,0,1,12,14,12,1,1,1,ROLE.RANGED,3,0,0,12,14,12,1,1])
	check(h.setup(ids,points,facings,meta,Rect2(0,0,900,600),false,false,true,true),"native mixed roster setup")
	check(h.configure_terrain(PackedVector2Array(),true,true,true),"empty terrain legal")
	h.campaign_sync()
	check(h.campaign_unit(1)[4]==37.0,"current health imported")
	check(h.campaign_player_init(Vector2(400,400),17.0,14.0),"player init")
	check(h.queue_command(1,1,6.0,Vector2.LEFT),"native hit command")
	check(h.request_tick(),"native advance")
	h.campaign_sync()
	check(h.campaign_unit(1)[4]==31.0 and h.frame_info().player_hp==17.0,"native HP authority")
	var events:=h.campaign_events()
	check(events.size()>0 and events[0][0]==1 and events[0][2]==1,"ordered damage event")
	check(h.campaign_events().is_empty(),"events drained exactly once")
	check(h.queue_command(1,2,999.0,Vector2.RIGHT),"native lethal hit")
	h.request_tick()
	h.campaign_sync()
	check(h.campaign_unit(2)[4]==0.0 and not h.campaign_unit(2)[5],"native death state")
	events=h.campaign_events()
	var deaths:=0
	for event: Array in events:
		if event[0]==2 and event[2]==2:
			deaths+=1
	check(deaths==1,"one native death event")
	check(h.campaign_roster().size()==4,"stage boundary full export")
	check(h.statistics().campaign and h.statistics().completed==2,"native ticks")
	check(h.campaign_unit_stats(1,160.0,1.2,1.1),"item stat command")
	h.request_tick()
	h.campaign_sync()
	check(is_equal_approx(h.campaign_unit(1)[4],62.0),"native item health ratio preserved")
	h.shutdown()
	# The legacy host API still accepts the original seven-column format.
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(100,100)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([0,ROLE.SKELETON,0,0,1,10,14]),Rect2(0,0,600,600),false,false,true),"Engine5 compatibility")
	h.shutdown()

func test_sentry() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2])
	var points:=PackedVector2Array([Vector2(250,300),Vector2(250,400)])
	var facings:=PackedVector2Array([Vector2.RIGHT,Vector2.RIGHT])
	var meta:=PackedFloat64Array([1,ROLE.SENTRY,0,0,0,19,14,19,1,1,-1,0,0,1,ROLE.SENTRY,1,0,0,19,14,19,1,1,-1,0,0])
	check(h.setup(ids,points,facings,meta,Rect2(0,0,900,700),false,false,true,true),"sentry metadata setup")
	check(h.campaign_player_init(Vector2(350,300),20.0,14.0),"sentry player target")
	for i in 15:
		h.request_tick()
		h.campaign_sync()
	check(h.frame_info().player_hp==20.0,"sentry windup does not damage player")
	check(h.campaign_unit(1)[1].distance_to(points[0])<1.0,"sentry holds during windup")
	for i in 24:
		h.request_tick()
		h.campaign_sync()
	check(h.frame_info().player_hp==16.0,"sentry dash hits once for four")
	check(h.campaign_unit(2)[1].distance_to(points[1])<1.0,"only one sentry engages")
	# Player leaves the leash while the first guard returns to its post.
	h.campaign_player_body(Vector2(700,650),14.0,false)
	for i in 180:
		h.request_tick()
		h.campaign_sync()
	check(h.campaign_unit(1)[1].distance_to(points[0])<20.0,"sentry returns to guard post")
	check(h.frame_info().player_hp==16.0,"no repeat damage outside leash")
	h.shutdown()

func start_map(arena,loc: int,loot: int=1) -> void:
	arena._development_maps._campaign_ai.select(5)
	arena._development_maps._loot_count.select(loot)
	arena._start_development_map(loc)
	arena.set_process(false)
	arena.set_physics_process(false)
	arena._active_map().begin_combat(arena.bodies[0])
	for i in 720:
		if is_instance_valid(arena._engine6) or arena._engine6_failed:
			break
		arena._physics_process(1.0/60.0)
	check(is_instance_valid(arena._engine6) and not arena._engine6_failed,"native actual map starts "+str(loc))
	check(arena._active_map().deployment.pending()==0,"ordinary deployment before import")
	if not is_instance_valid(arena._engine6):
		return
	var tick: int=arena.battle._tick
	for i in 60:
		if paused or not is_instance_valid(arena._engine6):
			break
		arena._physics_process(1.0/60.0)
	check(is_instance_valid(arena._engine6) and arena.battle._tick==tick,"legacy combat loop not executed "+str(loc))
	if is_instance_valid(arena._engine6):
		var s: Dictionary=arena._engine6.statistics()
		check(s.imports==1 and s.exports==0 and s.completed>0 and s.legacy_ai_ticks==0,"one import, no per-tick export")
		arena._process(1.0/60.0)
		print("ENGINE6_MAP ",loc," ",s.completed," units=",s.roster_size," legacy_ticks=",s.legacy_ai_ticks)

func run() -> void:
	test_native()
	test_sentry()
	var arena=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_process(false)
	arena.set_physics_process(false)
	arena.unlocks.saves_enabled=false
	for loc in [LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL]:
		start_map(arena,loc)
	# Force a real native death through the same core that owns HP.
	start_map(arena,LOC.LORD_GATE,2)
	if not is_instance_valid(arena._engine6):
		arena.free()
		quit(1)
		return
	var map=arena._active_map()
	var old_balance: int=arena._souls.balance
	check(arena._loot_carriers.carriers.size()==1,"forced loot carrier retained")
	if not arena._loot_carriers.carriers.is_empty():
		var carrier: BattalionBattle.Soldier=arena._loot_carriers.carriers[0]
		var id: int=arena._engine6.ids_by_unit[carrier]
		arena._engine6.host.queue_command(1,id,100000.0,Vector2.RIGHT)
		arena._physics_process(1.0/60.0)
		check(arena._loot_reward_open and paused,"native death opens original rare loot UI")
		check(arena._souls.balance>old_balance,"native enemy death awards souls")
		if not arena._items.pending.is_empty():
			arena._choose_artifact(arena._items.pending[0])
		check(arena._items.owned.size()==1 and not paused,"original item selection resumes native core")
	var expected:=0
	for unit: BattalionBattle.Soldier in arena._engine6.records:
		if unit.team==1:
			if unit.recruitable_after_defeat and not unit.undead:
				expected+=1
			arena._engine6.host.queue_command(1,arena._engine6.ids_by_unit[unit],100000.0,Vector2.RIGHT)
	for i in 120:
		if map.cleared:
			break
		arena._physics_process(1.0/60.0)
	check(map.cleared and not is_instance_valid(arena._engine6),"native victory releases combat owner")
	check(map.victory_recruits==expected,"native deaths use original recruit rules")
	check(arena._engine6_last_stats.imports==1 and arena._engine6_last_stats.exports==1 and arena._engine6_last_stats.legacy_ai_ticks==0,"single final export and no duplicate AI")
	var recruits: int=map.victory_recruits
	map.recruit_fallen_enemies(arena.bodies[0])
	check(map.victory_recruits==recruits,"no double recruit")
	arena._activate_village_from(map,LordGate.new(true),LordGate.INTERIOR_START)
	check(arena._engine6_selected and arena._active_map()!=map,"actual next campaign stage retains selection")
	arena._active_map().begin_combat(arena.bodies[0])
	for i in 720:
		if is_instance_valid(arena._engine6) or arena._engine6_failed:
			break
		arena._physics_process(1.0/60.0)
	check(is_instance_valid(arena._engine6),"next stage imports survivor roster")
	arena._development_maps._campaign_ai.select(5)
	arena._start_development_map(LOC.LORD_DUEL)
	check(not arena._engine6_wants_map() and not is_instance_valid(arena._engine6),"unsupported boss remains explicit legacy")
	arena._development_maps._campaign_ai.select(0)
	arena._start_development_map(LOC.LORD_COURTYARD)
	check(not arena._engine6_selected and not is_instance_valid(arena._engine6),"legacy selection restored")
	arena.free()
	print("ENGINE6_CAMPAIGN checks=",checks," failures=",failures)
	quit(int(failures>0))
