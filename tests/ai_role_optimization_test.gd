extends SceneTree

const Fixture = preload("res://tests/crowd_spacing_test.gd")
const Profile = preload("res://battlefield/army/battle_performance.gd")
const ROLE := BattalionBattle.Role
const DT := 1.0/60.0
var fixture := Fixture.new()
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures<=30:
			printerr("FAIL ",label)

func test_wounds() -> void:
	var b: BattalionBattle = fixture.make_battle(false)
	b.individual.use_group_movement=true
	var a := fixture.add(b,ROLE.SHIELD,0,Vector2(700,600))
	var c := fixture.add(b,ROLE.RANGED,0,Vector2(740,600))
	var healer := fixture.add(b,ROLE.CLERIC,0,Vector2(650,600))
	healer.undead=false
	b._rebuild_grid(true)
	b._ai_targets_valid=true
	var clerics := b.clerics
	check(clerics.patient_candidates(b,0).is_empty(),"healthy roster excluded")
	var builds := clerics.wounded_cache_builds
	check(clerics.patient_candidates(b,0).is_empty() and clerics.wounded_cache_builds==builds and clerics.wounded_cache_hits>0,"same tick reuse")
	a.hp-=1
	check(clerics.patient_candidates(b,0)==[a],"damage adds patient same tick")
	a.hp-=1
	check(clerics.patient_candidates(b,0)==[a],"more damage retains patient")
	c.max_hp+=4
	check(clerics.patient_candidates(b,0)==[a,c],"max HP change adds patient in original order")
	a.hp=a.max_hp
	check(clerics.patient_candidates(b,0)==[c],"healed patient removed same tick")
	c.hp=0
	check(clerics.patient_candidates(b,0).is_empty(),"death invalidates wounded set")
	c.hp=c.max_hp-1
	check(clerics.patient_candidates(b,0)==[c],"revival invalidates wounded set")
	b._ai_targets_valid=false
	check(clerics.patient_candidates(b,0)==b.melee_targets(0),"outside authoritative target snapshot falls back")
	# Reserved or already dead patients are still filtered by the actual planner.
	b._rebuild_grid(true)
	b._ai_targets_valid=true
	clerics._find_patient(b,b.squads[healer.squad_index],healer,false,Vector2.ZERO)
	check(healer.heal_patient==c,"shared list selects living wounded patient")

func create_battle(optimized: bool, terrain: bool) -> BattalionBattle:
	var b: BattalionBattle=fixture.make_battle(false)
	b.individual.use_group_ai=optimized
	b.individual.use_group_movement=optimized
	b.rear_safety.reuse_point_queries=true
	b.rear_safety.use_group_pressure_clear=optimized
	b.cover.use_group_open_navigation=optimized
	b.skeleton_exact_skips=optimized
	b.skeleton_approaches.exact_skips=optimized
	b.cover.use_empty_query_skip=optimized
	var roles := [ROLE.SKELETON,ROLE.GIANT_SKELETON,ROLE.RANGED,ROLE.MAGE,ROLE.SHIELD,ROLE.CLERIC,ROLE.KNIGHT]
	for team in 2:
		for index in roles.size():
			var role: int=roles[index]
			var center := Vector2(1000+float(team)*470.0,570.0+float(index)*55.0)
			var count := 1 if role==ROLE.KNIGHT else (3 if role==ROLE.CLERIC else 6)
			b._add_squad(team,role,center,Vector2.ZERO,count,team==0)
			for i in count:
				var unit := b.squads[-1].soldiers[i]
				unit.position=center+Vector2((i%3)*26.0,floori(i/3.0)*32.0)
				unit.previous=unit.position
				# Enough HP to keep role comparison stable; healers have wounded targets.
				unit.max_hp=10000.0
				unit.hp=unit.max_hp-(float(i+1)*10.0 if i%2==0 else 0.0)
	if terrain:
		b.cover.ruins.append(b.cover.barriers.add_ruin(Vector2(1250,625),Vector2(1250,930)))
	return b

func mixed_trial(optimized: bool,terrain: bool,bullets: BulletField,diagnostic: bool=false) -> Dictionary:
	seed(20261209)
	var b:=create_battle(optimized,terrain)
	var profile=Profile.new() if diagnostic else null
	if diagnostic:
		profile.begin(1000.0)
		profile.start_usec-=3000000
		profile.campaign_detail=true
		profile.deep_ai=true
		b.performance=profile
	bullets.clear()
	var player := Vector2(-1100,-1100)
	var shots:=0
	var hits:=0
	var elapsed:=0.0
	for tick in 120:
		var before:=bullets._simulation.get_count()
		var started:=Time.get_ticks_usec()
		b.advance(DT,bullets,player,null,0.0)
		elapsed+=(Time.get_ticks_usec()-started)/1000.0
		shots+=maxi(0,bullets._simulation.get_count()-before)
		hits+=b.melee_impacts.size()
		b.collect_bodies(player)
		bullets.advance(DT,b.cover.barriers,b.collision_positions,false,b.collision_units,b.field,b.field,b.collision_radii,null,player,Callable(),b.collision_ids,b.collision_defensive_contributions)
		b.apply_damage(bullets.damage_by_body,bullets.absorbed,player,bullets.player_damage_by_body)
	var states:=[]
	for squad in b.squads:
		for unit in squad.soldiers:
			states.append([unit.position,unit.hp])
	if diagnostic:
		check(profile.ai_measured_ticks==120,"AI tick count independent of frames")
		for role in ["ally_giant_skeleton","enemy_giant_skeleton","ally_knight","enemy_knight","ally_ranged","enemy_cleric","ally_cleric"]:
			check(int(profile.ai_role_unit_ticks.get(role,0))>0,"role exposure "+role)
			var match_found:=false
			for label in profile.samples:
				if label.begins_with("ai_detail/"+role+"/"):
					match_found=true
					break
			check(match_found,"role timing "+role)
		for label in ["ai_detail/ally_cleric/detail_special_resurrect_total","ai_detail/enemy_cleric/detail_special_heal_total","ai_detail/ally_knight/detail_movement_knight","ai_detail/ally_ranged/detail_individual_fire","ai_detail/ally_giant_skeleton/detail_attack_melee_contact"]:
			check(profile.samples.has(label),"separate action scope "+label)
		var totals: Dictionary={}
		for label in profile.samples:
			if label.begins_with("ai_detail/") and label.contains("/ai_role_"):
				var total:=0.0
				for ms in profile.samples[label]:
					total+=ms
				totals[label]=total/120.0
		print("MIXED_ROLE_MS "+JSON.stringify(totals))
		b.performance=null
	var result: Dictionary={"states":states,"shots":shots,"hits":hits,"mean_ms":elapsed/120.0,"cache_builds":b.clerics.wounded_cache_builds,"cache_hits":b.clerics.wounded_cache_hits}
	bullets.clear()
	return result

