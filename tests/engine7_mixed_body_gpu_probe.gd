extends SceneTree
# Exact mixed-atlas body raster gate. The production renderer is unchanged
# as a route; its shared pure pose rules are used by the native draw stream.
const Batch=preload("res://battlefield/rendering/engine7/mixed_body_batch.gd")
const FIELD=Rect2(0,0,1600,960)
var checks:=0
var failures:=0
var view:SubViewport
var ref_node:Node2D
var host:IndependentBattleHost
var batch:Batch
var samples:Array=[]
var atlases:Array[Texture2D]=[]
var rids:Array[RID]=[]
var sizes:=PackedVector2Array()

func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok
func capture()->PackedByteArray:
	for i in 3:await RenderingServer.frame_post_draw
	return view.get_texture().get_image().get_data()
func sha(data:PackedByteArray)->String:
	var c:=HashingContext.new();c.start(HashingContext.HASH_SHA256);c.update(data);return c.finish().hex_encode()
func diff(a:PackedByteArray,b:PackedByteArray)->Array:
	var count:=0
	var worst:=0
	var alpha:=0
	var examples:Array=[]
	for i in range(0,a.size(),4):
		var d:=0
		for k in 4:d=maxi(d,absi(int(a[i+k])-int(b[i+k])))
		if d>0:
			count+=1;worst=maxi(worst,d);alpha+=int(a[i+3]!=b[i+3])
			if examples.size()<8:examples.append([int(i/4)%view.size.x,int(i/4/view.size.x),Array(a.slice(i,i+4)),Array(b.slice(i,i+4))])
	if count>0:print("MIXED_EXAMPLES ",examples)
	return [count,worst,alpha]
func tick(n:int)->void:
	for i in n:
		check(host.request_tick(),"native mixed tick")
		host.campaign_sync()
func setup(points:PackedVector2Array,faces:PackedVector2Array,meta:PackedFloat64Array,individual:=false)->bool:
	host=IndependentBattleHost.new()
	var ids:=PackedInt64Array()
	for i in points.size():ids.append(i+1)
	if not check(host.setup(ids,points,faces,meta,FIELD,false,false,true,true),"mixed setup"):return false
	if not check(host.configure_render(ref_node.get_canvas_item(),rids) and host.configure_body_batch(sizes),"mixed reference"):return false
	host.campaign_player_init(Vector2(100,840),10000,14)
	host.configure_terrain(PackedVector2Array(),true,true,true)
	host.campaign_sync()
	batch=Batch.new();view.add_child(batch)
	var ok:=batch.configure(host,FIELD,atlases,individual)
	return check(ok,"native mixed body configure "+batch.native_error)
func clear_stage()->void:
	if host!=null:host.shutdown()
	if is_instance_valid(batch):batch.free()
	batch=null
