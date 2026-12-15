extends SceneTree
const Ledger=preload("res://systems/operation_ledger.gd")
const METRICS=["route.initializations","route.selection_slots","route.expansions","route.link_slots","route.visibility_requests","route.static_link_requests","route.static_link_misses","route.clear_travel_calls"]
var checks:=0
var failures:=0
var rows: Array=[]
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=15:printerr("FAIL ",label)

func digest(value: Variant) -> String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(value))
	return h.finish().hex_encode()

func cover_fixture() -> FormationCover:
	var cover:=FormationCover.new(BarrierSystem.new(),false,false,false,true)
	cover.use_shared_navigation=true
	cover.campaign_fast_geometry=true
	cover.add_footprint(PackedVector2Array([Vector2(340,180),Vector2(560,180),Vector2(560,480),Vector2(340,480)]))
	return cover

func route_batch(limit: int) -> Dictionary:
	var cover:=cover_fixture()
	var ledger:=Ledger.new()
	ledger.initialize(METRICS)
	cover.operation_ledger=ledger
	var field:=Rect2(0,0,900,700)
	var queries: Array=[]
	for i in 8:queries.append([Vector2(100,230+i*25),PackedVector2Array([Vector2(800,230+i*25)])])
	queries.append([Vector2(100,100),PackedVector2Array([Vector2(800,100)])])
	queries.append([Vector2(100,100),PackedVector2Array([Vector2(-100,100)])])
	queries.append([Vector2(100,330),PackedVector2Array([Vector2(800,310),Vector2(800,350)])])
	var result: Array=[]
	var max_slots:=0
	var total_slots:=0
	var slices:=0
	for pair in queries:
		var q:=cover.begin_route(pair[0],pair[1],18.0,field)
		for i in 2000:
			if q.done:break
			var before:=ledger.snapshot()
			var budget:=FormationCover.RouteWorkBudget.new(limit) if limit>0 else null
			cover.advance_route(q,-1,budget)
			var after:=ledger.snapshot()
			var slots: int=after["route.selection_slots"]-before["route.selection_slots"]+after["route.link_slots"]-before["route.link_slots"]
			if budget!=null:
				check(slots==budget.spent and slots<=limit,"charged slots match and bounded")
				check(q.done or budget.spent>0,"pending query makes progress")
			max_slots=maxi(max_slots,slots)
			total_slots+=slots
			slices+=1
		check(q.done,"route completed")
		result.append(q.result)
	var row={"limit":limit,"slices":slices,"max_slots":max_slots,"total_slots":total_slots,"counts":ledger.snapshot(),"digest":digest(result)}
	rows.append(row)
	return {"result":result,"row":row}

func invalidation() -> void:
	var cover:=cover_fixture()
	var field:=Rect2(0,0,900,700)
	var p:=Vector2(100,330)
	var goals:=PackedVector2Array([Vector2(800,330)])
	var q:=cover.begin_route(p,goals,18.0,field)
	var budget:=FormationCover.RouteWorkBudget.new(0)
	check(not cover.advance_route(q,-1,budget) and q.selection_cursor==0 and q.next_link==1,"zero budget leaves query unchanged")
	budget=FormationCover.RouteWorkBudget.new(1)
	check(not cover.advance_route(q,-1,budget) and q.selection_cursor==1,"partial minimum scan")
	var wall:=cover.barriers.add_ruin(Vector2(260,-100),Vector2(260,800))
	cover.ruins.append(wall)
	var expected:=cover.route_to(p,goals,18.0,field)
	for i in 2000:
		if cover.advance_route(q,-1,FormationCover.RouteWorkBudget.new(3)):break
	check(q.done and q.result==expected and expected.is_empty(),"changed terrain restarts partial scan")
	cover.ruins.erase(wall)
	q=cover.begin_route(p,goals,18.0,field)
	cover.advance_route(q,-1,FormationCover.RouteWorkBudget.new(1))
	check(cover.advance_route(q) and q.result==cover.route_to(p,goals,18.0,field),"resume partial scan synchronously")
	var a:=cover.begin_route(p,goals,18.0,field)
	var b:=cover.begin_route(p+Vector2(0,10),goals,18.0,field)
	budget=FormationCover.RouteWorkBudget.new(7)
	cover.advance_route(a,-1,budget)
	check(budget.spent==7,"first query consumes shared allowance")
	check(not cover.advance_route(b,-1,budget) and b.selection_cursor==0,"second query cannot exceed shared allowance")

