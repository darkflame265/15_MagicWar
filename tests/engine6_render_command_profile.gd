extends SceneTree
const Recorder=preload("res://systems/render_command_recorder.gd")
const TOLERANCE:=0.001
var checks:=0
var failures:=0
var rows: Array=[]
var maximum_error:=0.0
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=12:printerr("FAIL ",label)

func digest(value: Variant) -> String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(value))
	return h.finish().hex_encode()

func make_shield(enhanced: bool, ages: Array) -> PlayerShield:
	var s:=PlayerShield.new()
	s.enhanced=enhanced
	s.radius=134.375 if enhanced else 96.0
	s.ink=Color("#ff819f") if enhanced else PlayerShield.INK
	s.active=true
	for i in ages.size():
		var angle:=float(i%4)*0.19 if i%2==0 else float(i)*TAU/12.0
		s.record_impact(Vector2.from_angle(angle),100.0-float(ages[i])*PlayerShield.RIPPLE_LIFE)
	return s

func capture(s: PlayerShield, center: Vector2, shared: bool) -> RefCounted:
	BarrierCastFx.use_shared_impact_transform=shared
	var sink:=Recorder.new()
	s.draw_impact_reference(sink,center,100.0)
	check(sink.transform==Transform2D.IDENTITY,"reset transform")
	return sink

func compare_primitives(a: Array,b: Array) -> void:
	check(a.size()==b.size(),"same primitive count")
	if a.size()!=b.size():return
	for i in a.size():
		var x: Array=a[i]
		var y: Array=b[i]
		check(x[0]==y[0] and x.size()==y.size(),"same primitive kind/order")
		if x[0]!=y[0] or x.size()!=y.size():continue
		if x[0]=="arc":
			check(x==y,"arc arguments and transform identical")
			continue
		check(x[1].size()==y[1].size(),"same point count")
		for j in mini(x[1].size(),y[1].size()):
			var err: float=x[1][j].distance_to(y[1][j])
			maximum_error=maxf(maximum_error,err)
			check(err<=TOLERANCE,"world position tolerance")
		check(x.slice(2)==y.slice(2),"color width AA and basis unchanged")

func case_profile(label: String,enhanced: bool, ages: Array,center: Vector2) -> void:
	var s:=make_shield(enhanced,ages)
	var a:=capture(s,center,false)
	var b:=capture(s,center,true)
	compare_primitives(a.primitives,b.primitives)
	var input: Array=[s.enhanced,s.radius,s.ink,s._ripples.duplicate(),center,100.0]
	for pair in [["separate",a],["shared",b]]:
		var sink: RefCounted=pair[1]
		rows.append({"scenario":label,"variant":pair[0],"input_sha256":digest(input),"output_sha256":digest(sink.raw),"primitive_sha256":digest(sink.primitives),"counts":sink.ledger.snapshot()})
	var x: Dictionary=a.ledger.snapshot()
	var y: Dictionary=b.ledger.snapshot()
	for metric in Recorder.METRICS:
		if metric not in ["render.transforms","render.transform_resets"]:
			check(x[metric]==y[metric],"same emitted "+metric)
	if label=="dense_enhanced":
		check(x["render.transforms"]==72 and y["render.transforms"]==24,"dense transform count")
		check(x["render.polygons"]==60 and x["render.polylines"]==60 and x["render.arcs"]==12,"dense primitive counts")
	if label=="expired":
		check(a.raw.is_empty() and b.raw.is_empty(),"expired ripples emit nothing")

# Exercise the actual packet's prepare path without drawing or attaching
# it to the scene tree. Count queue requests, not renderer submissions.
func packet_profile() -> void:
	var packet:=preload("res://ui/combat/shield_render_packet.gd").new()
	packet.setup()
	var ledger:=Recorder.Ledger.new()
	ledger.initialize(["packet.prepares","packet.base_redraw_requests","packet.effect_redraw_requests"])
	packet.operation_ledger=ledger
	var shield:=PlayerShield.new()
	shield.active=true
	shield._raised_at=90.0
	var input: Array=[]
	var output: Array=[]
	for tick in 60:
		var time:=100.0+float(tick)/64.0
		var point:=Vector2(500+tick,300)
		if tick==20:shield.record_impact(Vector2.RIGHT,time)
		if tick==40:shield.radius=120.0
		if tick==45:shield.enhanced=true
		if tick==50:shield.active=false;shield._released_at=time
		input.append([point,time,shield.active,shield.radius,shield.ink,shield.enhanced,shield._ripples.duplicate(),shield._released_at])
		var before:=ledger.snapshot()
		packet.prepare(shield,point,time)
		var after:=ledger.snapshot()
		var base_changed: int=after["packet.base_redraw_requests"]-before["packet.base_redraw_requests"]
		var effects_changed: int=after["packet.effect_redraw_requests"]-before["packet.effect_redraw_requests"]
		check(packet.base.position==point,"packet tracks moving owner")
		check(packet.base.visible==(shield.base_fade(time)>0.0),"base visibility matches fade")
		check(packet.effects_live==shield.has_visual_effects(time),"effect lifetime matches")
		if tick>0 and tick<20:check(base_changed==0 and effects_changed==0,"stable moving base retains commands")
		if tick==20:check(base_changed==0 and effects_changed==1,"impact redraw affects effects only")
		if tick==36:check(effects_changed==1 and not packet.effects_live,"expired effect requests final clearing redraw")
		if tick==37:check(effects_changed==0,"expired effect idle")
		if tick in [40,45]:check(base_changed==1,"base property changes redraw")
		output.append([packet.base.position,packet.base.visible,packet.effects_live,packet.key.slice(1),base_changed,effects_changed])
	check(ledger.snapshot()["packet.prepares"]==60,"all packet prepares counted")
	rows.append({"scenario":"retained_packet","variant":"current","input_sha256":digest(input),"output_sha256":digest(output),"counts":ledger.snapshot()})
	packet.free()

func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	var original:=BarrierCastFx.use_shared_impact_transform
	case_profile("dense_enhanced",true,[0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4],Vector2(540.25,320.75))
	case_profile("dense_normal",false,[0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4,0.4],Vector2(2400,1440))
	case_profile("mixed_age",true,[-0.025,0.0,0.099,0.10,0.14,0.18,0.22,0.25,0.50,0.97,0.999,1.1],Vector2(-320,-800))
	case_profile("early",false,[0.0,0.01,0.03],Vector2.ZERO)
	case_profile("expired",true,[1.1,2.0],Vector2(12,30))
	case_profile("empty",false,[],Vector2.ZERO)
	BarrierCastFx.use_shared_impact_transform=original
	packet_profile()
	check(BarrierCastFx.use_native_impact_commands,"native default preserved")
	var file:=FileAccess.open("user://engine6_render_command_profile.json",FileAccess.WRITE)
	if file==null:check(false,"write evidence")
	else:
		file.store_string(JSON.stringify({"schema":1,"checks":checks,"failures":failures,"rows":rows,"max_world_error":maximum_error},"  "))
		file.close()
	print("RENDER_COMMAND_PROFILE checks=",checks," failures=",failures," rows=",rows.size()," max_error=",maximum_error)
	quit(int(failures>0))
