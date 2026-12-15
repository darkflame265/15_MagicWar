extends SceneTree
# Isolated reference/candidate body-only raster gate. Never launch in
# concurrent play. No PNGs or video; keep a bounded numerical result.
const Packet=preload("res://battlefield/rendering/engine7/state_packet.gd")
const BodyBatch=preload("res://battlefield/rendering/engine7/body_batch.gd")
const FIELD=Rect2(0,0,900,700)
const MAX_EVIDENCE_BYTES:=32768
const SAMPLE_COUNT:=19
var checks:=0
var failures:=0
var view:SubViewport
var reference:Node2D
var h:IndependentBattleHost
var batch:BodyBatch
var samples:Array=[]
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok
func capture()->PackedByteArray:
	for i in 3:
		await RenderingServer.frame_post_draw
	return view.get_texture().get_image().get_data()
func sha(data:PackedByteArray)->String:
	var context:=HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(data)
	return context.finish().hex_encode()
# Numerical diagnostics only; no image files or changed acceptance rule.
func raster_delta(a:PackedByteArray,b:PackedByteArray)->Dictionary:
	var w:=view.size.x
	var differences:=0
	var alpha_differences:=0
	var max_delta:=0
	var bounds_a:=Rect2i()
	var bounds_b:=Rect2i()
	var examples:Array=[]
	var histogram:Dictionary={}
	for i in range(0,a.size(),4):
		var point:=Vector2i(int(i/4)%w,int(i/4/w))
		if a[i+3]>0:
			bounds_a=Rect2i(point,Vector2i.ONE) if bounds_a.size==Vector2i.ZERO else bounds_a.merge(Rect2i(point,Vector2i.ONE))
		if b[i+3]>0:
			bounds_b=Rect2i(point,Vector2i.ONE) if bounds_b.size==Vector2i.ZERO else bounds_b.merge(Rect2i(point,Vector2i.ONE))
		var delta:=0
		for k in 4:
			delta=maxi(delta,absi(int(a[i+k])-int(b[i+k])))
		if delta>0:
			differences+=1
			alpha_differences+=int(a[i+3]!=b[i+3])
			max_delta=maxi(max_delta,delta)
			histogram[delta]=int(histogram.get(delta,0))+1
			if examples.size()<6:
				examples.append([point.x,point.y,Array(a.slice(i,i+4)),Array(b.slice(i,i+4))])
	return {"pixels":differences,"alpha":alpha_differences,"max":max_delta,"ref_bounds":str(bounds_a),"gpu_bounds":str(bounds_b),"histogram":histogram,"examples":examples}
func body_only()->void:
	var groups:=h.diagnostic_visible_canvas_items()
	for key in groups:
		if key=="bodies":continue
		for rid in groups[key]:
			RenderingServer.canvas_item_set_visible(rid,false)
