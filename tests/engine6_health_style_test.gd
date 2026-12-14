extends SceneTree
# Actual native host rectangle API input parity. No GPU pixels claimed.
const ROLE=BattalionBattle.Role
const FIELD=Rect2(0,0,900,700)
var h: IndependentBattleHost
var checks:=0
var failures:=0
var rows: Array=[]
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func tick(n: int) -> void:
	for i in n:h.request_tick()
	h.campaign_sync()
func pair(label: String) -> void:
	var fractions: Array=[0.0,.17,.51,.83,1.0]
	var views: Array=[FIELD,FIELD,Rect2(0,0,120,100),FIELD,FIELD]
	h.set_local_info_retention(false)
	h.set_health_style_cache(false)
	var ref: Array=[]
	var checksum: String=h.statistics().checksum
	var begin: Dictionary=h.health_style_statistics()
	for i in fractions.size():
		h.present(fractions[i],true,views[i])
		ref.append([var_to_bytes(h.health_rect_trace()),h.statistics().fx_health_bars,h.statistics().fx_danger_bars])
	var middle: Dictionary=h.health_style_statistics()
	h.set_health_style_cache(true)
	for i in fractions.size():
		h.present(fractions[i],true,views[i])
		check(ref[i]==[var_to_bytes(h.health_rect_trace()),h.statistics().fx_health_bars,h.statistics().fx_danger_bars],"ordered rect geometry/color exact "+label+" "+str(i))
		check(h.statistics().checksum==checksum,"simulation unchanged "+label)
	var end: Dictionary=h.health_style_statistics()
	var reference_requests: int=middle.requests-begin.requests
	var candidate_requests: int=end.requests-middle.requests
	var reference_evaluations: int=middle.evaluations-begin.evaluations
	var candidate_evaluations: int=end.evaluations-middle.evaluations
	check(reference_requests==candidate_requests and candidate_evaluations+end.reuses-middle.reuses==candidate_requests,"coverage exact "+label)
	check(candidate_evaluations<reference_evaluations,"style eval reduction "+label)
	rows.append({"label":label,"requests":reference_requests,"reference_evaluations":reference_evaluations,"candidate_evaluations":candidate_evaluations,"health_bars":ref[0][1],"danger_bars":ref[0][2]})
	h.set_health_style_cache(false)
	h.set_local_info_retention(true)
	for i in fractions.size():
		h.present(fractions[i],true,views[i])
		check(ref[i]==[var_to_bytes(h.health_rect_trace()),h.statistics().fx_health_bars,h.statistics().fx_danger_bars],"local retained ordered geometry/color exact "+label+" "+str(i))
		check(h.statistics().checksum==checksum,"local retained simulation unchanged "+label)
	h.set_local_info_retention(false)
func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	var canvas:=Node2D.new()
	root.add_child(canvas)
	h=IndependentBattleHost.new()
	var points:=PackedVector2Array([Vector2(180,300),Vector2(260,330),Vector2(620,300),Vector2(660,330),Vector2(360,400)])
	var ids:=PackedInt64Array([1,2,3,4,5])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT,Vector2.RIGHT])
	var meta:=PackedFloat64Array([0,ROLE.SHIELD,0,0,1,100,14,100,1,1,0,ROLE.GIANT_SKELETON,1,0,1,80,26,80,1,1,1,ROLE.KNIGHT,2,0,0,96,20,96,1,1,1,ROLE.RANGED,3,0,0,100,14,100,1,1,0,ROLE.SKELETON,4,0,1,20,14,20,1,1])
	var atlases: Array[RID]=[]
	for atlas: Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	check(h.setup(ids,points,faces,meta,FIELD,false,false,true,true),"native setup")
	check(h.configure_render(canvas.get_canvas_item(),atlases),"actual native command owner")
	h.set_health_rect_trace(true)
	h.set_work_profiling(true)
	tick(1)
	pair("full_health")
	h.queue_command(1,1,20,Vector2.RIGHT)
	h.queue_command(1,2,50,Vector2.RIGHT)
	h.queue_command(1,3,60,Vector2.LEFT)
	h.queue_command(1,4,80,Vector2.LEFT)
	tick(1)
	pair("damage_danger_and_roles")
	check(rows[-1].health_bars>=4 and rows[-1].danger_bars>=2,"damage palette coverage")
	tick(42)
	pair("after_42_ticks")
	h.queue_command(1,5,100,Vector2.RIGHT)
	tick(1)
	pair("death")
	tick(100)
	pair("visibility_expired")
	h.set_health_rect_trace(false)
	h.set_health_style_cache(false)
	h.shutdown()
	canvas.free()
	var file:=FileAccess.open("user://engine6_health_style_test.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"rows":rows},"  "))
		file.close()
	else:check(false,"save evidence")
	print("HEALTH_STYLE_TEST checks=",checks," failures=",failures," rows=",JSON.stringify(rows))
	quit(int(failures>0))
