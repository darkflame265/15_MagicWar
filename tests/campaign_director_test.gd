extends SceneTree

const ROLE=BattalionBattle.Role
const LOC=DevelopmentMapMenu.Location
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func test_assignment() -> void:
	var positions:=PackedVector2Array([Vector2(100,100),Vector2(110,100),Vector2(120,100),Vector2(130,100),Vector2(140,100),Vector2(150,100),Vector2(200,100),Vector2(205,100),Vector2(100,150),Vector2(110,150),Vector2(300,130),Vector2(350,130)])
	var meta:=PackedVector4Array()
	for i in 6:
		meta.append(Vector4(0,ROLE.SKELETON,3,14))
	for i in 2:
		meta.append(Vector4(1,ROLE.SKELETON,3,14))
	for i in 2:
		meta.append(Vector4(0,ROLE.CLERIC,3,14))
	for i in 2:
		meta.append(Vector4(0,ROLE.SHIELD,5,14))
	var plan: PackedInt32Array=BulletSimulation.campaign_director_plan(positions,meta,Rect2(0,0,800,600))
	check(plan.size()==positions.size()*4,"native packed plan rows")
	var targets: Dictionary={}
	for i in 6:
		var j:=plan[i*4]
		check(j==6 or j==7,"hostile target only")
		targets[j]=true
	check(targets.size()==2,"load distribution uses multiple targets")
	check(plan[8*4+2]>=10 and plan[9*4+2]>=10 and plan[8*4+2]!=plan[9*4+2],"unique wounded assignment")
	check(BulletSimulation.campaign_director_plan(positions,PackedVector4Array(),Rect2(0,0,800,600)).is_empty(),"invalid input rejected")

func test_execution() -> void:
	var points:=PackedVector2Array([Vector2(100,100),Vector2(110,100),Vector2(300,300)])
	var pushes: PackedVector2Array=BulletSimulation.campaign_director_spacing(points,0)
	check(pushes.size()==3 and pushes[0].x<0 and pushes[1].x>0 and pushes[2]==Vector2.ZERO,"shared crowd pushes close neighbors apart")
	var coincident: PackedVector2Array=BulletSimulation.campaign_director_spacing(PackedVector2Array([Vector2.ZERO,Vector2.ZERO]),0)
	check(coincident[0].is_finite() and coincident[0]==-coincident[1] and coincident[0]!=Vector2.ZERO,"coincident centers separate deterministically")
	var velocity:=PackedVector2Array([Vector2(1,4),Vector2(-2,7),Vector2.ZERO])
	var req:=PackedVector4Array([Vector4(200,110,145,0),Vector4(90,100,75,0),Vector4(300,300,145,0)])
	var dt:=1.0/60.0
	var result: PackedVector4Array=BulletSimulation.campaign_director_integrate(points,velocity,req,pushes,dt)
	check(result.size()==3,"one native movement batch")
	for i in 3:
		var desired:=BattleSteering.seek(points[i],Vector2(req[i].x,req[i].y),req[i].z,21.0)+pushes[i]
		var expected:=BattleSteering.accelerate(velocity[i],desired.limit_length(req[i].z+25.0),1150.0,dt)
		check(Vector2(result[i].x,result[i].y).distance_to(expected)<0.001 and Vector2(result[i].z,result[i].w).distance_to(points[i]+expected*dt)<0.001,"native integration matches ordinary steering")
	var bounds:=Rect2(0,0,720,720)
	var origins:=PackedVector2Array([Vector2(150,360),Vector2(150,375)])
	var goals:=PackedVector2Array([Vector2(570,360),Vector2(570,360)])
	var edges:=PackedVector2Array([Vector2(360,180),Vector2(360,540)])
	var radii:=PackedFloat64Array([16.0,16.0])
	var flow: PackedVector2Array=BulletSimulation.campaign_director_flow(origins,goals,radii,bounds,edges)
	check(flow.size()==2 and flow[0].is_finite() and flow[1].is_finite() and flow[0]!=goals[0],"shared field provides detour around finite wall")
	for i in 2:
		check(BulletSimulation.screen_contact(origins[i],flow[i],edges[0],edges[1],16.0)==INF,"returned flow waypoint is not through wall")
	var closed: PackedVector2Array=BulletSimulation.campaign_director_flow(origins,goals,radii,bounds,PackedVector2Array([Vector2(360,0),Vector2(360,720)]))
	check(not closed[0].is_finite() and not closed[1].is_finite(),"impassable wall falls back")
	var open: PackedVector2Array=BulletSimulation.campaign_director_flow(origins,goals,radii,bounds,PackedVector2Array())
	check(open==goals,"open field returns goal directly")
	check(BulletSimulation.campaign_director_integrate(points,PackedVector2Array(),req,pushes,dt).is_empty(),"invalid batch rejected")

