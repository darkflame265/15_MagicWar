extends "res://tests/engine7_info_resident_gpu_probe.gd"
var air_samples:Array=[]
func air_only()->void:
	for key in h.diagnostic_visible_canvas_items():
		for rid in h.diagnostic_visible_canvas_items()[key]:
			RenderingServer.canvas_item_set_visible(rid,key=="air")
func sample_air(label:String,f:float,view:Rect2=FIELD,visible:bool=true,kind:String="")->void:
	var checksum:String=h.statistics().checksum
	canvas.show();candidate.hide()
	h.present(f,true,view)
	air_only()
	var a:=await pixels()
	var aa:=await pixels()
	var rd:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	canvas.hide();candidate.show()
	var size:=BulletField.projectile_atlas().get_size()
	check(h.call("engine7_present_air",candidate.get_canvas_item(),size,f,view),"air publication "+label)
	var st:Dictionary=h.call("engine7_air_statistics")
	check(st.native_candidates==0 and st.native_visits==0,"no native air subset")
	var b:=await pixels()
	check(h.call("engine7_present_air",candidate.get_canvas_item(),size,f,view),"air repeated "+label)
	var bb:=await pixels()
	var gd:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var after:Dictionary=h.call("engine7_air_statistics")
	check(st.scans==after.scans and st.uploads==after.uploads and st.path_uploads==after.path_uploads and st.native_visits==after.native_visits and st.native_builds==after.native_builds,"unchanged frame retains air")
	canvas.show();candidate.hide()
	var aaa:=await pixels()
	check(a==aa and a==aaa,"reference stable "+label)
	check(b==bb,"candidate stable "+label)
	check(a==b,"exact air "+label)
	check(h.statistics().checksum==checksum,"immutable combat")
	check((a.count(0)!=a.size())==visible,"actual raster coverage "+label)
	if visible:check(rd>0 and gd>0,"actual draw coverage")
	if not kind.is_empty():
		if kind=="native":check(st.native_candidates>0,"actual native air subset")
		else:check(st.get(kind+"_rows",0)>0 and st.rows>0,"actual GPU "+kind)
	var changed:=0
	var maximum:=0
	var examples:Array=[]
	for i in range(0,a.size(),4):
		if a.slice(i,i+4)!=b.slice(i,i+4):
			if examples.size()<5:examples.append([int(i/4)%viewport.size.x,int(i/4/viewport.size.x),Array(a.slice(i,i+4)),Array(b.slice(i,i+4))])
			for k in 4:
				var d:=absi(int(a[i+k])-int(b[i+k]))
				if d>0:changed+=1;maximum=maxi(maximum,d)
	print("AIR_RESIDENT ",label," f=",f," delta=",changed," max=",maximum," gpu=",st.rows," native=",st.native_candidates," examples=",examples)
	air_samples.append({"case":label,"fraction":f,"exact":a==b,"reference_repeat":a==aa and a==aaa,"candidate_repeat":b==bb,"reference_sha256":sha(a),"candidate_sha256":sha(b),"changed_channels":changed,"max_delta":maximum,"rows":st.rows,"native_candidates":st.native_candidates,"native_visits":st.native_visits,"scans":st.scans,"uploads":st.uploads,"path_uploads":st.path_uploads,"draws_reference":rd,"draws_gpu":gd,"kind":kind})
func zoom_in()->void:
	canvas.scale=Vector2.ONE*.75;candidate.scale=canvas.scale
	canvas.position=Vector2(.37,.83);candidate.position=canvas.position
