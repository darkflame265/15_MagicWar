extends "res://tests/engine7_composition_gpu_probe.gd"
# Bounded matched full native composition. Large field with all unit
# centers inside the viewport; no offscreen workload reduction.
const SCALE_FIELD=Rect2(0,0,6400,3600)
var scale_rows:Array=[]
var isolates:Array=[]
var profiles:Array=[]
var precision_diagnostics:Array=[]
func setup_scale(count:int)->bool:
	h=IndependentBattleHost.new()
	var ids:=PackedInt64Array()
	var pts:=PackedVector2Array()
	var faces:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	var cols:=ceili(sqrt(float(count)*1.8))
	var lines:=ceili(float(count)/cols)
	var roles:=[ROLE.SHIELD,ROLE.RANGED,ROLE.MAGE,ROLE.CLERIC,ROLE.KNIGHT,ROLE.WARRIOR]
	for i in count:
		var team:=i%2
		var role:int=roles[(i/2)%roles.size()]
		var p:=Vector2(160+(i%cols)*6080.0/cols,160+(i/cols)*3280.0/lines)
		ids.append(i+1);pts.append(p);faces.append(Vector2.RIGHT if team==0 else Vector2.LEFT)
		meta.append_array(PackedFloat64Array([team,role,i,0,team==0,10000,14,9800 if i%7==0 else 10000,1,1]))
	return check(h.setup(ids,pts,faces,meta,SCALE_FIELD,false,false,true,true),"scale setup "+str(count)) and check(h.configure_render(canvas.get_canvas_item(),atlases),"scale render")
func initialize_scale(count:int)->bool:
	h.campaign_player_init(Vector2(3200,1800),100000,14)
	h.configure_terrain(PackedVector2Array(),true,true,true)
	h.campaign_set_dynamic_pursuit(true)
	h.campaign_set_mage_projectiles(true)
	h.set_campaign_shield_visual(Vector2(3200,1800),1800)
	h.campaign_lightning_field(Vector2(3200,1800))
	for i in count:
		var p:=Vector2(200+i%80*74,250+(i/80)*46)
		if not h.campaign_arcane_projectile(i%2,p,p+Vector2(100,0),1,90,3,false,SCALE_FIELD,false,0.0,-1):return false
	tick(1)
	check(h.configure_body_batch(sizes),"scale reference body")
	check(h.configure_team_rings(ring_assets,count/2,count/2,SCALE_FIELD),"scale reference ring")
	h.set_gpu_info(false);h.set_local_info_retention(true)
	composition=Composition.new();viewport.add_child(composition);composition.scale=canvas.scale
	return check(composition.configure(h,canvas,SCALE_FIELD,body_atlases,ring_assets,BulletField.projectile_atlas().get_size(),false),"scale composition configure "+composition.error)
func draw_calls()->int:
	return RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
func isolate(count:int,label:String,f:float)->void:
	# Isolate the first mixed fixture after recording its untouched whole
	# raster. The reference commands are not rebuilt between groups.
	var groups:=h.diagnostic_visible_canvas_items()
	for layer in ["bodies","underlay","rings","warnings","air","projectiles","info"]:
		composition.hide();canvas.show()
		for key in groups:
			for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,key==layer or (layer=="bodies" and key=="graves"))
		var a:=await pixels()
		h.call("engine7_hide_layers")
		canvas.hide();composition.show();composition._body.visible=layer=="bodies"
		var rid:=composition.get_canvas_item()
		var size:=BulletField.projectile_atlas().get_size()
		var ok:=true
		match layer:
			"underlay":ok=h.call("engine7_present_underlay",rid,size,f,SCALE_FIELD)
			"rings":ok=h.call("engine7_present_rings",rid,ring_assets,SCALE_FIELD,f,SCALE_FIELD)
			"warnings":ok=h.call("engine7_present_warnings",rid,size,f,SCALE_FIELD)
			"air":ok=h.call("engine7_present_air",rid,size,f,SCALE_FIELD)
			"projectiles":ok=h.call("engine7_present_projectiles",rid,size,f,SCALE_FIELD)
			"info":ok=h.call("engine7_present_info",rid,f,SCALE_FIELD)
		var b:=await pixels()
		var changed:=0
		var maximum:=0
		for k in a.size():
			var d:=absi(int(a[k])-int(b[k]))
			if d>0:changed+=1;maximum=maxi(maximum,d)
		if count==5000 and layer=="air" and changed>0 and "--engine7-precision-diagnostic" in OS.get_cmdline_user_args():
			var mismatches:Array=[]
			for k in range(0,a.size(),4):
				if a.slice(k,k+4)!=b.slice(k,k+4):
					mismatches.append({"pixel":[int(k/4)%viewport.size.x,int(k/4/viewport.size.x)],"ref":Array(a.slice(k,k+4)),"gpu":Array(b.slice(k,k+4)),"kinds":[],"offset":k})
			for kind in range(16,34):
				check(h.call("engine7_diagnostic_air_kind",kind),"diagnostic kind")
				var single:=await pixels()
				for m in mismatches:
					var offset:int=m.offset
					if single[offset+3]>0:m.kinds.append([kind,Array(single.slice(offset,offset+4))])
			check(h.call("engine7_diagnostic_air_kind",-1),"diagnostic restore")
			check(await pixels()==b,"diagnostic restore exact candidate")
			for m in mismatches:m.erase("offset")
			precision_diagnostics.append({"case":label,"pixels":mismatches})
			print("AIR_PRECISION_DIAGNOSTIC ",JSON.stringify(mismatches))
		isolates.append({"count":count,"case":label,"layer":layer,"admitted":ok,"changed_channels":changed,"max_delta":maximum})
		print("MIXED_SCALE_ISOLATE ",count," ",label," ",layer," delta=",changed," max=",maximum)
	h.call("engine7_hide_layers")
	composition.hide();canvas.show();composition._body.show()
	for key in groups:
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,true)
	h.present(f,true,SCALE_FIELD,true)
