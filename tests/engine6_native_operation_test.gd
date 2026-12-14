extends SceneTree
const Probe=preload("res://tests/engine6_native_render_probe.gd")
const Recorder=preload("res://systems/render_command_recorder.gd")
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

func shield_case(label: String,enhanced: bool,ages: Array,center: Vector2) -> void:
	var s:=PlayerShield.new()
	s.enhanced=enhanced
	s.radius=134.375 if enhanced else 96.0
	s.ink=Color("#ff819f") if enhanced else PlayerShield.INK
	s.active=true
	for i in ages.size():
		s.record_impact(Vector2.from_angle(float(i)*TAU/12.0),100.0-float(ages[i])*PlayerShield.RIPPLE_LIFE)
	var reference:=Recorder.new()
	s.draw_impact_reference(reference,center,100.0)
	var actual:=Probe.capture(s,center,100.0)
	var parity:=Probe.parity(reference.primitives,actual.primitives)
	check(parity.ok,label+" primitive parity")
	check(actual.reset,label+" reset")
	check(actual.counts==reference.ledger.snapshot(),label+" count parity")
	rows.append({"label":label,"counts":actual.counts,"parity":parity})

func collision_case(enabled: bool) -> Dictionary:
	var sim:=BulletSimulation.new()
	sim.set_operation_counting(enabled)
	var bodies:=PackedVector2Array([Vector2(450,300),Vector2(300,220),Vector2(550,220),Vector2(750,300)])
	var units:=PackedVector4Array([Vector4.ZERO,Vector4(0,-1,0,0.82),Vector4.ZERO,Vector4(1,0,0,0)])
	var edges:=PackedVector4Array([Vector4(250,200,250,400),Vector4(500,200,500,400)])
	var walls:=PackedVector4Array([Vector4(0,20,0,1),Vector4(-2,100,1,2)])
	var player_shield:=PackedVector4Array([Vector4(450,300,450,300),Vector4(96,20,0,0)])
	var boss_shield:=PackedVector4Array([Vector4(750,300,750,300),Vector4(96,20,0,0)])
	var trace: Array=[]
	for tick in 12:
		for i in 8:
			sim.spawn(Vector2(100,220+i*24),Vector2(1000,0),1,5.0,1.0,BulletField.BOSS_RAIN+i%7)
			sim.spawn(Vector2(600,220+i*24),Vector2(1000,0),0,3.0,1.0,0)
		var result:=sim.advance(0.05,bodies,edges,walls,4.0,Rect2(0,0,1200,1000),units,true,PackedFloat32Array([14,14,14,14]),player_shield,{}, {},PackedInt64Array(),PackedInt32Array(),0.0,boss_shield)
		trace.append([result,sim.get_impacts(),sim.get_player_damage(),sim.render_buffers(sim.get_count())])
	var counters:=sim.operation_statistics()
	if enabled:
		check(counters.ticks==12,"12 ticks counted")
		for metric in ["bullet_visits","grid_cell_visits","body_candidates","body_tests","wall_candidates","wall_segment_tests","boss_shield_candidates","player_shield_candidates","contacts_queued","contact_sort_comparisons","contact_resolutions","removed"]:
			check(counters[metric]>0,"coverage "+metric)
		check(counters.contacts_queued==counters.contact_resolutions,"contact traversal parity")
		check(counters.removal_visits==counters.bullet_visits,"removal traversal count")
	else:
		for value in counters.values():check(value==0,"disabled count zero")
	sim.set_operation_counting(false)
	for value in sim.operation_statistics().values():check(value==0,"explicit reset")
	return {"trace":trace,"counts":counters}

# High-velocity sweeps, empty hostile team, clamped border cells, ties,
# mixed radii and facing shields, moving mana shields, and excluded bodies.
# Bounded deterministic correctness fixture, not a stress benchmark.
func body_bounds_case() -> void:
	var sim:=BulletSimulation.new()
	var peer:=BulletSimulation.new()
	check(sim.body_bounds_enabled(),"default body bounds")
	peer.set_body_bounds(false)
	for b in [sim,peer]:b.set_operation_counting(true)
	sim.set_collision_probe(peer,false)
	var field:=Rect2(-2000,-2000,9000,9000)
	for tick in 24:
		sim.clear()
		var points:=PackedVector2Array([Vector2(500,500),Vector2(1700,500),Vector2(1700,500),Vector2(-700,-700),Vector2(5400,3200)])
		var units:=PackedVector4Array([Vector4.ZERO,Vector4(1,-1,0,.8),Vector4(1,-1,0,0),Vector4(0,1,0,.8),Vector4(0,0,-1,0)])
		if tick%4==1:
			for i in units.size():units[i].x=0
		elif tick%4==2:units.clear()
		if tick%3==1:
			for i in points.size():points[i]+=Vector2(80,-100)
		for i in 200:
			var origin:=Vector2(-1000+(i%20)*320,-900+(i/20)*340)
			var velocity:=Vector2(43000,0) if i%11==0 else Vector2(120+i%7*50,(-1 if i%2==0 else 1)*320)
			if i%19==0:velocity=Vector2.ZERO
			sim.spawn(origin,velocity,i%2,3,1.0,i%33,0,false,1002 if i%9==0 else 0)
		var radii:=PackedFloat32Array([14,14,38,90,17])
		var keys:=PackedInt64Array([1000,1001,1002,1003,1004])
		var shield:=PackedVector4Array([Vector4(500,500,510,500),Vector4(96,120,0,0)])
		var boss:=PackedVector4Array([Vector4(1700,500,1690,500),Vector4(120,120,0,0)])
		sim.advance(.05,points,PackedVector4Array(),PackedVector4Array(),4.0,field,units,true,radii,shield,{}, {},keys,PackedInt32Array(),.01,boss)
		check(sim.collision_probe_statistics().mismatches==0,"bounds exact edge state "+str(tick))
	check(sim.collision_probe_statistics().ticks==24,"edge pair coverage")
	check(sim.body_bounds_statistics().rejected>0,"bounds rejects exercised")
	check(sim.operation_statistics().body_tests==peer.operation_statistics().body_tests,"identical exact body tests")
	sim.set_collision_probe(null,false)

func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	var shared:=BarrierCastFx.use_shared_impact_transform
	BarrierCastFx.use_shared_impact_transform=false
	shield_case("dense_enhanced",true,[0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4],Vector2(540.25,320.75))
	shield_case("dense_normal",false,[0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4],Vector2(2400,1440))
	shield_case("mixed",true,[-0.025,0.0,0.099,0.10,0.14,0.18,0.22,0.25,0.50,0.97,0.999,1.1],Vector2(-320,-800))
	shield_case("early",false,[0.0,0.01,0.03],Vector2.ZERO)
	shield_case("expired",true,[1.1,2.0],Vector2(12,30))
	shield_case("empty",false,[],Vector2.ZERO)
	BarrierCastFx.use_shared_impact_transform=shared
	body_bounds_case()
	var off:=collision_case(false)
	var on:=collision_case(true)
	check(off.trace==on.trace,"enabled and disabled collision outputs exact")
	var file:=FileAccess.open("user://engine6_native_operation_test.json",FileAccess.WRITE)
	if file==null:check(false,"evidence")
	else:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"shield":rows,"collision":on.counts},"  "))
		file.close()
	print("NATIVE_OPERATION_TEST checks=",checks," failures=",failures," collision=",JSON.stringify(on.counts))
	quit(int(failures>0))
