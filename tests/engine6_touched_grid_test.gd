extends SceneTree
var checks:=0
var failures:=0
var rows: Array=[]
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func advance(sim: BulletSimulation,points: PackedVector2Array,units: PackedVector4Array) -> Array:
	var result:=sim.advance(0.1,points,PackedVector4Array(),PackedVector4Array(),4.0,Rect2(-2000,-2000,9000,9000),units,true,PackedFloat32Array())
	return [result,sim.get_impacts(),sim.get_player_damage(),sim.get_arcane_direct_damage(),sim.get_shell_hits(),sim.get_shell_profiles(),sim.get_chain_hits(),sim.get_chain_velocities(),sim.get_chain_trails(),sim.get_chain_arrivals(),sim.get_largest_player_hit(),sim.get_army_participation(),sim.render_buffers(sim.get_count())]

func cell_key(p: Vector2,team: int) -> int:
	return team*2400+clampi(floori(p.y/64.0)+4,0,39)*60+clampi(floori(p.x/64.0)+4,0,59)

# Reordered bodies, team changes, duplicate cells, clamped edge cells,
# mixed/direct/nonmixed mode switches, no roster with no shots, clear().
func scenario(touched: bool, switch_modes: bool=false) -> Dictionary:
	var sim:=BulletSimulation.new()
	sim.set_touched_grid(touched)
	sim.set_sparse_grid(false)
	sim.set_operation_counting(true)
	var previous: Dictionary={}
	var trace: Array=[]
	var expected_records:=0
	for tick in 48:
		if switch_modes and tick in [9,21,32]:
			touched=not touched
			sim.set_touched_grid(touched)
			previous.clear()
		if tick%11==0:sim.clear()
		var points:=PackedVector2Array()
		var units:=PackedVector4Array()
		var pattern:=tick%6
		if pattern==0:
			# No body reads in this tick; next grid rebuild must not reuse old IDs.
			sim.clear()
		elif pattern==1:
			points=PackedVector2Array([Vector2(100,100),Vector2(200,100)])
		elif pattern==2:
			points=PackedVector2Array([Vector2(100,100),Vector2(200,100),Vector2(200,100),Vector2(280,100)])
		else:
			for i in 18:
				var pos:=Vector2(150+(i%4)*36,100+floori(float(i)/4.0)*32)
				if pattern==4:pos+=Vector2(500,400)
				if i>=16:pos=Vector2(-1000 if i==16 else 8000,-1000 if tick%2==0 else 8000)
				points.append(pos)
				units.append(Vector4((i+tick)%2,-1,0,0.5 if i%5==0 else 0.0))
			if pattern==5:
				points.reverse()
				units.reverse()
		if not points.is_empty():
			for i in 16:
				var offset:=Vector2(500,400) if pattern==4 else Vector2.ZERO
				sim.spawn(Vector2(80,100+i%5*24)+offset,Vector2(1300,0),i%2,4.0,0.5,0,0,false,0,i%3==0)
		var before:=sim.operation_statistics()
		trace.append(advance(sim,points,units))
		var after:=sim.operation_statistics()
		var grid_mode:=points.size()>2 or not units.is_empty()
		var occupied: Dictionary={}
		var inserts:=0
		if grid_mode:
			for i in range(0 if not units.is_empty() else 1,points.size()):
				occupied[cell_key(points[i],int(units[i].x) if not units.is_empty() else 1)]=true
				inserts+=1
		var clears:=previous.size() if touched and grid_mode else 4800 if grid_mode else 0
		check(after.grid_clears-before.grid_clears==clears,"exact clear count tick "+str(tick))
		check(after.grid_inserts-before.grid_inserts==inserts,"exact insert count")
		check(after.grid_touch_checks-before.grid_touch_checks==(inserts if touched else 0),"exact touch checks")
		check(after.grid_touch_records-before.grid_touch_records==(occupied.size() if touched else 0),"one record per occupied team cell")
		if grid_mode:previous=occupied
		if touched:expected_records+=occupied.size()
	check(sim.operation_statistics().grid_touch_records==expected_records,"record total")
	return {"trace":trace,"counts":sim.operation_statistics()}

func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	var old:=scenario(false)
	var new:=scenario(true)
	var switched:=scenario(true,true)
	check(old.trace==new.trace and old.trace==switched.trace,"full collision output parity across modes")
	for k in old.counts:
		if k not in ["grid_clears","grid_touch_checks","grid_touch_records"]:
			check(old.counts[k]==new.counts[k] and old.counts[k]==switched.counts[k],"unchanged "+k)
	check(new.counts.grid_clears<old.counts.grid_clears,"fewer clears")
	check(new.counts.grid_clears+new.counts.grid_touch_checks+new.counts.grid_touch_records<old.counts.grid_clears,"including bookkeeping fewer visits")
	var file:=FileAccess.open("user://engine6_touched_grid_test.json",FileAccess.WRITE)
	if file==null:check(false,"write evidence")
	else:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"before":old.counts,"after":new.counts,"switched":switched.counts},"  "))
		file.close()
	print("TOUCHED_GRID checks=",checks," failures=",failures," before=",JSON.stringify(old.counts)," after=",JSON.stringify(new.counts))
	quit(int(failures>0))
