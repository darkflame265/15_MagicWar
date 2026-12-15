extends SceneTree
# Real rendered fixture: native state is identical across culling modes.
const ROLE=BattalionBattle.Role
const FIELD=Rect2(0,0,2600,1600)
var checks:=0
var failures:=0
var viewport:SubViewport
var canvas:Node2D
var host:IndependentBattleHost
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func run()->void:
	var rendered:=DisplayServer.get_name()!="headless"
	if rendered:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
		Engine.max_fps=120
	viewport=SubViewport.new()
	viewport.size=Vector2i(900,700)
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas=Node2D.new()
	viewport.add_child(canvas)
	var atlases:Array[RID]=[]
	for atlas:Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	host=IndependentBattleHost.new()
	var meta:=PackedFloat64Array([0,ROLE.WARRIOR,0,0,1,10000,14,10000,1,1,1,ROLE.RANGED,0,0,0,10000,14,10000,1,1,1,ROLE.MAGE,1,0,0,10000,14,10000,1,1])
	check(host.setup(PackedInt64Array([1,2,3]),PackedVector2Array([Vector2(220,620),Vector2(2280,1300),Vector2(2400,1300)]),PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT]),meta,FIELD,false,false,true,true),"native setup")
	check(host.configure_render(canvas.get_canvas_item(),atlases),"render setup")
	check(host.campaign_player_init(Vector2(130,110),10000,14),"player setup")
	check(host.configure_terrain(PackedVector2Array(),true,true,true),"terrain setup")
	for i in 24:
		for origin in [Vector2(190+i*15,240),Vector2(1450+i*15,240),Vector2(190+i*15,1060)]:
			check(host.campaign_arcane_projectile(i%5,origin,origin+Vector2(300,0),1,400,2,false,FIELD),"native shell/bolt")
	check(host.campaign_arcane_projectile(4,Vector2(908,380),Vector2(1200,380),1,400,2,false,FIELD),"edge shell")
	check(host.campaign_player_weapon(0,Vector2(1300,440),Vector2.LEFT,1,1250,1,6),"crossing laser")
	check(host.campaign_player_weapon(0,Vector2(1600,540),Vector2.RIGHT,1,600,1,6),"offscreen laser")
	check(host.campaign_player_weapon(2,Vector2(1400,480),Vector2.RIGHT,1,300,1,PI/4),"offscreen flame")
	check(host.campaign_player_weapon(2,Vector2(940,450),Vector2.LEFT,1,300,1,PI/4),"crossing flame")
	check(host.request_tick(),"native attack tick")
	host.campaign_sync()
	host.set_work_profiling(true)
	var checksum:String=host.statistics().checksum
	var bullet_count:int=host.frame_info().bullets
	check(bullet_count>=72,"real projectile coverage")
	var rows:Array=[]
	for rect in [Rect2(0,0,900,700),Rect2(900,0,900,700),Rect2(0,700,900,700),Rect2(0,0,900,700),Rect2(0,0,900,700)]:
		canvas.position=-rect.position
		canvas.scale=Vector2.ONE*(.83 if rows.size()>=8 else 1.0)
		for fraction in [.17,.83]:
			host.set_attack_visual_culling(true)
			host.set_attack_runs(false)
			var before:Dictionary=host.work_statistics()
			host.present(fraction,true,rect)
			var ref:Dictionary=host.work_statistics()
			var image:PackedByteArray
			var ref_calls:=0
			if rendered:
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				image=viewport.get_texture().get_image().get_data()
				ref_calls=viewport.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			host.set_attack_runs(true)
			host.present(fraction,true,rect)
			var candidate:Dictionary=host.work_statistics()
			var st:Dictionary=host.statistics()
			check(st.checksum==checksum and host.frame_info().bullets==bullet_count,"presentation preserves gameplay")
			check(st.culled_projectile_visuals>0,"offscreen projectiles actually excluded")
			var old_draws:int=ref.render_draw_commands-before.render_draw_commands
			var new_draws:int=candidate.render_draw_commands-ref.render_draw_commands
			check(new_draws<=old_draws,"no extra draw commands")
			var calls:=0
			if rendered:
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				check(image==viewport.get_texture().get_image().get_data(),"exact viewport pixels including crossing attacks")
				calls=viewport.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			rows.append({"view":str(rect),"fraction":fraction,"projectiles":bullet_count,"culled":st.culled_projectile_visuals,"traces_culled":st.culled_trace_visuals,"commands_before":old_draws,"commands_after":new_draws,"calls_before":ref_calls,"calls_after":calls})
	var costs:Array=[{},{}]
	canvas.scale=Vector2.ONE
	canvas.position=Vector2.ZERO
	for enabled in [false,true,true,false]:
		host.set_attack_runs(enabled)
		host.present(.5,true,FIELD)
		var before:Dictionary=host.work_statistics()
		for i in 240:host.present(float(i%4)*.25,true,FIELD)
		var after:Dictionary=host.work_statistics()
		var idx:=int(enabled)
		for key in ["present_cycles","render_draw_commands","render_transforms","render_clears","attack_texture_visits","attack_resets_saved","attack_line_batches"]:
			costs[idx][key]=int(costs[idx].get(key,0))+int(after[key])-int(before[key])
		check(host.statistics().checksum==checksum,"matched snapshot work")
	print("ATTACK_RUN_COST ",JSON.stringify(costs))
	check(costs[1].attack_resets_saved>0,"consecutive texture transforms exercised")
	check(costs[1].render_transforms<costs[0].render_transforms,"fewer redundant transform submissions")
	host.present(1.0,true,Rect2())
	check(host.statistics().culled_projectile_visuals==0 and host.statistics().culled_trace_visuals==0,"full-field diagnostic still draws all")
	host.shutdown()
	viewport.free()
	print("ATTACK_RUN_PACKET checks=",checks," failures=",failures," rows=",JSON.stringify(rows))
	quit(int(failures>0))
