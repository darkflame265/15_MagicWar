extends "res://tests/engine7_info_resident_gpu_probe.gd"
var underlay_samples:Array=[]
func underlay_only()->void:
	var groups:=h.diagnostic_visible_canvas_items()
	for key in groups:
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,key=="underlay")
func sample_underlay(label:String,f:float,view:Rect2=FIELD,gpu:bool=false,visible:bool=true)->void:
	var checksum:String=h.statistics().checksum
	canvas.show();candidate.hide()
	h.present(f,true,view)
	underlay_only()
	var ref_stats:=h.statistics()
	var a:=await pixels()
	var aa:=await pixels()
	var rd:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	canvas.hide();candidate.show()
	var size:=BulletField.projectile_atlas().get_size()
	var pre:Dictionary=h.call("engine7_underlay_statistics")
	check(h.call("engine7_present_underlay",candidate.get_canvas_item(),size,f,view),"underlay publication "+label)
	var st:Dictionary=h.call("engine7_underlay_statistics")
	check(st.gpu_mode==gpu,"expected backend "+label)
	var b:=await pixels()
	check(h.call("engine7_present_underlay",candidate.get_canvas_item(),size,f,view),"same frame")
	var bb:=await pixels()
	var gd:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var after:Dictionary=h.call("engine7_underlay_statistics")
	check(st.scans==after.scans and st.selections==after.selections and st.cpu_visits==after.cpu_visits and st.cpu_builds==after.cpu_builds and st.gpu_uploads==after.gpu_uploads,"same frame no scan geometry or upload")
	canvas.show();candidate.hide()
	var aaa:=await pixels()
	var changed:=0
	var maximum:=0
	var examples:Array=[]
	for i in range(0,a.size(),4):
		if a.slice(i,i+4)!=b.slice(i,i+4):
			if examples.size()<4:examples.append([int(i/4)%viewport.size.x,int(i/4/viewport.size.x),Array(a.slice(i,i+4)),Array(b.slice(i,i+4))])
			for k in 4:
				var d:=absi(int(a[i+k])-int(b[i+k]))
				if d>0:changed+=1;maximum=maxi(maximum,d)
	check(a==aa and a==aaa,"reference stable")
	check(b==bb,"candidate stable")
	check(a==b,"exact underlay pixels "+label)
	check(h.statistics().checksum==checksum,"immutable combat")
	check((a.count(0)!=a.size())==visible,"reference actual raster coverage "+label)
	if visible:check(rd>0 and gd>0,"visible draw coverage")
	if gpu and visible:check(st.gpu_rows>0 and st.cpu_visits==pre.cpu_visits and st.cpu_runs==0,"actual GPU only, no new CPU visits")
	if not gpu:
		check(st.protected==ref_stats.fx_protected_marks and st.ghost==ref_stats.fx_dash_ghosts and st.rise==ref_stats.fx_rise and st.threats+st.gpu_mage_rows+st.gpu_protected_rows+st.gpu_ghost_rows+st.gpu_rise_rows==st.gpu_rows,"actual ordered effect counts")
	print("UNDERLAY_RESIDENT ",label," ",f," gpu=",st.gpu_mode," delta=",changed," max=",maximum," rows=",st.gpu_rows," kinds=",[st.mage,st.rise,st.ghost,st.protected,st.threat_rows]," examples=",examples)
	underlay_samples.append({"case":label,"fraction":f,"gpu_mode":st.gpu_mode,"exact":a==b,"reference_repeat":a==aa and a==aaa,"candidate_repeat":b==bb,"reference_sha256":sha(a),"candidate_sha256":sha(b),"changed_channels":changed,"max_delta":maximum,"rows":st.gpu_rows,"ghost_preparations":st.ghost_preparations,"gpu_ghost_rows":st.gpu_ghost_rows,"gpu_rise_rows":st.gpu_rise_rows,"gpu_mage_rows":st.gpu_mage_rows,"gpu_protected_rows":st.gpu_protected_rows,"gpu_runs":st.gpu_runs,"cpu_runs":st.cpu_runs,"cpu_candidates":st.cpu_candidates,"draws_reference":rd,"draws_gpu":gd,"scans":st.scans,"cpu_visits":st.cpu_visits,"cpu_builds":st.cpu_builds,"gpu_uploads":st.gpu_uploads})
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
	if setup(PackedVector2Array([Vector2(300,300),Vector2(320,310),Vector2(350,340)]),PackedFloat64Array([1,ROLE.SHIELD,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1])):
		h.campaign_player_init(Vector2(500,300),10000,14)
		h.configure_terrain(PackedVector2Array(),true,true,true)
		check(h.campaign_set_dynamic_pursuit(true),"dynamic pursuit")
		tick(1)
		check(present().target_ring_count>0,"actual threat acquisition")
		for f in [0.0,.37,.83,1.0]:await sample_underlay("threat",f,FIELD,true)
		var before:Dictionary=h.call("engine7_underlay_statistics")
		await sample_underlay("threat_cull",.37,Rect2(0,0,1,1),true,false)
		check(h.call("engine7_underlay_statistics").gpu_uploads==before.gpu_uploads,"camera no new threat upload")
		canvas.scale=Vector2.ONE*.75;candidate.scale=canvas.scale
		canvas.position=Vector2(.37,.83);candidate.position=canvas.position
		await sample_underlay("threat_zoom",.37,FIELD,true)
		canvas.scale=Vector2.ONE;candidate.scale=canvas.scale;canvas.position=Vector2.ZERO;candidate.position=Vector2.ZERO
		h.set_target_ring_level(1)
		await sample_underlay("threat_low",.37,FIELD,true)
		h.set_target_ring_level(3)
		await sample_underlay("threat_high",.83,FIELD,true)
		h.set_target_ring_level(0)
		await sample_underlay("threat_off",.37,FIELD,true,false)
		h.set_target_ring_level(2)
		await sample_underlay("threat_reacquire",.83,FIELD,true)
		tick(12)
		await sample_underlay("threat_pulse",.37,FIELD,true)
		h.shutdown()
		check(h.call("engine7_underlay_statistics").tick==-1,"stage release")
	if setup(PackedVector2Array([Vector2(350,300),Vector2(180,300),Vector2(210,305),Vector2(370,305)]),PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,0,ROLE.SHIELD,1,0,1,100,14,100,1,1,0,ROLE.MAGE,2,0,0,100,14,100,1,1,1,ROLE.RANGED,3,0,0,100,14,100,1,1])):
		h.campaign_player_init(Vector2(500,300),10000,14)
		h.campaign_set_dynamic_pursuit(true)
		tick(1)
		h.set_campaign_shield_visual(Vector2(190,300),96.0)
		check(present().fx_protected_marks>=1,"actual shield protection")
		for f in [.37,.83]:await sample_underlay("mixed",f,FIELD,true)
		var mixed:Dictionary=h.call("engine7_underlay_statistics")
		check(mixed.source_runs>=3 and mixed.gpu_mage_rows==1 and mixed.gpu_protected_rows>=1 and mixed.cpu_runs==0,"interleaved all GPU threat/protected/mage order")
		check(mixed.exact_protected_rows>0 and mixed.protected_cache_rows>0,"exact protected arc parity cache exercised")
		var shield_before:Dictionary=h.call("engine7_underlay_statistics")
		h.set_campaign_shield_visual(Vector2(216,300),96.0)
		await sample_underlay("shield_envelope_move",.37,FIELD,true)
		check(h.call("engine7_underlay_statistics").gpu_uploads==shield_before.gpu_uploads and h.call("engine7_underlay_statistics").selections==shield_before.selections,"shield motion within envelope retains GPU rows")
		h.set_campaign_shield_visual(Vector2(260,300),96.0)
		await sample_underlay("shield_envelope_cross",.83,FIELD,true)
		check(h.call("engine7_underlay_statistics").selections==shield_before.selections+1,"shield crossing rebuilds selection once")
		h.set_campaign_shield_visual(Vector2.ZERO,0.0)
		await sample_underlay("shield_off",.37,FIELD,true)
		await sample_underlay("mixed_cull",.37,Rect2(0,0,1,1),true,false)
		tick(8)
		h.set_campaign_shield_visual(Vector2(190,300),96.0)
		for f in [0.0,.37,.83,1.0]:await sample_underlay("arc_move",f,FIELD,true)
		canvas.scale=Vector2.ONE*.75;candidate.scale=canvas.scale
		canvas.position=Vector2(.37,.83);candidate.position=canvas.position
		await sample_underlay("arc_zoom",.37,FIELD,true)
		canvas.scale=Vector2.ONE;candidate.scale=canvas.scale;canvas.position=Vector2.ZERO;candidate.position=Vector2.ZERO
		h.set_underlay_arc_batch(false)
		await sample_underlay("unbatched",.83,FIELD,false)
		h.set_underlay_arc_batch(true)
		await sample_underlay("batched_restore",.83,FIELD,true)
		h.shutdown()
	if setup(PackedVector2Array([Vector2(120,300)]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1])):
		h.campaign_player_init(Vector2(170,300),1000,14)
		tick(61)
		var pos:Vector2=h.campaign_unit(1)[1]
		h.campaign_player_body(pos+Vector2(125,0),14,false)
		for i in 30:
			tick(1)
			if h.campaign_special_visual(1)[0]==5:break
		check(present().fx_dash_ghosts>0,"actual dash ghost")
		for f in [0.0,.37,.83,1.0]:await sample_underlay("ghost",f,FIELD,true)
		check(h.call("engine7_underlay_statistics").ghost_preparations==1 and h.call("engine7_underlay_statistics").gpu_ghost_rows==3,"actual GPU ghost, one tick-only style preparation")
		canvas.scale=Vector2.ONE*.75;candidate.scale=canvas.scale
		canvas.position=Vector2(.37,.83);candidate.position=canvas.position
		await sample_underlay("ghost_zoom",.37,FIELD,true)
		check(h.call("engine7_underlay_statistics").ghost_preparations==1,"zoom retains prepared ghost style")
		canvas.scale=Vector2.ONE;candidate.scale=canvas.scale;canvas.position=Vector2.ZERO;candidate.position=Vector2.ZERO
		h.shutdown()
	if setup(PackedVector2Array([Vector2(200,300),Vector2(300,300),Vector2(260,360),Vector2(200,420)]),PackedFloat64Array([0,ROLE.CLERIC,0,0,1,100,14,100,1,1,0,ROLE.SKELETON,1,0,1,10,14,10,1,1,0,ROLE.SHIELD,2,0,0,10,14,10,1,1,0,ROLE.SKELETON,3,0,1,10,14,0,0,1])):
		h.campaign_player_init(Vector2(300,300),30,14)
		h.queue_command(1,2,100,Vector2.RIGHT);h.queue_command(1,3,100,Vector2.RIGHT)
		tick(45)
		for i in 25:
			if h.campaign_unit(2)[4]>0:break
			tick(1)
		check(present().fx_rise>0,"actual priest rise")
		for f in [0.0,.37,.83,1.0]:await sample_underlay("rise",f,FIELD,true)
		check(h.call("engine7_underlay_statistics").gpu_rise_rows>=11,"actual GPU rise primitives")
		canvas.scale=Vector2.ONE*.75;candidate.scale=canvas.scale
		canvas.position=Vector2(.37,.83);candidate.position=canvas.position
		await sample_underlay("rise_zoom",.37,FIELD,true)
		canvas.scale=Vector2.ONE;candidate.scale=canvas.scale;canvas.position=Vector2.ZERO;candidate.position=Vector2.ZERO
		tick(5)
		await sample_underlay("rise_progress",.83,FIELD,true)
		h.shutdown()
	check(underlay_samples.size()==35,"complete underlay samples")
	viewport.free()
	var evidence:=JSON.stringify({"complete":failures==0 and underlay_samples.size()==35,"checks":checks,"failures":failures,"samples":underlay_samples,"images_saved":0,"fps_certified":false})
	var file:=FileAccess.open("user://engine7_underlay_gpu_probe.json",FileAccess.WRITE)
	if file==null or evidence.to_utf8_buffer().size()>32768:quit(1);return
	file.store_string(evidence);file.close()
	print("ENGINE7_UNDERLAY_GPU checks=",checks," failures=",failures)
	quit(int(failures>0))
