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
		var packet:Array=batch.campaign_roster_packet()
		var ids:PackedInt64Array=packet[0]
		var v:PackedFloat64Array=packet[1]
		var reconstructed:Array=[]
		for j in ids.size():
			var k:=j*16
			reconstructed.append([ids[j],Vector2(v[k],v[k+1]),Vector2(v[k+2],v[k+3]),Vector2(v[k+4],v[k+5]),v[k+6],bool(v[k+7]),v[k+8],v[k+9],v[k+10],v[k+11],v[k+12],Vector2(v[k+13],v[k+14])])
		check(reconstructed==batch.campaign_roster(),"exact packed mirror payload")
		check(old.campaign_events()==batch.campaign_events(),"exact ordered events")
	old.shutdown()
	batch.shutdown()

func style_pair(sim: BulletSimulation,capacity: int,label: String) -> void:
	sim.set_projectile_style_table(false)
	var old: Array=sim.render_buffers(capacity)
	sim.set_projectile_style_table(true)
	var fresh: Array=sim.render_buffers(capacity)
	for i in 2:
		check(old[i].to_byte_array()==fresh[i].to_byte_array(),"byte exact "+label+" "+str(i))

func test_projectile_style_table() -> void:
	var sim:=BulletSimulation.new()
	check(sim.projectile_style_table_enabled(),"default style table active")
	# Both teams, all authored kinds plus unknown signed kinds, zero/axis/
	# arbitrary velocities. Guidance changes direction after spawning.
	for team in [0,1,3]:
		for kind in range(-1,35):
			for velocity: Vector2 in [Vector2.ZERO,Vector2(-100,0),Vector2(0,-90),Vector2(50,100)]:
				sim.spawn(Vector2(400+kind*2,300+team*20),velocity,team,1.0,1.0,kind,77)
	style_pair(sim,0,"empty output")
	style_pair(sim,17,"truncated output")
	style_pair(sim,sim.get_count(),"all kinds and teams")
	style_pair(sim,sim.get_count()+64,"neutral tail")
	var bounds:=Rect2(-1000,-1000,3000,3000)
	for tick in 8:
		sim.advance(1.0/60.0,PackedVector2Array([Vector2(-900,-900),Vector2(-800,-800)]),PackedVector4Array(),PackedVector4Array(),4.0,bounds,PackedVector4Array(),false,PackedFloat32Array(),PackedVector4Array(),{77:Vector2(100,700+tick*20)})
		style_pair(sim,sim.get_count()+32,"guided moving "+str(tick))
	sim.clear()
	style_pair(sim,64,"cleared tail")
	sim.spawn(Vector2(99,100),Vector2(-10,20),1,1.0,3.0,27)
	style_pair(sim,128,"blade after regrow")

# Force pool reuse past its ring depth while callers retain earlier arrays.
# Byte comparison includes capacity tail, previous transform and signed zero.
func test_render_buffer_pool() -> void:
	var sim:=BulletSimulation.new()
	var held: Array=[]
	var saved: Array=[]
	for i in 90:
		sim.spawn(Vector2(100+i,120),Vector2(40+i,17),i%2,1.0,.12+float(i%7)*.12,i%33)
	var bounds:=Rect2(-1000,-1000,3000,3000)
	sim.set_work_profiling(true)
	for t in 18:
		if t==10:
			for i in 90:
				sim.spawn(Vector2(150+i,230),Vector2(10,-80),i%2,1.0,1.0,i%33)
		sim.advance(1.0/60.0,PackedVector2Array([Vector2(-900,-900),Vector2(-800,-800)]),PackedVector4Array(),PackedVector4Array(),4.0,bounds,PackedVector4Array(),false,PackedFloat32Array(),PackedVector4Array())
		var cap: int=128 if t<8 else 64 if t<10 else 256
		var old: Array=sim.render_buffers(cap,0)
		var fresh: Array=sim.render_buffers(cap,2)
		for k in 2:
			check(old[k].to_byte_array()==fresh[k].to_byte_array(),"pool byte parity "+str(t)+"/"+str(k))
		for j in held.size():
			for k in 2:
				check(held[j][k].to_byte_array()==saved[j][k],"held buffer unchanged "+str(t)+"/"+str(j)+"/"+str(k))
		held.append(fresh)
		saved.append([fresh[0].to_byte_array(),fresh[1].to_byte_array()])
		if held.size()>5:
			held.pop_front()
			saved.pop_front()
	check(sim.work_statistics().buffer_cow_relocations>0,"shared array detached rather than mutated")
	sim.release_render_buffer_pool()
	sim.clear()
	for j in held.size():
		for k in 2:
			check(held[j][k].to_byte_array()==saved[j][k],"held buffer survives release "+str(j)+"/"+str(k))
	sim.spawn(Vector2(0,0),Vector2(1,0),0,1.0,1.0,31)
	var old: Array=sim.render_buffers(64,0)
	var fresh: Array=sim.render_buffers(64,2)
	for k in 2:
		check(old[k].to_byte_array()==fresh[k].to_byte_array(),"pool regrow byte parity "+str(k))
	sim.set_work_profiling(false)
	# Default policy detects sharing and switches back to fresh allocation,
	# preserving held snapshots. It retries only after explicit release.
	var guarded:=BulletSimulation.new()
	check(guarded.render_buffer_pool_enabled(),"production pool default")
	guarded.spawn(Vector2(120,120),Vector2.RIGHT,1,1.0,2.0,24)
	var keep: Array=[]
	for i in 4:keep.append(guarded.render_buffers(64))
	check(not guarded.render_buffer_pool_active(),"automatic COW guard suspended pool")
	guarded.set_work_profiling(true)
	var ref: Array=guarded.render_buffers(64,0)
	var actual: Array=guarded.render_buffers(64)
	for k in 2:check(ref[k].to_byte_array()==actual[k].to_byte_array(),"guarded fresh bytes "+str(k))
	check(guarded.work_statistics().buffer_resize_calls==4,"guard uses fresh allocation")
	guarded.release_render_buffer_pool()
	check(guarded.render_buffer_pool_active(),"pool resets at empty or clear")

