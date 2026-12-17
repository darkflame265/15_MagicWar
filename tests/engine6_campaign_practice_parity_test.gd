extends "res://tests/engine6_practice_pressure_test.gd"
# Real F10 menu path vs normal campaign entry with identical checkpoint inputs.
# The full unmodified forward route is separately required by the strict gate.
const Route=preload("res://battlefield/campaign_route.gd")
const Start=preload("res://battlefield/diagnostics/practice_start.gd")

func setup_mode(a,loc: int,practice: bool) -> void:
	seed(90201)
	a._recruitment_session_seed=4444
	a.test_move=Vector2.ZERO
	a.test_fire=false
	if practice:
		a._development_maps.map_selected.emit(loc)
	else:
		a._close_development_maps()
		a._start_campaign_run(LOC.CAMPAIGN,false,true) # compare battle checkpoints, not the noncombat prefix
		if loc!=LOC.FOREST_PATH:
			var snapshot:=Start.build(loc)
			# Seed an identical survivor input on the normal source, then
			# exercise the actual transfer, not a direct native fixture.
			for group in snapshot.roster:
				group.entry=a.bodies[0]
			a.battle.deploy_survivors(snapshot.roster,PackedInt32Array([0,0,0,0,0]))
			a._souls.grant(snapshot.souls)
			a._recruitment_stage_index=Route.ordinal(loc)
			a._enter_campaign_stage(a.forest.area,loc)
	a.set_process(false)
	a.set_physics_process(false)
	check(a._practice==practice,"mode "+str(loc)+" "+str(practice))
	check(a._campaign_location()==loc,"canonical location "+str(loc))
	check(a._engine6_selected and a._run_progression_active(),"same engine and progression "+str(loc))
	var contract:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tools/engine6_content_contract.json"))
	var name:String=LOC.keys()[loc]
	var registration:Array=contract.stages.filter(func(row:Dictionary)->bool:return row.id==name)
	check(registration.size()==1,"registered native stage "+name)
	if registration.size()==1:
		var actual:String=BattleStage.NativeCombatMode.keys()[a._entry_map().native_combat_mode]
		check(actual==registration[0].native_mode and a._engine6_wants_map(),"runtime native capability "+name)
	if practice:
		check(not a.unlocks.saves_enabled and a.unlocks!=a._campaign_unlocks,"isolated Practice profile")
	if a.field_boss!=null:
		a.field_boss._pattern_rng.seed=1201
		a.field_boss.blades.rng.seed=1202

func initial(a) -> Array:
	var m: BattleStage=a._entry_map()
	var b: BattalionBattle=a.battle
	var result: Array=[a._campaign_location(),b.field,a.bodies[0],a.player_hp,a.player_target.max_hp,a.barriers.mana[0],a.weapons.selected,
		a._souls.balance,a.run_items.owned.duplicate(),m.recruitment_seed,m.deployment.pending(),m.deployment.use_live_portal_release,
		m.deployment.use_portal_march,m.entry_safe_zone,b.counts,b.wards.enabled,b.individual.group_fire_stagger,a._next_village_is_boss(),
		a._forward_destination(0),Route.reward_at(a._campaign_location()),b.cover.solid_footprints.duplicate()]
	for squad in b.squads:
		for u in squad.soldiers:
			result.append([u.team,u.field_role,u.hp,u.max_hp,u.position,u.active,u.deployment_pending,u.undead,u.army_rank])
	return result

func trace(a,loc: int,practice: bool) -> Dictionary:
	setup_mode(a,loc,practice)
	var before:=initial(a)
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:break
		ticks(a,1)
	if not is_instance_valid(a._engine6):
		check(false,"native start "+str(loc))
		return {"before":before,"frames":[]}
	var frames: Array=[]
	var rear:=Vector2.INF
	for i in 120:
		if not is_instance_valid(a._engine6) or a.player_hp<=0.0:break
		if i==30 and loc in [LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL]:
			rear=target_point(a)
			if rear.is_finite():
				a.bodies[0]=rear
				a.old_player=rear
				a.player_target.position=rear
				a.player_velocity=Vector2.ZERO
		a.test_move=Vector2.DOWN if i>=60 and i<90 else Vector2.ZERO
		a.test_fire=i>=60
		a.test_aim=a.bodies[0]+Vector2.RIGHT*300
		ticks(a,1)
		if not is_instance_valid(a._engine6):break
		var f: Dictionary=a._engine6.host.frame_info()
		frames.append([a._engine6.statistics().checksum,f,a.bodies[0],a.player_hp,a.barriers.mana[0],a._entry_map().deployment.pending(),
			a._engine6.host.campaign_roster(),a.battle.pursuit_enabled,a._engine6.statistics().legacy_ai_ticks,
			a.field_boss.hp if a.field_boss!=null else -1.0])
	check(frames.size()>0,"native frames collected "+str(loc))
	check(a.script_ticks_with_native==0,"no alternate AI "+str(loc))
	a.test_move=Vector2.ZERO
	a.test_fire=false
	return {"before":before,"frames":frames,"rear":rear}

func run() -> void:
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a._campaign_unlocks=BattleUnlocks.new()
	a._campaign_unlocks.saves_enabled=false
	check(a._development_maps!=null,"actual F10 menu")
	if a._development_maps==null:
		a.free()
		quit(1)
		return
	var menu_locations: Array=[]
	for loc in range(LOC.FOREST_PATH,LOC.WAR_TEST):menu_locations.append(loc)
	check(Route.ORDER==menu_locations and a._development_maps._buttons.size()==menu_locations.size()+1,"every F10 map belongs to the single route")
	for loc in Route.ORDER:
		var normal:=trace(a,loc,false)
		var practice:=trace(a,loc,true)
		var same_start: bool=normal.before==practice.before
		var same_frames: bool=normal.frames==practice.frames
		if not same_start:
			for i in mini(normal.before.size(),practice.before.size()):
				if normal.before[i]!=practice.before[i]:
					print("START_DIFF map=",loc," index=",i," normal=",normal.before[i]," practice=",practice.before[i])
					break
		if not same_frames:
			for i in mini(normal.frames.size(),practice.frames.size()):
				if normal.frames[i]!=practice.frames[i]:
					print("FRAME_DIFF map=",loc," tick=",i," normal checksum=",normal.frames[i][0]," practice checksum=",practice.frames[i][0])
					break
		print("CAMPAIGN_PRACTICE_PARITY map=",loc," start=",same_start," frames=",normal.frames.size(),"/",practice.frames.size()," exact=",same_frames)
		check(same_start,"equal checkpoint initialization "+str(loc))
		check(same_frames and normal.frames.size()==120,"equal native execution "+str(loc))
	a.free()
	print("ENGINE6_CAMPAIGN_PRACTICE_PARITY checks=",checks," failures=",failures)
	quit(int(failures>0))
