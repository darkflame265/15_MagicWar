extends SceneTree
const Deployment=preload("res://battlefield/legion_deployment.gd")
const ROLE=BattalionBattle.Role
var checks:=0
var failures:=0

func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=12:printerr("FAIL ",label)

func test_queue() -> void:
	var b:=BattalionBattle.new()
	b.setup_gate_room(Rect2(0,0,1600,960),BarrierSystem.new(),BattleSpells.new())
	b.squads.clear()
	b.counts=Vector2i.ZERO
	for role in [ROLE.CLERIC,ROLE.MAGE,ROLE.RANGED,ROLE.KNIGHT,ROLE.SKELETON,ROLE.GIANT_SKELETON,ROLE.SHIELD]:
		b._add_squad(0,role,Vector2(200,480),Vector2.ZERO,2,true)
	var d:=Deployment.new()
	d.use_reference_timing=true
	d.use_live_portal_release=true
	var player:=Vector2(200,480)
	var portals:=PackedVector2Array([Vector2(225,340),Vector2(225,620)])
	d.stage(b,player,portals)
	var ordered:=d.queue.duplicate()
	check(ordered.size()==14 and not d.march_enabled,"no muster plan")
	var rank:=-1
	for u in ordered:
		check(d.rank(u.field_role)>=rank and u.deployment_pending and not u.active,"ordered hidden reserve")
		rank=d.rank(u.field_role)
	d.start(0.0)
	check(d.propose_live_wave(b,player,0.23,PackedVector3Array()).is_empty(),"initial rift delay")
	var blocked:=PackedVector3Array([Vector3(225,340,100),Vector3(225,620,100)])
	check(d.propose_live_wave(b,player,0.25,blocked).is_empty(),"fully blocked mouths wait, no distant spawn")
	check(d.live_probes==1 and d.live_blocked_probes==1,"one blocked probe")
	check(not d.live_wave_due(0.26) and not d.live_clearance_due(0.26),"no immediate retry or yield")
	check(d.propose_live_wave(b,player,0.26,blocked).is_empty() and d.live_probes==1,"blocked retry interval")
	check(d.propose_live_wave(b,player,0.34,blocked).is_empty(),"retry still blocked")
	check(not d.live_clearance_due(0.69) and d.live_clearance_due(0.71),"yield only after congestion grace")
	check(d.live_clearance_points.size()>0 and d.live_clearance_points.size()<=32,"bounded mouth points")
	for point in d.live_clearance_points:
		check(minf(point.distance_to(portals[0]),point.distance_to(portals[1]))<=67.0,"no displaced exit")
	var one_blocked:=PackedVector3Array([Vector3(225,340,100)])
	var wave:=d.propose_live_wave(b,player,0.75,one_blocked)
	check(not wave.is_empty() and wave.size()<14,"available second mouth releases prefix")
	if wave.is_empty():return
	for j in wave.size():
		check(wave[j][0]==ordered[j] and wave[j][1]==portals[1],"same rank order, alternate portal")
		check(wave[j][2].distance_to(wave[j][1])<=67.0,"near real mouth")
	check(d.pending()==14 and d.arrival_count==0 and ordered[0].deployment_pending,"proposal not yet active")
	check(not d.commit_live_wave(wave,wave.size()+1,0.75),"invalid acknowledgement rejected")
	check(d.commit_live_wave(wave,0,0.75) and d.pending()==14,"native rejection keeps queue")
	check(d.commit_live_wave(wave,1,0.75),"accepted prefix")
	check(d.pending()==13 and ordered[0].active and not ordered[0].deployment_pending,"one active before all release")
	check(not d.live_clearance_due(1.5) and d.live_clearance_points.is_empty(),"successful wave cancels yield")
	check(ordered[1].deployment_pending and not ordered[1].active,"unacknowledged suffix hidden")
	check(d.march_targets.is_empty() and d.march_moving.is_empty() and d.march_steps==0,"no forced formation or movement")
	var first: BattalionBattle.Soldier=ordered[0]
	var after_ai:=Vector2(700,340)
	first.position=after_ai
	first.previous=after_ai
	check(d.propose_live_wave(b,player,0.8,PackedVector3Array()).is_empty(),"wave spacing")
	var clock:=1.0
	while d.pending()>0 and clock<8.0:
		# Emulate native occupancy after prior active troops have left the mouths.
		wave=d.propose_live_wave(b,player,clock,PackedVector3Array())
		check(not wave.is_empty(),"next wave after clearing mouths")
		if wave.is_empty():break
		for j in wave.size():
			check(wave[j][0]==ordered[d.index+j],"stable priority suffix")
			check(wave[j][2].distance_to(wave[j][1])<=67.0,"all releases at actual mouths")
		check(d.commit_live_wave(wave,wave.size(),clock),"commit wave")
		clock+=0.25
	check(d.pending()==0 and d.arrival_count==14 and d.finished!=INF,"full queue drains")
	check(first.position==after_ai,"later waves do not overwrite earlier movement")
	check(d.march_steps==0 and d.march_targets.is_empty(),"no parking work")
	for u in ordered:
		check(u.active and not u.deployment_pending,"all activated exactly once")

