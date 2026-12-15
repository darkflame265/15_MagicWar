extends SceneTree
# Bounded, headless exact comparison of specialist collision and full render
# payload; no FPS, live GPU, or external process manipulation.
var checks:=0
var failures:=0
var results: Array=[]
const FIELD=Rect2(-1200,-1200,6000,5000)
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func state(sim: BulletSimulation,damage: PackedFloat32Array) -> Array:
	return [damage,sim.get_impacts(),sim.get_player_damage(),sim.get_arcane_direct_damage(),sim.get_shell_hits(),sim.get_shell_profiles(),sim.get_chain_hits(),sim.get_chain_velocities(),sim.get_chain_trails(),sim.get_chain_arrivals(),sim.get_largest_player_hit(),sim.get_army_participation(),sim.render_buffers(sim.get_count())]
func compare_case(label: String,stress: bool) -> void:
	var reference:=BulletSimulation.new()
	var candidate:=BulletSimulation.new()
	reference.set_row_span(true)
	candidate.set_row_span(true)
	reference.set_shield_direction_reuse(false)
	candidate.set_shield_direction_reuse(true)
	for sim in [reference,candidate]:
		sim.set_body_bounds(false) # isolate historical row-span policy
		sim.set_operation_counting(true)
	var visits:=0
	var peak:=0
	var rng:=RandomNumberGenerator.new()
	rng.seed=13711
	for tick in (6 if stress else 40):
		var bodies:=PackedVector2Array([Vector2(500,500),Vector2(1800,550)])
		var units:=PackedVector4Array([Vector4(0,1,0,0),Vector4(1,-1,0,0)])
		var radii:=PackedFloat32Array([14,38])
		var keys:=PackedInt64Array([1000,1001])
		var defense:=PackedInt32Array([0,0])
		if stress or tick%5!=0:
			for i in (160 if stress else 25):
				var point:=Vector2(400+(i%20)*66,400+(i/20)*23)
				if not stress and tick%7==1:point.y=-1000.0+i*120.0
				if not stress and tick%7==2:point.x=-1200 if i%2==0 else 4200
				if not stress and tick%7==3:point=Vector2(200,200)
				bodies.append(point)
				units.append(Vector4(i%2,-1,0,0.8 if i%2==0 or stress else 0.0))
				radii.append(26 if i%4==0 else 14)
				keys.append(i+1002)
				defense.append(0)
		elif tick%10==0:
			units.clear()
		if not stress and tick%9==0:
			for sim in [reference,candidate]:sim.clear()
		var count:=24001 if stress and tick==0 else (0 if stress else 90)
		for i in count:
			var origin:=Vector2(rng.randf_range(-400,3800),rng.randf_range(-500,2200))
			var velocity:=Vector2(rng.randf_range(-1500,1500),rng.randf_range(-1500,1500))
			if not stress and i==0:velocity=Vector2(43000,0)
			var team:=i%2
			var kind:=i%31
			for sim in [reference,candidate]:sim.spawn(origin,velocity,team,3,2.0,kind)
		peak=maxi(peak,reference.get_count())
		check(reference.get_count()==candidate.get_count(),"same count before step "+label)
		var edges:=PackedVector4Array([Vector4(1000,100,1000,1500)])
		var walls:=PackedVector4Array([Vector4(-2,200,0,1)])
		var player_shield:=PackedVector4Array([Vector4(500,500,501,500),Vector4(96,100,0,0)])
		var boss_shield:=PackedVector4Array([Vector4(1800,550,1800,551),Vector4(96,100,0,0)])
		var a:=reference.advance(1.0/60.0,bodies,edges,walls,4.0,FIELD,units,true,radii,player_shield,{}, {},keys,defense,.005,boss_shield)
		var b:=candidate.advance(1.0/60.0,bodies,edges,walls,4.0,FIELD,units,true,radii,player_shield,{}, {},keys,defense,.005,boss_shield)
		check(state(reference,a)==state(candidate,b),"exact damage, contacts, effects, current/previous buffers "+label+" "+str(tick))
		visits+=1
	var old:=reference.operation_statistics()
	var new:=candidate.operation_statistics()
	for key in old:
		if key not in ["grid_row_queries","grid_cell_visits"]:
			check(old[key]==new[key],"unchanged "+key+" "+label)
	check(new.grid_cell_visits==old.grid_cell_visits,"same occupied cell visits")
	check(new.grid_row_queries==old.grid_row_queries,"same grid queries")
	check(candidate.shield_direction_statistics().hits>0,"repeated shield directions exercised")
	check(candidate.row_span_statistics().skipped_rows>0,"candidate exercised "+label)
	if stress:check(peak==24000,"full native projectile cap")
	results.append({"label":label,"ticks":visits,"peak":peak,"reference":old,"candidate":new,"direction":candidate.shield_direction_statistics()})
func buffer_capacity() -> void:
	var field:=BulletField.new()
	root.add_child(field)
	check(field.use_compact_render_capacity,"compact default")
	for i in 24001:
		field.spawn(Vector2(100+(i%200)*4,100+(i/200)*4),Vector2(0,0),i%2,1,3,i%31)
	field.count=field._simulation.get_count()
	field._sync_render_instances()
	check(field.count==24000 and field._capacity==24000,"full compact capacity")
	check(field._mesh.instance_count==24000 and field._mesh.visible_instance_count==24000,"mesh full visibility")
	var full: Array=field._simulation.render_buffers(24000)
	check(full[0].size()==288000 and full[1].size()==288000,"full current and previous payload lengths")
	field.clear()
	for i in 30:field._sync_render_instances()
	check(field._capacity==64 and field._mesh.visible_instance_count==0,"compact shrink after clear")
	for i in 24001:field.spawn(Vector2(300,300),Vector2.ZERO,0,1,3,0)
	field.count=field._simulation.get_count()
	field._sync_render_instances()
	check(field._capacity==24000 and field._mesh.visible_instance_count==24000,"regrow to full capacity")
	field.free()
func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	compare_case("mixed_and_edge",false)
	compare_case("full_capacity",true)
	buffer_capacity()
	var f:=FileAccess.open("user://engine6_shield_direction.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"checks":checks,"failures":failures,"rows":results},"  "))
		f.close()
	else:check(false,"write evidence")
	print("SHIELD_DIRECTION checks=",checks," failures=",failures," rows=",JSON.stringify(results))
	quit(int(failures>0))
