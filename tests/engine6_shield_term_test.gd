extends SceneTree
const FIELD=Rect2(-1800,-1800,7000,6000)
var checks:=0
var failures:=0
var rows: Array=[]
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func state(sim: BulletSimulation,damage: PackedFloat32Array) -> Array:
	return [damage,sim.get_impacts(),sim.get_player_damage(),sim.get_arcane_direct_damage(),sim.get_shell_hits(),sim.get_shell_profiles(),sim.get_chain_hits(),sim.get_chain_velocities(),sim.get_chain_trails(),sim.get_chain_arrivals(),sim.get_largest_player_hit(),sim.get_army_participation(),sim.render_buffers(sim.get_count())]
func visit(label: String,number: int) -> void:
	var old:=BulletSimulation.new()
	var candidate:=BulletSimulation.new()
	old.set_shield_term_reuse(false)
	candidate.set_shield_term_reuse(true)
	for sim in [old,candidate]:
		sim.set_shield_bounds(false) # isolate the historical quadratic-term experiment
		sim.set_operation_counting(true)
	var rng:=RandomNumberGenerator.new()
	rng.seed=7251
	var bodies:=PackedVector2Array([Vector2(600,600),Vector2(1600,600),Vector2(1100,1000),Vector2(2000,900)])
	var units:=PackedVector4Array([Vector4.ZERO,Vector4(1,-1,0,0),Vector4(0,1,0,.8),Vector4(1,-1,0,0)])
	for tick in 24:
		var edges:=PackedVector4Array()
		var walls:=PackedVector4Array()
		for i in number:
			var j:=number-1-i if tick%2==1 else i
			var y:=100.0+j*31.0+tick*2.0
			var x:=900.0+(j%3)*140.0
			if j==0:y=-600.0
			if j==number-1:y=3700.0
			edges.append(Vector4(x,y,x+80,y+18))
			edges.append(Vector4(x+80,y+18,x+110,y-12))
			var team: int=-1 if number>=64 else [-2,0,1,-1][j%4]
			walls.append(Vector4(team,45.0,i*2,i*2+2))
		for i in 150:
			var p:=Vector2(rng.randf_range(-700,3200),rng.randf_range(-1000,4000))
			var v:=Vector2(rng.randf_range(-2500,2500),rng.randf_range(-2500,2500))
			if i%27==0:v=Vector2(50000,50000)
			if i%31==0:p=Vector2(900,100+tick*2-7.5);v=Vector2(1500,0)
			for sim in [old,candidate]:sim.spawn(p,v,i%2,3,1.2,i%31,0,false,0,i%3==0)
		if tick==12:
			for sim in [old,candidate]:sim.clear()
		var radii:=PackedFloat32Array([14,14,26,14])
		var shield:=PackedVector4Array([Vector4(600,600,604,603),Vector4(96,40,0,0)])
		var boss_shield:=PackedVector4Array([Vector4(1600,600,1598,601),Vector4(96,40,0,0)])
		var a:=old.advance(1.0/60,bodies,edges,walls,4,FIELD,units,true,radii,shield,{}, {},PackedInt64Array(),PackedInt32Array(),0,boss_shield)
		var b:=candidate.advance(1.0/60,bodies,edges,walls,4,FIELD,units,true,radii,shield,{}, {},PackedInt64Array(),PackedInt32Array(),0,boss_shield)
		check(state(old,a)==state(candidate,b),"exact collision and buffer "+label+" "+str(tick))
	var a:=old.operation_statistics()
	var b:=candidate.operation_statistics()
	check(a==b,"all existing collision counters identical "+label)
	var reuse:=candidate.shield_term_reuse_count()
	check(old.shield_term_reuse_count()==0,"reference path exercised "+label)
	check(reuse==b.player_shield_circle_tests+b.boss_shield_circle_tests and reuse>0,"exact reused quadratic terms "+label)
	rows.append({"label":label,"reference":a,"candidate":b,"reuses":reuse})
