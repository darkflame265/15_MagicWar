extends SceneTree
const Fixture = preload("res://tests/crowd_spacing_test.gd")
const Group = preload("res://tests/group_ai_test.gd")
const Profile = preload("res://battlefield/army/battle_performance.gd")
const ROLE := BattalionBattle.Role
const DT := 1.0/60.0
var fixture := Fixture.new()
var group := Group.new()
var checks := 0
var failures := 0
func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func boss_trial(n: int,enabled: bool,ticks: int,bullets: BulletField,diagnostic: bool=false,native_motion: bool=false,crowd: bool=false,squad_size: int=10) -> Dictionary:
	var b: BattalionBattle = fixture.make_battle(crowd)
	b.individual.use_group_ai=true
	b.use_campaign_native_motion=native_motion
	b.individual.use_group_movement=enabled
	b.cover.use_group_open_navigation=enabled
	b.rear_safety.reuse_point_queries=true
	b.rear_safety.use_group_pressure_clear=enabled
	var units: Array[BattalionBattle.Soldier]=[]
	var roles := [ROLE.SKELETON,ROLE.RANGED,ROLE.MAGE,ROLE.SHIELD,ROLE.CLERIC]
	for i in range(0,n,squad_size):
		var amount := mini(squad_size,n-i)
		var role: int = roles[floori(float(i)/squad_size)%roles.size()]
		var origin := Vector2(420+floori(i/50.0)*40,300+float(posmod(i,100))*6)
		var added := 0
		while added<amount:
			var size := mini(3,amount-added) if role==ROLE.CLERIC else amount-added
			b._add_squad(0,role,origin,Vector2.ZERO,size,true)
			for j in size:
				var u := b.squads[-1].soldiers[j]
				var index := added+j
				u.position=origin+Vector2(index%5*15,floori(index/5.0)*25)
				u.previous=u.position
				u.hp=1000000.0
				u.max_hp=u.hp
				units.append(u)
			added+=size
	var boss := FieldBoss.new(Vector2(1050,650),0.0)
	boss.active=true
	boss.hp=1000000.0
	boss.max_hp=boss.hp
	var profile = Profile.new() if diagnostic else null
	if diagnostic:
		profile.begin(1000.0)
		profile.campaign_detail=true
		profile.deep_ai=true
		profile.start_usec-=3000000
		b.performance=profile
	var player := Vector2(-1000,-1000)
	var samples := PackedFloat64Array()
	var swings := 0
	var participants := {}
	var shots := 0
	var measured_hp := boss.hp
	bullets.clear()
	for tick in ticks+60:
		if tick==60:
			measured_hp=boss.hp
		var before := bullets._simulation.get_count()
		var started := Time.get_ticks_usec()
		b.advance(DT,bullets,player,boss,1000000.0)
		var elapsed := Time.get_ticks_usec()-started
		if tick>=60:
			samples.append(elapsed/1000.0)
			shots+=maxi(0,bullets._simulation.get_count()-before)
			for u in units:
				if u.skeleton!=null and is_equal_approx(u.skeleton.swing_at,b.clock+u.skeleton.windup_time):
					swings+=1
					participants[u]=true
		b.collect_bodies(player,boss)
		bullets.advance(DT,b.cover.barriers,b.collision_positions,false,b.collision_units,b.field,b.field,b.collision_radii,null,player,Callable(),b.collision_ids,b.collision_defensive_contributions)
		b.apply_damage(bullets.damage_by_body,bullets.absorbed,player,bullets.player_damage_by_body)
		if b.boss_body>=0:
			boss.take_damage(bullets.damage_by_body[b.boss_body],b.clock)
	var alive := 0
	var idle_far := 0
	for u in units:
		alive+=int(u.active and u.hp>0.0)
		if u.skeleton!=null and u.position.distance_squared_to(boss.position)>(u.skeleton._contact_reach(u,boss)+40.0)**2 and u.velocity.length_squared()<1.0:
			idle_far+=1
	var sum := 0.0
	for v in samples:
		sum+=v
	samples.sort()
	var deep := {}
	if diagnostic:
		for key in profile.samples:
			if not key.begins_with("detail_") and not key.begins_with("campaign_"):
				continue
			var total := 0.0
			for value in profile.samples[key]:
				total+=value
			deep[key]=total/float(ticks+60)
	var record := {"n":n,"enabled":enabled,"alive":alive,"swings":swings,"participants":participants.size(),"shots":shots,"damage":measured_hp-boss.hp,"idle_far":idle_far,"mean_ms":sum/samples.size(),"p95_ms":samples[floori((samples.size()-1)*0.95)],"p99_ms":samples[floori((samples.size()-1)*0.99)],"cooldown_skips":b.individual.movement_cooldown_skips,"neighbor_skips":b.individual.movement_neighbor_skips,"clear_queries":b.individual.movement_clear_queries,"clear_pressure":b.rear_safety.group_clear_skips,"deep_ms_per_tick":deep,"native_motion":native_motion,"native_steps":b.campaign_native_steps,"native_stationary_skips":b.campaign_native_stationary_skips,"native_open_steps":b.campaign_native_open_steps,"native_squad_batches":b.individual.squad_motion_batches,"native_squad_queries":b.individual.squad_motion_queries}
	bullets.clear()
	return record

