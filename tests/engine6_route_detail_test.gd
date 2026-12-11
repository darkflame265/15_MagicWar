extends SceneTree
const Ledger=preload("res://systems/operation_ledger.gd")
var checks:=0
var failures:=0
var rows: Array=[]
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<15:printerr("FAIL ",label)

func fixture() -> FormationCover:
	var cover:=FormationCover.new(BarrierSystem.new(),false,false,false,true)
	cover.use_shared_navigation=true
	cover.campaign_fast_geometry=true
	for y in 6:
		for x in 8:
			var p:=Vector2(80+x*230,80+y*220)
			cover.add_footprint(PackedVector2Array([p,p+Vector2(50,0),p+Vector2(50,70),p+Vector2(0,70)]))
	cover.begin_shot_queries(1.0)
	return cover

func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	var cover:=fixture()
	var rng:=RandomNumberGenerator.new()
	rng.seed=31201
	var queries: Array=[]
	for i in 1200:
		var p:=Vector2(rng.randf_range(-128,1980),rng.randf_range(-128,1500))
		var q:=p+Vector2(rng.randf_range(-400,400),rng.randf_range(-400,400))
		if i%7==0:q=p
		if i%11==0:q=Vector2(1800,1200)-p
		queries.append([p,q,[0.0,4.0,18.0,48.0,64.0][i%5]])
	for x in 8:
		var p:=Vector2(80+x*230,80)
		queries.append([p,p,0.0])
		queries.append([p-Vector2(0,128),p+Vector2(0,128),0.0])
		queries.append([Vector2(x*128,128),Vector2((x+2)*128,128),0.0])
	var results: Array=[]
	for enabled in [false,true]:
		var ledger:=Ledger.new()
		ledger.initialize(FormationCover.ROUTE_DETAIL_METRICS)
		cover.route_detail_ledger=ledger
		cover.use_extended_sweep_grid=enabled
		var answers:=PackedByteArray()
		for q in queries:answers.append(int(cover.clear_travel(q[0],q[1],q[2])))
		results.append(answers)
		rows.append({"extended":enabled,"counts":ledger.snapshot()})
	check(results[0]==results[1],"legacy/extended all visibility results identical")
	cover.route_detail_ledger=null
	cover.use_native_footprint_sweep=false
	for i in queries.size():
		var q: Array=queries[i]
		check(int(cover.clear_travel(q[0],q[1],q[2]))==results[0][i],"script reference "+str(i))
	cover.use_native_footprint_sweep=true
	var old: Dictionary=rows[0].counts
	var new: Dictionary=rows[1].counts
	check(new["detail.extended_queries"]>0,"extended queries exercised")
	check(new["detail.footprint_bounds_tests"]<old["detail.footprint_bounds_tests"],"fewer bounds tests")
	for k in ["detail.native_sweeps","detail.footprint_bounds_passes","detail.polygon_tests","detail.segment_tests"]:
		check(old[k]==new[k],"same narrow-phase "+k)
	check(new["detail.polygon_tests"]>0 and new["detail.segment_tests"]>0,"native detailed counts nonzero")
	# Explicit expected count for blocked polygon containment and clear remote sweep.
	var keys:=PackedInt32Array([0])
	var box:=cover._solid_bounds[0]
	var a:=BulletSimulation.profile_footprint_sweep(Vector2(100,100),Vector2(110,110),0.0,box,keys,cover._solid_bounds,cover.solid_footprints,cover._closed_footprints)
	check(a==PackedInt64Array([0,1,1,1,0]),"endpoint containment counted before edge loop")
	var b:=BulletSimulation.profile_footprint_sweep(Vector2(0,0),Vector2(2,2),0.0,Rect2(0,0,2,2),keys,cover._solid_bounds,cover.solid_footprints,cover._closed_footprints)
	check(b==PackedInt64Array([1,1,0,0,0]),"remote footprint counted and rejected")
	# Add a new footprint; existing grid/caches must reflect it immediately.
	var from:=Vector2(30,20)
	var to:=Vector2(370,20)
	check(cover.clear_travel(from,to,0.0),"clear before footprint addition")
	cover.add_footprint(PackedVector2Array([Vector2(150,5),Vector2(180,5),Vector2(180,35),Vector2(150,35)]))
	check(not cover.clear_travel(from,to,0.0),"new footprint blocks extended query")
	# Reuse scope membership, but never freeze wall endpoints or ignore
	# same-size replacement/reordering between scopes.
	var ledger:=Ledger.new()
	ledger.initialize(FormationCover.ROUTE_DETAIL_METRICS)
	cover.route_detail_ledger=ledger
	var standalone:=cover.barriers.add_ruin(Vector2(50,-20),Vector2(50,0))
	cover.ruins.append(standalone)
	cover.begin_shot_queries(2.0)
	check(cover._navigation_walls==[standalone],"standalone scope")
	cover.begin_shot_queries(3.0)
	check(ledger.snapshot()["detail.scope_rebuilds"]==1,"identical list reused")
	standalone.points=PackedVector2Array([Vector2(400,-20),Vector2(400,0)])
	cover.begin_shot_queries(4.0)
	check(cover._navigation_walls[0].points==standalone.points,"endpoint mutation visible")
	check(ledger.snapshot()["detail.scope_rebuilds"]==1,"endpoint update needs no membership rebuild")
	var replacement:=cover.barriers.add_ruin(Vector2(70,-20),Vector2(70,0))
	cover.ruins[-1]=replacement
	cover.begin_shot_queries(5.0)
	check(cover._navigation_walls==[replacement],"same-size replacement invalidates")
	cover.ruins.append(standalone)
	cover.begin_shot_queries(6.0)
	cover.ruins.reverse()
	cover.begin_shot_queries(7.0)
	check(cover._navigation_walls==[standalone,replacement],"scope order follows original order")
	cover.reuse_navigation_wall_list=false
	cover.begin_shot_queries(8.0)
	check(cover._navigation_walls==[standalone,replacement],"reference list exact")
	cover.reuse_navigation_wall_list=true
	cover.begin_shot_queries(9.0)
	check(cover._navigation_walls==[standalone,replacement],"switch back exact")
	var file:=FileAccess.open("user://engine6_route_detail_test.json",FileAccess.WRITE)
	if file==null:check(false,"evidence")
	else:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"queries":queries.size(),"rows":rows},"  "))
		file.close()
	print("ROUTE_DETAIL_TEST checks=",checks," failures=",failures," rows=",JSON.stringify(rows))
	quit(int(failures>0))
