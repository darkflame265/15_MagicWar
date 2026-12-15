extends "res://tests/engine7_info_resident_gpu_probe.gd"
var rings=preload("res://ui/combat/troop_ring_batch.gd").new()
var ring_assets:Array[RID]=[]
var ring_samples:Array=[]
func ring_only()->void:
	var groups:=h.diagnostic_visible_canvas_items()
	for key in groups:
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,key=="rings")
func sample_ring(label:String,f:float,view:Rect2=FIELD,expected_rows:=-1,visible:=-1)->void:
	var checksum:String=h.statistics().checksum
	canvas.show();candidate.hide()
	h.present(f,true,view)
	ring_only()
	if visible>=0:check(h.statistics().ring_instances==visible,"reference actual visible ring count")
	var a:=await pixels()
	var aa:=await pixels()
	var rd:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	canvas.hide();candidate.show()
	check(h.call("engine7_present_rings",candidate.get_canvas_item(),ring_assets,FIELD,f,view),"ring publication "+label)
	var st:Dictionary=h.call("engine7_ring_statistics")
	if expected_rows>=0:check(st.rows==expected_rows,"resident actual ring count "+label)
	var b:=await pixels()
	check(h.call("engine7_present_rings",candidate.get_canvas_item(),ring_assets,FIELD,f,view),"same frame")
	var bb:=await pixels()
	var gd:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var after:Dictionary=h.call("engine7_ring_statistics")
	check(st.builds==after.builds and st.uploads==after.uploads,"same tick no roster or upload")
	canvas.show();candidate.hide()
	var aaa:=await pixels()
	var changed:=0
	var maximum:=0
	for i in a.size():
		var d:=absi(int(a[i])-int(b[i]))
		if d>0:changed+=1;maximum=maxi(maximum,d)
	check(a==aa and a==aaa,"reference stable")
	check(b==bb,"candidate stable")
	check(a==b,"exact ring pixels "+label)
	check(h.statistics().checksum==checksum,"immutable combat")
	if visible>0:check(rd>0 and gd>0,"visible raster coverage")
	print("RING_RESIDENT ",label," ",f," delta=",changed," max=",maximum," rows=",st.rows," draws=",rd,"/",gd)
	ring_samples.append({"case":label,"fraction":f,"exact":a==b,"reference_repeat":a==aa and a==aaa,"candidate_repeat":b==bb,"reference_sha256":sha(a),"candidate_sha256":sha(b),"changed_channels":changed,"max_delta":maximum,"rows":st.rows,"draws_reference":rd,"draws_gpu":gd,"builds":st.builds,"uploads":st.uploads})
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	set_physics_interpolation_enabled(false)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	Engine.max_fps=60
	viewport=SubViewport.new();viewport.world_2d=World2D.new();viewport.size=Vector2i(900,700);viewport.transparent_bg=true;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas=Node2D.new();viewport.add_child(canvas)
	candidate=Node2D.new();viewport.add_child(candidate)
	for atlas:Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	ring_assets=rings.native_assets()
	var pts:=PackedVector2Array([Vector2(180,300),Vector2(210,305),Vector2(350,300),Vector2(600,300),Vector2(620,315)])
	var meta:=PackedFloat64Array([0,ROLE.SKELETON,0,0,1,20,14,20,1,1,0,ROLE.GIANT_SKELETON,1,0,1,80,26,80,1,1,0,ROLE.MAGE,2,0,1,100,14,100,1,1,1,ROLE.SHIELD,3,0,0,100,14,100,1,1,1,ROLE.RANGED,4,0,0,100,14,100,1,1])
	if setup(pts,meta):
		check(h.configure_team_rings(ring_assets,3,2,FIELD),"reference ring assets")
		h.campaign_player_init(Vector2(100,600),10000,14)
		h.configure_terrain(PackedVector2Array(),true,true,true)
		h.campaign_sync()
		await sample_ring("idle",0.0,FIELD,5,5)
		tick(5)
		for f in [0.0,.37,.83,1.0]:await sample_ring("moving",f,FIELD,5,5)
		await sample_ring("culled",.37,Rect2(0,0,40,40),5,0)
		await sample_ring("restored",.83,FIELD,5,5)
		canvas.scale=Vector2.ONE*.75;candidate.scale=canvas.scale
		canvas.position=Vector2(.37,.83);candidate.position=canvas.position
		await sample_ring("zoom",.37,FIELD,5,5)
		canvas.scale=Vector2.ONE;candidate.scale=canvas.scale;canvas.position=Vector2.ZERO;candidate.position=Vector2.ZERO
		h.queue_command(1,1,1000,Vector2.RIGHT);tick(1)
		check(h.campaign_visual_state(1)==2,"actual death")
		await sample_ring("fall",.37,FIELD,4,4)
		tick(29)
		check(h.campaign_visual_state(1)==3,"actual grave")
		await sample_ring("grave",.37,FIELD,4,4)
		h.queue_command(3,1,100,Vector2.RIGHT);tick(1)
		await sample_ring("rise",.37,FIELD,4,4)
		for i in 45:
			tick(1)
			if h.campaign_visual_state(1)==1:break
		check(h.campaign_visual_state(1)==1,"actual revived")
		await sample_ring("revived",.83,FIELD,5,5)
		h.shutdown()
		check(h.call("engine7_ring_statistics").tick==-1,"ring lifecycle release")
	check(ring_samples.size()==12,"complete ring samples")
	viewport.free()
	var evidence:=JSON.stringify({"complete":failures==0 and ring_samples.size()==12,"checks":checks,"failures":failures,"samples":ring_samples,"images_saved":0,"fps_certified":false})
	var file:=FileAccess.open("user://engine7_ring_gpu_probe.json",FileAccess.WRITE)
	if file==null or evidence.to_utf8_buffer().size()>32768:quit(1);return
	file.store_string(evidence);file.close()
	print("ENGINE7_RING_GPU checks=",checks," failures=",failures)
	quit(int(failures>0))
