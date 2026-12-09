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

func tick_host(h: IndependentBattleHost,n: int) -> void:
	for i in n:
		h.request_tick()
		h.campaign_sync()

func test_knight() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(400,300),Vector2(455,300),Vector2(345,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.RIGHT])
	var meta:=PackedFloat64Array([0,ROLE.KNIGHT,0,0,1,96,20,96,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true),"knight setup")
	# Isolate blade geometry from the restored ranged retreat behavior.
	h.campaign_lightning_field(Vector2(400,300))
	tick_host(h,16)
	check(h.campaign_unit(2)[4]==100.0 and h.campaign_unit(3)[4]==100.0,"whirl windup")
	tick_host(h,29)
	check(h.campaign_unit(2)[4]<100.0 and h.campaign_unit(3)[4]<100.0,"whirl contacts front and rear")
	h.shutdown()
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(200,300)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1]),Rect2(0,0,900,700),false,false,true,true),"thrust setup")
	h.campaign_player_init(Vector2(400,300),30.0,14.0)
	tick_host(h,30)
	check(h.frame_info().player_hp==30.0,"thrust telegraph")
	tick_host(h,24)
	check(h.frame_info().player_hp==20.0,"thrust hits once")
	check(h.campaign_unit(1)[1].x>400.0,"thrust moves knight")
	h.shutdown()

func test_player_weapons() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(250,300),Vector2(350,300),Vector2(180,440)])
	var faces:=PackedVector2Array([Vector2.LEFT,Vector2.LEFT,Vector2.LEFT])
	var meta:=PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true),"native weapon setup")
	h.campaign_player_init(Vector2(100,300),30.0,14.0)
	check(h.campaign_player_weapon(0,Vector2(100,300),Vector2.RIGHT,7,850,4,6),"laser command")
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==93.0 and h.campaign_unit(2)[4]==93.0 and h.campaign_unit(3)[4]==100.0,"laser pierce and line geometry")
	check(h.campaign_player_weapon(2,Vector2(100,300),Vector2.RIGHT,4,200,1,PI/4),"flame command")
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==89.0 and h.campaign_unit(2)[4]==93.0 and h.campaign_unit(3)[4]==100.0,"flame range and cone")
	check(h.campaign_player_weapon(1,Vector2(100,300),Vector2.RIGHT,2,1280,2,0),"volley command")
	tick_host(h,9)
	check(h.campaign_unit(1)[4]==87.0,"volley projectile hit")
	h.campaign_player_shield(96.0,20.0)
	tick_host(h,65)
	check(h.frame_info().player_hp==30.0 and h.frame_info().shield_mana<20.0,"shield blocks enemy fire and spends mana")
	h.shutdown()

func test_native_skills() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2])
	var points:=PackedVector2Array([Vector2(200,300),Vector2(500,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.SKELETON,0,0,1,10,14,10,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true),"skills setup")
	h.campaign_player_init(Vector2(100,300),30.0,14.0)
	h.queue_command(1,1,100.0,Vector2.RIGHT)
	tick_host(h,1)
	check(not h.campaign_raise(),"no raise during fall")
	check(h.campaign_occupants().size()==1,"blink snapshot excludes corpses")
	tick_host(h,28)
	check(h.campaign_raise(),"eligible allied grave")
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==10.0 and not h.campaign_unit(1)[5],"native raise starts rise phase")
	tick_host(h,25)
	check(h.campaign_unit(1)[5],"native raise completes")
	check(h.campaign_blink(Vector2(100,500)),"native blink command")
	tick_host(h,1)
	var before: Vector2=h.campaign_unit(2)[1]
	check(h.campaign_lightning_field(before),"native lightning field")
	tick_host(h,1)
	check(h.campaign_unit(2)[2]==Vector2.ZERO,"lightning field interrupts movement")
	tick_host(h,30)
	check(h.campaign_unit(2)[1].distance_to(before)<1.0,"lightning stun holds")
	h.shutdown()

