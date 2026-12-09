extends SceneTree
const Fixture = preload("res://tests/crowd_spacing_test.gd")
const ROLE := BattalionBattle.Role
const DT := 1.0/60.0
var fixture := Fixture.new()
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=20:
			printerr("FAIL ",label)

func prepare(b: BattalionBattle) -> void:
	b.individual.prepare(b,Vector2(-1100,-1100),0.0)
	b._rebuild_grid(true)
	b._ai_targets_valid=true
	b.individual.begin_group_phase(0)

func compare_targets(b: BattalionBattle,units: Array[BattalionBattle.Soldier],melee: bool) -> void:
	for u in units:
		var expected: CombatTarget
		var actual: CombatTarget
		b.individual.use_group_ai=false
		if melee:
			expected=u.skeleton._choose_target(u,b.melee_targets(1))
		else:
			expected=b.individual._choose_target_impl(b,u)
		b.individual.use_group_ai=true
		if melee:
			var enemies := b.melee_targets(1)
			var candidates: Array[CombatTarget] = b.individual.group_candidates(b,u,enemies,true)
			actual=u.skeleton._choose_target(u,candidates)
		else:
			actual=b.individual._choose_target_impl(b,u)
		check(actual==expected,"exact target parity "+str(u.field_role))

func make_fixture(n: int,enabled: bool,stagger: bool,terrain: bool=false) -> BattalionBattle:
	var b: BattalionBattle = fixture.make_battle(false)
	b.individual.use_group_ai=enabled
	b.individual.group_fire_stagger=stagger
	var roles := [ROLE.SKELETON,ROLE.RANGED,ROLE.MAGE]
	# Actual squads, contiguous teams; no synthetic singleton-per-unit overhead.
	for team in 2:
		var count := floori(n*0.5) if team==0 else n-floori(n*0.5)
		var remaining: int = count
		var group := 0
		while remaining>0:
			var amount := mini(10,remaining)
			var center := Vector2(1100.0+float(team)*360.0,800.0+float(group%12)*40.0)
			b._add_squad(team,roles[group%3],center,Vector2.ZERO,amount,team==0)
			for i in amount:
				var u := b.squads[-1].soldiers[i]
				u.position=center+Vector2(float(i%5)*20.0,floori(i/5.0)*20.0)
				u.previous=u.position
				u.hp=1000000.0
				u.max_hp=u.hp
			group+=1
			remaining-=amount
	if terrain:
		b.cover.ruins.append(b.cover.barriers.add_ruin(Vector2(1290,830),Vector2(1290,930)))
	return b