func village_case(limit: int,ticks: int=360,fair: bool=false,native_scan:bool=true) -> Dictionary:
	seed(20261211)
	var village:=VillageA.new()
	var map:=BattleStage.new()
	map.battle=BattalionBattle.new()
	map.barriers=BarrierSystem.new()
	map.spells=BattleSpells.new()
	village.setup(map)
	var battle:=map.battle
	village.use_escape_operation_budget=true
	village.legacy_shelter_fixture=true # Historical fixed-shelter assertions only.
	village.escape_operation_limit=limit
	battle.cover.use_route_operation_budget=true
	battle.cover.route_operation_limit=limit
	battle.cover.use_fair_route_queue=fair
	battle.cover.use_shared_navigation=true
	battle.cover.campaign_fast_geometry=true
	battle.cover.use_native_route_scan=native_scan
	var durations:=PackedFloat64Array()
	var ledger:=Ledger.new()
	ledger.initialize(METRICS)
	battle.cover.operation_ledger=ledger
	village.alerted=true
	for person in village.civilians:
		person.state=VillageA.State.STARTLED
		person.notice_at=-1.0
	var trace: Array=[]
	var max_escape:=0
	var max_move:=0
	var total_escape:=0
	var total_move:=0
	var last_planning_tick:=-1
	var inside:=true
	var overdue:=false
	for tick in ticks:
		battle.clock+=1.0/60.0
		var start:=Time.get_ticks_usec()
		village.advance(Vector2(120,520),1.0/60.0)
		durations.append(float(Time.get_ticks_usec()-start))
		var work: int=battle.cover._route_work.spent if battle.cover._route_tick==battle.clock and battle.cover._route_work!=null else 0
		max_escape=maxi(max_escape,village.last_escape_work)
		max_move=maxi(max_move,work)
		total_escape+=village.last_escape_work
		total_move+=work
		var state: Array=[]
		for person in village.civilians:
			state.append([person.state,person.body.position,person.body.velocity,person.goal,person.shelter_slot,person.retreat_until,person.body.travel.path.duplicate()])
			if person.state==VillageA.State.STARTLED:last_planning_tick=tick
			# Same tolerance and state scope as village_a_ai_test.
			if person.state in [VillageA.State.RETREAT,VillageA.State.EVACUATE,VillageA.State.SHELTER]:
				inside=inside and village.safe_field.grow(2.0).has_point(person.body.position)
			if person.state==VillageA.State.RETREAT and battle.clock>person.retreat_until+0.03:overdue=true
		trace.append([state,village.shelter_owners.duplicate(),village.last_escape_work,work])
	var slots: Dictionary={}
	var pending:=0
	var arrived:=0
	var resist:=0
	for person in village.civilians:
		if person.state==VillageA.State.STARTLED:pending+=1
		if VillageA.is_evacuating_job(person.job):slots[person.shelter_slot]=true
		if person.state==VillageA.State.SHELTER:arrived+=1
		if person.state==VillageA.State.RESIST:resist+=1
	check(max_escape<=limit and max_move<=limit,"separate shared tick allowances")
	check(pending==0,"all startled residents leave planning")
	check(slots.size()==11 and not slots.has(-1),"eleven unique shelter assignments")
	check(inside,"fleeing residents remain within safe field")
	check(not overdue,"retreat deadline respected")
	if ticks>=1800:
		check(arrived==11 and resist==17,"all shelters reached and other residents resist")
	var row={"limit":limit,"ticks":ticks,"arrived":arrived,"resist":resist,"max_escape":max_escape,"max_move":max_move,"total_escape":total_escape,"total_move":total_move,"last_planning_tick":last_planning_tick,"pending":pending,"slots":slots.size(),"counts":ledger.snapshot(),"digest":digest(trace)}
	var elapsed:=0.0
	for duration in durations:elapsed+=duration
	durations.sort()
	print("NATIVE_ROUTE_VILLAGE ",JSON.stringify({"enabled":native_scan,"ticks":ticks,"selection":battle.cover.route_native_selection_slots,"links":battle.cover.route_native_link_slots,"candidates":battle.cover.route_native_link_candidates,"total_us":elapsed,"p99_us":durations[ceili(ticks*.99)-1],"digest":row.digest}))
	# BattleStage creates a detached BulletField node in setup.
	if is_instance_valid(map.bullets):map.bullets.free()
	return row