func test_dense_and_reserve() -> void:
	var b:=BattalionBattle.new()
	b.setup_gate_room(Rect2(0,0,1600,960),BarrierSystem.new(),BattleSpells.new())
	b.squads.clear()
	b.counts=Vector2i.ZERO
	b._add_squad(0,ROLE.SKELETON,Vector2(200,480),Vector2.ZERO,5,true)
	var d:=Deployment.new()
	d.use_reference_timing=true
	d.use_live_portal_release=true
	var player:=Vector2(200,480)
	var portal:=Vector2(225,340)
	d.stage(b,player,PackedVector2Array([portal]))
	d.start(0.0)
	var ordered:=d.queue.duplicate()
	var blocked:=PackedVector3Array()
	for row in d._live_mouth_points(ordered[0],false):
		var point: Vector2=row[1]
		blocked.append(Vector3(point.x,point.y,1.0))
	var wave:=d.propose_live_wave(b,player,0.25,blocked)
	check(not wave.is_empty(),"dense in-mouth alternate when ordinary slots blocked")
	if wave.is_empty():return
	check(wave[0][2].distance_to(portal)<=67.0,"dense fallback stays inside mouth")
	check(d.commit_live_wave(wave,1,0.25),"one released before victory")
	var sealed:=PackedVector3Array([Vector3(portal.x,portal.y,100)])
	check(d.propose_live_wave(b,player,0.5,sealed).is_empty(),"remaining reserve blocked")
	check(not d.should_carry_live_reserve(0.5,0),"early victory grace starts")
	check(not d.should_carry_live_reserve(3.49,0),"no premature reserve handoff")
	check(not d.should_carry_live_reserve(3.6,1),"never carry during battle")
	check(not d.should_carry_live_reserve(3.7,0),"new victory grace")
	check(d.should_carry_live_reserve(6.71,0),"bounded post-clear handoff")
	check(d.carry_live_reserve(6.71) and d.live_carried_reserve==4 and d.pending()==0,"four hidden reserves preserved")
	for j in range(1,ordered.size()):
		check(ordered[j].deployment_pending and not ordered[j].active and ordered[j].hp>0.0,"reserve remains hidden and alive")
	b.victory_portal_reserve=true
	b._plan_victory_gathering()
	check(b._victory_waiting.size()==1 and b._victory_waiting[0]==ordered[0],"only emerged body gathers")
	var roster:=b.send_survivors(Vector2(100,100))
	var transferred:=0
	for group in roster:transferred+=group.health.size()
	check(transferred==5,"all reserves transfer with surviving unit")

