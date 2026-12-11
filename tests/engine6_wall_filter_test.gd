extends SceneTree
var checks:=0
var failures:=0
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func sample(sim: BulletSimulation,edges: PackedVector4Array,walls: PackedVector4Array,delta: float) -> Array:
	var bodies:=PackedVector2Array([Vector2(800,800),Vector2(900,800)])
	var damage:=sim.advance(delta,bodies,edges,walls,4.0,Rect2(-500,-500,2000,2000),PackedVector4Array(),true,PackedFloat32Array([14,14]))
	return [damage,sim.get_impacts(),sim.get_player_damage(),sim.get_arcane_direct_damage(),sim.get_shell_hits(),sim.get_shell_profiles(),sim.get_chain_hits(),sim.get_chain_velocities(),sim.get_chain_trails(),sim.get_chain_arrivals(),sim.get_largest_player_hit(),sim.get_army_participation(),sim.render_buffers(sim.get_count())]

# All four categories, same-time contacts and finite HP, moving/reordered
# wall arrays, dead walls, switching between small and dense workloads.
func scenario(filtered: bool) -> Dictionary:
	var sim:=BulletSimulation.new()
	sim.set_wall_filtering(filtered)
	sim.set_operation_counting(true)
	var trace: Array=[]
	for tick in 24:
		var edges:=PackedVector4Array()
		var walls:=PackedVector4Array()
		var team_list: Array=[-2,-1,0,1,0,1,-3,2]
		if tick%3==1:team_list.reverse()
		if tick%5==2:team_list=[]
		for w in team_list.size():
			var x:=200.0+float(w%3)*30.0+float(tick%4)*4.0
			edges.append(Vector4(x,100,x,500))
			walls.append(Vector4(team_list[w],0 if w==2 else 6 if w%2==0 else 20,w,w+1))
		if tick%7==0:sim.clear()
		var spawn_count:=1 if tick%7==0 else 28
		for i in spawn_count:
			var category:=i%4
			var team:=0 if category<2 else 1
			var kind:=BulletField.BOSS_RAIN+i%7 if category==3 else 11 if i%3==0 else 0
			sim.spawn(Vector2(100,170+i%7*24),Vector2(850+i%3*50,0),team,3.0,1.0,kind,0,false,0,category==1)
		trace.append(sample(sim,edges,walls,0.12))
	return {"trace":trace,"counts":sim.operation_statistics()}

# Isolated category: one wall, 8 projectiles; compare expected HP and
# survivors as well as original algorithm.
func category_case(category: int,wall_team: int) -> void:
	var outcomes: Array=[]
	var eligible:=wall_team!=(0 if category<2 else 1) and not (category==3 and wall_team<0) and not (category==1 and wall_team==-2)
	for enabled in [false,true]:
		var sim:=BulletSimulation.new()
		sim.set_wall_filtering(enabled)
		sim.set_operation_counting(true)
		for i in 8:
			sim.spawn(Vector2(100,200+i*20),Vector2(1000,0),0 if category<2 else 1,3.0,1.0,BulletField.BOSS_RAIN if category==3 else 0,0,false,0,category==1)
		outcomes.append(sample(sim,PackedVector4Array([Vector4(200,100,200,500)]),PackedVector4Array([Vector4(wall_team,100,0,1)]),0.2))
		check(sim.get_count()==(0 if eligible else 8),"expected category survivors")
		check(outcomes[-1][0][2]==(76.0 if eligible else 100.0),"expected wall HP")
		var c:=sim.operation_statistics()
		check(c.wall_candidates==(8 if not enabled or eligible else 0),"expected candidate visits")
		check(c.wall_filter_checks==(1 if enabled else 0),"expected classification checks")
	check(outcomes[0]==outcomes[1],"category parity")

func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	for category in 4:
		for wall_team in [-3,-2,-1,0,1,2]:category_case(category,wall_team)
	var old:=scenario(false)
	var new:=scenario(true)
	check(old.trace==new.trace,"mixed dynamic wall full outputs exact")
	for k in old.counts:
		if k not in ["wall_candidates","wall_filter_checks","wall_filter_entries","wall_filter_builds","wall_list_queries"]:
			check(old.counts[k]==new.counts[k],"unchanged "+k)
	check(new.counts.wall_candidates+new.counts.wall_filter_checks<old.counts.wall_candidates,"net wall visits reduced")
	var file:=FileAccess.open("user://engine6_wall_filter_test.json",FileAccess.WRITE)
	if file==null:check(false,"write evidence")
	else:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"before":old.counts,"after":new.counts},"  "))
		file.close()
	print("WALL_FILTER checks=",checks," failures=",failures," before=",JSON.stringify(old.counts)," after=",JSON.stringify(new.counts))
	quit(int(failures>0))
