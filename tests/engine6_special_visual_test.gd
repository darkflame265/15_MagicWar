extends SceneTree
const ROLE=BattalionBattle.Role
var checks:=0
var failures:=0
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func tick(h: IndependentBattleHost,n: int) -> void:
	for i in n:
		h.request_tick()
		h.campaign_sync()
func run() -> void:
	var h:=IndependentBattleHost.new()
	var canvas:=Node2D.new()
	root.add_child(canvas)
	var atlases: Array[RID]=[]
	for atlas: Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:
		atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	var rings:=preload("res://ui/combat/troop_ring_batch.gd").new()
	var bounds:=Rect2(0,0,2400,1200)
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(200,300),Vector2(2100,1000),Vector2(2200,200)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT])
	var meta:=PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1,1,ROLE.RANGED,1,0,0,20,14,20,1,1,1,ROLE.SKELETON,2,0,0,20,14,20,1,1])
	check(h.setup(ids,points,faces,meta,bounds,false,false,true,true),"knight and offscreen roster")
	check(h.configure_terrain(PackedVector2Array([Vector2(470,250),Vector2(470,350)]),true,true,true),"thrust terrain")
	check(h.configure_render(canvas.get_canvas_item(),atlases),"native sprite render")
	check(h.configure_team_rings(rings.native_assets(),0,3,bounds),"native rings")
	h.campaign_player_init(Vector2(400,300),100,14)
	tick(h,1)
	var pose:=h.campaign_special_visual(1)
	check(pose[0]==2 and pose[2]==Vector2.RIGHT,"thrust actual windup state")
	check(pose[3].x<470 and pose[3].x>400,"thrust warning clipped by wall")
	tick(h,29)
	pose=h.campaign_special_visual(1)
	check(pose[0]==2 and pose[5] and pose[4]>.7,"thrust lock and progress")
	var checksum: String=h.statistics().checksum
	h.present(.5,true,Rect2(0,0,800,600))
	check(h.statistics().presented_bodies==1 and h.statistics().culled_bodies==2 and h.statistics().special_visuals==1,"conservative view retains attack and culls distant bodies")
	h.present(.5,true,Rect2(1850,100,550,1100))
	check(h.statistics().presented_bodies==2 and h.statistics().culled_bodies==1,"offscreen bodies reappear when camera moves")
	h.present(.5,true)
	check(h.statistics().presented_bodies==3 and h.statistics().ring_instances==3,"diagnostic full view")
	check(h.statistics().checksum==checksum,"render never changes native simulation")
	tick(h,24)
	check(h.frame_info().player_hp==90.0,"authored thrust damage unchanged")
	h.shutdown()
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(250,300)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.SENTRY,0,0,0,19,14,19,1,1,-1,0,0]),Rect2(0,0,900,700),false,false,true,true),"sentry fixture")
	h.campaign_player_init(Vector2(350,300),20,14)
	tick(h,15)
	pose=h.campaign_special_visual(1)
	check(pose[0]==6 and pose[3].x>350 and pose[4]>0,"sentry windup and endpoint")
	tick(h,10)
	check(h.campaign_special_visual(1)[0]==7,"sentry actual dash")
	tick(h,14)
	check(h.frame_info().player_hp==16,"sentry damage unchanged")
	h.shutdown()
	canvas.free()
	print("ENGINE6_SPECIAL_VISUAL checks=",checks," failures=",failures)
	quit(int(failures>0))