func test_resident() -> void:
	var store=ClassDB.instantiate("CampaignResidentWorld")
	check(store!=null,"resident native class registered")
	var slots:=PackedInt32Array([0,1])
	var empty_i:=PackedInt32Array()
	var empty_v:=PackedVector4Array()
	var empty_t:=PackedFloat64Array()
	var positions:=PackedVector2Array([Vector2(100,100),Vector2(200,200)])
	var vel:=PackedVector2Array([Vector2.ZERO,Vector2.ZERO])
	var poses:=PackedVector4Array([Vector4(100,100,0,0),Vector4(200,200,0,0)])
	var requests:=PackedVector4Array([Vector4(450,100,145,0),Vector4(200,200,145,0)])
	var sep:=PackedVector2Array([Vector2.ZERO,Vector2.ZERO])
	var dt:=1.0/60.0
	for i in 120:
		var clock:=float(i)*dt
		var patches:=slots if i==0 else empty_i
		var values:=poses if i==0 else empty_v
		if i==60:
			positions[0]=Vector2(320,100)
			vel[0]=Vector2(-15,10)
			patches=PackedInt32Array([0])
			values=PackedVector4Array([Vector4(320,100,-15,10)])
		var deadlines:=PackedFloat64Array([0.5,1.0]) if i==0 else (PackedFloat64Array([1.5]) if i==20 else empty_t)
		var timers:=slots if i==0 else (PackedInt32Array([0]) if i==20 else empty_i)
		var packet: Array=store.step(slots,patches,values,requests,sep,timers,deadlines,dt,clock)
		check(packet.size()==2,"resident step packet "+str(i))
		var baseline: PackedVector4Array=BulletSimulation.campaign_director_integrate(positions,vel,requests,sep,dt)
		var next: PackedVector4Array=packet[0]
		var flags: PackedInt32Array=packet[1]
		for j in 2:
			check(next[j].is_equal_approx(baseline[j]),"resident equals stateless step")
			positions[j]=Vector2(next[j].z,next[j].w)
			vel[j]=Vector2(next[j].x,next[j].y)
		check((flags[0]==1)==(clock>=(0.5 if i<20 else 1.5)) and (flags[1]==1)==(clock>=1.0),"deadline event and stale replacement")
	var stats: Dictionary=store.statistics()
	check(stats.members==240 and stats.pose_patches==3 and stats.timer_updates==3 and stats.timer_wakes==2,"sparse synchronization and event counts")
	check(stats.stationary_skips>=120,"stationary native bodies skip integration")
	check(store.step(PackedInt32Array([0,0]),empty_i,empty_v,requests,sep,empty_i,empty_t,dt,2.0).is_empty(),"duplicate slot rejected")
	check(store.step(PackedInt32Array([99]),empty_i,empty_v,PackedVector4Array([requests[0]]),PackedVector2Array([Vector2.ZERO]),empty_i,empty_t,dt,2.0).is_empty(),"unregistered slot rejected")
	store.clear()
	check(store.statistics().slots==0 and store.statistics().pending_timers==0,"stage reset clears native data and timers")