func trial(n: int,enabled: bool,stagger: bool,ticks: int,bullets: BulletField,terrain: bool=false, movement: bool=false,native_motion: bool=false, threshold: int=128, skeleton_exact: bool=false, shared_posts: bool=false) -> Dictionary:
	var b := make_fixture(n,enabled,stagger,terrain)
	b.individual.group_min_targets=threshold
	b.skeleton_approaches.exact_skips=skeleton_exact
	b.skeleton_approaches.group_posts=shared_posts
	b.skeleton_exact_skips=skeleton_exact
	b.cover.use_empty_query_skip=skeleton_exact
	b.individual.use_group_movement=movement
	b.use_campaign_native_motion=native_motion
	b.cover.use_group_open_navigation=movement
	b.rear_safety.use_group_pressure_clear=movement
	var samples := PackedFloat64Array()
	var melee_hits := 0
	var shot_count := 0
	var damage := Vector2.ZERO
	var units: Array[BattalionBattle.Soldier] = []
	for squad in b.squads:
		units.append_array(squad.soldiers)
	var player := Vector2(-1100,-1100)
	bullets.clear()
	for tick in ticks+60:
		if tick==60:
			for u in units:
				u.hp=u.max_hp
			melee_hits=0
			shot_count=0
			b.individual.candidate_checks=0
			b.individual.group_melee_checks=0
			b.individual.group_builds=0
			b.individual.group_hits=0
			b.individual.group_candidates_saved=0
			b.individual.group_build_checks=0
			b.individual.group_index_entries=0
		var count_before := bullets._simulation.get_count()
		var started := Time.get_ticks_usec()
		b.advance(DT,bullets,player,null,0.0)
		var elapsed := Time.get_ticks_usec()-started
		if tick>=60:
			samples.append(elapsed/1000.0)
			melee_hits+=b.melee_impacts.size()
			shot_count+=maxi(0,bullets._simulation.get_count()-count_before)
		# Keep the real projectile collision and damage path outside timed AI.
		b.collect_bodies(player)
		bullets.advance(DT,b.cover.barriers,b.collision_positions,false,b.collision_units,b.field,b.field,b.collision_radii,null,player,Callable(),b.collision_ids,b.collision_defensive_contributions)
		b.apply_damage(bullets.damage_by_body,bullets.absorbed,player,bullets.player_damage_by_body)
	var alive := 0
	for u in units:
		if u.hp>0.0 and u.active:
			alive+=1
		damage[u.team]+=u.max_hp-u.hp
	var sum := 0.0
	for v in samples:
		sum+=v
	samples.sort()
	var record := {"n":n,"enabled":enabled,"stagger":stagger,"terrain":terrain,"alive":alive,"melee_hits":melee_hits,"shots":shot_count,"ally_damage_taken":damage.x,"enemy_damage_taken":damage.y,"mean_ms":sum/samples.size(),"p95_ms":samples[floori((samples.size()-1)*0.95)],"p99_ms":samples[floori((samples.size()-1)*0.99)],"candidate_checks":b.individual.candidate_checks,"melee_checks":b.individual.group_melee_checks,"group_build_checks":b.individual.group_build_checks,"group_index_entries":b.individual.group_index_entries,"group_builds":b.individual.group_builds,"group_hits":b.individual.group_hits,"saved":b.individual.group_candidates_saved,"fire_offsets":b.individual.group_fire_offsets,"movement":movement,"neighbor_skips":b.individual.movement_neighbor_skips,"cooldown_skips":b.individual.movement_cooldown_skips,"clear_queries":b.individual.movement_clear_queries,"clear_pressure":b.rear_safety.group_clear_skips,"native_motion":native_motion,"native_steps":b.campaign_native_steps,"native_stationary_skips":b.campaign_native_stationary_skips,"native_open_steps":b.campaign_native_open_steps,"native_squad_batches":b.individual.squad_motion_batches,"native_squad_queries":b.individual.squad_motion_queries}
	record["shared_posts"]=shared_posts
	record["post_builds"]=b.skeleton_approaches.group_builds
	record["post_hits"]=b.skeleton_approaches.group_hits
	bullets.clear()
	return record

