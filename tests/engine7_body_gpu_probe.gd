extends SceneTree
# Isolated reference/candidate body-only raster gate. Never launch in
# concurrent play. No PNGs or video; keep a bounded numerical result.
const Packet=preload("res://battlefield/rendering/engine7/state_packet.gd")
const BodyBatch=preload("res://battlefield/rendering/engine7/body_batch.gd")
const FIELD=Rect2(0,0,900,700)
const MAX_EVIDENCE_BYTES:=32768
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
func body_only()->void:
	var groups:=h.diagnostic_visible_canvas_items()
	for key in groups:
		if key=="bodies":continue
		for rid in groups[key]:
			RenderingServer.canvas_item_set_visible(rid,false)
func sample(fraction:float,epoch:int)->void:
	var checksum:String=h.statistics().checksum
	batch.hide()
	reference.show()
	h.present(fraction,true,FIELD,true)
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
	var calls_gpu:=RenderingServer.viewport_get_render_info(view.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	batch.hide()
	reference.show()
	var restored:=await capture()
	check(ref==repeat and ref==restored,"A/A exact raster")
	check(ref.size()==candidate.size() and ref.size()>0,"valid image sizes")
	check(ref==candidate,"A/B exact body raster")
	check(calls_ref>0 and calls_gpu>0,"both render paths drew")
	check(batch.upload_count==uploads and batch.upload_bytes==bytes,"no frame texture upload")
	check(h.statistics().checksum==checksum,"same native state")
	samples.append({"epoch":epoch,"fraction":fraction,"reference_sha256":sha(ref),"candidate_sha256":sha(candidate),"reference_repeat":ref==repeat and ref==restored,"exact":ref==candidate,"draws_reference":calls_ref,"draws_gpu":calls_gpu,"uploads":uploads,"upload_bytes":bytes})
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
	var meta:=PackedFloat32Array()
	for i in 4:
		var team:=int(i>=2)
		native_meta.append_array(PackedFloat64Array([team,0,i,0,0,100,14,100,1,1]))
		meta.append_array(PackedFloat32Array([0,team,0,0,i,100]))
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
	check(packet.publish_native(h,meta),"initial packet")
	batch=BodyBatch.new()
	view.add_child(batch)
	if check(batch.configure(packet,FIELD,TroopPose.SHIELD_ATLAS),"candidate setup"):
		for epoch in 3:
			if epoch>0:
				for i in 5:
					check(h.request_tick(),"tick")
					h.campaign_sync()
				if not check(packet.publish_native(h,meta) and batch.publish_tick(),"new tick upload"):
					break
			for fraction in [0.0,.37,.83,1.0]:
				await sample(fraction,epoch)
		check(batch.upload_count==3 and batch.upload_bytes==3*4*Packet.ROW_BYTES,"three tick payloads only")
		check(samples.size()==12,"full raster coverage")
	h.shutdown()
	view.free()
	var payload:=JSON.stringify({"checks":checks,"failures":failures,"samples":samples,"complete":failures==0 and samples.size()==12,"fps_certified":false,"images_saved":0})
	if payload.to_utf8_buffer().size()>MAX_EVIDENCE_BYTES:
		printerr("FAIL evidence budget");quit(1);return
	var output:=FileAccess.open("user://engine7_body_gpu_probe.json",FileAccess.WRITE)
	if output==null:
		printerr("FAIL evidence output");quit(1);return
	output.store_string(payload)
	output.close()
	print("ENGINE7_BODY_GPU checks=",checks," failures=",failures," samples=",samples.size()," evidence_bytes=",payload.to_utf8_buffer().size())
	quit(int(failures>0))
