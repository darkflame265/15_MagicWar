extends "res://tests/engine6_unit_fx_test.gd"
# Diagnostic actual roster, identical native snapshot and interpolation.
# Never certify a different image as exact.
func sample(label:String,view:=FIELD,fraction:=.37) -> void:
	var state:String=h.statistics().checksum
	var images:Array[PackedByteArray]=[]
	var calls:Array=[]
	for enabled in [false,false,true,true,false]:
		h.set_gpu_info(enabled)
		h.present(fraction,true,view)
		for i in 3:await RenderingServer.frame_post_draw
		images.append(viewport.get_texture().get_image().get_data())
		calls.append(RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		check(h.statistics().checksum==state,"state "+label)
	check(images[0]==images[1] and images[0]==images[4],"reference repeat "+label)
	check(images[2]==images[3],"candidate repeat "+label)
	var changed:=0
	var max_delta:=0
	for i in images[0].size():
		var delta:=absi(int(images[0][i])-int(images[2][i]))
		if delta>0:changed+=1
		max_delta=maxi(max_delta,delta)
	print("GPU_INFO_RASTER ",JSON.stringify({"label":label,"calls":calls,"changed_channels":changed,"max_delta":max_delta}))
	check(images[0]==images[2],"exact raster "+label)
	if changed>0:
		for i in [0,2]:
			var img:=Image.create_from_data(viewport.size.x,viewport.size.y,false,Image.FORMAT_RGBA8,images[i])
			img.save_png("user://gpu_info_"+label+"_"+str(i)+".png")

func run()->void:
	rendered=DisplayServer.get_name()!="headless"
	if not rendered:quit(2);return
	set_physics_interpolation_enabled(false)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	Engine.max_fps=120
	viewport=SubViewport.new()
	viewport.world_2d=World2D.new()
	viewport.size=Vector2i(900,700)
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas=Node2D.new()
	viewport.add_child(canvas)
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
		check(h.campaign_set_mage_projectiles(true),"actual cooldown")
		for advance in [1,20,50,90]:
			tick(advance)
			check(present().fx_cooldown_rings>0,"visible cooldown")
			await sample(str(advance))
		h.queue_command(1,1,25,Vector2.RIGHT)
		h.queue_command(1,2,60,Vector2.LEFT)
		tick(1)
		var damaged:=present()
		print("GPU_INFO_DAMAGE_COVERAGE ",damaged.fx_health_bars," ",damaged.fx_danger_bars," ",damaged.fx_cooldown_rings)
		check(damaged.fx_health_bars>=1 and damaged.fx_cooldown_rings>0,"mixed HP and cooldown coverage")
		await sample("damage",FIELD,.83)
		await sample("culled",Rect2(0,0,1,1))
		await sample("restored",FIELD)
		canvas.scale=Vector2.ONE*.75
		canvas.position=Vector2(.37,.83)
		await sample("zoom")
		var stats:=h.work_statistics()
		print("GPU_INFO_WORK ",JSON.stringify(stats))
		check(stats.gpu_info_frames>0 and stats.gpu_info_style_builds>0 and not h.statistics().fx_gpu_info_failed,"GPU path exercised")
		h.shutdown()
	canvas.scale=Vector2.ONE
	canvas.position=Vector2.ZERO
	# Existing authored danger fixture: two actual hits, not injected timers.
	if setup(PackedVector2Array([Vector2(180,300),Vector2(480,300)]),PackedFloat64Array([0,ROLE.SHIELD,0,0,1,100,14,100,1,1,0,ROLE.SHIELD,1,0,1,100,14,100,1,1])):
		tick(1)
		h.queue_command(1,1,10,Vector2.RIGHT)
		tick(1)
		h.queue_command(1,1,10,Vector2.RIGHT)
		tick(1)
		check(h.campaign_unit(1)[4]==80.0 and present().fx_danger_bars==1,"actual danger HP outline")
		await sample("danger",FIELD,.83)
		h.shutdown()
	viewport.free()
	print("GPU_INFO_DONE checks=",checks," failures=",failures)
	quit(int(failures>0))