func test_post_clear_absolute_deadline() -> void:
	var b:=BattalionBattle.new()
	b.setup_gate_room(Rect2(0,0,1600,960),BarrierSystem.new(),BattleSpells.new())
	b.squads.clear()
	b.counts=Vector2i.ZERO
	b._add_squad(0,ROLE.SKELETON,Vector2(200,480),Vector2.ZERO,4,true)
	var d:=Deployment.new()
	d.use_reference_timing=true
	d.use_live_portal_release=true
	d.stage(b,Vector2(200,480),PackedVector2Array([Vector2(225,340)]))
	d.start(0.0)
	check(not d.should_carry_live_reserve(1.0,0),"post-clear clock starts")
	for t in [2.0,4.0,6.0,8.0]:
		d.live_blocked_since=INF
		check(not d.should_carry_live_reserve(t,0),"ongoing progress inside absolute grace")
	check(d.should_carry_live_reserve(9.01,0),"post-clear trickle cannot postpone forever")
	check(not d.should_carry_live_reserve(9.02,1),"new enemy resets the absolute deadline")
	check(not d.should_carry_live_reserve(10.0,0),"new clear starts new deadline")
	check(d.should_carry_live_reserve(18.01,0),"absolute deadline applies after second clear")

func test_retry_budget() -> void:
	var b:=BattalionBattle.new()
	b.setup_gate_room(Rect2(0,0,1600,960),BarrierSystem.new(),BattleSpells.new())
	b.squads.clear()
	b.counts=Vector2i.ZERO
	b._add_squad(0,ROLE.SKELETON,Vector2(200,480),Vector2.ZERO,1,true)
	var d:=Deployment.new()
	d.use_reference_timing=true
	d.use_live_portal_release=true
	d.stage(b,Vector2(200,480),PackedVector2Array([Vector2(225,340)]))
	d.start(0.0)
	var snapshots:=0
	for i in 120:
		var clock:=0.25+float(i)/60.0
		if d.live_wave_due(clock):
			snapshots+=1
			d.propose_live_wave(b,Vector2(200,480),clock,PackedVector3Array([Vector3(225,340,100)]))
	check(snapshots==24 and d.live_probes==24 and d.live_blocked_probes==24,"120 ticks only 24 blocked occupancy probes")
	check(d.pending()==1 and d.arrival_count==0,"retry budget cannot lose reserves")
	print("LIVE_PORTAL_RETRY ticks=120 occupant_probes=",snapshots)

func tick(h: IndependentBattleHost) -> void:
	check(h.request_tick(),"native tick")
	h.campaign_sync()

func test_native(h: IndependentBattleHost) -> void:
	# New 18-column ABI. Pending positive-health units are neither graves nor
	# participants. The first accepted skeleton gets its existing AI this tick.
	var ids:=PackedInt64Array([1,2,3,4])
	var points:=PackedVector2Array([Vector2(120,120),Vector2(120,120),Vector2(120,120),Vector2(700,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.RIGHT,Vector2.RIGHT,Vector2.LEFT])
	var meta:=PackedFloat64Array()
	for i in 4:
		var enemy:=i==3
		meta.append_array(PackedFloat64Array([int(enemy),ROLE.SKELETON if not enemy else ROLE.SHIELD,i,0,int(not enemy),100,16,100,int(enemy),1,-1,0,0,0,1,-1,100,int(not enemy)]))
	if not h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true):
		check(false,"pending ABI setup")
		return
	check(h.configure_terrain(PackedVector2Array(),true,true,true),"terrain")
	h.campaign_sync()
	check(h.campaign_occupants().size()==1,"pending absent from occupancy")
	for i in range(1,4):
		check(h.call("campaign_portal_pending",i) and h.campaign_visual_state(i)==0,"pending invisible")
	check(h.campaign_player_init(Vector2(400,600),100.0,14.0),"player")
	check(h.queue_command(1,2,999.0,Vector2.RIGHT),"queued attempted hit")
	for i in 30:tick(h)
	check(h.call("campaign_portal_pending",2) and h.campaign_unit(2)[4]==100.0,"pending never autoactivates or takes damage")
	check(h.campaign_unit(2)[1]==points[1] and h.campaign_unit(2)[2]==Vector2.ZERO,"pending never moves")
	check(not h.campaign_raise(Vector2.INF),"pending not resurrectable")
	var mouth:=Vector2(200,300)
	check(h.call("campaign_portal_release",1,mouth,Vector2.RIGHT,1.0),"release first")
	check(not h.call("campaign_portal_release",1,mouth,Vector2.RIGHT),"duplicate queued release refused")
	check(h.call("campaign_portal_release",2,mouth,Vector2.RIGHT),"blocked suffix proposed")
	check(h.call("campaign_portal_release",3,Vector2(200,400),Vector2.RIGHT),"later suffix proposed")
	tick(h)
	var row:=h.campaign_unit(1)
	check(not h.call("campaign_portal_pending",1) and row[5] and h.campaign_visual_state(1)==1,"first live")
	check(row[2].x>0 and row[2].y<0,"outer lane steers outward on release")
	check(row[1]!=mouth or row[2].length_squared()>0.0,"class AI runs in release tick")
	check(h.call("campaign_portal_pending",2) and h.call("campaign_portal_pending",3),"blocked suffix not released")
	check(h.campaign_occupants().size()==2,"only real bodies occupy space")
	check(not h.call("campaign_portal_release",1,mouth,Vector2.RIGHT),"already active not released twice")
	check(h.call("campaign_portal_release",2,Vector2(200,400),Vector2.RIGHT),"retry second")
	tick(h)
	check(not h.call("campaign_portal_pending",2) and h.call("campaign_portal_pending",3),"second fights before third")
	h.shutdown()

