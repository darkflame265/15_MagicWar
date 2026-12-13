extends SceneTree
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

func make_host() -> IndependentBattleHost:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2])
	var points:=PackedVector2Array([Vector2(120,120),Vector2(700,120)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.SKELETON,0,0,1,80,14,80,1,1,1,9,1,0,0,600,20,600,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,900,600),false,false,true,true),"host setup")
	check(h.configure_terrain(PackedVector2Array(),true,true,true),"terrain setup")
	h.campaign_sync()
	return h

func test_duel_parity() -> void:
	var old:=make_host()
	var batch:=make_host()
	for i in 90:
		var boss: Array=[2,Vector2(700,120),Vector2.ZERO,Vector2.LEFT,600.0-i,true,Vector3.ZERO,Vector3.ZERO,Vector2.ZERO]
		var unit: Array=[1,Vector2(120+i,120),Vector2(2,0),Vector2.RIGHT,80.0-i*.1,true,Vector3(.1 if i%4==0 else 0.0,.2,1),Vector3(2,.3,.4),Vector2.ZERO]
		if i%3==0:unit.append(Vector2(300,200))
		var rows: Array=[boss,unit]
		for h in [old,batch]:
			check(h.campaign_player_init(Vector2(400,400),17.0,3.0),"same player")
		for r: Array in rows:
			check(old.campaign_duel_state(r[0],r[1],r[2],r[3],r[4],r[5],r[6],r[7],r[8]),"old state")
			if r.size()==10:check(old.campaign_duel_escape(r[0],r[9]),"old escape")
		if i==2:
			check(not batch.call("campaign_duel_batch",[boss,[0]]),"atomic invalid batch")
		check(batch.call("campaign_duel_batch",rows),"ordered batch")
		for h in [old,batch]:
			check(h.request_tick(),"duel tick")
			h.campaign_sync()
		check(old.statistics().checksum==batch.statistics().checksum,"exact checksum")
		check(old.campaign_roster()==batch.campaign_roster(),"exact roster")
		check(old.campaign_events()==batch.campaign_events(),"exact ordered events")
	old.shutdown()
	batch.shutdown()

func run() -> void:
	test_duel_parity()
	var sim:=BulletSimulation.new()
	for kind in range(31):
		sim.spawn(Vector2(100+kind,150),Vector2(50,100),kind%2,1.0,2.0,kind)
	var small: Array=sim.render_buffers(31)
	var large: Array=sim.render_buffers(512)
	var neutral:=PackedFloat32Array([1,0,0,0,0,1,0,0,.28,.85,1,1])
	for k in 2:
		var a: PackedFloat32Array=small[k]
		var b: PackedFloat32Array=large[k]
		check(a.size()==31*12 and b.size()==512*12,"capacity shape")
		check(a==b.slice(0,31*12),"live prefix exact")
		for i in range(31,512):
			check(b.slice(i*12,(i+1)*12)==neutral,"neutral tail")
	var h:=make_host()
	check(h.has_method("campaign_duel_batch"),"native batch available")
	var row: Array=[1,Vector2(200,150),Vector2(2,0),Vector2.RIGHT,75.0,true,Vector3.ZERO,Vector3.ZERO,Vector2.ZERO,Vector2(300,200)]
	check(not h.call("campaign_duel_batch",[row,[0]]),"malformed row rejected")
	check(not h.call("campaign_duel_batch",[row,[0,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,0.0,false,Vector3.ZERO,Vector3.ZERO,Vector2.ZERO]]),"invalid id rejected")
	var retired: Array=row.duplicate()
	retired[8]=Vector2(1,3)
	check(not h.call("campaign_duel_batch",[row,retired]),"nonzero retired slot rejected atomically")
	check(h.call("campaign_duel_batch",[row]),"valid batch accepted")
	h.shutdown()
	print("DUEL_BUFFER_TEST checks=",checks," failures=",failures)
	quit(int(failures!=0))
