extends SceneTree
const Ledger=preload("res://systems/operation_ledger.gd")
const FOREST_METRICS=["forest.point_evaluations","forest.depth_predicates","forest.slice_resets","forest.binary_search_calls","forest.traveler_dispatches"]
const ROUTE_METRICS=["route.initializations","route.selection_slots","route.expansions","route.link_slots","route.visibility_requests","route.static_link_requests","route.static_link_misses","route.clear_travel_calls"]
const NATIVE_METRICS=["candidate_checks","projectile_candidates","director_updates","director_cells","director_commands","buffer_reallocations","completed"]
class Recorder extends ForestPath:
	var commands: Array=[]
	func _draw_traveler(_canvas: CanvasItem,_clock: float,traveler: Traveler,point: Vector2) -> void:
		commands.append([travelers.find(traveler),point])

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
# Hash full Godot value encoding, not lossy decimal/vector JSON strings.
func digest(value: Variant) -> String:
	var context:=HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(value))
	return context.finish().hex_encode()

func emit_row(scenario: String,variant: String,input: Variant,output: Variant,ledger: RefCounted) -> void:
	rows.append({"scenario":scenario,"variant":variant,"input_sha256":digest(input),"output_sha256":digest(output),"counts":ledger.snapshot()})

func forest_case(bucket: bool) -> Array:
	var f:=Recorder.new()
	var battle:=BattalionBattle.new()
	battle.setup_gate_room(ForestPath.FIELD,BarrierSystem.new(),null)
	f.deploy_travelers(battle)
	var ledger:=Ledger.new()
	ledger.initialize(FOREST_METRICS)
	f.operation_ledger=ledger
	var depths: Array[float]=[240.0,259.0,333.0,395.0,453.0,483.0]
	var input: Array=[]
	var output: Array=[]
	for tick in 12:
		for i in f.travelers.size():
			var u:=f.travelers[i].body
			u.hp=0.0 if i==1 and tick%3==0 else 1.0
			u.position=Vector2(100+i*4,depths[(tick+i)%depths.size()]-ForestPath.FOOT_OFFSET)
			u.previous=u.position+Vector2(0,(-1 if i%2==0 else 1)*20.0)
			input.append([u.position,u.previous,u.hp])
		for fraction in [0.0,0.25,0.5,0.75]:
			if bucket:f.prepare_party_slices(fraction,depths)
			for i in depths.size()+1:
				f.commands.clear()
				if bucket:f.draw_party_slice(null,0.0,i)
				else:f.draw_party(null,0.0,fraction,depths[i-1] if i>0 else -INF,depths[i] if i<depths.size() else INF)
				output.append(f.commands.duplicate(true))
	emit_row("forest_depth","bucket" if bucket else "scan",[depths,input,[0.0,0.25,0.5,0.75]],output,ledger)
	return output

func route_case(warm: bool) -> Array:
	var cover:=FormationCover.new(BarrierSystem.new(),false,false,false,true)
	cover.use_shared_navigation=true
	cover.campaign_fast_geometry=true
	var field:=Rect2(0,0,900,700)
	var polygon:=PackedVector2Array([Vector2(340,180),Vector2(560,180),Vector2(560,480),Vector2(340,480)])
	cover.add_footprint(polygon)
	var queries: Array=[]
	for i in 8:
		queries.append([Vector2(100,230+i*25),Vector2(800,230+i*25)])
	if warm:
		for q in queries:cover.route_to(q[0],PackedVector2Array([q[1]]),18.0,field)
	var ledger:=Ledger.new()
	ledger.initialize(ROUTE_METRICS)
	cover.operation_ledger=ledger
	var output: Array=[]
	for q in queries:
		var result:=cover.route_to(q[0],PackedVector2Array([q[1]]),18.0,field)
		check(result.size()>=2 and result[-1]==q[1],"complete detour")
		output.append(result)
	emit_row("blocked_routes","warm" if warm else "cold",[field,polygon,queries,18.0],output,ledger)
	return output

func native_case() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3,4])
	var points:=PackedVector2Array([Vector2(120,120),Vector2(700,120),Vector2(120,300),Vector2(700,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.RIGHT,Vector2.LEFT])
	var role:=BattalionBattle.Role
	var meta:=PackedFloat64Array([0,role.GIANT_SKELETON,0,0,1,80,26,80,1,1,1,role.KNIGHT,1,0,0,96,20,96,1,1,0,role.CLERIC,2,0,1,12,14,12,1,1,1,role.RANGED,3,0,0,12,14,12,1,1])
	var field:=Rect2(0,0,900,600)
	if not h.setup(ids,points,faces,meta,field,false,false,true,true):
		check(false,"native setup")
		return
	check(h.configure_terrain(PackedVector2Array(),true,true,true),"native terrain")
	h.campaign_sync()
	check(h.campaign_player_init(Vector2(400,400),100.0,14.0),"native player")
	var trace: Array=[]
	for i in 60:
		check(h.request_tick(),"accepted fixed tick")
		h.campaign_sync()
		trace.append([h.campaign_roster(),h.campaign_events(),h.frame_info().player_hp])
	var ledger:=Ledger.new()
	check(ledger.import_native(h.statistics(),NATIVE_METRICS),"native cumulative counters")
	check(h.statistics().completed==60,"complete fixed ticks")
	emit_row("native_mixed_roster","current",[ids,points,faces,meta,field,60,Vector2(400,400),100.0],trace,ledger)
	h.shutdown()

func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	var scan:=forest_case(false)
	var bucket:=forest_case(true)
	check(scan==bucket,"ordered forest commands exact")
	check(route_case(false)==route_case(true),"cold and warm routes exact")
	native_case()
	var output:=FileAccess.open("user://engine6_operation_profile.json",FileAccess.WRITE)
	if output==null:
		check(false,"write evidence")
	else:
		output.store_string(JSON.stringify({"schema":1,"checks":checks,"failures":failures,"rows":rows},"  "))
		output.close()
	print("OPERATION_PROFILE checks=",checks," failures=",failures," rows=",rows.size())
	quit(int(failures>0))