func summary(values:Array)->Dictionary:
	values.sort()
	var total:=0.0
	for v in values:total+=float(v)
	return {"samples":values.size(),"mean":total/values.size(),"p99":values[ceili(values.size()*.99)-1],"min":values[0],"max":values[-1]}
func matched_profile(count:int)->void:
	# Frozen snapshot, same fractions, same viewport, alternating order.
	# Bounded 60Hz cap: report actual renderer metrics, NOT live FPS.
	var checksum:String=h.statistics().checksum
	var rid:=viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	var by_mode:Array=[{"present":[],"cpu":[],"gpu":[]},{"present":[],"cpu":[],"gpu":[]}]
	for block in 4:
		var mode:=block%2 if count!=2000 else 1-block%2
		for n in 24:
			var f:=float(n%8)/8.0
			var start:=Time.get_ticks_usec()
			if mode==0:
				composition.hide();canvas.show()
				h.present(f,true,SCALE_FIELD,true)
			else:
				check(composition.present(f,SCALE_FIELD),"profile admission")
			var elapsed:=float(Time.get_ticks_usec()-start)/1000.0
			await RenderingServer.frame_post_draw
			if n<12:continue
			by_mode[mode].present.append(elapsed)
			by_mode[mode].cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
			by_mode[mode].gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	var out:={"count":count,"snapshot":"active_frozen","fps_cap":60,"warmup_frames_per_block":12,"timing_scope":"frozen snapshot; not live FPS; GPU timer latency possible; memory includes both paths","reference":{},"candidate":{},"checksum":checksum}
	for mode in 2:
		var key:="reference" if mode==0 else "candidate"
		for metric in ["present","cpu","gpu"]:out[key][metric+"_ms"]=summary(by_mode[mode][metric])
	out["tracked_video_bytes"]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	out["tracked_texture_bytes"]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)
	out["tracked_buffer_bytes"]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)
	check(h.statistics().checksum==checksum,"profile immutable snapshot")
	profiles.append(out)
	print("MIXED_SCALE_PROFILE ",JSON.stringify(out))
	RenderingServer.viewport_set_measure_render_time(rid,false)