func test_support_parity() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3,4])
	var points:=PackedVector2Array([Vector2(200,300),Vector2(300,300),Vector2(260,360),Vector2(200,420)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT,Vector2.RIGHT])
	var meta:=PackedFloat64Array([1,ROLE.CLERIC,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,40,1,1,1,ROLE.RANGED,2,0,0,100,14,70,1,1,1,ROLE.CLERIC,3,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true),"two clerics setup")
	tick_host(h,30)
	check(h.campaign_unit(2)[4]==40.0 and h.campaign_unit(3)[4]==70.0,"cleric windup no early heal")
	tick_host(h,30)
	var first: float=h.campaign_unit(2)[4]
	var second: float=h.campaign_unit(3)[4]
	check(first>41.0 and first<42.0 and second>71.0 and second<72.0,"two clerics reserve distinct patients")
	tick_host(h,60)
	check(absf(h.campaign_unit(2)[4]-first-3.6)<0.03 and absf(h.campaign_unit(3)[4]-second-3.6)<0.03,"stable treatment and rate across director replans")
	h.shutdown()
	meta=PackedFloat64Array([0,ROLE.CLERIC,0,0,1,100,14,100,1,1,0,ROLE.SKELETON,1,0,1,10,14,10,1,1,0,ROLE.SHIELD,2,0,0,10,14,10,1,1,0,ROLE.SKELETON,3,0,1,10,14,0,0,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true),"grave priest setup")
	h.campaign_player_init(points[1],30,14)
	h.queue_command(1,2,100,Vector2.RIGHT)
	h.queue_command(1,3,100,Vector2.RIGHT)
	tick_host(h,45)
	check(h.campaign_unit(2)[4]==0.0,"grave fall and priest windup")
	tick_host(h,25)
	var raised:=h.campaign_unit(2)
	check(raised[4]==10.0 and not raised[5],"priest raises eligible undead")
	check(raised[1].distance_to(points[1])>=31.0,"priest finds safe landing outside player")
	tick_host(h,30)
	check(h.campaign_unit(2)[5],"raised unit finishes rising")
	check(h.campaign_unit(3)[4]==0.0 and h.campaign_unit(4)[4]==0.0,"non-undead and undeployed dead never raised")
	h.shutdown()

func test_iron_will() -> void:
	var h:=IndependentBattleHost.new()
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(180,300)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1]),Rect2(0,0,1600,700),false,false,true,true),"iron will setup")
	h.campaign_player_init(Vector2(1400,300),100,14)
	h.queue_command(1,1,48,Vector2.RIGHT)
	h.campaign_lightning_field(Vector2(180,300))
	tick_host(h,20)
	check(h.campaign_unit(1)[1].x>195.0,"iron will prevents lightning stun at half health")
	tick_host(h,170)
	h.campaign_blink(Vector2(100,600))
	tick_host(h,20)
	var pos: Vector2=h.campaign_unit(1)[1]
	h.campaign_lightning_field(pos)
	tick_host(h,30)
	check(h.campaign_unit(1)[1].distance_to(pos)<0.01,"iron will expires and cannot retrigger")
	h.shutdown()

func test_ranged_aim_lock() -> void:
	var h:=IndependentBattleHost.new()
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(200,300)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1]),Rect2(0,0,1000,700),false,false,true,true),"ranged aim setup")
	h.campaign_player_init(Vector2(500,300),30,14)
	tick_host(h,12)
	h.campaign_player_body(Vector2(500,450),14,false)
	tick_host(h,65)
	check(h.statistics().event_counts[5]==1,"ranged shot releases once after windup")
	check(h.frame_info().player_hp==30.0,"committed aim does not follow late player movement")
	h.shutdown()

func test_rank_and_dash() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2])
	var points:=PackedVector2Array([Vector2(200,300),Vector2(500,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.RANGED,0,0,1,100,14,100,1,2,-1,0,0,4,2,1,ROLE.RANGED,1,0,0,100,14,100,1,1,-1,0,0,0,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,700),false,false,true,true),"rank and initial rate metadata")
	tick_host(h,60)
	check(h.campaign_unit(2)[4]==96.0,"undead rank and item power use legacy scaling")
	check(h.campaign_unit_stats(1,100,2,2,8),"native rank update")
	tick_host(h,60)
	check(h.campaign_unit(2)[4]==88.0,"updated rank affects next native shot")
	h.shutdown()
	points[1]=Vector2(300,300)
	meta=PackedFloat64Array([0,ROLE.KNIGHT,0,0,1,96,20,96,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true),"pursuit dash setup")
	tick_host(h,1)
	check(h.campaign_unit(1)[1].x>210.0,"knight uses pursuit dash near engagement")
	h.shutdown()

func test_sentry_left() -> void:
	var h:=IndependentBattleHost.new()
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(250,300)]),PackedVector2Array([Vector2.LEFT]),PackedFloat64Array([1,ROLE.SENTRY,0,0,0,19,14,19,1,1]),Rect2(0,0,900,700),false,false,true,true),"sentry left approach setup")
	h.campaign_player_init(Vector2(130,300),20,14)
	tick_host(h,40)
	check(h.frame_info().player_hp==16.0,"sentry notices player on either side of post")
	h.shutdown()

