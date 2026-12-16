extends "res://tests/engine7_info_resident_gpu_probe.gd"
const PROJECTILE_FIELD=Rect2(0,0,2600,1600)
func projectile_only()->void:
	var groups:=h.diagnostic_visible_canvas_items()
	for key in groups:
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,key=="projectiles")
func sample_projectile(label:String,f:float,view:Rect2=FIELD)->void:
	var checksum:String=h.statistics().checksum
	canvas.show();candidate.hide()
	h.present(f,true,view)
	projectile_only()
	var a:=await pixels()
	var aa:=await pixels()
	var ref_draws:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	canvas.hide();candidate.show()
	var size:=BulletField.projectile_atlas().get_size()
	var ok:bool=h.call("engine7_present_projectiles",candidate.get_canvas_item(),size,f,view)
	var st:Dictionary=h.call("engine7_projectile_statistics")
	check(ok,"projectile resident "+label+" "+str(st.error))
	var b:=await pixels()
	check(h.call("engine7_present_projectiles",candidate.get_canvas_item(),size,f,view),"resident repeat")
	var bb:=await pixels()
	var gpu_draws:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var after:Dictionary=h.call("engine7_projectile_statistics")
	check(st.builds==after.builds and st.uploads==after.uploads,"no frame projectile upload")
	canvas.show();candidate.hide()
	var aaa:=await pixels()
	var changed:=0
	var max_delta:=0
	var examples:Array=[]
	for i in range(0,a.size(),4):
		if a.slice(i,i+4)!=b.slice(i,i+4):
			if examples.size()<4:examples.append([int(i/4)%viewport.size.x,int(i/4/viewport.size.x),Array(a.slice(i,i+4)),Array(b.slice(i,i+4))])
			for k in 4:
				var d:=absi(int(a[i+k])-int(b[i+k]))
				if d>0:changed+=1;max_delta=maxi(max_delta,d)
	check(a==aa and a==aaa,"reference repeat")
	check(b==bb,"candidate repeat")
	check(a==b,"exact projectile raster "+label)
	check(h.statistics().checksum==checksum,"same gameplay")
	if label!="culled":check(ref_draws>0 and gpu_draws>0 and st.rows>0,"draw coverage")
	print("PROJECTILE_RESIDENT ",label," ",f," delta=",changed," max=",max_delta," draws=",ref_draws,"/",gpu_draws," runs=",st.runs," examples=",examples)
	samples.append({"case":label,"fraction":f,"exact":a==b,"reference_repeat":a==aa and a==aaa,"candidate_repeat":b==bb,"reference_sha256":sha(a),"candidate_sha256":sha(b),"changed_channels":changed,"max_delta":max_delta,"draws_reference":ref_draws,"draws_gpu":gpu_draws,"rows":st.rows,"runs":st.runs,"uploads":st.uploads})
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
	# Actual shell ranks, overlap and offscreen culling.
	if setup(PackedVector2Array([Vector2(100,650)]),PackedFloat64Array([0,ROLE.WARRIOR,0,0,1,10000,14,10000,1,1])):
		h.campaign_player_init(Vector2(100,620),10000,14)
		for i in 24:
			var pos:=Vector2(180+i*19,250+(i%3)*7)
			check(h.campaign_arcane_projectile(1+i%4,pos,pos+Vector2(300,30),1,400,2,false,FIELD,false,0.0,-1),"actual shell")
		check(h.campaign_arcane_projectile(4,Vector2(870,380),Vector2(1200,380),1,400,2,false,FIELD,false,0.0,-1),"edge shell")
		tick(1)
		for f in [0.0,.37,.83,1.0]:await sample_projectile("shells",f)
		var instance_before:Dictionary=h.call("engine7_projectile_statistics")
		tick(5)
		await sample_projectile("advanced",.37)
		var instance_after:Dictionary=h.call("engine7_projectile_statistics")
		check(instance_after.instance_uploads==instance_before.instance_uploads and instance_after.instance_reuses>instance_before.instance_reuses and instance_after.uploads>instance_before.uploads,"stable run reuses identity/index buffer across ticks")
		await sample_projectile("culled",.83,Rect2(0,0,1,1))
		await sample_projectile("restored",.83)
		canvas.scale=Vector2.ONE*.75;candidate.scale=canvas.scale
		canvas.position=Vector2(.37,.83);candidate.position=canvas.position
		await sample_projectile("zoom",.37)
		canvas.scale=Vector2.ONE;candidate.scale=canvas.scale;canvas.position=Vector2.ZERO;candidate.position=Vector2.ZERO
		check(h.campaign_player_weapon(0,Vector2(100,500),Vector2.RIGHT,1,200,1,2),"actual trace")
		tick(1)
		check(h.campaign_player_weapon(2,Vector2(530,480),Vector2.LEFT,1,200,1,PI/4),"actual flame trace")
		check(h.campaign_player_weapon(1,Vector2(100,500),Vector2.RIGHT,1,200,1,2),"actual line shot")
		check(h.campaign_player_weapon(3,Vector2(400,480),Vector2(.9,.1),1,200,1,2),"actual wide line shot")
		tick(1)
		check(h.engine7_state_packet().traces.size()>=16,"laser and flame actual traces")
		for f in [0.0,.37,.83,1.0]:await sample_projectile("trace_line",f)
		await sample_projectile("trace_cull",.37,Rect2(400,400,200,150))
		canvas.scale=Vector2.ONE*.75;candidate.scale=canvas.scale
		canvas.position=Vector2(.37,.83);candidate.position=canvas.position
		await sample_projectile("trace_zoom",.37)
		canvas.scale=Vector2.ONE;candidate.scale=canvas.scale;canvas.position=Vector2.ZERO;candidate.position=Vector2.ZERO
		for i in 30:
			if h.engine7_state_packet().traces.is_empty():break
			tick(1)
		check(h.engine7_state_packet().traces.is_empty(),"actual trace expired")
		await sample_projectile("after_trace",.37)
		h.shutdown()
		check(h.call("engine7_projectile_statistics").tick==-1,"stage releases projectile resources")
	# Live troop arrow + actual shell, retain source ordering.
	if setup(PackedVector2Array([Vector2(400,400),Vector2(700,400)]),PackedFloat64Array([0,ROLE.RANGED,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])):
		h.campaign_player_init(Vector2(100,650),10000,14)
		h.configure_terrain(PackedVector2Array(),true,true,true)
		for i in 60:
			tick(1)
			if h.frame_info().bullets>0:break
		check(h.frame_info().bullets>0,"actual troop arrows")
		check(h.campaign_arcane_projectile(2,Vector2(230,180),Vector2(700,180),1,400,2,false,FIELD,false,0.0,-1),"mixed shell")
		tick(1)
		for f in [.37,.83]:await sample_projectile("arrow_shell",f)
		h.shutdown()
	# Current mage projectile path, actual ordinary/barrage casts.
	if setup(PackedVector2Array([Vector2(200,300)]),PackedFloat64Array([1,ROLE.MAGE,0,0,0,100,14,100,1,1])):
		h.campaign_player_init(Vector2(500,300),10000,14)
		h.configure_terrain(PackedVector2Array(),true,true,true)
		check(h.campaign_set_mage_projectiles(true),"mage projectiles enabled")
		for i in 900:
			tick(1)
			if h.frame_info().bullets>0:break
		check(h.frame_info().bullets>0,"actual mage bullets")
		check(h.campaign_arcane_projectile(3,Vector2(150,200),Vector2(700,200),1,400,2,false,FIELD,false,0.0,-1),"mage and shell")
		tick(1)
		for f in [.37,.83]:await sample_projectile("mage_shell",f)
		h.shutdown()
	# Actual row >2048: GL instance custom data stores binary16, so a
	# single float row index would silently alias the odd high row.
	# Only the final shot is inside the camera; not a scale/FPS benchmark.
	if setup(PackedVector2Array([Vector2(100,650)]),PackedFloat64Array([0,ROLE.WARRIOR,0,0,1,10000,14,10000,1,1])):
		h.campaign_player_init(Vector2(100,620),10000,14)
		var accepted:=true
		for i in 2049:
			accepted=accepted and h.campaign_arcane_projectile(1,Vector2(750,600),Vector2(850,600),1,100,2,false,FIELD,false,0.0,-1)
		check(accepted,"actual high-index shell inputs")
		check(h.campaign_arcane_projectile(4,Vector2(230,180),Vector2(700,180),1,400,2,false,FIELD,false,0.0,-1),"distinct visible row 2049")
		tick(1)
		check(h.frame_info().bullets==2050,"high-index actual native count")
		await sample_projectile("high_row",.37,Rect2(100,100,300,250))
		h.shutdown()
	check(samples.size()==20,"complete projectile samples")
	viewport.free()
	var evidence:=JSON.stringify({"complete":failures==0 and samples.size()==20,"checks":checks,"failures":failures,"samples":samples,"images_saved":0,"fps_certified":false})
	if evidence.to_utf8_buffer().size()>32768:quit(1);return
	var file:=FileAccess.open("user://engine7_projectile_gpu_probe.json",FileAccess.WRITE)
	if file==null:quit(1);return
	file.store_string(evidence);file.close()
	print("ENGINE7_PROJECTILE_GPU checks=",checks," failures=",failures)
	quit(int(failures>0))