func zoom_out()->void:
	canvas.scale=Vector2.ONE;candidate.scale=canvas.scale
	canvas.position=Vector2.ZERO;candidate.position=Vector2.ZERO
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
	if setup(PackedVector2Array([Vector2(220,300)]),PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1])):
		h.campaign_player_init(Vector2(80,300),30,14)
		check(h.campaign_arcane_projectile(0,Vector2(180,300),Vector2(420,300),2,1280,1,false,FIELD,true),"actual sigil")
		tick(18)
		check(present().fx_status_marks==1,"actual moving slow")
		for f in [0.0,.37,.83,1.0]:await sample_air("slow",f,FIELD,true,"slow")
		var before:Dictionary=h.call("engine7_air_statistics")
		await sample_air("slow_cull",.37,Rect2(0,0,1,1),false,"slow")
		zoom_in()
		await sample_air("slow_zoom",.37,FIELD,true,"slow")
		zoom_out()
		var after:Dictionary=h.call("engine7_air_statistics")
		check(after.uploads==before.uploads and after.path_uploads==before.path_uploads and after.scans==before.scans and after.native_visits==0,"slow same tick no CPU or uploads")
		tick(30)
		await sample_air("slow_expired",.37,FIELD,false)
		check(h.campaign_lightning_field(h.campaign_unit(1)[1]),"actual lightning")
		tick(1)
		check(present().fx_status_marks>0,"actual native stun")
		for f in [.37,.83]:await sample_air("stun",f,FIELD,true,"stun")
		zoom_in()
		await sample_air("stun_zoom",.37,FIELD,true,"stun")
		zoom_out()
		tick(61)
		await sample_air("stun_expired",.37,FIELD,false)
		h.shutdown()
		check(h.call("engine7_air_statistics").snapshot_tick==-1,"air release")
	if setup(PackedVector2Array([Vector2(200,300),Vector2(360,300)]),PackedFloat64Array([1,ROLE.CLERIC,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,98,1,1])):
		tick(25)
		await sample_air("heal_windup",.37,FIELD,true,"support")
		tick(20)
		check(present().fx_heal_beams==1,"actual treatment")
		await sample_air("heal_beam",.37,FIELD,true,"support")
		await sample_air("heal_beam",.83,FIELD,true,"support")
		check(h.call("engine7_air_statistics").native_candidates==0,"support no native subset")
		zoom_in()
		await sample_air("heal_beam_zoom",.37,FIELD,true,"support")
		zoom_out()
		await sample_air("heal_beam_cull",.37,Rect2(0,0,1,1),true,"support")
		tick(40)
		check(present().fx_heal_bursts==1,"actual heal completion")
		for f in [.37,.83]:await sample_air("heal_burst",f,FIELD,true,"heal")
		zoom_in()
		await sample_air("heal_zoom",.37,FIELD,true,"heal")
		zoom_out()
		tick(200)
		await sample_air("heal_expired",.37,FIELD,false)
		h.shutdown()
	if setup(PackedVector2Array([Vector2(200,300),Vector2(300,300),Vector2(260,360),Vector2(200,420)]),PackedFloat64Array([0,ROLE.CLERIC,0,0,1,100,14,100,1,1,0,ROLE.SKELETON,1,0,1,10,14,10,1,1,0,ROLE.SHIELD,2,0,0,10,14,10,1,1,0,ROLE.SKELETON,3,0,1,10,14,0,0,1])):
		h.campaign_player_init(Vector2(300,300),30,14)
		h.queue_command(1,2,100,Vector2.RIGHT);h.queue_command(1,3,100,Vector2.RIGHT)
		tick(45)
		check(present().fx_priest_casts==1,"actual resurrection windup")
		await sample_air("priest_windup",.37,FIELD,true,"support")
		var found_flight:=false
		for i in 25:
			var state:Array=h.campaign_support_visual(1)
			if state[4]==2 and state[1]>state[5] and state[1]-state[5]<.22:
				found_flight=true;break
			tick(1)
		check(found_flight,"actual resurrection flight")
		for f in [0.0,.37,.83,1.0]:await sample_air("priest_flight",f,FIELD,true,"support")
		zoom_in()
		await sample_air("priest_zoom",.37,FIELD,true,"support")
		zoom_out()
		check(h.call("engine7_air_statistics").native_candidates==0,"priest no native subset")
		h.shutdown()
	if setup(PackedVector2Array([Vector2(400,300),Vector2(443,300),Vector2(444,323),Vector2(348,300)]),PackedFloat64Array([0,ROLE.GIANT_SKELETON,0,0,1,80,26,80,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1,1,ROLE.RANGED,3,0,0,100,14,100,1,1])):
		h.campaign_lightning_field(Vector2(400,300))
		tick(31)
		check(present().fx_giant_sweep==1,"actual sweep")
		for f in [.37,.83]:await sample_air("sweep",f,FIELD,true,"sweep")
		zoom_in()
		await sample_air("sweep_zoom",.37,FIELD,true,"sweep")
		zoom_out()
		h.queue_command(1,1,1000,Vector2.RIGHT)
		tick(1)
		check(present().fx_fall_dust>0,"actual fall")
		for f in [.37,.83]:await sample_air("fall",f,FIELD,true,"fall")
		zoom_in()
		await sample_air("fall_zoom",.37,FIELD,true,"fall")
		zoom_out()
		tick(30)
		await sample_air("fall_expired",.37,FIELD,false)
		h.shutdown()
	if setup(PackedVector2Array([Vector2(200,300)]),PackedFloat64Array([1,ROLE.MAGE,0,0,0,100,14,100,1,1])):
		h.campaign_player_init(Vector2(500,300),100,14)
		h.configure_terrain(PackedVector2Array(),true,true,true)
		check(h.campaign_set_mage_projectiles(true),"actual mage spell")
		var found:=false
		for i in 900:
			tick(1)
			if i%5==4 and is_finite(h.campaign_ranged_state(1)[3]) and present().fx_mage_charges==1:
				found=true;break
		check(found,"actual mage charge")
		await sample_air("mage",.37,FIELD,true,"mage")
		await sample_air("mage",.83,FIELD,true,"mage")
		check(h.call("engine7_air_statistics").native_candidates==0,"mage no native subset")
		zoom_in()
		await sample_air("mage_zoom",.37,FIELD,true,"mage")
		zoom_out()
		tick(5)
		await sample_air("mage_progress",.83,FIELD,true,"mage")
		h.shutdown()
	if setup(PackedVector2Array([Vector2(300,300),Vector2(540,300)]),PackedFloat64Array([1,ROLE.CLERIC,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,98,1,1])):
		h.campaign_player_init(Vector2(100,300),100,14)
		h.queue_command(1,1,10,Vector2.RIGHT)
		tick(1)
		check(h.campaign_support_visual(1)[6]>h.campaign_support_visual(1)[5],"actual priest escape")
		for f in [.37,.83]:await sample_air("escape",f,FIELD,true,"escape")
		zoom_in()
		await sample_air("escape_zoom",.37,FIELD,true,"escape")
		zoom_out()
		h.shutdown()
	if setup(PackedVector2Array([Vector2(120,300),Vector2(145,310)]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])):
		h.campaign_player_init(Vector2(500,300),1000,14)
		h.campaign_lightning_field(Vector2(145,310))
		tick(1)
		check(present().fx_status_marks>0,"actual mixed weapon and stun")
		await sample_air("weapon_mixed",.37,FIELD,true,"stun")
		await sample_air("weapon_mixed",.83,FIELD,true,"weapon")
		zoom_in()
		await sample_air("weapon_zoom",.37,FIELD,true,"stun")
		zoom_out()
		h.shutdown()
	if setup(PackedVector2Array([Vector2(200,500)]),PackedFloat64Array([1,ROLE.WARRIOR,0,0,0,12,14,12,1,1])):
		h.configure_terrain(PackedVector2Array(),true,true,true)
		h.campaign_player_init(Vector2(320,500),100,14)
		var player:=Vector2(320,500)
		var started:=false
		var dashed:=false
		for i in 90:
			player.x+=380.0/60.0
			h.campaign_player_body(player,14,false)
			tick(1)
			var pose:Array=h.campaign_special_visual(1)
			if pose[0]==6 and pose[5] and not started:
				started=true
				await sample_air("sword_warning",.37,FIELD,true,"weapon")
				zoom_in()
				await sample_air("sword_warning_zoom",.83,FIELD,true,"weapon")
				zoom_out()
			if pose[0]==7 and not dashed:
				dashed=true
				await sample_air("sword_dash",.37,FIELD,true,"weapon")
				zoom_in()
				await sample_air("sword_dash_zoom",.83,FIELD,true,"weapon")
				zoom_out()
				break
		check(started and dashed,"actual sword warning and dash")
		h.shutdown()
	if setup(PackedVector2Array([Vector2(120,300)]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1])):
		h.campaign_player_init(Vector2(170,300),1000,14)
		tick(61)
		var pos:Vector2=h.campaign_unit(1)[1]
		h.campaign_player_body(pos+Vector2(125,0),14,false)
		for i in 30:
			tick(1)
			if h.campaign_special_visual(1)[0]==5:break
		check(h.campaign_special_visual(1)[0]==5,"actual knight dash")
		await sample_air("knight_dash",.37,FIELD,true,"weapon")
		zoom_in()
		await sample_air("knight_dash_zoom",.83,FIELD,true,"weapon")
		zoom_out()
		h.shutdown()
	if setup(PackedVector2Array([Vector2(300,400)]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1])):
		h.configure_terrain(PackedVector2Array(),true,true,true)
		h.campaign_player_init(Vector2(350,400),1000,14)
		var thrust:=false
		var thrust_release:=false
		for i in 90:
			tick(1)
			var mode:int=h.campaign_special_visual(1)[0]
			if mode==2 and not thrust:
				thrust=true
				await sample_air("knight_thrust",.37,FIELD,true,"weapon")
			if mode==4 and not thrust_release:
				thrust_release=true
				await sample_air("knight_thrust_release",.83,FIELD,true,"weapon")
			if thrust_release and mode==0:break
		var whirl:=false
		var spin:=false
		for i in 90:
			var at:Vector2=h.campaign_unit(1)[1]
			h.campaign_player_body(at+Vector2(55,0),14,false)
			tick(1)
			var mode:int=h.campaign_special_visual(1)[0]
			if mode==1 and not whirl:
				whirl=true
				await sample_air("knight_whirl",.37,FIELD,true,"weapon")
			if mode==3 and not spin:
				spin=true
				# The first spin tick can contain a degenerate partial arc.
				await sample_air("knight_spin_entry",.37,FIELD,true,"weapon")
				tick(2)
				check(h.campaign_special_visual(1)[0]==3,"actual spin remains active")
				await sample_air("knight_spin",.83,FIELD,true,"weapon")
				zoom_in()
				await sample_air("knight_spin_zoom",.37,FIELD,true,"weapon")
				zoom_out()
				break
		check(thrust and thrust_release and whirl and spin,"actual knight special phases")
		h.shutdown()
	if setup(PackedVector2Array([Vector2(200,500),Vector2(320,500),Vector2(348,500),Vector2(280,518)]),PackedFloat64Array([0,ROLE.WARRIOR,0,0,1,6,14,6,1,1,1,ROLE.TRAVELER,1,0,0,100,14,100,1,1,1,ROLE.TRAVELER,2,0,0,100,14,100,1,1,0,ROLE.TRAVELER,3,0,1,100,14,100,1,1])):
		h.configure_terrain(PackedVector2Array(),true,true,true)
		h.campaign_player_init(Vector2(350,500),100,14)
		var started:=false
		var dashed:=false
		for i in 100:
			tick(1)
			var mode:int=h.campaign_special_visual(1)[0]
			if mode==6 and not started:
				started=true
				await sample_air("ally_warning",.37,FIELD,true,"weapon")
			if mode==7 and not dashed:
				dashed=true
				await sample_air("ally_dash",.83,FIELD,true,"weapon")
				break
		check(started and dashed,"actual allied charge")
		h.shutdown()
	check(air_samples.size()==57,"complete air samples")
	viewport.free()
	var evidence:=JSON.stringify({"complete":failures==0 and air_samples.size()==57,"checks":checks,"failures":failures,"samples":air_samples,"images_saved":0,"fps_certified":false})
	var file:=FileAccess.open("user://engine7_air_gpu_probe.json",FileAccess.WRITE)
	if file==null or evidence.to_utf8_buffer().size()>32768:quit(1);return
	file.store_string(evidence);file.close()
	print("ENGINE7_AIR_GPU checks=",checks," failures=",failures)
	quit(int(failures>0))