func test_native_ward_wall() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(500,300),Vector2(500,500),Vector2(520,500)])
	var faces:=PackedVector2Array([Vector2.LEFT,Vector2.LEFT,Vector2.LEFT])
	var meta:=PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,1,ROLE.MAGE,1,0,0,100,14,100,1,1,1,ROLE.MAGE,2,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"native ward fixture")
	h.campaign_player_shot(Vector2(100,300),Vector2.RIGHT,3)
	tick_host(h,9)
	var walls:=h.campaign_wards()
	check(walls.size()==1 and walls[0][0]==1 and walls[0][3],"one mage reserves ward on threatened ally")
	tick_host(h,18)
	walls=h.campaign_wards()
	check(walls.size()==1 and not walls[0][3] and absf(walls[0][2]-19.2)<0.01 and walls[0][5].size()==9,"actual nine-point ward with legacy HP")
	tick_host(h,15)
	walls=h.campaign_wards()
	check(walls.size()==1 and absf(walls[0][2]-16.2)<0.01 and h.campaign_unit(1)[4]==100.0,"projectile hits ward before protected unit")
	h.campaign_player_weapon(0,Vector2(800,300),Vector2.LEFT,7,850,1,6)
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==93.0,"rear laser hits body rather than radial immunity")
	h.campaign_player_weapon(2,Vector2(280,300),Vector2.RIGHT,4,200,1,PI/4)
	tick_host(h,1)
	walls=h.campaign_wards()
	check(walls.size()==1 and absf(walls[0][2]-12.2)<0.01,"flame damages ward exactly once")
	h.campaign_player_weapon(0,Vector2(100,300),Vector2.RIGHT,7,850,4,6)
	tick_host(h,1)
	walls=h.campaign_wards()
	check(walls.size()==1 and absf(walls[0][2]-5.2)<0.01 and h.campaign_unit(1)[4]==93.0,"frontal laser damages wall without hitting body")
	# Spawn both bolts inside the forecast window; first breaks the ward, next reaches unit.
	h.campaign_player_weapon(1,Vector2(400,300),Vector2.RIGHT,8,1280,1,0)
	h.campaign_player_weapon(1,Vector2(400,300),Vector2.RIGHT,8,1280,1,0)
	tick_host(h,6)
	check(h.frame_info().ward_breaks==1 and h.campaign_unit(1)[4]==85.0,"broken wall no longer blocks subsequent projectile")
	h.shutdown()
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"ward expiry fixture")
	h.campaign_player_shot(Vector2(100,300),Vector2.RIGHT,3)
	tick_host(h,45)
	check(h.campaign_wards().size()==1,"ward alive after intercept")
	h.queue_command(1,2,999,Vector2.RIGHT)
	h.queue_command(1,3,999,Vector2.RIGHT)
	tick_host(h,30)
	check(h.campaign_wards().size()==1,"active ward survives caster death")
	tick_host(h,180)
	check(h.campaign_wards().is_empty(),"ward expires after three seconds")
	h.shutdown()
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"ward pending interruption fixture")
	h.campaign_player_shot(Vector2(100,300),Vector2.RIGHT,3)
	tick_host(h,9)
	h.campaign_lightning_field(Vector2(510,500))
	tick_host(h,30)
	check(h.campaign_wards().is_empty() and h.campaign_unit(1)[4]==97.0,"stunned casters cancel pending ward without immunity")
	h.shutdown()

