extends "res://tests/engine7_info_resident_gpu_probe.gd"
var warning_samples:Array=[]
func warning_only()->void:
	var groups:=h.diagnostic_visible_canvas_items()
	for key in groups:
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,key=="warnings")
func sample_warning(label:String,f:float,view:Rect2,limit:int,expect_visible:bool)->void:
	var checksum:String=h.statistics().checksum
	canvas.show();candidate.hide()
	h.set_ranged_warning_limit(limit)
	h.present(f,true,view)
	warning_only()
	var a:=await pixels()
	var aa:=await pixels()
	var ref_draws:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	canvas.hide();candidate.show()
	var size:=BulletField.projectile_atlas().get_size()
	check(h.call("engine7_present_warnings",candidate.get_canvas_item(),size,f,view),"warning publication "+label)
	var st:Dictionary=h.call("engine7_warning_statistics")
	check(st.cast_gpu_resident and st.cast_visits==0,"GPU cast path, no CPU cast traversal")
	var b:=await pixels()
	check(h.call("engine7_present_warnings",candidate.get_canvas_item(),size,f,view),"warning repeat")
	var bb:=await pixels()
	var gpu_draws:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var after:Dictionary=h.call("engine7_warning_statistics")
	check(st.scans==after.scans and st.uploads==after.uploads and st.selections==after.selections and st.cast_builds==after.cast_builds and st.cast_visits==after.cast_visits and st.cast_uploads==after.cast_uploads and after.selection_hits==st.selection_hits+1,"unchanged frame no roster or geometry")
	canvas.show();candidate.hide()
	var aaa:=await pixels()
	check(a==aa and a==aaa,"reference stable")
	check(b==bb,"candidate stable")
	check(a==b,"exact warning pixels "+label)
	check(h.statistics().checksum==checksum,"same simulation")
	check((st.rows>0 or st.casts>0)==expect_visible and (ref_draws>0)==expect_visible and (gpu_draws>0)==expect_visible,"actual warning coverage")
	var delta:=0
	var max_delta:=0
	var examples:Array=[]
	for i in range(0,a.size(),4):
		var different:=false
		for k in 4:
			var d:=absi(int(a[i+k])-int(b[i+k]))
			if d>0:delta+=1;different=true;max_delta=maxi(max_delta,d)
		if different and examples.size()<6:examples.append([int(i/4)%viewport.size.x,int(i/4/viewport.size.x),Array(a.slice(i,i+4)),Array(b.slice(i,i+4))])
	if delta>0:print("WARNING_DELTA max=",max_delta," examples=",examples)
	print("WARNING_RESIDENT ",label," rows=",st.rows," selected=",st.selected," locked=",st.locked," delta=",delta)
	warning_samples.append({"case":label,"exact":a==b,"reference_repeat":a==aa and a==aaa,"candidate_repeat":b==bb,"reference_sha256":sha(a),"candidate_sha256":sha(b),"changed_channels":delta,"selected":st.selected,"locked":st.locked,"rows":st.rows,"casts":st.casts,"cast_gpu_rows":st.cast_gpu_rows,"cast_uploads":st.cast_uploads,"cast_builds":st.cast_builds,"scans":st.scans,"uploads":st.uploads,"draws_reference":ref_draws,"draws_gpu":gpu_draws})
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
	var points:=PackedVector2Array([Vector2(200,300),Vector2(200,350),Vector2(200,250),Vector2(250,300)])
	var meta:=PackedFloat64Array()
	for i in points.size():meta.append_array(PackedFloat64Array([1,ROLE.MAGE,i,0,0,100,14,100,1,1]))
	if setup(points,meta):
		h.campaign_player_init(Vector2(500,300),10000,14)
		h.configure_terrain(PackedVector2Array(),true,true,true)
		check(h.campaign_set_mage_projectiles(true),"real mage attack")
		var found:=false
		for i in 900:
			tick(1)
			h.present(.5,true,FIELD)
			if h.statistics().fx_warning_packet_vertices>0:
				found=true;break
		if check(found,"real warning"):
			await sample_warning("initial",.37,FIELD,4,true)
			await sample_warning("fraction",.83,FIELD,4,true)
			var before:Dictionary=h.call("engine7_warning_statistics")
			await sample_warning("same_selection",.37,FIELD.grow(1),4,true)
			var after:Dictionary=h.call("engine7_warning_statistics")
			check(before.scans==after.scans and before.uploads==after.uploads and after.selected_reuses>before.selected_reuses,"camera same selection retains rows")
			await sample_warning("limit_one",.37,FIELD,1,true)
			await sample_warning("limit_zero",.83,FIELD,0,false)
			await sample_warning("outside",.37,Rect2(0,0,40,40),4,false)
			await sample_warning("restored",.83,FIELD,4,true)
			canvas.scale=Vector2.ONE*.75;candidate.scale=canvas.scale
			canvas.position=Vector2(.37,.83);candidate.position=canvas.position
			await sample_warning("zoom",.37,FIELD,4,true)
			canvas.scale=Vector2.ONE;candidate.scale=canvas.scale;canvas.position=Vector2.ZERO;candidate.position=Vector2.ZERO
			var locked:=false
			for i in 900:
				tick(1)
				if h.call("engine7_present_warnings",candidate.get_canvas_item(),BulletField.projectile_atlas().get_size(),.37,FIELD) and h.call("engine7_warning_statistics").locked>0:
					locked=true;break
			if check(locked,"actual locked warning"):
				await sample_warning("locked",.37,FIELD,4,true)
				var locked_before:Dictionary=h.call("engine7_warning_statistics")
				await sample_warning("locked_fraction",.83,FIELD,4,true)
				check(h.call("engine7_warning_statistics").cast_uploads==locked_before.cast_uploads,"locked fraction retains GPU data")
				canvas.scale=Vector2.ONE*.75;candidate.scale=canvas.scale
				canvas.position=Vector2(.37,.83);candidate.position=canvas.position
				await sample_warning("locked_zoom",.37,FIELD,4,true)
				canvas.scale=Vector2.ONE;candidate.scale=canvas.scale;canvas.position=Vector2.ZERO;candidate.position=Vector2.ZERO
				check(h.call("engine7_warning_statistics").casts>0,"actual cast glyph included")
		h.shutdown()
		check(h.call("engine7_warning_statistics").snapshot_tick==-1,"warning resources released")
	# Existing grave-priest fixture: real cast/target cross, not injected state.
	if setup(PackedVector2Array([Vector2(200,300),Vector2(300,300),Vector2(260,360),Vector2(200,420)]),PackedFloat64Array([0,ROLE.CLERIC,0,0,1,100,14,100,1,1,0,ROLE.SKELETON,1,0,1,10,14,10,1,1,0,ROLE.SHIELD,2,0,0,10,14,10,1,1,0,ROLE.SKELETON,3,0,1,10,14,0,0,1])):
		h.campaign_player_init(Vector2(300,300),30,14)
		h.queue_command(1,2,100,Vector2.RIGHT);h.queue_command(1,3,100,Vector2.RIGHT)
		tick(45)
		var support:Array=h.campaign_support_visual(1)
		check(support[4]==2 and support[1]>support[5],"actual priest cast")
		await sample_warning("priest",.37,FIELD,4,true)
		await sample_warning("priest_fraction",.83,FIELD,4,true)
		await sample_warning("priest_target_cull",.37,Rect2(175,280,50,50),4,true)
		canvas.scale=Vector2.ONE*.75;candidate.scale=canvas.scale
		canvas.position=Vector2(.37,.83);candidate.position=canvas.position
		await sample_warning("priest_zoom",.37,FIELD,4,true)
		canvas.scale=Vector2.ONE;candidate.scale=canvas.scale;canvas.position=Vector2.ZERO;candidate.position=Vector2.ZERO
		h.shutdown()
	check(warning_samples.size()==15,"complete warning samples")
	viewport.free()
	var evidence:=JSON.stringify({"complete":failures==0 and warning_samples.size()==15,"checks":checks,"failures":failures,"samples":warning_samples,"images_saved":0,"fps_certified":false})
	var file:=FileAccess.open("user://engine7_warning_gpu_probe.json",FileAccess.WRITE)
	if file==null or evidence.to_utf8_buffer().size()>32768:quit(1);return
	file.store_string(evidence);file.close()
	print("ENGINE7_WARNING_GPU checks=",checks," failures=",failures)
	quit(int(failures>0))