# Larger authored-style graph, exact state at every allowance boundary.
func native_scan_pair() -> void:
	var a:=FormationCover.new(BarrierSystem.new(),false,false,false,true)
	var b:=FormationCover.new(BarrierSystem.new(),false,false,false,true)
	for cover in [a,b]:
		cover.use_shared_navigation=true
		cover.campaign_fast_geometry=true
		for i in 15:
			var p:=Vector2(300+(i%5)*130,100+int(i/5)*175)
			cover.add_footprint(PackedVector2Array([p,p+Vector2(70,0),p+Vector2(70,95),p+Vector2(0,95)]))
	a.use_native_route_scan=false
	b.use_native_route_scan=true
	var field:=Rect2(0,0,1200,700)
	for limit in [0,1,7,32,65,512]:
		for y in [130.0,290.0,470.0]:
			var start:=Vector2(100,y)
			var goals:=PackedVector2Array([Vector2(1120,y),Vector2(1120,y+10)])
			var q:=a.begin_route(start,goals,18.0,field)
			var r:=b.begin_route(start,goals,18.0,field)
			check(q.nodes.size()>=32 and q.nodes==r.nodes,"large matched graph")
			for i in 50000:
				if q.done or r.done:break
				var x:=FormationCover.RouteWorkBudget.new(limit) if limit>0 else null
				var z:=FormationCover.RouteWorkBudget.new(limit) if limit>0 else null
				a.advance_route(q,-1,x)
				b.advance_route(r,-1,z)
				var same:=q.done==r.done and q.costs==r.costs and q.parents==r.parents and q.visited==r.visited and q.current==r.current and q.next_link==r.next_link and q.selection_cursor==r.selection_cursor and q.selection_index==r.selection_index and q.selection_best==r.selection_best
				check(same and (x==null or x.spent==z.spent),"exact intermediate native scan")
				if not same:break
			check(q.done and r.done and q.result==r.result and not q.result.is_empty(),"large exact path")
func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	var baseline:=route_batch(0)
	for limit in [1,7,32,512]:
		var candidate:=route_batch(limit)
		check(candidate.result==baseline.result,"exact synchronous route parity")
		check(candidate.row.counts==baseline.row.counts,"same counted work across slices")
	invalidation()
	native_scan_pair()
	var village_ref:=village_case(512,360,false,false)
	var village_a:=village_case(512)
	var village_b:=village_case(512)
	var village_ref_b:=village_case(512,360,false,false)
	check(village_a==village_b,"village fixed tick trace and counters repeat")
	check(village_ref==village_a and village_b==village_ref_b,"native scan exact fixed village trace and allowances")
	var long_run:=village_case(512,1800)
	var file:=FileAccess.open("user://engine6_route_operation_budget.json",FileAccess.WRITE)
	if file==null:check(false,"evidence write")
	else:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"routes":rows,"village":[village_a,village_b],"arrival_run":long_run},"  "))
		file.close()
	print("ROUTE_OPERATION_BUDGET checks=",checks," failures=",failures," village=",JSON.stringify(village_a)," arrival=",JSON.stringify(long_run))
	quit(int(failures>0))