func test_native_shield_line() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3,4])
	var points:=PackedVector2Array([Vector2(450,269),Vector2(450,300),Vector2(450,331),Vector2(570,300)])
	var faces:=PackedVector2Array([Vector2.LEFT,Vector2.LEFT,Vector2.LEFT,Vector2.LEFT])
	var meta:=PackedFloat64Array()
	for i in 3:
		meta.append_array(PackedFloat64Array([1,ROLE.SHIELD,0,i,0,100,17,100,1,1,-1,0,0,0,1,-1,100]))
	meta.append_array(PackedFloat64Array([1,ROLE.RANGED,1,0,0,100,14,100,1,1,-1,0,0,0,1,0,120]))
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"shield escort metadata")
	h.campaign_player_init(Vector2(150,300),100,14)
	tick_host(h,60)
	var a: Vector2=h.campaign_unit(1)[1]
	var b: Vector2=h.campaign_unit(2)[1]
	var c: Vector2=h.campaign_unit(3)[1]
	var rear: Vector2=h.campaign_unit(4)[1]
	check(absf(a.x-b.x)<8 and absf(c.x-b.x)<8 and absf(a.distance_to(b)-31)<10 and absf(c.distance_to(b)-31)<10,"shield line keeps distinct slots")
	check(b.x<rear.x-80 and h.campaign_unit(2)[3].x<-.95,"shield line faces threat and stays in front of escort")
	h.queue_command(1,2,1000,Vector2.RIGHT)
	tick_host(h,80)
	a=h.campaign_unit(1)[1]
	c=h.campaign_unit(3)[1]
	check(absf(a.distance_to(c)-31)<12,"surviving shields close the dead slot")
	h.shutdown()

func test_native_melee_posts() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3,4,5])
	var points:=PackedVector2Array([Vector2(240,245),Vector2(240,285),Vector2(240,315),Vector2(240,355),Vector2(640,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.RIGHT,Vector2.RIGHT,Vector2.RIGHT,Vector2.LEFT])
	var meta:=PackedFloat64Array()
	for i in 4:
		meta.append_array(PackedFloat64Array([0,ROLE.SKELETON,0,i,1,100,14,100,1,1]))
	meta.append_array(PackedFloat64Array([1,ROLE.RANGED,1,0,0,100,14,100,1,1]))
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"melee post fixture")
	tick_host(h,20)
	var cells:={}
	var owned:=0
	for i in range(1,5):
		var state:=h.campaign_melee_state(i)
		check(state[0]==5,"melee retains living target "+str(i))
		if state[2]:
			var goal: Vector2=state[1]
			var key:=Vector2i(floori(goal.x/40),floori(goal.y/40))
			check(not cells.has(key),"unique approach cell "+str(i))
			cells[key]=true
			owned+=1
	check(owned>=3,"several independent surround posts")
	check(h.frame_info().melee_reuses>0,"stationary target reuses approach lease")
	h.queue_command(1,1,1000,Vector2.RIGHT)
	tick_host(h,1)
	check(not h.campaign_melee_state(1)[2],"death releases approach reservation immediately")
	h.queue_command(1,5,1000,Vector2.RIGHT)
	tick_host(h,1)
	for i in range(2,5):
		check(not h.campaign_melee_state(i)[2] and h.campaign_melee_state(i)[0]==-1,"dead target releases approach "+str(i))
	h.shutdown()

func test_native_melee_actions() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1])
	var points:=PackedVector2Array([Vector2(300,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT])
	var meta:=PackedFloat64Array([1,ROLE.SKELETON,0,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"melee timing fixture")
	h.campaign_player_init(Vector2(334,300),100,14)
	tick_host(h,1)
	var state:=h.campaign_melee_state(1)
	check(state[0]==0 and is_equal_approx(state[5]-h.frame_info().clock,.23),"skeleton commits player with legacy windup")
	tick_host(h,13)
	check(h.frame_info().player_hp==100,"no damage before windup")
	tick_host(h,1)
	check(h.frame_info().player_hp==98,"contact at windup deals legacy damage")
	state=h.campaign_melee_state(1)
	check(is_equal_approx(state[6]-h.frame_info().clock,.18),"skeleton follow through")
	tick_host(h,30)
	check(h.frame_info().player_hp==98,"attack cooldown retained")
	h.shutdown()
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"melee retreat fixture")
	h.campaign_player_init(Vector2(334,300),100,14)
	h.campaign_player_body(Vector2(335,300),14,false)
	tick_host(h,1)
	check(h.campaign_melee_state(1)[5]==-INF and h.campaign_unit(1)[2].x>0,"flee forecast prevents out-of-reach swing")
	h.shutdown()
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"melee lunge fixture")
	h.campaign_player_init(Vector2(322.13,300),100,14)
	h.campaign_player_body(Vector2(323.05,300),14,false)
	tick_host(h,1)
	check(h.campaign_melee_state(1)[3] and h.frame_info().melee_lunges==1,"moving target starts valid lunge")
	for i in range(1,14):
		h.campaign_player_body(Vector2(323.05+i*0.92,300),14,false)
		tick_host(h,1)
	check(h.campaign_unit(1)[1].x>300,"lunge advances in windup")
	h.campaign_blink(Vector2(800,600))
	tick_host(h,1)
	check(not h.campaign_melee_state(1)[3] and h.campaign_melee_state(1)[5]==-INF and h.frame_info().player_hp==100,"blink cancels committed player swing")
	h.shutdown()

