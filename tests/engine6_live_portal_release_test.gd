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
	var one_blocked:=PackedVector3Array([Vector3(225,340,100)])
	var wave:=d.propose_live_wave(b,player,0.25,one_blocked)
	check(not wave.is_empty() and wave.size()<14,"available second mouth releases prefix")
	if wave.is_empty():return
	for j in wave.size():
		check(wave[j][0]==ordered[j] and wave[j][1]==portals[1],"same rank order, alternate portal")
		check(wave[j][2].distance_to(wave[j][1])<=67.0,"near real mouth")
	check(d.pending()==14 and d.arrival_count==0 and ordered[0].deployment_pending,"proposal not yet active")
	check(not d.commit_live_wave(wave,wave.size()+1,0.25),"invalid acknowledgement rejected")
	check(d.commit_live_wave(wave,0,0.25) and d.pending()==14,"native rejection keeps queue")
	check(d.commit_live_wave(wave,1,0.25),"accepted prefix")
	check(d.pending()==13 and ordered[0].active and not ordered[0].deployment_pending,"one active before all release")
	check(ordered[1].deployment_pending and not ordered[1].active,"unacknowledged suffix hidden")
	check(d.march_targets.is_empty() and d.march_moving.is_empty() and d.march_steps==0,"no forced formation or movement")
	var first: BattalionBattle.Soldier=ordered[0]
	var after_ai:=Vector2(700,340)
	first.position=after_ai
	first.previous=after_ai
	check(d.propose_live_wave(b,player,0.3,PackedVector3Array()).is_empty(),"wave spacing")
	var clock:=0.5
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
	check(not h.campaign_raise(),"pending not resurrectable")
	var mouth:=Vector2(200,300)
	check(h.call("campaign_portal_release",1,mouth,Vector2.RIGHT),"release first")
	check(not h.call("campaign_portal_release",1,mouth,Vector2.RIGHT),"duplicate queued release refused")
	check(h.call("campaign_portal_release",2,mouth,Vector2.RIGHT),"blocked suffix proposed")
	check(h.call("campaign_portal_release",3,Vector2(200,400),Vector2.RIGHT),"later suffix proposed")
	tick(h)
	var row:=h.campaign_unit(1)
	check(not h.call("campaign_portal_pending",1) and row[5] and h.campaign_visual_state(1)==1,"first live")
	check(row[1]!=mouth or row[2].length_squared()>0.0,"class AI runs in release tick")
	check(h.call("campaign_portal_pending",2) and h.call("campaign_portal_pending",3),"blocked suffix not released")
	check(h.campaign_occupants().size()==2,"only real bodies occupy space")
	check(not h.call("campaign_portal_release",1,mouth,Vector2.RIGHT),"already active not released twice")
	check(h.call("campaign_portal_release",2,Vector2(200,400),Vector2.RIGHT),"retry second")
	tick(h)
	check(not h.call("campaign_portal_pending",2) and h.call("campaign_portal_pending",3),"second fights before third")
	h.shutdown()

func run() -> void:
	test_queue()
	var h:=IndependentBattleHost.new()
	var native_available:=h.has_method("campaign_portal_release") and h.has_method("campaign_portal_pending")
	if native_available:test_native(h)
	elif "--require-native" in OS.get_cmdline_user_args():check(false,"new native DLL required")
	print("LIVE_PORTAL_RELEASE checks=",checks," failures=",failures," native_tested=",native_available)
	quit(int(failures>0))
