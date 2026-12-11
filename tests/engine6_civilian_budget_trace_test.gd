extends SceneTree
const Ledger=preload("res://systems/operation_ledger.gd")
const LOC=DevelopmentMapMenu.Location
const METRICS=["route.initializations","route.selection_slots","route.expansions","route.link_slots","route.visibility_requests","route.static_link_requests","route.static_link_misses","route.clear_travel_calls"]
const NATIVE_METRICS=["candidate_checks","projectile_candidates","director_updates","director_cells","director_commands","buffer_reallocations","completed"]
var checks:=0
var failures:=0
var rows: Array=[]
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok
func digest(value: Variant) -> String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(value))
	return h.finish().hex_encode()

func visit(location: int) -> Dictionary:
	seed(20261210)
	CombatEffects._profile_clock_usec=100000000
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	a.rng.seed=20261210
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(location)
	a.set_process(false)
	a.set_physics_process(false)
	a.combat_fx._rng.seed=20261210
	a.village.use_escape_operation_budget=true
	a.battle.cover.use_route_operation_budget=true
	var ledger:=Ledger.new()
	ledger.initialize(METRICS)
	a.battle.cover.operation_ledger=ledger
	a.player_target.max_hp=10000.0
	a.player_hp=10000.0
	for squad in a.battle.squads:
		for u in squad.soldiers:
			u.max_hp=10000.0
			u.hp=10000.0
	a._begin_entry_combat()
	var trace: Array=[]
	var peak_escape:=0
	var peak_move:=0
	var total_escape:=0
	var total_move:=0
	var native_ticks:=0
	var previous_route_clock: float=a.battle.cover._route_tick
	for tick in 300:
		CombatEffects._profile_clock_usec+=16667
		a._physics_process(1.0/60.0)
		var move_work: int=a.battle.cover._route_work.spent if a.battle.cover._route_tick!=previous_route_clock and a.battle.cover._route_work!=null else 0
		previous_route_clock=a.battle.cover._route_tick
		peak_escape=maxi(peak_escape,a.village.last_escape_work)
		peak_move=maxi(peak_move,move_work)
		total_escape+=a.village.last_escape_work
		total_move+=move_work
		var civ: Array=[]
		for person in a.village.civilians:
			civ.append([person.state,person.body.position,person.body.hp,person.goal,person.shelter_slot,person.body.travel.path.duplicate()])
		if is_instance_valid(a._engine6):
			native_ticks+=1
			var stats: Dictionary=a._engine6.statistics()
			trace.append([stats.checksum,stats.snapshot_tick,a._engine6.host.campaign_roster(),a.player_hp,a.battle.counts,a.barriers.clock,civ,a.village.last_escape_work,move_work])
		else:
			trace.append([a.player_hp,a.battle.counts,a.barriers.clock,civ,a.village.last_escape_work,move_work])
	var native:=Ledger.new()
	if check(is_instance_valid(a._engine6),"native owner remains active"):
		var stats: Dictionary=a._engine6.statistics()
		check(stats.legacy_ai_ticks==0,"native owns AI")
		check(native.import_native(stats,NATIVE_METRICS),"native counters")
	check(peak_escape<=512 and peak_move<=512,"per-tick shared allowances")
	check(native_ticks>200 and total_escape>0,"active native and escape coverage")
	var row={"location":location,"ticks":trace.size(),"native_ticks":native_ticks,"peak_escape":peak_escape,"peak_move":peak_move,"total_escape":total_escape,"total_move":total_move,"counts":ledger.snapshot(),"native":native.snapshot(),"digest":digest(trace)}
	a.free()
	CombatEffects._profile_clock_usec=-1
	await process_frame
	return row

func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	for location in [LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A]:
		var first:=await visit(location)
		var second:=await visit(location)
		rows.append([first,second])
		check(first==second,"repeat native civilian trace "+str(location))
	var file:=FileAccess.open("user://engine6_civilian_budget_trace.json",FileAccess.WRITE)
	if file==null:check(false,"evidence")
	else:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"rows":rows},"  "))
		file.close()
	print("CIVILIAN_BUDGET_TRACE checks=",checks," failures=",failures," rows=",JSON.stringify(rows))
	quit(int(failures>0))