func test_native_melee_lock_and_cover() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(300,300),Vector2(330,300),Vector2(332,303)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.SKELETON,0,0,1,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"melee lock fixture")
	h.campaign_lightning_field(Vector2(330,300))
	tick_host(h,1)
	var locked: int=h.campaign_melee_state(1)[0]
	check(locked==2 or locked==3,"windup locked onto one body")
	var other:=5-locked
	h.queue_command(1,locked,1000,Vector2.RIGHT)
	tick_host(h,14)
	check(h.campaign_unit(other)[4]==100,"dead committed target does not redirect the swing")
	check(h.campaign_melee_state(1)[6]>h.frame_info().clock,"miss retains original follow through")
	tick_host(h,60)
	check(h.campaign_melee_state(1)[0]==other,"next approach selects surviving target")
	h.shutdown()
	ids=PackedInt64Array([1])
	points=PackedVector2Array([Vector2(300,300)])
	faces=PackedVector2Array([Vector2.RIGHT])
	meta=PackedFloat64Array([1,ROLE.SKELETON,0,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"melee terrain fixture")
	check(h.configure_terrain(PackedVector2Array([Vector2(318,100),Vector2(318,700)]),true,true,true),"melee wall geometry")
	h.campaign_player_init(Vector2(334,300),100,14)
	tick_host(h,30)
	check(h.frame_info().player_hp==100 and h.campaign_melee_state(1)[5]==-INF,"melee cannot attack through a terrain wall")
	h.shutdown()

func test_native_giant_sweep() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3,4])
	var points:=PackedVector2Array([Vector2(400,300),Vector2(443,300),Vector2(444,323),Vector2(348,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT,Vector2.RIGHT])
	var meta:=PackedFloat64Array([0,ROLE.GIANT_SKELETON,0,0,1,80,26,80,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1,1,ROLE.RANGED,3,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"giant cone fixture")
	h.campaign_lightning_field(Vector2(400,300))
	tick_host(h,1)
	var state:=h.campaign_melee_state(1)
	check(is_equal_approx(state[5]-h.frame_info().clock,.43),"giant legacy windup")
	tick_host(h,26)
	check(h.campaign_unit(2)[4]==98 and h.campaign_unit(3)[4]==98 and h.campaign_unit(4)[4]==100,"giant hits two front targets and not rear")
	check(is_equal_approx(h.campaign_melee_state(1)[6]-h.frame_info().clock,.32),"giant legacy recovery")
	h.shutdown()

func test_native_melee_cutoff() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(400,300),Vector2(360,340),Vector2(480,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.RIGHT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.SKELETON,0,0,1,100,14,100,1,1,0,ROLE.SKELETON,0,1,1,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1200,800),false,false,true,true),"melee cutoff fixture")
	tick_host(h,90)
	check(h.frame_info().melee_intercepts>0,"following pursuer predicts rear target cutoff")
	h.shutdown()

func test_native_group_volley() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(200,170),Vector2(200,340),Vector2(200,510)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.RIGHT,Vector2.RIGHT])
	var meta:=PackedFloat64Array()
	for i in 3:
		meta.append_array(PackedFloat64Array([1,ROLE.RANGED,0,i,0,100,14,100,1,1]))
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1200,800),false,false,true,true),"group volley setup")
	h.campaign_player_init(Vector2(560,340),100,14)
	tick_host(h,1)
	var first:=h.campaign_ranged_state(1)
	var second:=h.campaign_ranged_state(2)
	check(first[2]>=0 and first[2]==second[2] and first[3]==second[3] and first[3]==h.campaign_ranged_state(3)[3],"group shares launch time")
	check(is_equal_approx(first[3]-h.frame_info().clock,.8),"group opens legacy 0.8 s volley")
	tick_host(h,30)
	check(h.frame_info().volley_shots==0,"no early group launch")
	h.campaign_lightning_field(points[0])
	tick_host(h,20)
	check(h.frame_info().volley_shots==2 and h.statistics().event_counts[5]==2,"interrupted member skips volley without cancelling peers")
	tick_host(h,75)
	check(h.frame_info().volley_shots==2,"second volley does not launch early")
	tick_host(h,8)
	check(h.frame_info().volley_cycles>=2 and h.frame_info().volley_shots==5,"second volley keeps original 1.35 s interval")
	h.shutdown()

