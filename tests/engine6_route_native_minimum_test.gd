extends SceneTree
const LOC:=DevelopmentMapMenu.Location
const SLICE:=1400
var checks:=0
var failures:=0
var a
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=12: printerr("FAIL ",label)
func measure(cover: FormationCover,field: Rect2,queries: Array,expected: Array,native_minimum: bool,label: String) -> void:
	cover.use_precise_route_deadline=true
	cover.use_native_route_scan=native_minimum
	cover._route_graphs.clear()
	var times: Array[int]=[]
	var total:=0
	var overshoot:=0
	var max_excess:=0
	for i in queries.size():
		var row: Array=queries[i]
		var q:=cover.begin_route(row[0],PackedVector2Array([row[1]]),18.0,field)
		for iteration in 200:
			var start:=Time.get_ticks_usec()
			var done:=cover.advance_route(q,start+SLICE)
			var elapsed:=Time.get_ticks_usec()-start
			times.append(elapsed)
			total+=elapsed
			overshoot+=int(elapsed>SLICE)
			max_excess=maxi(max_excess,elapsed-SLICE)
			if done:break
		check(q.done and q.result==expected[i],"exact resumed path "+str(i)+" "+label)
	times.sort()
	print("ROUTE_NATIVE_MINIMUM ",label," calls=",times.size()," total_us=",total," p99_us=",times[ceili(times.size()*.99)-1]," max_us=",times[-1]," overshoot=",overshoot," max_excess_us=",max_excess)
func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(LOC.VILLAGE_A)
	a.set_process(false)
	a.set_physics_process(false)
	var v: VillageA=a.village
	var cover: FormationCover=a.battle.cover
	cover.use_shared_navigation=true
	cover.campaign_fast_geometry=true
	cover.begin_shot_queries(1.0)
	var field:=v.safe_field
	var rng:=RandomNumberGenerator.new()
	rng.seed=20261211
	var queries: Array=[]
	var expected: Array=[]
	for i in 2000:
		if queries.size()>=32:break
		var p:=field.position+Vector2(rng.randf(),rng.randf())*field.size
		var q:=field.position+Vector2(rng.randf(),rng.randf())*field.size
		if not cover._valid_route_point(p,field,18.0,Vector2.INF) or not cover._valid_route_point(q,field,18.0,Vector2.INF) or cover.clear_travel(p,q,18.0):continue
		var path:=cover.route_to(p,PackedVector2Array([q]),18.0,field)
		if path.size()<2:continue
		queries.append([p,q])
		expected.append(path)
	check(queries.size()==32,"32 blocked authored routes")
	if not queries.is_empty():
		measure(cover,field,queries,expected,false,"control_a")
		measure(cover,field,queries,expected,true,"precise_a")
		measure(cover,field,queries,expected,true,"precise_b")
		measure(cover,field,queries,expected,false,"control_b")
		cover.use_native_route_scan=true
		cover.use_precise_route_deadline=true
		var row: Array=queries[0]
		var q:=cover.begin_route(row[0],PackedVector2Array([row[1]]),18.0,field)
		var old_link:=q.next_link
		check(not cover.advance_route(q,Time.get_ticks_usec()-1) and q.next_link==old_link,"expired deadline does no link work")
		check(cover.advance_route(q) and q.result==expected[0],"resume exact route after expiration")
	cover.end_shot_queries()
	a.free()
	await process_frame
	print("ROUTE_NATIVE_MINIMUM checks=",checks," failures=",failures)
	quit(int(failures>0))