func test_native_clearance(h: IndependentBattleHost) -> void:
	var mouth:=Vector2(225,340)
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([mouth,mouth,Vector2(700,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.RIGHT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.CLERIC,0,0,1,100,14,100,1,1,-1,0,0,0,1,-1,100,0,
		0,ROLE.SKELETON,1,0,1,100,16,100,0,1,-1,0,0,0,1,-1,100,1,
		1,ROLE.SHIELD,2,0,0,100,16,0,0,1,-1,0,0,0,1,-1,100,0])
	if not h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true):
		check(false,"early victory fixture setup")
		return
	check(h.configure_terrain(PackedVector2Array(),true,true,true),"clearance terrain")
	h.campaign_sync()
	check(h.campaign_player_init(mouth,100.0,14.0),"player at mouth")
	tick(h)
	var before: Vector2=h.campaign_unit(1)[1]
	check(h.call("campaign_portal_clearance",2,PackedVector2Array([mouth]),Vector2.RIGHT),"request player-blocked mouth")
	tick(h)
	check(h.campaign_unit(1)[1]==before,"player-blocked mouth cannot move allies")
	check(h.campaign_player_init(Vector2(400,600),100.0,14.0),"player leaves mouth")
	var moved:=false
	for i in 45:
		check(h.call("campaign_portal_clearance",2,PackedVector2Array([mouth]),Vector2.RIGHT),"idle yield request")
		var previous: Vector2=h.campaign_unit(1)[1]
		tick(h)
		var current: Vector2=h.campaign_unit(1)[1]
		check(current.distance_to(previous)<=145.0/60.0+0.01,"continuous local step")
		check(current.distance_squared_to(mouth)+0.01>=previous.distance_squared_to(mouth),"yield never reverses toward mouth")
		moved=moved or current!=before
		if current.distance_to(mouth)>32.1:break
	check(moved and h.campaign_unit(1)[1].distance_to(mouth)>32.0,"idle ally frees mouth after enemies gone")
	check(h.call("campaign_portal_release",2,mouth,Vector2.RIGHT),"release after clearance")
	tick(h)
	check(not h.call("campaign_portal_pending",2) and h.campaign_unit(2)[5],"post-clear reserve can emerge")
	h.shutdown()

func test_rift_key() -> void:
	var d:=Deployment.new()
	d.use_reference_timing=true
	d.portals=PackedVector2Array([Vector2(100,100),Vector2(1000,100)])
	d.started=0.0
	var left:=Rect2(0,0,400,400)
	var right:=Rect2(800,0,400,400)
	check(d.rift_render_key(0.0,left).is_empty(),"initial invisible rift")
	var a:=d.rift_render_key(1.0,left)
	var b:=d.rift_render_key(1.0,right)
	check(a==[1.0,1.0,[Vector2(100,100),0,Vector2.RIGHT,90.0]],"left portal exact draw key")
	check(a==d.rift_render_key(1.0,left.grow(20.0)),"same visible set retains commands")
	check(b==[1.0,1.0,[Vector2(1000,100),1,Vector2.RIGHT,90.0]],"camera changes visible portal and preserves phase")
	check(a!=d.rift_render_key(1.01,left),"new physics clock changes draw key")
	check(d.rift_render_key(1.0,Rect2(2000,0,100,100)).is_empty(),"fully culled portal empty")
	d.finished=1.0
	check(d.rift_render_key(1.14,left)[1]<1.0,"closing opacity is retained exactly")
	check(d.rift_render_key(1.5,left).is_empty(),"finished portal clears")

