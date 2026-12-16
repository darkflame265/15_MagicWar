extends "res://tests/engine7_info_resident_gpu_probe.gd"
const Composition=preload("res://battlefield/rendering/engine7/resident_composition.gd")
var composition:Composition
var rings=preload("res://ui/combat/troop_ring_batch.gd").new()
var ring_assets:Array[RID]=[]
var body_atlases:Array[Texture2D]=[]
var sizes:=PackedVector2Array()
var composition_samples:Array=[]
func create_composition(allies:int,enemies:int,individual:=false)->bool:
	h.campaign_sync()
	check(h.configure_body_batch(sizes),"reference bodies")
	check(h.configure_team_rings(ring_assets,allies,enemies,FIELD),"reference rings")
	h.set_gpu_info(false)
	h.set_local_info_retention(true)
	composition=Composition.new()
	viewport.add_child(composition)
	return check(composition.configure(h,canvas,FIELD,body_atlases,ring_assets,BulletField.projectile_atlas().get_size(),individual),"composition configure "+composition.error)
func clear_composition()->void:
	composition.release()
	check(h.call("engine7_air_statistics").snapshot_tick==-1 and h.call("engine7_ring_statistics").tick==-1 and h.call("engine7_underlay_statistics").tick==-1 and h.call("engine7_info_statistics").tick==-1 and h.call("engine7_warning_statistics").snapshot_tick==-1 and h.call("engine7_projectile_statistics").tick==-1,"all native composition layers released")
	check(canvas.visible and not composition.visible,"reference restored on release")
	composition.free()
	h.shutdown()
func work()->Array:
	var b:Dictionary=h.call("engine7_draw_statistics")
	var u:Dictionary=h.call("engine7_underlay_statistics")
	var r:Dictionary=h.call("engine7_ring_statistics")
	var w:Dictionary=h.call("engine7_warning_statistics")
	var a:Dictionary=h.call("engine7_air_statistics")
	var p:Dictionary=h.call("engine7_projectile_statistics")
	var i:Dictionary=h.call("engine7_info_statistics")
	return [b.builds,composition._body.upload_count,u.scans,u.gpu_uploads,u.cpu_visits,r.builds,r.uploads,w.scans,w.cast_uploads,a.scans,a.uploads,a.path_uploads,a.native_visits,p.builds,p.uploads,i.builds,i.anchor_uploads,i.style_uploads]
func sample_composition(label:String,f:float,view:Rect2=FIELD,individual:=false)->void:
	var checksum:String=h.statistics().checksum
	composition.hide();canvas.show()
	h.present(f,true,view,not individual)
	var ref_stats:Dictionary=h.statistics()
	var a:=await pixels()
	var aa:=await pixels()
	var rd:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var ok:=composition.present(f,view)
	check(ok,"composition "+label+" "+composition.error)
	var first:=work()
	var layers:=[h.call("engine7_underlay_statistics").gpu_rows,h.call("engine7_ring_statistics").rows,h.call("engine7_warning_statistics").rows+h.call("engine7_warning_statistics").cast_gpu_rows,h.call("engine7_air_statistics").rows,h.call("engine7_projectile_statistics").rows,h.call("engine7_info_statistics").rows]
	if label=="all_layers":check(layers.all(func(n):return n>0),"actual all six FX layers and bodies")
	var b:=await pixels()
	check(composition.present(f,view),"repeat composition "+label)
	var bb:=await pixels()
	var gd:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	check(first==work(),"unchanged frame no upload or scan")
	check(composition.active and not canvas.visible and composition.visible,"single visible route")
	composition.hide();canvas.show()
	var aaa:=await pixels()
	var changed:=0
	var maximum:=0
	var examples:Array=[]
	for k in range(0,a.size(),4):
		if a.slice(k,k+4)!=b.slice(k,k+4):
			if examples.size()<5:examples.append([int(k/4)%viewport.size.x,int(k/4/viewport.size.x),Array(a.slice(k,k+4)),Array(b.slice(k,k+4))])
			for j in 4:
				var d:=absi(int(a[k+j])-int(b[k+j]))
				if d>0:changed+=1;maximum=maxi(maximum,d)
	check(a==aa and a==aaa,"reference repeat "+label)
	check(b==bb,"candidate repeat "+label)
	check(a==b,"whole scene exact "+label)
	check(h.statistics().checksum==checksum,"same gameplay")
	print("COMPOSITION ",label," f=",f," delta=",changed," max=",maximum," draws=",rd,"/",gd," examples=",examples," ref=", [ref_stats.presented_bodies,ref_stats.ring_instances,ref_stats.fx_status_marks,ref_stats.fx_heal_beams,ref_stats.target_ring_count])
	composition_samples.append({"case":label,"fraction":f,"exact":a==b,"reference_repeat":a==aa and a==aaa,"candidate_repeat":b==bb,"reference_sha256":sha(a),"candidate_sha256":sha(b),"changed_channels":changed,"max_delta":maximum,"draws_reference":rd,"draws_gpu":gd,"reference_bodies":ref_stats.presented_bodies,"reference_rings":ref_stats.ring_instances,"layer_rows":layers})