func body_only()->void:
	var groups:=host.diagnostic_visible_canvas_items()
	for key in groups:
		if key in ["bodies","graves"]:continue
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,false)
func sample(label:String,fraction:float,individual:=false)->void:
	var checksum:String=host.statistics().checksum
	batch.hide();ref_node.show()
	host.present(fraction,true,FIELD,not individual)
	body_only()
	var a:=await capture()
	var aa:=await capture()
	var ref_draws:=RenderingServer.viewport_get_render_info(view.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	ref_node.hide();batch.show()
	var uploads:=batch.upload_count
	var nbytes:=batch.upload_bytes
	var builds:int=host.call("engine7_draw_statistics").builds
	check(batch.present_fraction(fraction),"mixed fraction "+batch.native_error)
	var b:=await capture()
	var bb:=await capture()
	var gpu_draws:=RenderingServer.viewport_get_render_info(view.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	batch.hide();ref_node.show()
	var restored:=await capture()
	var exact:=a==b
	check(a==aa and a==restored,"mixed A/A "+label)
	check(b==bb,"mixed B/B "+label)
	check(exact,"mixed A/B "+label+" "+str(fraction))
	check(ref_draws>0 and gpu_draws>0,"both drew mixed bodies")
	check(batch.upload_count==uploads and batch.upload_bytes==nbytes and host.call("engine7_draw_statistics").builds==builds,"no frame upload or native preparation")
	check(host.statistics().checksum==checksum,"same native checksum")
	var delta:=diff(a,b) if not exact else [0,0,0]
	if not exact:print("MIXED_DELTA ",label," ",fraction," ",delta)
	samples.append({"case":label,"fraction":fraction,"individual":individual,"exact":exact,"reference_repeat":a==aa and a==restored,"candidate_repeat":b==bb,"reference_sha256":sha(a),"candidate_sha256":sha(b),"delta":delta,"draws_reference":ref_draws,"draws_gpu":gpu_draws,"live":batch.live_ids.size(),"graves":batch.grave_ids.size(),"uploads":uploads,"bytes":nbytes})
func scheduled_ids(fraction:float)->PackedInt64Array:
	var schedule:=batch.live_order
	if schedule.is_empty():return batch.live_ids
	var result:=PackedInt64Array()
	for rank in batch.live_ids.size():
		var start:=int(schedule[rank*4])
		var lo:=0
		var hi:=int(schedule[rank*4+1])
		while lo+1<hi:
			var mid:=lo+int((hi-lo)/2)
			if schedule[(start+mid)*4]<=fraction:lo=mid
			else:hi=mid
		result.append(batch.live_ids[int(schedule[(start+lo)*4+1])])
	return result
func expected_depth_ids(roles:Array,fraction:float)->PackedInt64Array:
	var roster:Array=host.campaign_roster_packet()
	var ids:PackedInt64Array=roster[0]
	var rows:PackedFloat64Array=roster[1]
	var keys:Dictionary={}
	var order:Array[int]=[]
	for i in ids.size():
		if not batch.live_ids.has(ids[i]):continue
		var p:=Vector2(rows[i*16+13],rows[i*16+14]).lerp(Vector2(rows[i*16],rows[i*16+1]),fraction)
		var foot:=33.0 if roles[i]==7 else (10.0 if roles[i]==6 else 12.0)
		keys[ids[i]]=int(clampf(Vector2(0,p.y+foot).y,-30000,30000))*32768+i
		order.append(ids[i])
	order.sort_custom(func(a:int,b:int)->bool:return keys[a]<keys[b])
	return PackedInt64Array(order)
func first_order_event()->float:
	var schedule:=batch.live_order
	var earliest:=INF
	for rank in batch.live_ids.size():
		var start:=int(schedule[rank*4])
		if schedule[rank*4+1]>1:earliest=minf(earliest,schedule[(start+1)*4])
	return earliest
func previous_float(fraction:float)->float:
	var bytes:=PackedFloat32Array([fraction]).to_byte_array()
	var bits:=bytes.decode_u32(0)
	bytes.encode_u32(0,bits-1)
	return bytes.decode_float(0)

func attack_cases()->void:
	# Current mage barrage, not retired ward. Use native clocks/FX counts
	# to prove the attack atlas state was actually exercised.
	var point:=PackedVector2Array([Vector2(200,300)])
	var face:=PackedVector2Array([Vector2.RIGHT])
	if setup(point,face,PackedFloat64Array([1,2,0,0,0,100,14,100,1,1])):
		host.campaign_player_init(Vector2(500,300),10000,14)
		check(host.campaign_set_mage_projectiles(true),"current barrage enabled")
		var found:=false
		for i in 900:
			tick(1)
			if i%5==4 and is_finite(host.campaign_ranged_state(1)[3]):
				host.present(.37,true,FIELD,true)
				if host.statistics().fx_mage_charges>0:
					found=true;break
		if check(found,"actual mage windup") and check(batch.publish_tick(),"mage packet"):
			await sample("mage_windup",.37)
			await sample("mage_windup",.83)
		clear_stage()
	var giant_points:=PackedVector2Array([Vector2(400,300),Vector2(443,300),Vector2(444,323),Vector2(348,300)])
	var giant_faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT,Vector2.RIGHT])
	var giant_meta:=PackedFloat64Array([0,7,0,0,1,80,26,80,1,1,1,1,1,0,0,100,14,100,1,1,1,1,2,0,0,100,14,100,1,1,1,1,3,0,0,100,14,100,1,1])
	if setup(giant_points,giant_faces,giant_meta):
		host.campaign_lightning_field(Vector2(400,300))
		tick(31)
		host.present(.37,true,FIELD,true)
		if check(host.statistics().fx_giant_sweep>0,"actual giant strike") and check(batch.publish_tick(),"giant strike packet"):
			await sample("giant_strike",.37)
			await sample("giant_strike",.83)
		clear_stage()
	if setup(PackedVector2Array([Vector2(120,300)]),face,PackedFloat64Array([1,4,0,0,0,96,20,96,1,1])):
		host.campaign_player_init(Vector2(170,300),1000,14)
		tick(61)
		var pos:Vector2=host.campaign_unit(1)[1]
		host.campaign_player_body(pos+Vector2(125,0),14,false)
		for i in 30:
			tick(1)
			if host.campaign_special_visual(1)[0]==5:break
		if check(host.campaign_special_visual(1)[0]==5,"actual knight dash") and check(batch.publish_tick(),"knight dash packet"):
			await sample("knight_dash",.37)
			await sample("knight_dash",.83)
		clear_stage()

