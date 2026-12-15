extends "res://tests/engine6_unit_fx_test.gd"
# Real skill cooldowns; rebuild identical local slot geometry in both modes.
func rebuild(enabled:bool,fraction:float)->void:
	h.set_info_background_reuse(enabled)
	h.set_info_stroke_batch(false)
	h.present(fraction,true,FIELD)
	h.set_info_stroke_batch(true)

func raster()->PackedByteArray:
	for j in 3:await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image().get_data()

func run()->void:
	rendered=DisplayServer.get_name()!="headless"
	set_physics_interpolation_enabled(false)
	viewport=SubViewport.new()
	viewport.world_2d=World2D.new()
	viewport.size=Vector2i(900,700)
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas=Node2D.new()
	viewport.add_child(canvas)
	for atlas:Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	if rendered:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
		Engine.max_fps=0
	var points:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in 32:
		points.append(Vector2(100+(i%8)*82,100+int(i/8)*100))
		meta.append_array(PackedFloat64Array([1,ROLE.MAGE if i%2==0 else ROLE.WARRIOR,i,0,0,100,14,100,1,1]))
	if not setup(points,meta):viewport.free();quit(1);return
	h.campaign_player_init(Vector2(800,550),10000,14)
	h.configure_terrain(PackedVector2Array(),true,true,true)
	check(h.campaign_set_mage_projectiles(true),"real mage cooldowns enabled")
	for advance in [1,20,50,90]:
		tick(advance)
		var checksum:String=h.statistics().checksum
		check(present().fx_cooldown_rings>0,"visible real cooldown")
		for fraction in [.37,.83]:
			var original:PackedByteArray
			for enabled in [false,false,true,false]:
				rebuild(enabled,fraction)
				h.present(fraction,true,FIELD)
				check(h.statistics().checksum==checksum,"same simulation")
				if rendered:
					var img:=await raster()
					if original.is_empty():original=img
					else:check(original==img,"exact regenerated cooldown raster")
	var totals:Array=[{},{}]
	var times:Array=[PackedFloat64Array(),PackedFloat64Array()]
	for t in 80:
		tick(1)
		var checksum:String=h.statistics().checksum
		for k in 2:
			var mode:int=(t+k)%2
			rebuild(mode==1,.5)
			h.set_work_profiling(true)
			var old:Dictionary=h.work_statistics()
			var stamp:=Time.get_ticks_usec()
			h.present(.5,true,FIELD)
			times[mode].append(float(Time.get_ticks_usec()-stamp))
			var next:Dictionary=h.work_statistics()
			h.set_work_profiling(false)
			for key in ["present_cycles","render_draw_commands","render_triangle_vertices","render_triangle_indices","info_background_hits"]:
				totals[mode][key]=int(totals[mode].get(key,0))+int(next[key])-int(old[key])
		check(h.statistics().checksum==checksum,"matched active tick")
	for key in ["render_draw_commands","render_triangle_vertices","render_triangle_indices"]:
		check(totals[0][key]==totals[1][key],"identical work "+key)
	check(totals[1].info_background_hits>0 and totals[0].info_background_hits==0,"fixed background actually reused")
	print("INFO_BACKGROUND_WORK ",JSON.stringify({"work":totals,"times_usec":[Array(times[0]),Array(times[1])]}))
	h.shutdown()
	viewport.free()
	print("INFO_BACKGROUND_TEST checks=",checks," failures=",failures," rendered=",rendered)
	quit(int(failures>0))