# Controlled contact fixture: all 12 melee attackers and six shooters
# have time to reach a large stationary boss. Count actual windup and
# release participation, not just movement/target assignment.
func test_native_melee_state() -> void:
	var store=ClassDB.instantiate("CampaignMeleeWorld")
	check(store!=null,"native melee class registered")
	var slots:=PackedInt32Array([0])
	var poses:=PackedVector4Array([Vector4(100,100,0,0)])
	var targets:=PackedVector4Array([Vector4(130,100,0,0)])
	var goals:=PackedVector2Array([Vector2(105,100)])
	var pushes:=PackedVector2Array([Vector2.ZERO])
	var params:=PackedVector4Array([Vector4(14,14,1,1)])
	var config:=PackedFloat64Array([8,150,0.23,0.18,1.25,0.72,0.16,16])
	var bounds:=Rect2(0,0,800,600)
	var flags:=PackedInt32Array([1])
	var empty_i:=PackedInt32Array()
	var empty_p:=PackedVector2Array()
	var empty_d:=PackedFloat64Array()
	var packet: Array=store.step(slots,poses,targets,goals,pushes,params,flags,slots,PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([-INF,0,-INF]),PackedInt32Array([0]),config,bounds,0.0,1.0/60.0)
	check(packet.size()==4 and (packet[3][0]&15)==6 and is_equal_approx(packet[2][0],0.23),"native contact starts windup")
	packet=store.step(slots,poses,targets,goals,pushes,params,flags,empty_i,empty_p,empty_d,empty_i,empty_d,bounds,0.1,1.0/60.0)
	check((packet[3][0]&15)==3 and is_equal_approx(packet[2][0],0.23),"native windup persisted without upload")
	packet=store.step(slots,poses,targets,goals,pushes,params,flags,empty_i,empty_p,empty_d,empty_i,empty_d,bounds,0.24,1.0/60.0)
	check((packet[3][0]&15)==5 and packet[2][0]==-INF and is_equal_approx(packet[2][2],0.42),"native strike event and recovery")
	packet=store.step(slots,poses,targets,goals,pushes,params,flags,empty_i,empty_p,empty_d,empty_i,empty_d,bounds,0.3,1.0/60.0)
	check((packet[3][0]&15)==2,"native recovery")
	packet=store.step(slots,poses,targets,goals,pushes,params,PackedInt32Array([2]),empty_i,empty_p,empty_d,empty_i,empty_d,bounds,0.31,1.0/60.0)
	check((packet[3][0]&15)==1 and packet[2][2]==-INF,"external stun cancels action")
	packet=store.step(slots,poses,targets,goals,pushes,params,flags,slots,PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([-INF,0,-INF]),PackedInt32Array([0]),config,bounds,0.5,1.0/60.0)
	check((packet[3][0]&15)==6 and is_equal_approx(packet[2][0],0.73),"resurrection/revision patch replaces old cooldown")
	packet=store.step(slots,poses,targets,goals,pushes,params,PackedInt32Array([0]),empty_i,empty_p,empty_d,empty_i,empty_d,bounds,0.74,1.0/60.0)
	check((packet[3][0]&15)==5,"expired attack emits event even when target died; live adapter revalidates")
	check(store.statistics().brain_uploads==2 and store.statistics().units==7,"native brain persists across steps")
	check(store.step(PackedInt32Array([8]),poses,targets,goals,pushes,params,flags,empty_i,empty_p,empty_d,empty_i,empty_d,bounds,0.8,1.0/60.0).is_empty(),"uninitialized slot rejected")
	store.clear()
	check(store.statistics().slots==0,"stage reset clears native melee slots")

