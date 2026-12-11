extends "res://tests/engine6_route_operation_budget_test.gd"

func competing(limit: int,fair: bool) -> Dictionary:
	var cover:=cover_fixture()
	# Isolate independent requests from shared corridor hits.
	cover.use_shared_navigation=false
	cover.use_route_operation_budget=true
	cover.use_fair_route_queue=fair
	cover.route_operation_limit=limit
	var field:=Rect2(0,0,900,700)
	var origins: Array[Vector2]=[]
	var goals: Array[Vector2]=[]
	var travels: Array[FormationCover.Travel]=[]
	var first: Array[int]=[]
	var ready: Array[int]=[]
	var service: Array[int]=[]
	for i in 12:
		origins.append(Vector2(100,220+i*18))
		goals.append(Vector2(800,220+i*18))
		travels.append(FormationCover.Travel.new())
		first.append(-1)
		ready.append(-1)
		service.append(0)
	var peak:=0
	var total:=0
	var result: Array=[]
	var ledger:=Ledger.new()
	ledger.initialize(METRICS)
	cover.operation_ledger=ledger
	for tick in 300:
		var clock: float=tick/60.0
		for i in travels.size():
			if ready[i]>=0:continue
			var before: int=cover._route_work.spent if cover._route_tick==clock and cover._route_work!=null else 0
			var step:=cover.routed_step(travels[i],origins[i],goals[i],clock,18.0,field,true)
			var after: int=cover._route_work.spent if cover._route_tick==clock and cover._route_work!=null else 0
			if after>before:
				service[i]+=1
				if first[i]<0:first[i]=tick
			if not travels[i].path.is_empty():
				ready[i]=tick
				check(cover.clear_travel(origins[i],step,17.8),"first waypoint clear")
		peak=maxi(peak,cover._route_work.spent)
		total+=cover._route_work.spent
		if ready.all(func(v):return v>=0):break
	check(ready.all(func(v):return v>=0),"all requests completed")
	check(peak<=limit,"shared budget bounded")
	var counts:=ledger.snapshot()
	cover.operation_ledger=null
	for i in travels.size():
		var expected:=cover.route_to(origins[i],PackedVector2Array([goals[i]]),18.0,field)
		check(travels[i].path==expected,"exact independent path "+str(i))
		result.append(travels[i].path)
	return {"limit":limit,"fair":fair,"first":first,"ready":ready,"service":service,"peak":peak,"total":total,"counts":counts,"path_digest":digest(result),"queue_services":cover.fair_route_services,"queue_waits":cover.fair_route_waits,"queue_expired":cover.fair_route_expired}

func removed_caller() -> void:
	var cover:=cover_fixture()
	cover.use_route_operation_budget=true
	cover.use_fair_route_queue=true
	cover.route_operation_limit=16
	cover.use_shared_navigation=false
	var field:=Rect2(0,0,900,700)
	var a:=FormationCover.Travel.new()
	var b:=FormationCover.Travel.new()
	var c:=FormationCover.Travel.new()
	for travel in [a,b,c]:cover.routed_step(travel,Vector2(100,330),Vector2(800,330),0.0,18.0,field,true)
	check(cover._fair_route_queue.has(b),"queued caller")
	# b disappears while at the head, a and c remain.
	for tick in range(1,200):
		for travel in [a,c]:
			cover.routed_step(travel,Vector2(100,330),Vector2(800,330),tick/60.0,18.0,field,true)
		if not a.path.is_empty() and not c.path.is_empty():break
	check(not cover._fair_route_queue.has(b) and cover.fair_route_expired>0,"stale caller expired")
	check(not a.path.is_empty() and not c.path.is_empty(),"remaining callers progress")
	# Existing path invalidation runs before queue admission.
	var wall:=cover.barriers.add_ruin(Vector2(200,-100),Vector2(200,800))
	cover.ruins.append(wall)
	var step:=cover.routed_step(a,Vector2(100,330),Vector2(800,330),5.0,18.0,field,true)
	check(a.path.is_empty() and step==Vector2(100,330),"new wall invalidates active path")
	cover.ruins.erase(wall)
	for tick in range(301,600):
		cover.routed_step(a,Vector2(100,330),Vector2(800,330),tick/60.0,18.0,field,true)
		if not a.path.is_empty():break
	check(not a.path.is_empty(),"opened passage replans")

func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	var comparisons: Array=[]
	for limit in [8,16,32,512]:
		var old:=competing(limit,false)
		var new:=competing(limit,true)
		var repeat:=competing(limit,true)
		check(new==repeat,"fair queue repeat")
		check(new.path_digest==old.path_digest,"policy path parity")
		check(new.first.max()<=old.first.max(),"last first-service tick not worse")
		comparisons.append([old,new])
	removed_caller()
	var village: Array=[]
	for limit in [256,512,1024]:
		village.append(village_case(limit,360,true))
	var file:=FileAccess.open("user://engine6_route_fairness.json",FileAccess.WRITE)
	if file==null:check(false,"evidence")
	else:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"comparisons":comparisons,"village":village},"  "))
		file.close()
	print("ROUTE_FAIRNESS checks=",checks," failures=",failures," comparisons=",JSON.stringify(comparisons)," village=",JSON.stringify(village))
	quit(int(failures>0))
