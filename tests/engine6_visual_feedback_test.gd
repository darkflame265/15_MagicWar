extends SceneTree
const ROLE=BattalionBattle.Role
const DT:=1.0/60.0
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
		check(h.request_tick(),"native tick")
		h.campaign_sync()

func run() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3,4,5])
	var points:=PackedVector2Array([Vector2(200,200),Vector2(250,300),Vector2(200,400),Vector2(1600,400),Vector2(1600,200)])
	var facings:=PackedVector2Array([Vector2.RIGHT,Vector2.RIGHT,Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.SKELETON,0,0,1,20,14,20,1,1,0,ROLE.GIANT_SKELETON,1,0,1,80,26,80,1,1,0,ROLE.RANGED,2,0,1,20,14,20,1,1,1,ROLE.SHIELD,3,0,0,80,14,80,1,1,1,ROLE.RANGED,4,0,0,20,14,20,1,1])
	check(h.setup(ids,points,facings,meta,Rect2(0,0,2000,900),false,false,true,true),"visual fixture")
	var canvas:=Node2D.new()
	root.add_child(canvas)
	var rings:=preload("res://ui/combat/troop_ring_batch.gd").new()
	for allied in [true,false]:
		var image := rings._ring_image(allied)
		var center := image.get_pixel(64,64)
		check(center.a > 0.34 and center.a < 0.38 and center.r < 0.12,"soft dark center")
		check(image.get_pixel(90,64).a < center.a and image.get_pixel(111,64).a == 0,"clear space before ring")
		var ink := TroopPose.ALLY_FOOT_RING if allied else TroopPose.ENEMY_FOOT_RING
		check(image.get_pixel(64,118).to_rgba32() == ink.to_rgba32(),"preserve team color")
		check((image.get_pixel(118,64).a>0)==allied,"preserve enemy gaps")
	var atlases: Array[RID]=[]
	for atlas: Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:
		atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	check(h.configure_render(canvas.get_canvas_item(),atlases),"approved sprite atlases")
	check(h.configure_team_rings(rings.native_assets(),3,2,Rect2(0,0,2000,900)),"two team batches")
	h.campaign_sync()
	h.present(0.5,true)
	check(h.statistics().ring_instances==5,"five living rings")
	var uploads: int=h.statistics().ring_uploads
	h.present(0.5,true)
	check(h.statistics().ring_uploads==uploads,"unchanged ring buffer reused")
	for id in ids:
		check(h.campaign_visual_state(id)==1,"live sprite")
	h.campaign_player_init(Vector2(100,100),20,14)
	check(h.queue_command(1,4,10.0,Vector2.RIGHT),"guard damage command")
	tick(h,1)
	var guarded:=false
	for event in h.campaign_events():
		if event[0]==1 and event[2]==4:
			guarded=event[3]==2 and event[5]==2 and event[6]==Vector2.RIGHT and event[7]
	check(guarded,"guarded damage reports actual reduced loss")
	for id in [1,2,3,5]:
		check(h.queue_command(1,id,1000,Vector2.RIGHT),"lethal command")
	tick(h,1)
	for id in [1,2,3,5]:
		check(h.campaign_visual_state(id)==2,"fall before hide or grave")
	h.present(0.5,true)
	check(h.statistics().ring_instances==1,"no team rings on falling troops")
	var loss:=false
	for event in h.campaign_events():
		if event[0]==1 and event[2]==1:
			loss=event.size()==8 and event[3]==20 and event[5]==20 and event[6]==Vector2.RIGHT and not event[7]
	check(loss,"damage presentation contains exact loss, owned share, direction and guarded flag")
	tick(h,29)
	for id in [1,2,3]:
		check(h.campaign_visual_state(id)==3,"fallen allied undead grave")
	check(h.campaign_visual_state(5)==0,"defeated enemy hidden after fall")
	h.present(0.5,true)
	check(h.statistics().ring_instances==1,"no rings on graves")
	h.campaign_player_body(Vector2(100,300),14,false)
	check(h.campaign_raise(Vector2(100,300)),"in-range E accepted")
	tick(h,1)
	for id in [1,2,3]:
		check(h.campaign_visual_state(id)==3,"reserved grave remains rendered before the wave")
	tick(h,17)
	for id in [1,2,3]:
		check(h.campaign_visual_state(id)==4,"rising body visible")
		check(h.campaign_unit(id)[4]>0 and not h.campaign_unit(id)[5],"rise is not active combat body")
	h.present(0.5,true)
	check(h.statistics().ring_instances==1,"no rings during rise")
	tick(h,26)
	for id in [1,2,3]:
		check(h.campaign_visual_state(id)==1 and h.campaign_unit(id)[5],"active after rise timer")
	h.present(0.5,true)
	check(h.statistics().ring_instances==4,"team rings return on activation")
	h.shutdown()
	canvas.free()
	# Retired event slot must stay unused across threshold damage.
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(200,200)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1]),Rect2(0,0,900,700),false,false,true,true),"knight feedback fixture")
	h.campaign_player_init(Vector2(850,650),20,14)
	check(h.queue_command(1,1,48,Vector2.RIGHT),"half health hit")
	tick(h,1)
	check(h.statistics().event_counts[20]==0,"no retired cue")
	check(h.queue_command(1,1,1,Vector2.RIGHT),"repeat hit")
	tick(h,1)
	check(h.statistics().event_counts[20]==0,"no repeated retired cue")
	h.shutdown()
	print("ENGINE6_VISUAL_FEEDBACK checks=",checks," failures=",failures)
	quit(int(failures>0))