func test_arrow_flight() -> void:
	var sim:=BulletSimulation.new()
	var field:=Rect2(0,0,2200,1000)
	var bodies:=PackedVector2Array([Vector2(50,50),Vector2(50,90)])
	sim.set_arrow_field(field)
	sim.spawn(Vector2(100,500),Vector2(710,0),0,1,INF,3)
	sim.spawn(Vector2(100,600),Vector2(710,0),1,1,INF,3)
	var data: PackedFloat32Array=sim.render_buffers(2)[0]
	check(is_equal_approx(data[0],34.0/10.5) and is_equal_approx(data[5],10.0/10.5),"arrow dimensions")
	check(data[11]==.9375 and data[23]==.8125,"two faction arrow tiles")
	for i in 120:
		sim.advance(1.0/60.0,bodies,PackedVector4Array(),PackedVector4Array(),4,field.grow(180),PackedVector4Array(),true,PackedFloat32Array())
	check(sim.get_count()==2,"arrows survive old 1.15s lifetime")
	for i in 60:
		sim.advance(1.0/60.0,bodies,PackedVector4Array(),PackedVector4Array(),4,field.grow(180),PackedVector4Array(),true,PackedFloat32Array())
	check(sim.get_count()==0,"arrows leave actual field, not padded bounds")
	sim.spawn(Vector2(100,500),Vector2(710,0),0,1,INF,3)
	sim.advance(.5,bodies,PackedVector4Array([Vector4(300,400,300,600)]),PackedVector4Array([Vector4(-2,1000,0,1)]),4,field.grow(180),PackedVector4Array(),true,PackedFloat32Array())
	check(sim.get_count()==0 and sim.get_impacts().size()>=6,"arrow terrain contact consumes shot")
	var atlas:=BulletField.projectile_atlas().get_image()
	check(atlas.get_size()==Vector2i(640,64),"shared arrow atlas extended")
	check(atlas.get_pixel(512+56,32).a>0.5 and atlas.get_pixel(576+56,32).a>0.5,"both arrowheads present")
	check(atlas.get_pixel(512+20,23)!=atlas.get_pixel(576+20,23),"faction feathers distinct")

func test_native_archer_flight() -> void:
	var h:=IndependentBattleHost.new()
	var field:=Rect2(0,0,2400,1100)
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(500,500)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1]),field,false,false,true,true),"native archer setup")
	check(h.configure_terrain(PackedVector2Array(),true,true,true),"native arrow empty terrain")
	check(h.campaign_player_init(Vector2(900,500),100,14),"native arrow target")
	var fired:=false
	for i in 120:
		h.request_tick()
		h.campaign_sync()
		if h.frame_info().bullets>0:
			fired=true
			break
	check(fired,"native archer fires within attack reach")
	if fired:
		# Dodge and remove the source so the only survivor is the actual
		# launched arrow, rather than a subsequent shot.
		h.campaign_player_body(Vector2(900,100),14,false)
		h.queue_command(1,1,1000,Vector2.RIGHT)
		for i in 90:
			h.request_tick()
			h.campaign_sync()
		check(h.frame_info().bullets==1,"native launched arrow outlives finite flight cap")
		for i in 120:
			h.request_tick()
			h.campaign_sync()
		check(h.frame_info().bullets==0,"native launched arrow removed at map edge")
	h.shutdown()

func run() -> void:
	test_duel_parity()
	test_arrow_flight()
	test_native_archer_flight()
	test_projectile_style_table()
	test_render_buffer_pool()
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