func run()->void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="gl_compatibility":quit(2);return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	set_physics_interpolation_enabled(false)
	Engine.max_fps=60
	view=SubViewport.new();view.size=Vector2i(FIELD.size);view.world_2d=World2D.new();view.transparent_bg=true;view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	ref_node=Node2D.new();view.add_child(ref_node)
	for atlas:Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:
		atlases.append(atlas);rids.append(atlas.get_rid());sizes.append(atlas.get_size())
	rids.append(BulletField.projectile_atlas().get_rid())
	var roles:=[0,0,1,1,2,2,3,3,6,7,4,10,6,10]
	var undead:=[0,1,0,1,0,1,0,1,1,1,0,1,0,0]
	var points:=PackedVector2Array()
	var faces:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in roles.size():
		points.append(Vector2(150+(i%7)*200,220+int(i/7)*500))
		faces.append(Vector2.RIGHT.rotated(i*PI/4.0))
		meta.append_array(PackedFloat64Array([int(i%2==0),roles[i],i,0,undead[i],100,14,100,1,1]))
	# Different atlas overlap (later row is visually in front in batch mode).
	points[2]=points[0]+Vector2(10,-8)
	if setup(points,faces,meta):
		check(batch.live_ids.size()==14,"all combat role variants visible")
		for f in [0.0,.37,1.0]:await sample("mixed_idle",f)
		tick(5)
		if check(batch.publish_tick(),"mixed moving publication "+batch.native_error):
			for f in [0.0,.37,.83,1.0]:await sample("mixed_move",f)
		clear_stage()
	if setup(points,faces,meta,true):
		await sample("mixed_depth",0.0,true)
		for i in 30:
			tick(1)
			if not check(batch.publish_tick(),"dynamic depth publication "+batch.native_error):break
			if not batch.live_order.is_empty():break
		if check(not batch.live_order.is_empty(),"actual depth crossing schedule"):
			var event:=first_order_event()
			check(is_finite(event) and event>0 and event<=1,"finite order event")
			var before:=previous_float(event)
			check(scheduled_ids(before)!=scheduled_ids(event),"actual rank transition at exact float32 boundary")
			for f in [0.0,.37,.83,1.0,before,event]:
				# Uniform and native Vector2::lerp use float32 fractions.
				var precise:float=PackedFloat32Array([f])[0]
				check(scheduled_ids(precise)==expected_depth_ids(roles,precise),"scheduled order equals native foot keys")
				await sample("depth_crossing",precise,true)
		clear_stage()
	# Actual damage/fall/grave/raise, without ward or unrelated combat.
	var transition_points:=PackedVector2Array([Vector2(200,400),Vector2(400,400),Vector2(600,400),Vector2(1450,800)])
	var transition_meta:=PackedFloat64Array([0,0,0,0,1,100,14,100,1,1,0,6,1,0,1,100,14,100,1,1,0,7,2,0,1,100,26,100,1,1,1,0,3,0,0,100,14,100,1,1])
	var transition_faces:=PackedVector2Array([Vector2.RIGHT,Vector2.RIGHT,Vector2.RIGHT,Vector2.LEFT])
	if setup(transition_points,transition_faces,transition_meta):
		check(host.queue_command(1,1,25,Vector2.RIGHT),"actual damage")
		tick(1)
		if check(batch.publish_tick(),"hit publication "+batch.native_error):await sample("hit",.37)
		for id in [1,2,3]:check(host.queue_command(1,id,1000,Vector2.RIGHT),"actual lethal")
		tick(1)
		if check(batch.publish_tick(),"fall publication "+batch.native_error):
			check(host.campaign_visual_state(1)==2 and batch.live_ids.size()==4,"actual falling")
			await sample("fall",.37)
		tick(12)
		if check(batch.publish_tick(),"midfall publication "+batch.native_error):await sample("midfall",.83)
		tick(17)
		if check(batch.publish_tick(),"grave publication "+batch.native_error):
			check(batch.grave_ids.size()==3 and batch.live_ids.size()==1,"actual graves separated")
			await sample("grave",.37)
		for id in [1,2,3]:check(host.queue_command(3,id,100,Vector2.RIGHT),"actual raise")
		tick(1)
		if check(batch.publish_tick(),"raise publication "+batch.native_error):
			check(batch.grave_ids.is_empty() and batch.live_ids.size()==4,"raised rows in live layer")
			await sample("raise",.37)
		tick(12)
		if check(batch.publish_tick(),"midrise publication "+batch.native_error):await sample("midrise",.83)
		clear_stage()
	await attack_cases()
	check(samples.size()==26,"all mixed samples")
	view.free()
	var evidence:=JSON.stringify({"complete":failures==0 and samples.size()==26,"checks":checks,"failures":failures,"samples":samples,"images_saved":0,"fps_certified":false})
	if evidence.to_utf8_buffer().size()>32768:printerr("FAIL mixed evidence budget");quit(1);return
	var f:=FileAccess.open("user://engine7_mixed_body_gpu_probe.json",FileAccess.WRITE)
	if f==null:quit(1);return
	f.store_string(evidence);f.close()
	print("ENGINE7_MIXED_GPU checks=",checks," failures=",failures," samples=",samples.size())
	quit(int(failures>0))