func test_combat_participation() -> void:
	var fixture=preload("res://tests/crowd_spacing_test.gd").new()
	var bullets:=BulletField.new()
	root.add_child(bullets)
	var records: Array[Dictionary]=[]
	for variant in 4:
		var enabled:=variant>0
		seed(20261209)
		var b: BattalionBattle=fixture.make_battle(false)
		b.director.enabled=true
		b.director.execution_enabled=enabled
		b.director.resident_enabled=variant==2
		b.director_melee.enabled=variant==3
		b.individual.use_group_movement=true
		b.cover.use_group_open_navigation=true
		var melee: Array[BattalionBattle.Soldier]=[]
		var ranged: Array[BattalionBattle.Soldier]=[]
		for i in 12:
			var u: BattalionBattle.Soldier=fixture.add(b,ROLE.SKELETON,0,Vector2(560+(i%3)*28,430+floori(i/3.0)*44))
			melee.append(u)
		for i in 6:
			ranged.append(fixture.add(b,ROLE.RANGED,0,Vector2(340,400+i*52)))
		var boss:=FieldBoss.new(Vector2(870,520),0.0)
		boss.active=true
		boss.hit_radius=65.0
		boss.max_hp=1000000.0
		boss.hp=boss.max_hp
		var attacking: Dictionary={}
		var firing: Dictionary={}
		var swings:=0
		var shots:=0
		for tick in 360:
			b.advance(1.0/60.0,bullets,Vector2(-1000,-1000),boss,1000000.0)
			for i in melee.size():
				var u:=melee[i]
				if is_equal_approx(u.skeleton.swing_at,b.clock+u.skeleton.windup_time):
					attacking[i]=true
					swings+=1
			for i in ranged.size():
				if is_equal_approx(ranged[i].shot_flash_until,b.clock+0.12):
					firing[i]=true
					shots+=1
			bullets.clear()
		var record: Dictionary={"execution":enabled,"resident":variant==2,"native_melee":variant==3,"melee_participants":attacking.size(),"ranged_participants":firing.size(),"swings":swings,"shots":shots,"melee_damage":boss.max_hp-boss.hp}
		records.append(record)
		print("DIRECTOR_PARTICIPATION ",JSON.stringify(record))
		b.director.clear()
	check(records[1].melee_participants>=maxi(4,ceili(records[0].melee_participants*0.7)),"melee attack participation preserved")
	check(records[1].ranged_participants>=maxi(4,ceili(records[0].ranged_participants*0.7)),"ranged release participation preserved")
	check(records[1].melee_damage>0.0 and records[1].melee_damage>=records[0].melee_damage*0.6,"actual melee damage not lost")
	check(records[1].shots>=records[0].shots*0.6,"actual projectile releases not lost")
	for key in ["melee_participants","ranged_participants","swings","shots","melee_damage"]:
		check(records[2][key]==records[1][key],"resident fixed-boss participation "+key)
	check(records[3].melee_participants>=maxi(4,ceili(records[1].melee_participants*0.7)),"native melee participation")
	check(records[3].ranged_participants>=maxi(4,ceili(records[1].ranged_participants*0.7)),"native melee ranged participation")
	check(records[3].melee_damage>=records[1].melee_damage*0.6 and records[3].melee_damage>0,"native melee actual damage")
	check(records[3].shots>=records[1].shots*0.6,"native melee projectile releases")
	bullets.free()
	fixture.free()

func test_map(arena,location: int, directed:=true) -> void:
	arena._development_maps._campaign_ai.select(4 if directed else 0)
	arena._development_maps._loot_count.select(1)
	arena._start_development_map(location)
	arena.set_process(false)
	arena.set_physics_process(false)
	check(arena.battle.director.enabled==directed and not is_instance_valid(arena._engine5_fixture),"actual map uses selected AI, no parallel simulator "+str(location))
	var map=arena._active_map()
	if location==LOC.FOREST_PATH:
		return
	if not map.combat_started:
		map.begin_combat(arena.bodies[0])
	# Advance the authoritative gameplay loop, including native projectile
	# simulation and normal deployment. No synthetic soldier replacement.
	arena.player_hp=arena.player_target.max_hp
	for i in 180:
		if paused or map.cleared or arena.player_hp<=0:
			break
		arena._physics_process(1.0/60.0)
	if directed:
		check(arena.battle.director.updates>0,"central orders generated "+str(location))
		check(arena.battle.director.commands>0,"live units receive commands "+str(location))
		check(arena.battle.director.execution_enabled and arena.battle.director.spacing_batches>0,"shared spacing actually runs "+str(location))
		check(arena.battle.director.movement_batches>0 and arena.battle.director.moved_units>0,"movement batch actually runs "+str(location))
		var stats: Dictionary=arena.battle.director_melee.statistics()
		check(stats.enabled,"native melee mode active "+str(location))
		var eligible:=false
		for squad in arena.battle.squads:
			if squad.role==ROLE.SKELETON and squad.count>0:
				eligible=true
		if eligible:
			check(stats.get("units",0)>0 and stats.get("steps",0)>0,"native melee runs in actual map "+str(location))
	check(arena.battle.clock>0,"real stage clock advances "+str(location))
	for squad in arena.battle.squads:
		for soldier in squad.soldiers:
			check(soldier.position.is_finite() and soldier.hp>=0.0,"finite authoritative body")
	print("DIRECTOR_MAP ",location," updates=",arena.battle.director.updates," commands=",arena.battle.director.commands," counts=",arena.battle.counts)