# Moving shields with actual incoming contacts, interior spawns, tangents,
# very short life, high speed and exceptional radius/motion. Bounded headless
# correctness and paired CPU fixture; no graphics/stress benchmark.
func bounds_case(counted: bool,reverse: bool) -> void:
	var sim:=BulletSimulation.new()
	var peer:=BulletSimulation.new()
	check(sim.shield_bounds_enabled(),"default shield bounds")
	peer.set_shield_bounds(false)
	for b in [sim,peer]:
		b.set_operation_counting(counted)
		b.set_work_profiling(true)
	sim.set_collision_probe(peer,reverse)
	var rng:=RandomNumberGenerator.new()
	rng.seed=83919
	var contact_ticks:=0
	for tick in 48:
		sim.clear()
		var pc:=Vector2(600+tick*2,600)
		var bc:=Vector2(1600-tick*2,620)
		var pm:=Vector2(10,-4) if tick%7!=0 else Vector2(300,0)
		var bm:=Vector2(-8,6) if tick%11!=0 else Vector2.ZERO
		var radius:=96.0 if tick%13!=0 else 600.0
		var bodies:=PackedVector2Array([pc+pm,bc+bm,Vector2(900,400),Vector2(1200,800)])
		var units:=PackedVector4Array([Vector4.ZERO,Vector4(1,-1,0,0),Vector4(0,1,0,.8),Vector4(1,-1,0,0)])
		var shield:=PackedVector4Array([Vector4(pc.x,pc.y,pc.x+pm.x,pc.y+pm.y),Vector4(radius,1.0 if tick%9==0 else 120.0,0,0)])
		var boss:=PackedVector4Array([Vector4(bc.x,bc.y,bc.x+bm.x,bc.y+bm.y),Vector4(96,1.0 if tick%8==0 else 120.0,0,0)])
		for i in 240:
			var team:=i%2
			var center:=pc if team==1 else bc
			var r:=radius if team==1 else 96.0
			var pos:=Vector2(rng.randf_range(-700,3200),rng.randf_range(-1000,3400))
			var vel:=Vector2(rng.randf_range(-1200,1200),rng.randf_range(-1200,1200))
			match i%24:
				0,1: pos=center;vel=Vector2.ZERO
				2,3: pos=center+Vector2(-r-12,0);vel=Vector2(1400,0)
				4,5: pos=center+Vector2(-18,r+3.5);vel=Vector2(1800,0)
				6,7: pos=center+Vector2(-800,0);vel=Vector2(60000,0)
				8,9: pos=center+Vector2(-r-2,0);vel=Vector2(-100,0)
				10,11: pos=center+Vector2(-r-8,0);vel=Vector2(900,0)
				12,13: pos=center+Vector2(-r-8,r+8);vel=Vector2(600,-600)
			sim.spawn(pos,vel,team,3,.004 if i%17==0 else 1.0,i%33)
		var dt:=0.0 if tick%19==0 else 1.0/60.0
		sim.advance(dt,bodies,PackedVector4Array([Vector4(1100,300,1100,900)]),PackedVector4Array([Vector4(0,50,0,1)]),4,FIELD,units,true,PackedFloat32Array([14,38,14,14]),shield,{}, {},PackedInt64Array(),PackedInt32Array(),0,boss)
		check(sim.collision_probe_statistics().mismatches==0,"shield bounds state exact "+str(tick))
		if sim.get_impacts().size()>0:contact_ticks+=1
	check(contact_ticks>0,"nearby contacts exercised")
	check(sim.collision_probe_statistics().ticks==48,"all shield ticks compared")
	var ref:=peer.operation_statistics()
	var actual:=sim.operation_statistics()
	var bounds:=sim.shield_bounds_statistics()
	if counted:
		check(bounds.player_rejected>0 and bounds.boss_rejected>0,"both shields reject remote shots")
		check(actual.player_shield_circle_tests>0 and actual.boss_shield_circle_tests>0,"both shields retain near tests")
		check(actual.player_shield_circle_tests<ref.player_shield_circle_tests and actual.boss_shield_circle_tests<ref.boss_shield_circle_tests,"both shield tests reduced")
		for key in ref:
			if key not in ["player_shield_circle_tests","boss_shield_circle_tests"]:
				check(ref[key]==actual[key],"other counters exact "+key)
	print("SHIELD_BOUNDS_FIXTURE ",JSON.stringify({"counted":counted,"reverse":reverse,"contact_ticks":contact_ticks,"bounds":bounds,"reference":ref,"candidate":actual,"old_work":peer.work_statistics(),"new_work":sim.work_statistics(),"parity":sim.collision_probe_statistics()}))
	sim.set_collision_probe(null,false)

func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	visit("mixed_teams",32)
	visit("slot63",64)
	visit("over64",65)
	bounds_case(true,false)
	bounds_case(false,true)
	bounds_case(false,false)
	var f:=FileAccess.open("user://engine6_shield_term_test.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"checks":checks,"failures":failures,"rows":rows},"  "))
		f.close()
	else:check(false,"write evidence")
	print("SHIELD_TERM_TEST checks=",checks," failures=",failures," rows=",JSON.stringify(rows))
	quit(int(failures>0))