func zoom_in()->void:
	canvas.scale=Vector2.ONE*.75;composition.scale=canvas.scale
	canvas.position=Vector2(.37,.83);composition.position=canvas.position
func zoom_out()->void:
	canvas.scale=Vector2.ONE;composition.scale=canvas.scale
	canvas.position=Vector2.ZERO;composition.position=Vector2.ZERO
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	set_physics_interpolation_enabled(false)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	Engine.max_fps=60
	viewport=SubViewport.new();viewport.world_2d=World2D.new();viewport.size=Vector2i(900,700);viewport.transparent_bg=true;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas=Node2D.new();viewport.add_child(canvas)
	for atlas:Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:
		body_atlases.append(atlas);sizes.append(atlas.get_size());atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	ring_assets=rings.native_assets()
	var pts:=PackedVector2Array([Vector2(180,300),Vector2(210,305),Vector2(220,315),Vector2(350,300),Vector2(375,310),Vector2(600,300),Vector2(620,315),Vector2(650,310)])
	var meta:=PackedFloat64Array([0,ROLE.SKELETON,0,0,1,20,14,20,1,1,0,ROLE.SHIELD,1,0,1,100,14,100,1,1,0,ROLE.MAGE,2,0,1,100,14,100,1,1,1,ROLE.KNIGHT,3,0,0,96,20,96,1,1,1,ROLE.RANGED,4,0,0,100,14,98,1,1,1,ROLE.MAGE,5,0,0,100,14,100,1,1,1,ROLE.CLERIC,6,0,0,100,14,100,1,1,1,ROLE.WARRIOR,7,0,0,100,14,100,1,1])
	if setup(pts,meta):
		h.campaign_player_init(Vector2(500,500),10000,14)
		h.configure_terrain(PackedVector2Array(),true,true,true)
		h.campaign_set_dynamic_pursuit(true)
		h.campaign_set_mage_projectiles(true)
		tick(1)
		h.set_campaign_shield_visual(Vector2(200,300),96)
		if create_composition(3,5):
			await sample_composition("initial",.37)
			for i in 8:
				check(h.campaign_arcane_projectile(0,Vector2(140+i*12,280),Vector2(650,320),1,400,2,false,FIELD,false,0.0,-1),"actual projectile")
			h.campaign_lightning_field(Vector2(380,300))
			tick(1)
			for f in [0.0,.37,.83,1.0]:await sample_composition("mixed",f)
			var before:=work()
			await sample_composition("culled",.37,Rect2(0,0,20,20))
			await sample_composition("restored",.83)
			zoom_in()
			await sample_composition("zoom",.37)
			zoom_out()
			check(before[0]==work()[0] and before[1]==work()[1],"no new body upload across view/fraction")
			# Force an admission failure, then restore without duplicate routes.
			h.set_air_runs(false)
			check(not composition.present(.37,FIELD) and canvas.visible and not composition.visible and not composition.active,"diagnostic atomic fallback")
			var fallback:=await pixels()
			h.present(.37,true,FIELD,true)
			check(fallback==await pixels(),"fallback reference exact")
			h.set_air_runs(true)
			await sample_composition("fallback_restore",.37)
			# Fail after the first layer has accepted; the entire candidate
			# must disappear, not just the failing ring layer.
			check(composition.present(.37,FIELD),"pre partial failure")
			var bad_assets:Array[RID]=ring_assets.duplicate()
			bad_assets[0]=RID()
			composition._assets=bad_assets
			check(not composition.present(.37,FIELD) and composition.error=="rings" and canvas.visible and not composition.visible,"late layer atomic fallback")
			var late:=await pixels()
			h.present(.37,true,FIELD,true)
			check(late==await pixels(),"late fallback exact")
			composition._assets=ring_assets.duplicate()
			await sample_composition("late_restore",.37)
			# Exact HUD query, including edge, offscreen and negative cases.
			for hud in [Rect2(160,280,100,60),Rect2(0,0,1,1),Rect2(190,270,1,1),Rect2(0,0,900,700)]:
				for fraction in [0.0,.37,.83,1.0]:
					for camera in [FIELD,Rect2(0,0,1,1)]:
						h.set_hud_occlusion_rect(hud)
						h.present(fraction,true,camera,true)
						var expected:bool=h.is_hud_occluded()
						check(composition.present(fraction,camera),"HUD indexed admission")
						check(h.is_hud_occluded()==expected,"exact HUD occlusion")
			var hud_work:Dictionary=h.call("engine7_draw_statistics")
			check(hud_work.hud_queries>0 and hud_work.hud_cells>0,"spatial HUD query exercised")
			h.set_hud_occlusion_rect(Rect2())
			check(composition.present(.37,FIELD),"HUD clear")
			# No reference presentation across these ticks; fallback must
			# transfer the candidate's threat acquisition state.
			for j in 12:
				tick(1)
				check(composition.present(.37,FIELD),"continuous candidate tick")
			var candidate_pixels:=await pixels()
			composition._assets=bad_assets
			check(not composition.present(.37,FIELD),"continuous fallback")
			check(candidate_pixels==await pixels(),"continuous threat phase and composition retained")
			composition._assets=ring_assets.duplicate()
			await sample_composition("continuity_restore",.37)
			# Continue native combat while candidate is active, without a
			# reference present between ticks. Wait for a real mage cast.
			var found:=false
			for j in 900:
				tick(1)
				if not composition.present(.37,FIELD):
					check(false,"continuous composition "+composition.error);break
				var warning:Dictionary=h.call("engine7_warning_statistics")
				if warning.cast_gpu_rows>0 and warning.rows>0:
					found=true;break
			check(found,"actual mixed cast and directional warning")
			if found:
				check(h.campaign_arcane_projectile(0,Vector2(200,280),Vector2(650,320),1,400,2,false,FIELD,false,0.0,-1),"cast overlap projectile")
				tick(1)
				await sample_composition("all_layers",.37)
				zoom_in()
				await sample_composition("all_layers_zoom",.83)
				zoom_out()
			h.queue_command(1,1,1000,Vector2.RIGHT);tick(1)
			await sample_composition("fall",.37)
			tick(29)
			await sample_composition("grave",.83)
			clear_composition()
		else:h.shutdown()
	if setup(PackedVector2Array([Vector2(200,300),Vector2(360,300),Vector2(370,310)]),PackedFloat64Array([1,ROLE.CLERIC,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,98,1,1,0,ROLE.SKELETON,2,0,1,100,14,100,1,1])):
		if create_composition(1,2,true):
			tick(25)
			await sample_composition("individual_windup",.37,FIELD,true)
			tick(20)
			await sample_composition("individual_mixed",.83,FIELD,true)
			clear_composition()
		else:h.shutdown()
	check(composition_samples.size()==17,"complete composition samples")
	viewport.free()
	var evidence:=JSON.stringify({"complete":failures==0 and composition_samples.size()==17,"checks":checks,"failures":failures,"samples":composition_samples,"images_saved":0,"fps_certified":false})
	var file:=FileAccess.open("user://engine7_composition_gpu_probe.json",FileAccess.WRITE)
	if file==null or evidence.to_utf8_buffer().size()>32768:quit(1);return
	file.store_string(evidence);file.close()
	print("ENGINE7_COMPOSITION_GPU checks=",checks," failures=",failures)
	quit(int(failures>0))