func run() -> void:
	test_assignment()
	test_execution()
	test_resident()
	test_native_melee_state()
	test_combat_participation()
	var arena=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_process(false)
	arena.set_physics_process(false)
	arena.unlocks.saves_enabled=false
	var directed:=not "--legacy-control" in OS.get_cmdline_user_args()
	for loc in [LOC.FOREST_PATH,LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A,LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL,LOC.LORD_DUEL]:
		test_map(arena,loc,directed)
	if not directed:
		arena.free()
		print("LEGACY_CONTROL checks=",checks," failures=",failures)
		quit(int(failures>0))
		return
	# Actual item-death callback and reward UI must stay authoritative.
	arena._development_maps._campaign_ai.select(4)
	arena._development_maps._loot_count.select(2)
	arena._start_development_map(LOC.LORD_GATE)
	check(arena._loot_carriers.carriers.size()==1,"real forced loot carrier")
	if not arena._loot_carriers.carriers.is_empty():
		var unit: BattalionBattle.Soldier=arena._loot_carriers.carriers[0]
		unit.take_damage(100000.0,arena.barriers.clock)
		arena._physics_process(1.0/60.0)
		check(arena._loot_reward_open and paused,"authoritative death opens loot")
		if not arena._items.pending.is_empty():
			arena._choose_artifact(arena._items.pending[0])
		check(arena._items.owned.size()==1 and not paused,"item reward selected and resumes")
	# Clear the real approach with ordinary death events and ensure the next
	# map receives the recruited roster without changing the AI selection.
	arena._development_maps._loot_count.select(1)
	arena._start_development_map(LOC.LORD_GATE)
	var gate_map=arena._active_map()
	gate_map.begin_combat(arena.bodies[0])
	for i in 360:
		if gate_map.deployment.pending()==0:
			break
		arena._physics_process(1.0/60.0)
	check(gate_map.deployment.pending()==0,"ordinary reinforcement deployment completed")
	var expected:=0
	for squad in arena.battle.squads:
		if squad.team==1:
			for soldier in squad.soldiers:
				if soldier.recruitable_after_defeat and not soldier.undead:
					expected+=1
				soldier.take_damage(100000.0,arena.battle.clock)
	for i in 120:
		if gate_map.cleared:
			break
		arena._physics_process(1.0/60.0)
	check(gate_map.cleared and gate_map.victory_recruits==expected,"real clear and one-time recruits")
	var recruits: int=gate_map.victory_recruits
	gate_map.recruit_fallen_enemies(arena.bodies[0])
	check(gate_map.victory_recruits==recruits,"no double recruit")
	arena._activate_village_from(gate_map,LordGate.new(true),LordGate.INTERIOR_START)
	check(arena.battle.director.enabled and arena._active_map()!=gate_map,"next real stage retains director")
	# Verify that selecting legacy actually disables the director.
	arena._development_maps._campaign_ai.select(0)
	arena._start_development_map(LOC.LORD_COURTYARD)
	check(not arena.battle.director.enabled,"legacy A/B selection restored")
	arena._development_maps._campaign_ai.select(2)
	arena._start_development_map(LOC.LORD_COURTYARD)
	check(arena.battle.director.enabled and not arena.battle.director.execution_enabled,"previous director A/B selection")
	arena._development_maps._campaign_render_batch.button_pressed=true
	arena._development_maps._campaign_ai.select(4)
	arena._start_development_map(LOC.LORD_COURTYARD)
	check(arena.use_batched_troop_bodies and arena.use_ordered_troop_triangles and arena._campaign_pose_cache_enabled(),"opt-in ordered render batch and pose cache")
	arena._development_maps._campaign_render_batch.button_pressed=false
	arena._development_maps._campaign_record.button_pressed=true
	arena._development_maps._campaign_ai.select(4)
	arena._start_development_map(LOC.LORD_COURTYARD)
	check(arena._live_profile_requested and not arena._live_profile_active,"real map recording waits for combat")
	arena._active_map().begin_combat(arena.bodies[0])
	arena._physics_process(1.0/60.0)
	check(arena._live_profile_active and arena.battle.performance==arena._combat_profile and not arena._campaign_profile,"recording uses ordinary gameplay")
	arena._combat_profile.report_directory=OS.get_user_data_dir().path_join("director_test_reports")
	arena._combat_profile.start_usec-=3000000
	arena._combat_profile.last_frame_usec=Time.get_ticks_usec()-16000
	arena._physics_process(1.0/60.0)
	arena._process(1.0/60.0)
	arena._pause_combat()
	check(arena._combat_profile.saved and not arena._live_profile_active and paused,"actual performance report saved on pause without quitting")
	check(arena._combat_profile.initial_metadata.get("director_enabled",false),"real report distinguishes selected AI")
	arena._resume_combat()
	arena.free()
	print("CAMPAIGN_DIRECTOR checks=",checks," failures=",failures)
	quit(int(failures>0))
