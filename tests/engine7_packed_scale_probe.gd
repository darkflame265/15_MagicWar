extends "res://tests/engine7_info_resident_gpu_probe.gd"
# Actual snapshot effects, not generated renderer rows. All effects inside
# the 900x700 camera. Bounded raster/work gate, not a timing benchmark.
var scale_samples:Array=[]
func only_layer(layer:String)->void:
	var groups:=h.diagnostic_visible_canvas_items()
	for key in groups:
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,key==layer)
func layer_stats(layer:String)->Dictionary:
	return h.call("engine7_projectile_statistics" if layer=="projectiles" else "engine7_underlay_statistics")
func sample_scale(label:String,layer:String,f:float,expected_rows:int)->Dictionary:
	var checksum:String=h.statistics().checksum
	canvas.show();candidate.hide()
	h.present(f,true,FIELD)
	only_layer(layer)
	var a:=await pixels()
	var rd:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var ref:Dictionary=h.statistics()
	canvas.hide();candidate.show()
	var method:="engine7_present_projectiles" if layer=="projectiles" else "engine7_present_underlay"
	check(h.call(method,candidate.get_canvas_item(),BulletField.projectile_atlas().get_size(),f,FIELD),"packed admission "+label)
	var st:=layer_stats(layer)
	var b:=await pixels()
	var gd:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	check(h.call(method,candidate.get_canvas_item(),BulletField.projectile_atlas().get_size(),f,FIELD),"same frame")
	var after:=layer_stats(layer)
	var bb:=await pixels()
	canvas.show();candidate.hide()
	var aa:=await pixels()
	var rows:int=st.get("rows",st.get("gpu_rows",0))
	var runs:int=st.get("runs",st.get("gpu_runs",0))
	var source:int=st.source_runs
	check(rows==expected_rows and source>512 and runs==st.packed_pages and runs==ceili(float(rows)/256.0),"actual former overflow reduced to pages "+label)
	check(st.page_builds==after.page_builds and st.page_reuses==after.page_reuses,"same frame no mesh rebuild")
	check(a==aa and b==bb,"stable reference and candidate "+label)
	check(a==b,"exact packed raster "+label)
	check(h.statistics().checksum==checksum,"same combat")
	check(rd>0 and gd>0 and a.count(0)!=a.size(),"actual visible output")
	var changed:=0
	var maximum:=0
	for i in a.size():
		var d:=absi(int(a[i])-int(b[i]))
		if d>0:changed+=1;maximum=maxi(maximum,d)
	print("PACKED_SCALE ",label," rows=",rows," source_runs=",source," pages=",runs," draws=",rd,"/",gd," delta=",changed," max=",maximum)
	scale_samples.append({"case":label,"layer":layer,"fraction":f,"rows":rows,"source_runs":source,"packed_pages":runs,"reference_draws":rd,"candidate_draws":gd,"exact":a==b,"reference_repeat":a==aa,"candidate_repeat":b==bb,"changed_channels":changed,"max_delta":maximum,"reference_sha256":sha(a),"candidate_sha256":sha(b),"page_builds":st.page_builds,"page_reuses":st.page_reuses})
	return st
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
	for count in [1000,2000,5000]:
		if not setup(PackedVector2Array([Vector2(100,650)]),PackedFloat64Array([0,ROLE.WARRIOR,0,0,1,10000,14,10000,1,1])):continue
		h.campaign_player_init(Vector2(100,620),10000,14)
		var accepted:=true
		var cols:=ceili(sqrt(float(count)*1.4))
		for i in count:
			var pos:=Vector2(80+(i%cols)*floorf(730.0/cols),80+floori(float(i)/cols)*floorf(500.0/ceili(float(count)/cols)))
			accepted=accepted and h.campaign_arcane_projectile(i%2,pos,pos+Vector2(50,0),1,60,2,false,FIELD,false,0.0,-1)
		check(accepted,"actual mixed shots")
		tick(1)
		check(h.frame_info().bullets==count,"actual bullet count")
		var before:=await sample_scale("shots_"+str(count),"projectiles",.37,count)
		tick(2)
		var after:=await sample_scale("shots_move_"+str(count),"projectiles",.83,count)
		check(before.quad_pages==before.packed_pages and before.quad_page_builds==1 and after.quad_page_builds==1,"one shared quad template across all pages")
		check(before.page_builds==after.page_builds and after.page_reuses>before.page_reuses and before.instance_uploads==after.instance_uploads,"retained page and instance buffer across ticks")
		h.shutdown()
		check(h.call("engine7_projectile_statistics").tick==-1,"release packed resources")
	# Actual protected mage arcs alternate in roster order, so the old
	# topology switch limit was reached even with fewer than 1000 units.
	var pts:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in 600:
		pts.append(Vector2(50+i%30*26,60+floori(float(i)/30)*28))
		meta.append_array(PackedFloat64Array([0,ROLE.MAGE,i,0,0,100,14,100,1,1]))
	if setup(pts,meta):
		h.campaign_player_init(Vector2(450,680),10000,14)
		h.campaign_sync()
		h.set_campaign_shield_visual(Vector2(450,350),1000)
		var st:=await sample_scale("protected_mages","underlay",.37,1200)
		check(st.gpu_mage_rows==600 and st.gpu_protected_rows==600 and st.cpu_runs==0,"actual default GPU arc kinds")
		h.shutdown()
	check(scale_samples.size()==7,"complete packed scale samples")
	viewport.free()
	var evidence:=JSON.stringify({"complete":failures==0 and scale_samples.size()==7,"checks":checks,"failures":failures,"samples":scale_samples,"images_saved":0,"fps_certified":false})
	var file:=FileAccess.open("user://engine7_packed_scale_probe.json",FileAccess.WRITE)
	if file==null or evidence.to_utf8_buffer().size()>32768:quit(1);return
	file.store_string(evidence);file.close()
	print("ENGINE7_PACKED_SCALE checks=",checks," failures=",failures)
	quit(int(failures>0))
