extends SceneTree
const LOC:=DevelopmentMapMenu.Location
var a
var checks:=0
var failures:=0
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=10: printerr("FAIL ",label)
func query_batch(cover: FormationCover,queries: Array,enabled: bool) -> Dictionary:
	cover.use_native_footprint_sweep=enabled
	var results:=PackedByteArray()
	results.resize(queries.size())
	var start:=Time.get_ticks_usec()
	for i in queries.size():
		var row: Array=queries[i]
		results[i]=int(cover.clear_travel(row[0],row[1],row[2]))
	return {"us":Time.get_ticks_usec()-start,"results":results}
func route_batch(cover: FormationCover,field: Rect2,queries: Array,enabled: bool,expected: Array) -> Dictionary:
	cover.use_native_footprint_sweep=enabled
	cover._route_graphs.clear()
	var results: Array=[]
	var elapsed:=0
	var max_call:=0
	var calls:=0
	for i in queries.size():
		var row: Array=queries[i]
		var start:=Time.get_ticks_usec()
		var q:=cover.begin_route(row[0],PackedVector2Array([row[1]]),18.0,field)
		elapsed+=Time.get_ticks_usec()-start
		for iteration in 200:
			start=Time.get_ticks_usec()
			var done:=cover.advance_route(q,start+1400)
			var duration:=Time.get_ticks_usec()-start
			elapsed+=duration
			max_call=maxi(max_call,duration)
			calls+=1
			if done:break
		check(q.done,"route finishes")
		results.append(q.result)
		if not expected.is_empty(): check(q.result==expected[i],"same route "+str(i))
	return {"us":elapsed,"calls":calls,"max_us":max_call,"results":results}
func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	var rng:=RandomNumberGenerator.new()
	rng.seed=6112026
	for location in [LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A,LOC.LORD_HALL]:
		a._start_development_map(location)
		a.set_process(false)
		a.set_physics_process(false)
		var cover: FormationCover=a.battle.cover
		var field: Rect2=a.village.safe_field
		cover.use_shared_navigation=true
		cover.campaign_fast_geometry=true
		cover.begin_shot_queries(1.0)
		var queries: Array=[]
		for i in 12000:
			var p:=field.position+Vector2(rng.randf(),rng.randf())*field.size
			var q:=field.position+Vector2(rng.randf(),rng.randf())*field.size
			if i%2==0:q=p+Vector2(rng.randf_range(-64,64),rng.randf_range(-64,64))
			if i%19==0:q=p
			queries.append([p,q,[0.0,4.0,18.0,28.0,64.0][i%5]])
		for poly in cover.solid_footprints:
			for p in poly:
				queries.append([p,p,0.0])
				queries.append([p,p+Vector2(50,0),18.0])
		var c1:=query_batch(cover,queries,false)
		var b1:=query_batch(cover,queries,true)
		var b2:=query_batch(cover,queries,true)
		var c2:=query_batch(cover,queries,false)
		for i in queries.size():
			check(c1.results[i]==b1.results[i] and c1.results[i]==b2.results[i] and c1.results[i]==c2.results[i],"visibility "+str(location)+"/"+str(i))
		print("FOOTPRINT_SWEEP location=",location," count=",queries.size()," control_us=",c1.us,"/",c2.us," native_us=",b1.us,"/",b2.us)
		if location==LOC.VILLAGE_A:
			var paths: Array=[]
			cover.use_native_footprint_sweep=false
			for row in queries:
				if paths.size()>=40:break
				var p: Vector2=row[0]
				var q: Vector2=row[1]
				if not cover._valid_route_point(p,field,18.0,Vector2.INF) or not cover._valid_route_point(q,field,18.0,Vector2.INF) or cover.clear_travel(p,q,18.0):continue
				if cover.route_to(p,PackedVector2Array([q]),18.0,field).size()>=2:paths.append([p,q])
			check(paths.size()==40,"blocked route coverage")
			var r1:=route_batch(cover,field,paths,false,[])
			var n1:=route_batch(cover,field,paths,true,r1.results)
			var n2:=route_batch(cover,field,paths,true,r1.results)
			var r2:=route_batch(cover,field,paths,false,r1.results)
			for pair in [["control_a",r1],["native_a",n1],["native_b",n2],["control_b",r2]]:
				print("FOOTPRINT_ROUTE ",pair[0]," total_us=",pair[1].us," calls=",pair[1].calls," max_us=",pair[1].max_us)
		cover.end_shot_queries()
	a.free()
	await process_frame
	print("FOOTPRINT_SWEEP_TEST checks=",checks," failures=",failures)
	quit(int(failures>0))
