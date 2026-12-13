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
	old.set_wall_rows(false)
	candidate.set_wall_rows(true)
	for sim in [old,candidate]:sim.set_operation_counting(true)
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
	for k in a:
		if k!="wall_candidates":check(a[k]==b[k],"unchanged "+label+" "+k)
	var extra:=candidate.wall_row_statistics()
	check(a.wall_candidates-b.wall_candidates==extra.skipped_walls,"accounted skipped candidates "+label)
	if number<=64:
		check(extra.queries>0 and extra.skipped_walls>0,"index exercised "+label)
		check(a.wall_candidates>b.wall_candidates+extra.build_entries+extra.queries,"net work reduction "+label)
	else:check(extra.queries==0 and a==b,"64-bit bound fallback "+label)
	rows.append({"label":label,"reference":a,"candidate":b,"index":extra})
func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	visit("mixed_teams",32)
	visit("slot63",64)
	visit("over64",65)
	var f:=FileAccess.open("user://engine6_wall_row_test.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"checks":checks,"failures":failures,"rows":rows},"  "))
		f.close()
	else:check(false,"write evidence")
	print("WALL_ROW_TEST checks=",checks," failures=",failures," rows=",JSON.stringify(rows))
	quit(int(failures>0))
