extends SceneTree
const ROLE=BattalionBattle.Role
const FIELD=Rect2(0,0,16000,12000)
const TICKS=30
var checks:=0
var failures:=0
var rows:Array=[]
var atlases:Array[RID]=[]
var canvas:Node2D
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func fixture(count:int,projectiles:int,axis:String)->void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array()
	var positions:=PackedVector2Array()
	var facing:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	var roles:=[ROLE.SHIELD,ROLE.RANGED,ROLE.MAGE,ROLE.CLERIC,ROLE.KNIGHT,ROLE.SKELETON,ROLE.GIANT_SKELETON,ROLE.WARRIOR]
	for i in count:
		var team:=i%2
		var n:=i/2
		ids.append(i+1)
		positions.append(Vector2(2000+team*300+float(n%25)*48,2000+float(n/25)*48))
		facing.append(Vector2.RIGHT if team==0 else Vector2.LEFT)
		meta.append_array(PackedFloat64Array([team,roles[n%roles.size()],n,0,int(team==0),10000,14,10000,1,1]))
	if not h.setup(ids,positions,facing,meta,FIELD,false,false,true,true):
		check(false,"setup "+axis);h.shutdown();return
	check(h.configure_render(canvas.get_canvas_item(),atlases),"native render "+axis)
	check(h.campaign_player_init(Vector2(1500,1500),10000,14),"player "+axis)
	check(h.configure_terrain(PackedVector2Array(),true,true,true),"terrain "+axis)
	for i in projectiles:
		var origin:=Vector2(1000+float(i%100)*64,7000+float(i/100)*48)
		if axis=="mixed":origin=Vector2(1650+float(i%5)*12,2000+float((i/5)%maxi(1,ceili(count/50.0)))*48)
		check(h.campaign_arcane_projectile(1+i%4,origin,origin+Vector2(600,0),1,600 if axis=="mixed" else 120,3,false,FIELD),"projectile command "+axis)
	h.set_work_profiling(true)
	var peak:=0
	var visits:=0
	var candidates:=0
	var physics:=0
	var render:=0
	for t in TICKS:
		var start:=Time.get_ticks_usec()
		check(h.request_tick(),"tick "+axis)
		h.campaign_sync()
		physics+=Time.get_ticks_usec()-start
		var st:Dictionary=h.statistics()
		peak=maxi(peak,int(h.frame_info().bullets))
		visits+=int(h.frame_info().bullets)
		candidates+=int(st.projectile_candidates)
		start=Time.get_ticks_usec()
		h.present(.5,true,FIELD)
		render+=Time.get_ticks_usec()-start
	var stats:Dictionary=h.statistics()
	var work:Dictionary=h.work_statistics()
	check(peak>=projectiles,"actual projectile coverage "+axis)
	check(bool(stats.campaign) and bool(stats.centralized),"native campaign director "+axis)
	check(int(stats.snapshot_tick)==TICKS,"complete tick schedule "+axis)
	var row:Dictionary={"axis":axis,"units":count,"requested_projectiles":projectiles,"peak_bullets":peak,"ticks":TICKS,"bullet_samples":visits,"projectile_candidate_samples":candidates,"physics_usec":physics,"present_usec":render,"native_cycles":work.present_cycles,"render_commands":work.render_draw_commands,"transforms":work.render_transforms,"buffer_reallocations":stats.buffer_reallocations,"checksum":stats.checksum,"native_campaign":stats.campaign,"centralized":stats.centralized}
	rows.append(row)
	print("SCALE_WORK ",JSON.stringify(row))
	h.shutdown()
func run()->void:
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tools/engine6_content_contract.json"))
	canvas=Node2D.new()
	root.add_child(canvas)
	for atlas:Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:
		atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	for item in data.scale_cases:
		fixture(int(item.units),0,"units")
		fixture(50,int(item.projectiles),"projectiles")
		fixture(int(item.units),int(item.projectiles),"mixed")
	canvas.free()
	var out:=FileAccess.open("user://engine6_content_scale_work.json",FileAccess.WRITE)
	if out!=null:out.store_string(JSON.stringify({"rows":rows,"checks":checks,"failures":failures},"  "))
	else:failures+=1
	print("CONTENT_SCALE_WORK checks=",checks," failures=",failures," rows=",rows.size())
	quit(int(failures>0 or rows.size()!=15))