func run() -> void:
	var b: BattalionBattle = fixture.make_battle(false)
	var archers: Array[BattalionBattle.Soldier] = []
	var mages: Array[BattalionBattle.Soldier] = []
	var weak: Array[BattalionBattle.Soldier] = []
	for i in 24:
		archers.append(fixture.add(b,ROLE.RANGED,0,Vector2(390+i%6*12,390+floori(i/6.0)*12)))
		mages.append(fixture.add(b,ROLE.MAGE,0,Vector2(390+i%6*12,390+floori(i/6.0)*12)))
		weak.append(fixture.add(b,ROLE.SKELETON,0,Vector2(390+i%6*12,390+floori(i/6.0)*12)))
	for i in 144:
		fixture.add(b,ROLE.SHIELD if i%3==0 else ROLE.RANGED,1,Vector2(700+i%12*230,380+floori(i/12.0)*180))
	prepare(b)
	compare_targets(b,archers,false)
	compare_targets(b,mages,false)
	compare_targets(b,weak,true)
	check(b.individual.group_hits>0 and b.individual.group_candidates_saved>0,"candidate sharing actually reduces inspections")
	var source := b.individual._targets[1]
	var witness: CombatTarget = b.individual._group_plans[b.individual._group_key(archers[0])].witness
	witness.hp=0.0
	var fallback_before := b.individual.group_fallbacks
	compare_targets(b,archers,false)
	check(b.individual.group_fallbacks>fallback_before,"dead witness invalidates bound")
	b.cover.ruins.append(b.cover.barriers.add_ruin(Vector2(550,340),Vector2(550,600)))
	prepare(b)
	compare_targets(b,archers,false)
	compare_targets(b,mages,false)
	check(b.individual._group_indices[0].source.is_empty(),"terrain ranged index intentionally skipped")
	b.individual.begin_group_phase(1)
	check(b.individual._group_plans.is_empty(),"opposing team block clears cache")
	# Stable 60 Hz offsets never exceed five ticks.
	var buckets := {}
	for u in archers:
		var offset := IndividualCombat.initial_fire_offset(u)
		check(offset>=0.0 and offset<=5.0/60.0 and offset==IndividualCombat.initial_fire_offset(u),"bounded deterministic offset")
		buckets[roundi(offset*60.0)]=true
	check(buckets.size()==6,"all six phases used")
	var bullets := BulletField.new()
	root.add_child(bullets)
	var base := trial(300,false,false,300,bullets)
	var group := trial(300,true,false,300,bullets)
	print("GROUP_TEST_AB "+JSON.stringify({"base":base,"group":group}))
	check(base.alive==300 and group.alive==300,"fixed live roster")
	check(base.shots>0 and group.shots>=base.shots*0.95 and group.shots<=base.shots*1.05,"ranged fire cadence preserved")
	check(group.melee_hits>=base.melee_hits*0.95,"melee participation preserved")
	check(group.enemy_damage_taken>=base.enemy_damage_taken*0.95 and group.ally_damage_taken>=base.ally_damage_taken*0.95,"actual projectile and melee damage")
	check(group.group_hits>0,"live candidate sharing")
	var small_base := trial(100,false,false,300,bullets)
	var phased := trial(100,true,true,300,bullets)
	check(phased.fire_offsets>0 and phased.shots>=small_base.shots*0.90,"optional stagger fires and retains cadence")
	check(phased.group_builds==0 and phased.group_index_entries==0,"small battles skip candidate index")
	var terrain_base := trial(300,false,false,180,bullets,true)
	var terrain_group := trial(300,true,false,180,bullets,true)
	print("GROUP_TERRAIN_AB "+JSON.stringify({"base":terrain_base,"group":terrain_group}))
	check(terrain_base.alive==300 and terrain_group.alive==300,"terrain fixed roster")
	check(terrain_group.shots>=terrain_base.shots*0.95 and terrain_group.melee_hits>=terrain_base.melee_hits*0.95,"terrain attack output")
	check(terrain_group.enemy_damage_taken>=terrain_base.enemy_damage_taken*0.95 and terrain_group.ally_damage_taken>=terrain_base.ally_damage_taken*0.95,"terrain damage")
	# Verify the stagger never extends the ongoing cooldown; real fire path.
	var cadence: BattalionBattle = fixture.make_battle(false)
	cadence.individual.group_fire_stagger=true
	cadence._add_squad(0,ROLE.RANGED,Vector2(500,500),Vector2.ZERO,6,true)
	var order := cadence.squads[-1]
	var u := order.soldiers[5]
	var aim := Vector2(800,500)
	var offset := IndividualCombat.initial_fire_offset(u)
	cadence.clock=1.0
	cadence.advance_mobile_fire(order,u,aim,700.0,bullets)
	check(offset>0.0 and u.group_fire_started and is_equal_approx(u.shot_ready_at,1.0+offset) and u.mobile_warning==null,"first phase delay")
	cadence.clock=u.shot_ready_at
	cadence.advance_mobile_fire(order,u,aim,700.0,bullets)
	check(u.mobile_warning!=null,"first windup begins after offset")
	cadence.clock=u.mobile_warning.launch_at
	cadence.advance_mobile_fire(order,u,aim,700.0,bullets)
	check(is_equal_approx(u.shot_ready_at,cadence.clock+SoldierFire.interval(false)/cadence.item_attack_speed(u)),"original cooldown after first shot")
	cadence.clock=u.shot_ready_at
	cadence.advance_mobile_fire(order,u,aim,700.0,bullets)
	check(u.mobile_warning!=null and cadence.individual.group_fire_offsets==1,"next windup has no additional offset")
	bullets.clear()
	if "--dev-maps" in OS.get_cmdline_user_args():
		var arena = load("res://battlefield/arena.tscn").instantiate()
		root.add_child(arena)
		arena.set_process(false)
		arena.set_physics_process(false)
		var menu = arena._development_maps
		check(menu!=null,"F10 exists")
		if menu!=null:
			check(menu._group_ai.button_pressed and not menu._group_fire.button_pressed,"validated group AI on; fire stagger off")
			menu._group_ai.button_pressed=true
			menu._group_fire.button_pressed=true
			check(arena.battle.individual.use_group_ai and arena.battle.individual.group_fire_stagger,"F10 enables both")
			arena._start_development_map(DevelopmentMapMenu.Location.LORD_DUEL)
			check(arena.battle.individual.use_group_ai and arena.battle.individual.group_fire_stagger,"stage switch preserves flags")
			menu._group_ai.button_pressed=false
			menu._group_fire.button_pressed=false
			check(not arena.battle.individual.use_group_ai and not arena.battle.individual.group_fire_stagger,"F10 disables")
		arena.free()
	bullets.free()
	fixture.free()
	print("GROUP_AI checks=",checks," failures=",failures)
	quit(int(failures>0))
