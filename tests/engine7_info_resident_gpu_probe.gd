extends "res://tests/engine6_unit_fx_test.gd"
# Isolate information pixels from all other native layers. Same actual
# snapshots, unchanged reference, no PNGs and no wall-clock FPS claim.
var candidate:Node2D
var samples:Array=[]
func setup(points:PackedVector2Array,meta:PackedFloat64Array)->bool:
	var ok:=super.setup(points,meta)
	if ok and "--engine7-packed-topology" in OS.get_cmdline_user_args():
		ok=check(h.call("engine7_force_packed_topology"),"force ordered packed topology")
	return ok
func pixels()->PackedByteArray:
	for i in 3:await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image().get_data()
func info_only()->void:
	var groups:=h.diagnostic_visible_canvas_items()
	for key in groups:
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,key=="info")
func sha(data:PackedByteArray)->String:
	var c:=HashingContext.new()
	c.start(HashingContext.HASH_SHA256)
	c.update(data)
	return c.finish().hex_encode()
func sample_info(label:String,fraction:float,view:Rect2=FIELD)->void:
	var checksum:String=h.statistics().checksum
	canvas.show();candidate.hide()
	h.set_gpu_info(false)
	h.set_local_info_retention(true)
	h.present(fraction,true,view)
	info_only()
	var a:=await pixels()
	var aa:=await pixels()
	var ref_draws:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	canvas.hide();candidate.show()
	var ok:bool=h.call("engine7_present_info",candidate.get_canvas_item(),fraction,view)
	var stats:Dictionary=h.call("engine7_info_statistics")
	check(ok,"resident info "+label+" "+str(stats.error))
	var b:=await pixels()
	check(h.call("engine7_present_info",candidate.get_canvas_item(),fraction,view),"resident repeat")
	var bb:=await pixels()
	var gpu_draws:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var after:Dictionary=h.call("engine7_info_statistics")
	check(stats.builds==after.builds and stats.anchor_uploads==after.anchor_uploads and stats.style_uploads==after.style_uploads and stats.variant_uploads==after.variant_uploads,"same tick constant work")
	canvas.show();candidate.hide()
	var aaa:=await pixels()
	check(a==aa and a==aaa,"reference stable "+label)
	check(b==bb,"candidate stable "+label)
	var changed:=0
	var max_delta:=0
	for i in a.size():
		var delta:=absi(int(a[i])-int(b[i]))
		if delta>0:changed+=1;max_delta=maxi(max_delta,delta)
	if changed>0:
		h.set_gpu_info(true)
		h.present(fraction,true,view)
		info_only()
		var old_gpu:=await pixels()
		h.set_gpu_info(false)
		h.present(fraction,true,view)
		info_only()
		var examples:Array=[]
		for i in range(0,a.size(),4):
			if a.slice(i,i+4)!=b.slice(i,i+4) and examples.size()<8:
				examples.append([int(i/4)%viewport.size.x,int(i/4/viewport.size.x),Array(a.slice(i,i+4)),Array(b.slice(i,i+4)),Array(old_gpu.slice(i,i+4))])
		print("INFO_DELTA ",examples," old_gpu_exact=",old_gpu==a)
	check(a==b,"exact information pixels "+label+" "+str(changed))
	check(h.statistics().checksum==checksum,"immutable combat")
	if label!="culled" and label!="empty":check(ref_draws>0 and gpu_draws>0 and stats.rows>0,"visible information coverage")
	samples.append({"case":label,"fraction":fraction,"exact":a==b,"reference_repeat":a==aa and a==aaa,"candidate_repeat":b==bb,"reference_sha256":sha(a),"candidate_sha256":sha(b),"changed_channels":changed,"max_delta":max_delta,"draws_reference":ref_draws,"draws_gpu":gpu_draws,"rows":stats.rows,"builds":stats.builds,"anchor_uploads":stats.anchor_uploads,"style_uploads":stats.style_uploads,"variant_rows":stats.variant_rows})
	print("INFO_RESIDENT ",label," ",fraction," delta=",changed," max=",max_delta," draws=",ref_draws,"/",gpu_draws," rows=",stats.rows)
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	set_physics_interpolation_enabled(false)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	Engine.max_fps=60
	viewport=SubViewport.new()
	viewport.world_2d=World2D.new()
	viewport.size=Vector2i(900,700)
	viewport.transparent_bg=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas=Node2D.new();viewport.add_child(canvas)
	candidate=Node2D.new();viewport.add_child(candidate)
	for atlas:Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	var points:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in 32:
		points.append(Vector2(100+(i%8)*82,100+int(i/8)*100))
		meta.append_array(PackedFloat64Array([1,ROLE.MAGE if i%2==0 else ROLE.WARRIOR,i,0,0,100,14,100,1,1]))
	if setup(points,meta):
		h.campaign_player_init(Vector2(800,550),10000,14)
		h.configure_terrain(PackedVector2Array(),true,true,true)
		check(h.campaign_set_mage_projectiles(true),"actual mage cooldown")
		tick(1)
		for f in [0.0,.37,.83,1.0]:await sample_info("cooldown",f)
		var prior_instance:Dictionary=h.call("engine7_info_statistics")
		tick(20)
		await sample_info("advance",.37)
		check(h.call("engine7_info_statistics").instance_uploads==prior_instance.instance_uploads,"resident style changes without instance upload")
		await sample_info("culled",.83,Rect2(0,0,1,1))
		await sample_info("restored",.83)
		canvas.scale=Vector2.ONE*.75;candidate.scale=canvas.scale
		canvas.position=Vector2(.37,.83);candidate.position=canvas.position
		await sample_info("zoom",.37)
		var before_invalid:Dictionary=h.call("engine7_info_statistics")
		check(not h.call("engine7_present_info",candidate.get_canvas_item(),NAN,FIELD),"invalid fraction rejects")
		check(h.call("engine7_present_info",candidate.get_canvas_item(),.37,FIELD),"valid same tick recovers")
		check(h.call("engine7_info_statistics").anchor_uploads==before_invalid.anchor_uploads,"recovery does not republish")
		canvas.scale=Vector2.ONE;candidate.scale=canvas.scale
		canvas.position=Vector2.ZERO;candidate.position=canvas.position
		h.queue_command(1,1,25,Vector2.RIGHT)
		h.queue_command(1,2,60,Vector2.LEFT)
		tick(1)
		var damaged:=present()
		check(damaged.fx_health_bars>0 and damaged.fx_cooldown_rings>0,"actual mixed hit/cooldown")
		for f in [0.0,.37,.83,1.0]:await sample_info("mixed_damage",f)
		h.shutdown()
		check(h.call("engine7_info_statistics").tick==-1,"shutdown resident release")
	canvas.scale=Vector2.ONE;candidate.scale=canvas.scale
	canvas.position=Vector2.ZERO;candidate.position=canvas.position
	if setup(PackedVector2Array([Vector2(180,300),Vector2(480,300)]),PackedFloat64Array([0,ROLE.SHIELD,0,0,1,100,14,100,1,1,0,ROLE.SHIELD,1,0,1,100,14,100,1,1])):
		h.campaign_sync()
		await sample_info("empty",.37)
		h.queue_command(1,1,10,Vector2.RIGHT);tick(1)
		h.queue_command(1,1,10,Vector2.RIGHT);tick(1)
		check(h.campaign_unit(1)[4]==80.0 and present().fx_danger_bars==1,"actual danger health outline")
		for f in [0.0,.37,.83,1.0]:await sample_info("danger",f)
		h.shutdown()
	# Real moving mage damage near float32 exponent boundaries. Do not
	# inject presentation state: damage uses the normal native command.
	points=PackedVector2Array();meta=PackedFloat64Array()
	for i in 12:
		points.append(Vector2(250.0+float(i%4)*1.35,55.0+float(i)*52.0))
		meta.append_array(PackedFloat64Array([1,ROLE.MAGE,i,0,0,100,14,100,1,1]))
	if setup(points,meta):
		h.campaign_player_init(Vector2(800,350),10000,14)
		h.configure_terrain(PackedVector2Array(),true,true,true)
		check(h.campaign_set_mage_projectiles(true),"moving mage cooldown")
		tick(1)
		for i in 12:h.queue_command(1,i+1,10,Vector2.RIGHT)
		tick(1)
		var admitted:=false
		for j in 6:
			if h.call("engine7_present_info",candidate.get_canvas_item(),.37,FIELD) and h.call("engine7_info_statistics").variant_rows>0:
				admitted=true
				break
			tick(1)
		if check(admitted,"actual moving combined hit variants"):
			for f in [0.0,.17,.37,.83,1.0]:await sample_info("moving_hit",f)
			canvas.scale=Vector2.ONE*.75;candidate.scale=canvas.scale
			canvas.position=Vector2(.37,.83);candidate.position=canvas.position
			await sample_info("moving_hit_zoom",.37)
		h.shutdown()
	check(samples.size()==23,"all resident information samples")
	viewport.free()
	var evidence:=JSON.stringify({"complete":failures==0 and samples.size()==23,"checks":checks,"failures":failures,"samples":samples,"images_saved":0,"fps_certified":false})
	if evidence.to_utf8_buffer().size()>32768:quit(1);return
	var file:=FileAccess.open("user://engine7_info_resident_gpu_probe.json",FileAccess.WRITE)
	if file==null:quit(1);return
	file.store_string(evidence);file.close()
	print("ENGINE7_INFO_RESIDENT checks=",checks," failures=",failures)
	quit(int(failures>0))
