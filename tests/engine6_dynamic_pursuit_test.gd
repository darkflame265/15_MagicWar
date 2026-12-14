extends SceneTree
const ROLE=BattalionBattle.Role
var checks:=0
var failures:=0
var canvas:Node2D
var atlases:Array[RID]=[]

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func tick(h: IndependentBattleHost,n: int) -> void:
	for i in n:
		if not h.request_tick():
			check(false,"native tick")
			return
		h.campaign_sync()

func fixture(player: Vector2,mode: int) -> IndependentBattleHost:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array()
	var points:=PackedVector2Array()
	var faces:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for row in [[0,ROLE.SHIELD,8,600,320,500],[0,ROLE.RANGED,4,600,528,500],[0,ROLE.KNIGHT,4,600,632,500],[1,ROLE.SHIELD,10,1100,300,40],[1,ROLE.KNIGHT,10,1150,325,40],[1,ROLE.RANGED,12,1350,300,30],[1,ROLE.MAGE,4,1450,355,30],[1,ROLE.CLERIC,4,1520,355,35]]:
		var team: int=row[0]
		var role: int=row[1]
		for n in int(row[2]):
			ids.append(ids.size()+1)
			points.append(Vector2(float(row[3])+float(n%2)*42,float(row[4])+float(n/2)*70))
			faces.append(Vector2.RIGHT if team==0 else Vector2.LEFT)
			meta.append_array(PackedFloat64Array([team,role,role,n,int(team==0),row[5],14,row[5],1,1]))
	check(h.setup(ids,points,faces,meta,Rect2(0,0,3200,2200),false,false,true,true),"real native roster import")
	check(h.configure_terrain(PackedVector2Array(),true,true,true),"existing terrain owner")
	check(h.campaign_player_init(player,200,14),"player native body")
	if mode==2:
		check(h.has_method("campaign_set_dynamic_pursuit"),"dynamic native capability")
		if not h.has_method("campaign_set_dynamic_pursuit"):
			return h
		check(h.campaign_set_dynamic_pursuit(true),"dynamic command")
	else:
		check(h.campaign_set_pursuit(true),"legacy command")
	tick(h,1)
	return h

func responding(h: IndependentBattleHost, id: int) -> bool:
	var state:=h.campaign_ranged_state(id)
	return state.size()>6 and state[6]

func verify_target_rings(h:IndependentBattleHost,expect_flash:bool) -> void:
	var expected:=0
	var committed:=0
	for row in h.campaign_roster():
		var state:=h.campaign_ranged_state(int(row[0]))
		if state.size()>8 and state[7]:
			expected+=1
			if state[8]:committed+=1
	h.set_target_ring_level(2)
	var before:String=h.statistics().checksum
	h.present(1.0,true,Rect2(),false)
	var stats:=h.statistics()
	check(stats.target_ring_count==expected,"render count equals authoritative target state")
	check(stats.target_ring_committed==committed,"attack emphasis follows target state")
	if expect_flash:check(expected>0 and stats.target_ring_flashes>0,"new target acquisition flash")
	h.set_target_ring_level(0)
	h.present(1.0,true,Rect2(),false)
	check(h.statistics().target_ring_count==0 and h.statistics().checksum==before,"disable only changes presentation")
	h.set_target_ring_level(1)
	h.present(1.0,true,Rect2(),false)
	check(h.statistics().target_ring_count==expected,"low emphasis uses same targets")
	h.set_target_ring_level(3)
	h.present(1.0,true,Rect2(),false)
	check(h.statistics().target_ring_count==expected,"high emphasis uses same targets")
	h.set_target_ring_level(2)

func run() -> void:
	canvas=Node2D.new()
	root.add_child(canvas)
	for atlas:Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:
		atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	var front:=fixture(Vector2(810,500),2)
	var front_count:int=front.frame_info().pressure_local
	check(front.frame_info().pursuing==0,"no fixed detachment at front")
	front.shutdown()
	var h:=fixture(Vector2(100,500),2)
	check(h.configure_render(canvas.get_canvas_item(),atlases),"target ring rendering fixture")
	verify_target_rings(h,false)
	check(h.statistics().target_ring_count==0,"safe position no highlighted enemies")
	check(h.frame_info().pressure_local==0 and h.frame_info().pursuing==0,"safe behind allies")
	check(h.campaign_blink(Vector2(1410,540)),"rear entry")
	tick(h,1)
	var rear:=h.frame_info()
	print("INDIVIDUAL_THREAT_REAR ",JSON.stringify(rear))
	check(rear.pursuing==0 and rear.pressure_local>front_count,"rear attracts more individual responses")
	check(rear.pressure_local>0 and rear.enemies==40,"no spawned or detached roster")
	var knights:=0
	for id in range(27,37):
		if responding(h,id):knights+=1
	check(knights==0,"knights retain ally targeting")
	var ranged:=0
	for id in range(37,53):
		if responding(h,id):ranged+=1
	check(ranged>0,"rear ranged units target player")
	verify_target_rings(h,true)
	tick(h,100)
	check(h.frame_info().pursuit_shots>0 and h.frame_info().player_hp<200,"real independent player-directed shots and damage")
	verify_target_rings(h,false)
	check(h.campaign_blink(Vector2(100,2000)),"withdraw")
	for i in 300:
		h.campaign_player_body(Vector2(100,2000),14,false)
		tick(h,1)
	check(h.frame_info().pressure_local==0 and h.frame_info().pursuing==0,"distant withdrawal restores army combat")
	verify_target_rings(h,false)
	check(h.statistics().target_ring_count==0,"withdrawal clears highlight")
	h.shutdown()
	# A nearby ally is initially the more credible threat. Player hit changes that.
	var hit:=IndependentBattleHost.new()
	check(hit.setup(PackedInt64Array([1,2]),PackedVector2Array([Vector2(700,500),Vector2(800,500)]),PackedVector2Array([Vector2.RIGHT,Vector2.LEFT]),PackedFloat64Array([0,ROLE.SHIELD,0,0,0,500,14,500,1,1,1,ROLE.SHIELD,0,0,0,40,14,40,1,1]),Rect2(0,0,2000,1200),false,false,true,true),"controlled closer ally fixture")
	check(hit.campaign_player_init(Vector2(1000,500),200,14),"controlled player")
	check(hit.campaign_set_dynamic_pursuit(true),"individual response enabled")
	tick(hit,1)
	check(not responding(hit,2),"nearer ally keeps shield engaged")
	hit.queue_command(1,2,5,Vector2.LEFT)
	tick(hit,16)
	check(responding(hit,2),"direct player damage triggers individual retaliation")
	hit.shutdown()
	var legacy:=fixture(Vector2(100,500),1)
	check(legacy.frame_info().pressure_local==0,"explicit historical API stays separate")
	legacy.shutdown()
	canvas.free()
	print("ENGINE6_INDIVIDUAL_THREAT checks=",checks," failures=",failures)
	quit(int(failures>0))
