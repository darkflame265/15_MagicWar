extends SceneTree
const ROLE=BattalionBattle.Role
const FIELD=Rect2(0,0,1800,1200)
var checks:=0
var failures:=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func tick(h: IndependentBattleHost,n: int) -> void:
	for i in n:h.request_tick()
	h.campaign_sync()
func native_range() -> void:
	var h:=IndependentBattleHost.new()
	var origin:=Vector2(600,600)
	var points:=PackedVector2Array([origin+Vector2(360,0),origin+Vector2(200,0),origin+Vector2(361,0),origin+Vector2(0,-500),origin+Vector2(-100,0),origin+Vector2(0,200),origin+Vector2(0,300),origin+Vector2(0,-200),origin+Vector2(0,90)])
	var ids:=PackedInt64Array([1,2,3,4,5,6,7,8,9])
	var faces:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in ids.size():
		faces.append(Vector2.RIGHT)
		meta.append_array(PackedFloat64Array([1 if i==5 else 0,ROLE.SKELETON,i,0,0 if i==5 else 1,20,14,20,1,1]))
	check(h.setup(ids,points,faces,meta,FIELD,false,false,true,true),"range native setup")
	h.campaign_player_init(origin,10000,14)
	for id in [1,2,3,4,6,8,9]:h.queue_command(1,id,100,Vector2.RIGHT)
	tick(h,1)
	check(not h.campaign_raise(origin),"falling bodies not eligible")
	tick(h,28)
	check(not h.campaign_raise(Vector2(1700,1100)),"no graves near remote origin")
	# Capture cast center; moving the actual player does not change queued range.
	h.queue_command(1,7,100,Vector2.RIGHT)
	check(h.campaign_raise(origin),"valid range cast")
	check(not h.campaign_raise(origin),"queued duplicate blocked")
	h.campaign_player_body(Vector2(1200,600),14,false)
	tick(h,10)
	for id in [1,2,8,9]:
		check(h.campaign_visual_state(id)==3,"reserved grave visible before contact "+str(id))
	tick(h,1)
	check(h.campaign_visual_state(9)==4,"90px grave becomes a rising skeleton on tick 11")
	check(h.campaign_visual_state(2)==3 and h.campaign_visual_state(1)==3,"farther graves remain visible")
	tick(h,12)
	check(h.campaign_visual_state(2)==3 and h.campaign_visual_state(8)==3,"midrange graves remain until the contact tick")
	tick(h,1)
	check(h.campaign_unit(2)[4]==20 and h.campaign_visual_state(2)==4,"200px grave is raised on tick 24")
	check(h.campaign_unit(8)[4]==20 and h.campaign_visual_state(8)==4,"equidistant graves rise together")
	tick(h,17)
	check(h.campaign_visual_state(1)==3,"boundary grave remains visible until the final wave tick")
	tick(h,1)
	check(h.campaign_unit(1)[4]==20 and h.campaign_visual_state(1)==4,"360px grave rises on tick 42")
	check(h.campaign_unit(3)[4]==0,"one unit outside excluded")
	check(h.campaign_unit(4)[4]==0,"far grave excluded")
	check(h.campaign_unit(6)[4]==0,"enemy not converted by E")
	check(h.campaign_unit(7)[4]==0,"new death not included")
	var contacts:=0
	var success:=0
	for e in h.campaign_events():
		if e[0]==12:success=int(e[3])
		if e[0]==4 and e[1]==0:
			contacts+=1
			check(e.size()>5 and e[5]==points[int(e[2])-1],"E carries original grave")
	check(contacts==4,"one landing per successful E target")
	check(success==4,"completion count exact")
	tick(h,28)
	check(h.campaign_raise(Vector2(961,600)),"outside grave available on later cast")
	tick(h,1)
	check(h.campaign_unit(3)[4]==20,"new cast can raise excluded grave")
	h.shutdown()
func fx_range() -> void:
	var fx:=ResurrectionFx.new()
	var p:=Vector2(111,222)
	check(fx.range_alpha(0)==0,"initial hidden")
	fx.cast_local(p,5.0)
	check(fx._from==p and fx._wave_reach==360 and fx._local_cast,"wave uses cast origin and gameplay radius")
	check(is_equal_approx(ResurrectionFx.LOCAL_WAVE_DURATION,42.0/60.0),"wave matches native arrival duration")
	check(fx.range_alpha(5.0)==0 and fx.range_alpha(5.48)==0,"successful cast has no fixed range outline")
	check(fx.notice_render_key(5.0).is_empty(),"no false zero-unit notice")
	fx.add_player_landing(p,p+Vector2(10,0),5.02)
	check(fx._raised_graves[0]==p and fx._raised[0]!=p,"grave stays at source when landing moves")
	check(ResurrectionFx.player_rise_opacity(0.2)==0 and ResurrectionFx.player_rise_opacity(0.55)==1,"body fades in after contact")
	check(ResurrectionFx.GRAVE_TRANSITION_DURATION<ResurrectionFx.PLAYER_RISE_DURATION,"grave fades before activation")
	check(not fx.notice_render_key(5.1).is_empty(),"success count remains")
	fx.cast_global(p,PackedVector2Array([p]),FIELD,7.0)
	check(not fx._local_cast and fx._raised_graves.size()==1 and not fx._raised_graves[0].is_finite(),"auto raise resets violet source")
	fx.show_range(Vector2(500,500),8.0,false)
	check(is_equal_approx(fx.range_alpha(8),.35) and fx._range_origin==Vector2(500,500),"no-target subtle indicator")
	check(fx.range_alpha(9.2)==0,"no-target range expires")
func legacy_grave_visibility() -> void:
	var battle := BattalionBattle.new()
	battle.clock=2.0
	var soldier := BattalionBattle.Soldier.new()
	soldier.team=0
	soldier.undead=true
	soldier.hp=0.0
	soldier.last_damage_at=0.0
	check(battle.has_grave(soldier) and battle.has_visible_grave(soldier),"unclaimed legacy grave is visible and eligible")
	soldier.resurrection_pending=true
	check(not battle.has_grave(soldier) and battle.has_visible_grave(soldier),"reserved legacy grave is visible but unavailable to priests")
	soldier.hp=1.0
	check(not battle.has_visible_grave(soldier),"success removes legacy grave")

func draw_packets() -> void:
	var fx := ResurrectionFx.new()
	var center := Vector2(280, 260)
	var layer := Node2D.new()
	root.add_child(layer)
	var times := [0.0, 0.06, 0.14, 0.24, 0.25, 0.31, 0.39, 0.49, 0.71, 1.15]
	var drawn := [0, 0]
	fx.cast_local(center, 0.0)
	for i in 25:
		var grave := center + Vector2.from_angle(TAU * i / 25.0) * (360.0 * 0.25 / 0.70)
		fx.add_player_landing(grave, grave + Vector2.RIGHT * 6.0, 0.25)
	layer.draw.connect(func():
		for time: float in times:
			fx.draw(layer, time)
			if time == 0.49:
				drawn[1] = fx._render_pool.landing_rings.mesh.visible_instance_count
		drawn[0] += 1)
	layer.queue_redraw()
	await process_frame
	await process_frame
	check(drawn[0] > 0, "headless canvas submitted transition commands")
	check(drawn[1] == 25, "all simultaneous contacts receive a violet ring beyond the particle budget")
	layer.free()

func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	native_range()
	fx_range()
	legacy_grave_visibility()
	await draw_packets()
	print("LOCAL_RAISE_TEST checks=",checks," failures=",failures)
	quit(int(failures>0))
