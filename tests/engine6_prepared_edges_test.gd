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
		if failures<12:printerr("FAIL ",label)
func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	var cover:=FormationCover.new(BarrierSystem.new(),false,false,false,true)
	cover.use_shared_navigation=true
	cover.campaign_fast_geometry=true
	for y in 5:
		for x in 6:
			var p:=Vector2(80+x*220,80+y*230)
			# Include oblique segments and an intentionally repeated vertex.
			cover.add_footprint(PackedVector2Array([p,p+Vector2(45,7),p+Vector2(61,60),p+Vector2(61,60),p+Vector2(-5,49)]))
	check(not cover.use_prepared_footprint_edges and cover._prepared_footprint_edges.is_empty(),"production skips prepared metadata")
	var rng:=RandomNumberGenerator.new()
	rng.seed=781234
	var queries: Array=[]
	for i in 1800:
		var p:=Vector2(rng.randf_range(-200,1500),rng.randf_range(-200,1400))
		var q:=p+Vector2(rng.randf_range(-600,600),rng.randf_range(-600,600))
		if i%9==0:q=p
		queries.append([p,q,[0.0,0.01,4.0,18.0,48.0,64.0][i%6]])
	for poly in cover.solid_footprints:
		for p in poly:
			queries.append([p,p,0.0])
			queries.append([p+Vector2(-70,18),p+Vector2(70,18),18.0])
	queries.append_array(queries.slice(0,150))
	var results: Array=[]
	for enabled in [false,true]:
		var ledger:=Ledger.new()
		ledger.initialize(FormationCover.ROUTE_DETAIL_METRICS)
		cover.route_detail_ledger=ledger
		cover._detail_seen_sweeps.clear()
		cover.use_prepared_footprint_edges=enabled
		var answers:=PackedByteArray()
		for q in queries:answers.append(int(cover.clear_travel(q[0],q[1],q[2])))
		results.append(answers)
		rows.append({"prepared":enabled,"counts":ledger.snapshot()})
	check(results[0]==results[1],"prepared exact visibility")
	var old: Dictionary=rows[0].counts
	var new: Dictionary=rows[1].counts
	check(old["detail.segment_tests"]>0 and old["detail.edge_length_calculations"]==old["detail.segment_tests"],"legacy length coverage")
	check(new["detail.edge_length_calculations"]==0 and new["detail.prepared_edge_uses"]==old["detail.segment_tests"],"all edge lengths reused")
	for k in old:
		if k not in ["detail.prepared_edge_uses","detail.edge_length_calculations"]:check(old[k]==new[k],"same "+k)
	check(new["detail.exact_sweep_repeats"]>=150,"repeat opportunity observed")
	# Uninstrumented prepared and original script reference.
	cover.route_detail_ledger=null
	for i in queries.size():
		var q: Array=queries[i]
		check(int(cover.clear_travel(q[0],q[1],q[2]))==results[0][i],"uncounted prepared "+str(i))
	cover.use_native_footprint_sweep=false
	for i in queries.size():
		var q: Array=queries[i]
		check(int(cover.clear_travel(q[0],q[1],q[2]))==results[0][i],"script reference "+str(i))
	cover.use_native_footprint_sweep=true
	# Re-registering a new obstacle appends matching metadata.
	var p:=Vector2(30,20)
	var q:=Vector2(370,20)
	check(cover.clear_travel(p,q,0.0),"clear before new obstacle")
	cover.add_footprint(PackedVector2Array([Vector2(150,5),Vector2(180,5),Vector2(180,35),Vector2(150,35)]))
	check(not cover.clear_travel(p,q,0.0),"new obstacle blocks")
	check(cover._prepared_footprint_edges.size()==cover.solid_footprints.size(),"prepared count")
	var total:=0
	for edges in cover._prepared_footprint_edges:total+=edges.size()
	cover.use_prepared_footprint_edges=false
	check(cover._prepared_footprint_edges.is_empty(),"disable releases metadata")
	cover.use_prepared_footprint_edges=true
	check(cover._prepared_footprint_edges.size()==cover.solid_footprints.size(),"enable rebuilds all metadata")
	check(not cover.clear_travel(p,q,0.0),"rebuilt metadata collision parity")
	var file:=FileAccess.open("user://engine6_prepared_edges_test.json",FileAccess.WRITE)
	if file==null:check(false,"evidence")
	else:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"queries":queries.size(),"registered_edges":total,"rows":rows},"  "))
		file.close()
	print("PREPARED_EDGES checks=",checks," failures=",failures," rows=",JSON.stringify(rows))
	quit(int(failures>0))