func test_mixed_entry() -> void:
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(0,0,1600,960),BarrierSystem.new(),BattleSpells.new())
	battle.squads.clear()
	battle.counts = Vector2i.ZERO
	for role in [ROLE.SKELETON,ROLE.RANGED,ROLE.MAGE,ROLE.CLERIC,ROLE.GIANT_SKELETON,ROLE.SHIELD,ROLE.WARRIOR]:
		battle._add_squad(0,role,Vector2(200,480),Vector2.ZERO,40 if role==ROLE.SKELETON else (2 if role==ROLE.CLERIC else 4),true)
	var d := Deployment.new()
	d.use_live_portal_release = true
	var player := Vector2(500,480)
	d.stage(battle,player,PackedVector2Array([Vector2(200,340),Vector2(200,620)]))
	check(d.portals.size()==3 and d.vanguard_end==6 and d.queue.size()==62, "three exits, bounded vanguard")
	var roles := d.queue.map(func(u):return u.field_role)
	check(roles[0]==ROLE.WARRIOR and roles.find(ROLE.SKELETON)>=6, "warriors before weak troops")
	for role in [ROLE.RANGED,ROLE.MAGE,ROLE.CLERIC,ROLE.SKELETON]:
		check(roles.find(role)>=6 and roles.find(role)<15, "support mixed early "+str(role))
	d.start(0.0)
	var wave := d.propose_live_wave(battle,player,0.11,PackedVector3Array())
	check(wave.size()==6 and wave[0][0].field_role==ROLE.WARRIOR, "distinct first release")
	var seen := {}
	for u in d.queue:
		seen[u]=true
	check(seen.size()==62, "no duplicates")
	check(d.commit_live_wave(wave,2,0.11,battle), "partial native acknowledgement")
	wave = d.propose_live_wave(battle,player,0.18,PackedVector3Array())
	check(wave.size()==4 and wave[0][0]==d.queue[2], "finish vanguard before mixing")
	for i in 6:
		check(Deployment.portal_count([15,16,41,81,151,301][i])==i+1, "portal count "+str(i))

func test_boss_mouth() -> void:
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(0,0,1600,960),BarrierSystem.new(),BattleSpells.new())
	battle.squads.clear()
	battle.counts = Vector2i.ZERO
	battle.boss_army_combat = true
	for role in [ROLE.SKELETON, ROLE.WARRIOR]:
		battle._add_squad(0,role,Vector2(200,480),Vector2.ZERO,6,true)
	var d := Deployment.new()
	d.forward = Vector2.UP
	var player := Vector2(800,760)
	d.stage(battle,player,PackedVector2Array([Vector2(570,800),Vector2(1030,800)]))
	d.start(0.0)
	d.advance(battle,player,0.11)
	check(d.arrival_count==4 and battle.squads[0].soldiers[0].deployment_pending,"duel deploys warriors first")
	for event in d.arrivals:
		check(event.portal.y-event.landing.y==8 and absf(event.portal.x-event.landing.x)<=d.mouth_half,"upward duel mouth")
	d.advance(battle,player,0.12)
	check(d.arrival_count==4,"duel respects wave interval")

func run() -> void:
	test_boss_mouth()
	test_mixed_entry()
	test_rift_key()
	test_queue()
	test_dense_and_reserve()
	test_post_clear_absolute_deadline()
	test_retry_budget()
	var h:=IndependentBattleHost.new()
	var native_available:=h.has_method("campaign_portal_release") and h.has_method("campaign_portal_pending") and h.has_method("campaign_portal_clearance")
	if native_available:
		test_native(h)
		test_native_clearance(h)
	elif "--require-native" in OS.get_cmdline_user_args():check(false,"new native DLL required")
	print("LIVE_PORTAL_RELEASE checks=",checks," failures=",failures," native_tested=",native_available)
	quit(int(failures>0))