func run() -> void:
	# Check exact open navigation against legacy, including newly added terrain.
	var b: BattalionBattle = fixture.make_battle(false)
	var cover := b.cover
	var rng := RandomNumberGenerator.new()
	rng.seed=20261209
	for terrain in [false,true]:
		if terrain:
			cover.ruins.append(cover.barriers.add_ruin(Vector2(700,500),Vector2(700,700)))
		for i in 100:
			var origin := Vector2(rng.randf_range(300,1000),rng.randf_range(300,900))
			var dest := Vector2(rng.randf_range(300,1000),rng.randf_range(300,900))
			var t1 := FormationCover.Travel.new()
			var t2 := FormationCover.Travel.new()
			cover.use_group_open_navigation=false
			var expected := cover.routed_step(t1,origin,dest,0.0,18.0,b.field.grow(-24.0))
			var constrained := cover.constrain_step(origin,origin.move_toward(dest,2.0),18.0)
			cover.use_group_open_navigation=true
			var actual := cover.routed_step(t2,origin,dest,0.0,18.0,b.field.grow(-24.0))
			check(expected.is_equal_approx(actual) and t1.route_state==t2.route_state,"navigation parity")
			check(constrained.is_equal_approx(cover.constrain_step(origin,origin.move_toward(dest,2.0),18.0)),"collision parity")
	# Real pressure rectangles: proof is conservative at cell boundaries.
	var foe := FieldBoss.new(Vector2(750,600),0.0)
	foe.active=true
	var pressure := b.rear_safety
	pressure.reuse_point_queries=true
	pressure._sample(b)
	pressure.add_pressure(foe,Vector2(700,550),Vector2(800,650),75.0,true)
	for i in 200:
		var origin := Vector2(rng.randf_range(300,1000),rng.randf_range(300,900))
		var end := origin+Vector2(rng.randf_range(-80,80),rng.randf_range(-80,80))
		pressure.use_group_pressure_clear=false
		var point := pressure.point_threats(b,0,origin)
		var path := pressure.threat(b,0,origin,end,false,true)
		pressure.use_group_pressure_clear=true
		check(point==pressure.point_threats(b,0,origin),"point pressure parity")
		check(path==pressure.threat(b,0,origin,end,false,true),"path pressure parity")
	var fresh := Vector2(400,400)
	check(pressure.point_threats(b,0,fresh)==Vector3(INF,INF,0),"safe cell")
	pressure.add_pressure(foe,fresh,fresh+Vector2(10,0),25.0,true)
	check(pressure.point_threats(b,0,fresh).z>0.0,"new same-tick danger invalidates clear")
	check(pressure.group_clear_skips>0,"shared empty cells used")
	var bullets := BulletField.new()
	root.add_child(bullets)
	for terrain in [false,true]:
		var base: Dictionary=group.trial(200,true,false,180,bullets,terrain,false)
		var candidate: Dictionary=group.trial(200,true,false,180,bullets,terrain,true)
		print("MOVE_BATTLE_AB "+JSON.stringify({"base":base,"candidate":candidate}))
		check(base.alive==200 and candidate.alive==200,"fixed roster")
		for key in ["shots","melee_hits","ally_damage_taken","enemy_damage_taken"]:
			check(base[key]==candidate[key],"exact combat output "+key)
		check(candidate.cooldown_skips>0,"cooldown prep eliminated")
	for n in [100,200]:
		var base := boss_trial(n,false,480,bullets)
		var candidate := boss_trial(n,true,480,bullets)
		print("MOVE_BOSS_AB "+JSON.stringify({"base":base,"candidate":candidate}))
		check(candidate.alive==n and base.alive==n,"boss fixed roster")
		check(candidate.damage==base.damage,"exact boss damage")
		check(candidate.swings==base.swings and candidate.shots==base.shots,"exact boss attack counts")
		check(candidate.participants==base.participants,"exact melee participation")
		check(candidate.idle_far==0,"no stranded melee")
		check(candidate.cooldown_skips>0 and candidate.clear_queries>0,"redundant work eliminated")
	var detail := boss_trial(100,false,180,bullets,true)
	print("MOVE_DEEP "+JSON.stringify(detail))
	check(not detail.deep_ms_per_tick.is_empty(),"deep phase metrics")
	if "--dev-maps" in OS.get_cmdline_user_args():
		var arena = load("res://battlefield/arena.tscn").instantiate()
		root.add_child(arena)
		arena.set_process(false)
		arena.set_physics_process(false)
		var menu = arena._development_maps
		check(menu!=null and menu._group_movement.button_pressed,"validated movement skips default on")
		menu._group_movement.button_pressed=true
		check(arena.battle.individual.use_group_movement and arena.battle.cover.use_group_open_navigation,"F10 enable")
		arena._start_development_map(DevelopmentMapMenu.Location.LORD_DUEL)
		check(arena.battle.individual.use_group_movement and arena.battle.cover.use_group_open_navigation,"map transfer")
		menu._group_movement.button_pressed=false
		check(not arena.battle.individual.use_group_movement and not arena.battle.cover.use_group_open_navigation,"F10 disable")
		arena.free()
	bullets.free()
	group.fixture.free()
	group.free()
	fixture.free()
	print("GROUP_MOVEMENT checks=",checks," failures=",failures)
	quit(int(failures>0))
