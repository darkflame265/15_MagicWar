extends "res://tests/engine6_unit_fx_test.gd"
func compare_info(label:String) -> void:
	var checksums: String=h.statistics().checksum
	var original: PackedByteArray
	var calls: Array=[]
	for enabled in [false,true]:
		h.set_present_storage_optimizations(enabled)
		h.present(.37,true,FIELD)
		for j in 3:await RenderingServer.frame_post_draw
		var img:=viewport.get_texture().get_image().get_data()
		calls.append(RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		check(h.statistics().checksum==checksums,"same native state "+label)
		if not enabled:original=img
		else:
			var changed:=0
			var max_delta:=0
			for i in original.size():
				var delta:=absi(int(original[i])-int(img[i]))
				if delta>0:changed+=1
				max_delta=maxi(max_delta,delta)
			print("PRESENT_STORAGE ",label," calls=",calls," changed=",changed," max=",max_delta)
			check(original==img,"pixel exact "+label)
			check(calls[1]==calls[0],"same calls "+label)
func run() -> void:
	rendered=DisplayServer.get_name()!="headless"
	if not rendered:quit(2);return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	Engine.max_fps=120
	viewport=SubViewport.new()
	viewport.size=Vector2i(900,700)
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas=Node2D.new()
	viewport.add_child(canvas)
	for atlas: Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	if setup(PackedVector2Array([Vector2(200,300),Vector2(240,330),Vector2(280,270)]),PackedFloat64Array([1,ROLE.MAGE,0,0,0,100,14,100,1,1,1,ROLE.MAGE,1,0,0,100,14,100,1,1,1,ROLE.WARRIOR,2,0,0,100,14,100,1,1])):
		h.campaign_player_init(Vector2(500,300),10000,14)
		h.configure_terrain(PackedVector2Array(),true,true,true)
		check(h.campaign_set_mage_projectiles(true),"current mage projectiles")
		for t in [1,20,50,90]:
			tick(t)
			check(present().fx_cooldown_rings>0,"active cooldown "+str(t))
			await compare_info(str(t))
		var costs: Array=[{},{}]
		for i in 120:
			tick(1)
			for j in 2:
				var mode: int=(i+j)%2
				h.set_present_storage_optimizations(mode==1)
				h.set_work_profiling(true)
				var before: Dictionary=h.work_statistics()
				for f in 4:h.present(float(f)*.25,true,FIELD)
				var after: Dictionary=h.work_statistics()
				h.set_work_profiling(false)
				for key in ["present_cycles","present_cycle_samples","render_draw_commands","render_triangle_vertices","render_triangle_indices","basis_hits","basis_builds"]:
					costs[mode][key]=int(costs[mode].get(key,0))+int(after[key])-int(before[key])
		print("PRESENT_STORAGE_COST ",JSON.stringify(costs))
		check(costs[1].basis_hits>0,"basis reuse exercised")
		canvas.scale=Vector2.ONE*.75
		canvas.position=Vector2(.37,.83)
		await compare_info("zoom fractional")
		h.shutdown()
	viewport.free()
	print("PRESENT_STORAGE_TEST checks=",checks," failures=",failures)
	quit(int(failures>0))