func sample_scale(count:int,label:String,f:float)->void:
	var checksum:String=h.statistics().checksum
	composition.hide();canvas.show()
	var t:=Time.get_ticks_usec()
	h.present(f,true,SCALE_FIELD,true)
	var ref_us:=Time.get_ticks_usec()-t
	var ref:=h.statistics()
	var a:=await pixels()
	var rd:=draw_calls()
	t=Time.get_ticks_usec()
	var admitted:=composition.present(f,SCALE_FIELD)
	var gpu_us:=Time.get_ticks_usec()-t
	var error:=composition.error
	var b:=await pixels()
	var gd:=draw_calls()
	var first:=work()
	var times:Array=[]
	for n in 8:
		t=Time.get_ticks_usec()
		var ok:=composition.present(float(n)/8.0,SCALE_FIELD)
		times.append(Time.get_ticks_usec()-t)
		check(ok,"fraction admission "+label)
	check(first==work(),"same tick no new upload "+label)
	composition.present(f,SCALE_FIELD)
	var bb:=await pixels()
	var changed:=0
	var max_delta:=0
	var examples:Array=[]
	for k in range(0,a.size(),4):
		if a.slice(k,k+4)!=b.slice(k,k+4):
			if examples.size()<4:examples.append([int(k/4)%viewport.size.x,int(k/4/viewport.size.x),Array(a.slice(k,k+4)),Array(b.slice(k,k+4))])
			for j in 4:
				var d:=absi(int(a[k+j])-int(b[k+j]))
				if d>0:changed+=1;max_delta=maxi(max_delta,d)
	var u:Dictionary=h.call("engine7_underlay_statistics")
	var w:Dictionary=h.call("engine7_warning_statistics")
	var air:Dictionary=h.call("engine7_air_statistics")
	var info:Dictionary=h.call("engine7_info_statistics")
	var p:Dictionary=h.call("engine7_projectile_statistics")
	var r:Dictionary=h.call("engine7_ring_statistics")
	var layers:=[u.gpu_rows,r.rows,w.rows+w.cast_gpu_rows,air.rows,p.rows,info.rows]
	check(ref.presented_bodies==count,"all bodies visible "+label)
	check(ref.ring_instances==count,"all rings visible "+label)
	check(admitted,"composition "+label+" "+error)
	check(a==b,"strict full raster "+label)
	check(b==bb,"stable candidate "+label)
	check(h.statistics().checksum==checksum,"immutable native simulation "+label)
	scale_rows.append({"count":count,"case":label,"admitted":admitted,"error":error,"exact":a==b,"changed_channels":changed,"max_delta":max_delta,"reference_bodies":ref.presented_bodies,"reference_rings":ref.ring_instances,"reference_bullets":h.frame_info().bullets,"layer_rows":layers,"reference_draws":rd,"candidate_draws":gd,"reference_present_us":ref_us,"candidate_publish_us":gpu_us,"candidate_fraction_us":times,"body_bytes":composition._body.upload_bytes,"ring_bytes":r.bytes,"projectile_bytes":p.bytes,"air_bytes":air.bytes,"info_bytes":info.anchor_bytes+info.style_bytes+info.instance_bytes,"info_instance_bytes":info.instance_bytes,"info_instance_uploads":info.instance_uploads,"underlay_bytes":u.gpu_bytes,"air_path_refs":air.path_references,"air_path_unique":air.path_unique,"air_path_bytes":air.path_bytes,"warning_path_refs":w.path_references,"warning_path_unique":w.path_unique,"warning_path_bytes":w.path_bytes,"candidate_repeat":b==bb,"reference_sha256":sha(a),"candidate_sha256":sha(b)})
	print("MIXED_SCALE ",count," ",label," admit=",admitted," error=",error," draws=",rd,"/",gd," delta=",changed," max=",max_delta," layers=",layers," examples=",examples," cpu_us=",ref_us,"/",gpu_us," fractions=",times," paths=", [air.path_references,air.path_unique,air.path_bytes,w.path_references,w.path_unique,w.path_bytes]," info_instances=",info.instance_uploads)
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	set_physics_interpolation_enabled(false)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	Engine.max_fps=60
	viewport=SubViewport.new();viewport.world_2d=World2D.new();viewport.size=Vector2i(2560,1440);viewport.transparent_bg=true;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas=Node2D.new();viewport.add_child(canvas);canvas.scale=Vector2.ONE*.4
	for atlas:Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:
		body_atlases.append(atlas);sizes.append(atlas.get_size());atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	ring_assets=rings.native_assets()
	for count in [1000,2000,5000]:
		if not setup_scale(count):continue
		if initialize_scale(count):
			await sample_scale(count,"initial",.37)
			if count in [1000,5000]:await isolate(count,"initial",.37)
			tick(12)
			await sample_scale(count,"active",.83)
			if count in [1000,5000]:await isolate(count,"active",.83)
			if "--engine7-matched-profile" in OS.get_cmdline_user_args():await matched_profile(count)
			clear_composition()
		else:h.shutdown()
	check(scale_rows.size()==6,"all scale samples")
	viewport.free()
	var file:=FileAccess.open("user://engine7_mixed_scale_probe.json",FileAccess.WRITE)
	if file==null:quit(1);return
	file.store_string(JSON.stringify({"complete":failures==0 and scale_rows.size()==6,"checks":checks,"failures":failures,"samples":scale_rows,"isolates":isolates,"profiles":profiles,"precision_diagnostics":precision_diagnostics,"images_saved":0,"fps_certified":false}));file.close()
	print("ENGINE7_MIXED_SCALE checks=",checks," failures=",failures)
	quit(int(failures>0))