func sample(fraction:float,epoch:int,label: String="base",world_view: Rect2=FIELD,depth_order: bool=false)->void:
	var checksum:String=h.statistics().checksum
	batch.hide()
	reference.show()
	h.present(fraction,true,world_view,not depth_order)
	var native_stats:=h.statistics()
	if label=="edge":
		check(native_stats.culled_bodies>0 and native_stats.presented_bodies>0,"actual native culling exercised")
	elif label=="restored":
		check(native_stats.culled_bodies==0 and native_stats.presented_bodies==4,"all bodies restored")
	body_only()
	var ref:=await capture()
	var repeat:=await capture()
	var calls_ref:=RenderingServer.viewport_get_render_info(view.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	reference.hide()
	batch.show()
	var uploads:=batch.upload_count
	var bytes:=batch.upload_bytes
	check(batch.present_fraction(fraction),"GPU fraction")
	var candidate:=await capture()
	var candidate_repeat:=await capture()
	var calls_gpu:=RenderingServer.viewport_get_render_info(view.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	batch.hide()
	reference.show()
	var restored:=await capture()
	check(ref==repeat and ref==restored,"A/A exact raster")
	check(ref.size()==candidate.size() and ref.size()>0,"valid image sizes")
	check(candidate==candidate_repeat,"B/B exact raster")
	check(ref==candidate,"A/B exact body raster")
	if ref!=candidate:
		print("RASTER_DELTA ",label," ",epoch," ",fraction," ",JSON.stringify(raster_delta(ref,candidate)))
	check(calls_ref>0 and calls_gpu>0,"both render paths drew")
	check(batch.upload_count==uploads and batch.upload_bytes==bytes,"no frame texture upload")
	check(h.statistics().checksum==checksum,"same native state")
	samples.append({"case":label,"depth_order":depth_order,"epoch":epoch,"native_visible":native_stats.presented_bodies,"native_culled":native_stats.culled_bodies,"candidate_repeat":candidate==candidate_repeat,"fraction":fraction,"reference_sha256":sha(ref),"candidate_sha256":sha(candidate),"reference_repeat":ref==repeat and ref==restored,"exact":ref==candidate,"draws_reference":calls_ref,"draws_gpu":calls_gpu,"uploads":uploads,"upload_bytes":bytes})
func run()->void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="gl_compatibility":
		quit(2);return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	set_physics_interpolation_enabled(false)
	Engine.max_fps=60
	view=SubViewport.new()
	view.size=Vector2i(900,700)
	view.world_2d=World2D.new()
	view.transparent_bg=true
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	reference=Node2D.new()
	view.add_child(reference)
	h=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3,4])
	var points:=PackedVector2Array([Vector2(160,130),Vector2(250,230),Vector2(680,510),Vector2(730,620)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT,Vector2.UP])
	var native_meta:=PackedFloat64Array()
	for i in 4:
		var team:=int(i>=2)
		native_meta.append_array(PackedFloat64Array([team,0,i,0,0,100,14,100,1,1]))
	var atlases:Array[RID]=[]
	var sizes:=PackedVector2Array()
	for atlas:Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:
		atlases.append(atlas.get_rid())
		sizes.append(atlas.get_size())
	atlases.append(BulletField.projectile_atlas().get_rid())
	if not check(h.setup(ids,points,faces,native_meta,FIELD,false,false,true,true),"native setup"):
		h.shutdown();view.free();quit(1);return
	if not check(h.configure_render(reference.get_canvas_item(),atlases) and h.configure_body_batch(sizes),"native body reference"):
		h.shutdown();view.free();quit(1);return
	check(h.campaign_player_init(Vector2(400,350),10000,14),"player")
	check(h.configure_terrain(PackedVector2Array(),true,true,true),"terrain")
	h.campaign_sync()
	var packet:=Packet.new()
	check(packet.publish_native(h) and packet.source_schema==Packet.NATIVE_SCHEMA,"initial native schema 2 packet")
	batch=BodyBatch.new()
	view.add_child(batch)
	if check(batch.configure(packet,FIELD,TroopPose.SHIELD_ATLAS),"candidate setup"):
		for epoch in 3:
			if epoch>0:
				for i in 5:
					check(h.request_tick(),"tick")
					h.campaign_sync()
				if not check(packet.publish_native(h) and batch.publish_tick(),"new tick upload"):
					break
			for fraction in [0.0,.37,.83,1.0]:
				await sample(fraction,epoch)
		check(batch.upload_count==3 and batch.upload_bytes==3*4*BodyBatch.DRAW_BYTES,"three tick payloads only")
		if samples.size()==12 and batch.upload_count==3:
			# Same packet, fractional camera transform and conservative native
			# culling; no texture upload or stage change for these samples.
			reference.scale=Vector2.ONE*.75
			reference.position=Vector2(.37,.83)
			batch.transform=reference.transform
			await sample(.37,2,"zoom",Rect2(-reference.position/.75,Vector2(view.size)/.75))
			reference.scale=Vector2.ONE*2.0
			reference.position=Vector2(-.37,-.83)
			batch.transform=reference.transform
			await sample(.83,2,"edge",Rect2(-reference.position/2.0,Vector2(view.size)/2.0))
			reference.transform=Transform2D.IDENTITY
			batch.transform=Transform2D.IDENTITY
			await sample(.83,2,"restored")
			check(batch.upload_count==3,"camera-only changes do not upload state")
	h.shutdown()
	batch.free()
	# Deliberately reverse depth vs roster order for two opposing,
	# overlapping shield sprites. Preserve each existing native route.
	var overlap:=PackedVector2Array([Vector2(460,360),Vector2(200,180),Vector2(460,345),Vector2(720,530)])
	var overlap_meta:=native_meta
	if check(h.setup(ids,overlap,faces,overlap_meta,FIELD,false,false,true,true),"overlap stage setup") and check(h.configure_render(reference.get_canvas_item(),atlases) and h.configure_body_batch(sizes),"overlap reference"):
		h.campaign_sync()
		var overlap_packet:=Packet.new()
		if check(overlap_packet.publish_native(h),"overlap native epoch"):
			check(overlap_packet.native_epoch>packet.native_epoch and overlap_packet.tick==0,"separate stage epoch")
			check(Vector2(overlap_packet.rows[2],overlap_packet.rows[3]).distance_to(Vector2(overlap_packet.rows[34],overlap_packet.rows[35]))<27,"actual overlapping centers")
			batch=BodyBatch.new()
			view.add_child(batch)
			if check(batch.configure(overlap_packet,FIELD,TroopPose.SHIELD_ATLAS),"overlap candidate"):
				await sample(0.0,0,"overlap")
				await sample(1.0,0,"overlap")
				check(batch.upload_count==1,"overlap same-tick upload")
			batch.free()
			batch=BodyBatch.new()
			view.add_child(batch)
			if check(batch.configure(overlap_packet,FIELD,TroopPose.SHIELD_ATLAS,true),"individual RID depth candidate"):
				await sample(0.0,0,"overlap_depth",FIELD,true)
				await sample(1.0,0,"overlap_depth",FIELD,true)
				check(batch.upload_count==1,"depth same-tick upload")
				if samples.size()==SAMPLE_COUNT:
					check(samples[15].reference_sha256!=samples[17].reference_sha256 and samples[16].reference_sha256!=samples[18].reference_sha256,"overlap distinguishes existing roster and RID orders")
	h.shutdown()
	check(samples.size()==SAMPLE_COUNT,"full raster coverage")
	view.free()
	var payload:=JSON.stringify({"checks":checks,"failures":failures,"samples":samples,"complete":failures==0 and samples.size()==SAMPLE_COUNT,"fps_certified":false,"images_saved":0,"source_schema":packet.source_schema})
	if payload.to_utf8_buffer().size()>MAX_EVIDENCE_BYTES:
		printerr("FAIL evidence budget");quit(1);return
	var output:=FileAccess.open("user://engine7_body_gpu_probe.json",FileAccess.WRITE)
	if output==null:
		printerr("FAIL evidence output");quit(1);return
	output.store_string(payload)
	output.close()
	print("ENGINE7_BODY_GPU checks=",checks," failures=",failures," samples=",samples.size()," evidence_bytes=",payload.to_utf8_buffer().size())
	quit(int(failures>0))