func test_skeleton_queries() -> void:
	var b: BattalionBattle=fixture.make_battle(false)
	var from:=Vector2(1100,600)
	var to:=Vector2(1300,600)
	b.cover.use_empty_query_skip=true
	check(not b.cover.screened(from,to,1) and b.cover.firing_obstacle(from,to)==-1 and b.cover.walk_target(from,to)==to and b.cover.clear_travel(from,to,12.0),"empty geometry exact fast paths")
	b.cover.ruins.append(b.cover.barriers.add_ruin(Vector2(1200,500),Vector2(1200,700)))
	check(b.cover.screened(from,to,1) and b.cover.firing_obstacle(from,to)>=0 and not b.cover.clear_travel(from,to,12.0),"new obstacle still blocks immediately")
	var unit:=fixture.add(b,ROLE.SKELETON,0,Vector2(1000,600))
	var target:=fixture.add(b,ROLE.SKELETON,1,Vector2(1300,600))
	var grid:=b.skeleton_approaches
	grid.exact_skips=true
	grid.prepare(b,unit.squad_index)
	grid.reserve(b.clock,unit,unit.position)
	grid.reserve(b.clock,unit,unit.position)
	check(grid.reserved_points(target,[unit])==PackedVector2Array([unit.position]),"duplicate reservation preserves point")
	grid.reserve(b.clock,unit,unit.position+Vector2(5,0))
	check(grid.reserved_points(target,[unit])==PackedVector2Array([unit.position+Vector2(5,0)]),"changed reservation updates same cell")
	var ring:=grid.ring(b.clock,target,35.0)
	check(ring.size()==8 and grid.ring(b.clock,target,35.0)==ring and grid.group_hits==1,"shared ring reuses geometry")
	target.position+=Vector2(12,0)
	check(grid.ring(b.clock,target,35.0)!=ring,"moving target invalidates group ring")
	check(b.individual.group_min_targets==128 and not grid.group_posts,"unproven group ring stays off")
	if "--dev-maps" in OS.get_cmdline_user_args():
		var arena=load("res://battlefield/arena.tscn").instantiate()
		root.add_child(arena)
		arena.set_process(false)
		arena.set_physics_process(false)
		arena.unlocks.saves_enabled=false
		var menu=arena._development_maps
		check(menu!=null and not menu._war_deep_ai.button_pressed,"normal profile remains default")
		menu._war_deep_ai.button_pressed=true
		arena._start_war_options(200,"campaign_current",true,true)
		check(arena._combat_profile.deep_ai and arena._combat_profile.campaign_detail,"F10 deep checkbox reaches live war profiler")
		check(arena.battle.skeleton_exact_skips and not arena.battle.skeleton_approaches.group_posts,"validated exact paths default, group ring off")
		menu._war_deep_ai.button_pressed=false
		arena._start_war_options(200,"campaign_current",true,true)
		check(not arena._combat_profile.deep_ai and not arena._combat_profile.campaign_detail,"F10 normal recording clears diagnostic flags")
		root.get_node("GameSettings").end_benchmark()
		arena.free()

func run() -> void:
	test_wounds()
	test_skeleton_queries()
	var bullets:=BulletField.new()
	root.add_child(bullets)
	for terrain in [false,true]:
		var a:=mixed_trial(false,terrain,bullets)
		var b:=mixed_trial(true,terrain,bullets)
		print("MIXED_AB "+JSON.stringify({"terrain":terrain,"baseline_ms":a.mean_ms,"candidate_ms":b.mean_ms,"shots":[a.shots,b.shots],"hits":[a.hits,b.hits],"cache_builds":b.cache_builds,"cache_hits":b.cache_hits}))
		check(a.shots==b.shots and a.hits==b.hits,"attack counts preserved")
		check(a.states.size()==b.states.size(),"same roster")
		var different:=0
		for i in a.states.size():
			if not a.states[i][0].is_equal_approx(b.states[i][0]) or not is_equal_approx(a.states[i][1],b.states[i][1]):
				different+=1
		check(different==0,"position and HP parity terrain="+str(terrain)+" differences="+str(different))
		check(b.cache_hits>0,"multiple healers share wounded scan")
	mixed_trial(true,true,bullets,true)
	bullets.free()
	fixture.free()
	print("AI_ROLE_OPTIMIZATION checks=",checks," failures=",failures)
	quit(int(failures>0))