func test_native_pursuit_assignment() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array()
	var points:=PackedVector2Array()
	var faces:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in 16:
		ids.append(i+1)
		points.append(Vector2(200,280+i*10))
		faces.append(Vector2.RIGHT)
		meta.append_array(PackedFloat64Array([1,ROLE.RANGED,0,i,0,100,14,100,1,1]))
	check(h.setup(ids,points,faces,meta,Rect2(0,0,2200,800),false,false,true,true),"pursuit quota fixture")
	h.campaign_player_init(Vector2(1000,360),100,14)
	check(h.campaign_set_pursuit(true),"enable pursuit")
	tick_host(h,1)
	check(h.frame_info().pursuing==4,"pursuit keeps twelve main archers")
	var detached:=0
	for i in range(1,17):
		var state:=h.campaign_ranged_state(i)
		if state[0]:
			detached+=1
			check(state[3]>0 and state[2]==-1,"pursuit fires beyond normal range outside volley")
	check(detached==4,"four detached archers")
	tick_host(h,22)
	check(h.frame_info().pursuit_shots==4 and h.frame_info().volley_shots==0,"detached shots release before main volley")
	h.campaign_set_pursuit(false)
	tick_host(h,6)
	check(h.frame_info().pursuing==0,"disabling pursuit returns members to main")
	h.shutdown()

func test_native_mage_pursuit() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array()
	var points:=PackedVector2Array()
	var faces:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in 8:
		ids.append(i+1)
		points.append(Vector2(240,300+i*10))
		faces.append(Vector2.RIGHT)
		meta.append_array(PackedFloat64Array([1,ROLE.MAGE,0,i,0,100,14,100,1,1]))
	check(h.setup(ids,points,faces,meta,Rect2(0,0,2200,800),false,false,true,true),"mage pursuit fixture")
	h.campaign_player_init(Vector2(1000,340),100,14)
	h.campaign_set_pursuit(true)
	tick_host(h,1)
	check(h.frame_info().pursuing==1,"mage quota respects main minimum")
	var detached:=0
	for i in range(1,9):
		var state:=h.campaign_ranged_state(i)
		if state[0]:
			detached=i
			check(is_equal_approx(state[3]-h.frame_info().clock,.60),"mage uses individual 0.60 s windup at extended range")
	check(detached>0,"mage detaches from group")
	tick_host(h,38)
	check(h.frame_info().pursuit_shots==1,"mage pursuit shot launches")
	h.shutdown()

func test_native_rear_safety() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2])
	var points:=PackedVector2Array([Vector2(300,300),Vector2(365,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.RANGED,0,0,1,100,14,100,1,1,1,ROLE.SKELETON,1,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"rear safety fixture")
	tick_host(h,8)
	check(h.campaign_ranged_state(1)[1] and h.campaign_unit(1)[1].x<300,"near melee threat triggers retreat")
	check(h.campaign_ranged_state(1)[3]==-INF,"retreat interrupts aiming")
	h.queue_command(1,2,1000,Vector2.RIGHT)
	tick_host(h,6)
	check(h.campaign_ranged_state(1)[1],"rear unit waits before rejoin")
	tick_host(h,30)
	check(not h.campaign_ranged_state(1)[1],"rear safety rejoin after pressure ends")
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
	test_knight()
	test_player_weapons()
	test_native_skills()
	test_support_parity()
	test_iron_will()
	test_ranged_aim_lock()
	test_rank_and_dash()
	test_sentry_left()
	test_native_ward_wall()
	test_native_shield_line()
	test_native_melee_posts()
	test_native_melee_actions()
	test_native_melee_lock_and_cover()
	test_native_giant_sweep()
	test_native_melee_cutoff()
	test_native_group_volley()
	test_native_pursuit_assignment()
	test_native_mage_pursuit()
	test_native_rear_safety()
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
	# Native death marks inactive; the legacy handoff must preserve a deployed grave.
	var fallen: BattalionBattle.Soldier
	for unit: BattalionBattle.Soldier in arena._engine6.records:
		if unit.team==0 and unit.undead and unit.hp>0.0:
			fallen=unit
			arena._engine6.host.queue_command(1,arena._engine6.ids_by_unit[unit],100000.0,Vector2.RIGHT)
			break
	check(fallen!=null,"victory grave fixture")
	arena._physics_process(1.0/60.0)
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
	check(fallen!=null and fallen.hp>0.0 and map.victory_revived>0,"native fallen ally restored at victory")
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
