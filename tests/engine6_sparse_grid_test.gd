extends SceneTree
var checks:=0
var failures:=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func sample(sim: BulletSimulation,points: PackedVector2Array,units: PackedVector4Array,delta: float=0.1) -> Array:
	var damage:=sim.advance(delta,points,PackedVector4Array(),PackedVector4Array(),4.0,Rect2(-2000,-2000,9000,9000),units,true,PackedFloat32Array())
	return [damage,sim.get_impacts(),sim.get_player_damage(),sim.get_arcane_direct_damage(),sim.get_shell_hits(),sim.get_shell_profiles(),sim.get_chain_hits(),sim.get_chain_velocities(),sim.get_chain_trails(),sim.get_chain_arrivals(),sim.get_largest_player_hit(),sim.get_army_participation(),sim.render_buffers(sim.get_count())]

func scenario(sparse: bool,touched: bool,switch_modes: bool=false) -> Dictionary:
	var sim:=BulletSimulation.new()
	sim.set_sparse_grid(sparse)
	sim.set_body_bounds(false) # isolate historical sparse-grid policy
	sim.set_touched_grid(touched)
	sim.set_operation_counting(true)
	var trace: Array=[]
	for tick in 48:
		if switch_modes and tick in [9,21,32]:
			sparse=not sparse
			touched=not touched
			sim.set_sparse_grid(sparse)
			sim.set_touched_grid(touched)
		if tick%11==0:sim.clear()
		var points:=PackedVector2Array()
		var units:=PackedVector4Array()
		var pattern:=tick%8
		if pattern==0:sim.clear()
		elif pattern==1:points=PackedVector2Array([Vector2(100,100),Vector2(200,100)])
		elif pattern==2:points=PackedVector2Array([Vector2(100,100),Vector2(200,100),Vector2(200,100),Vector2(280,100)])
		else:
			for i in (120 if pattern==7 else 18):
				var pos:=Vector2(150+(i%4)*36,100+floori(float(i)/4.0)*32)
				if pattern==4:pos+=Vector2(500,400)
				if pattern==6:pos=Vector2(-240+(i%2)*3790,-240+floori(float(i)/2.0)*64)
				if pattern==7:pos=Vector2(-224+(i%60)*64,100+floori(float(i)/60.0)*64)
				points.append(pos)
				units.append(Vector4((i+tick)%2,-1,0,0.5 if i%5==0 else 0.0))
			if pattern==5:points.reverse();units.reverse()
		if not points.is_empty():
			for i in 16:
				var offset:=Vector2(500,400) if pattern==4 else Vector2.ZERO
				var origin:=Vector2(80,100+i%5*24)+offset
				var velocity:=Vector2(1300,0)
				if pattern in [6,7]:
					origin=Vector2(-400,-240+i*64 if pattern==6 else 100+i%2*64)
					velocity=Vector2(43000,0)
				if i==15:velocity=Vector2.ZERO
				sim.spawn(origin,velocity,i%2,4.0,0.5,0)
		var before:=sim.operation_statistics()
		trace.append(sample(sim,points,units))
		var after:=sim.operation_statistics()
		var grid_mode:=points.size()>2 or not units.is_empty()
		check(after.grid_mask_resets-before.grid_mask_resets==(80 if sparse and grid_mode else 0),"row reset policy")
		check(after.grid_mask_writes-before.grid_mask_writes<=after.grid_inserts-before.grid_inserts,"bounded mask writes")
		if not sparse:check(after.grid_row_queries==before.grid_row_queries,"legacy no row queries")
	return {"trace":trace,"counts":sim.operation_statistics()}

func tie_case(sparse: bool) -> void:
	var sim:=BulletSimulation.new()
	sim.set_sparse_grid(sparse)
	# Same center: strict first contact preserves body insertion order.
	var p:=PackedVector2Array([Vector2(800,800),Vector2(200,100),Vector2(200,100)])
	var u:=PackedVector4Array([Vector4.ZERO,Vector4(1,0,0,0),Vector4(1,0,0,0)])
	sim.spawn(Vector2(100,100),Vector2(2000,0),0,7.0,1.0,0)
	var result:=sample(sim,p,u)
	check(result[0][1]==7.0 and result[0][2]==0.0,"equal contact keeps original first body")

func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	var old:=scenario(false,true)
	var new:=scenario(true,true)
	var full:=scenario(true,false)
	var switched:=scenario(true,true,true)
	check(old.trace==new.trace and old.trace==full.trace and old.trace==switched.trace,"full collision outputs exact")
	for k in old.counts:
		if k not in ["grid_cell_visits","grid_mask_resets","grid_mask_writes","grid_row_queries","grid_clears","grid_touch_checks","grid_touch_records"]:
			check(old.counts[k]==new.counts[k] and old.counts[k]==full.counts[k] and old.counts[k]==switched.counts[k],"unchanged "+k)
	tie_case(false)
	tie_case(true)
	check(new.counts.grid_cell_visits<old.counts.grid_cell_visits,"fewer cell visits")
	check(new.counts.grid_cell_visits+new.counts.grid_row_queries+new.counts.grid_mask_resets+new.counts.grid_mask_writes<old.counts.grid_cell_visits,"reduced counted scan and mask work")
	var file:=FileAccess.open("user://engine6_sparse_grid_test.json",FileAccess.WRITE)
	if file==null:check(false,"write evidence")
	else:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"before":old.counts,"after":new.counts,"full_clear":full.counts,"switched":switched.counts},"  "))
		file.close()
	print("SPARSE_GRID checks=",checks," failures=",failures," before=",JSON.stringify(old.counts)," after=",JSON.stringify(new.counts))
	quit(int(failures>0))
