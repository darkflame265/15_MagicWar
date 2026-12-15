extends "res://tests/engine6_isolated_native_profile.gd"
# The same native-only SubViewport and explicit fractions as the established
# raster fixture. Includes every authored map and dense500/dense1000.
var total_hp:=0
var total_danger:=0
var total_cooldowns:=0
var total_gpu:=0
func audit(label:String,batch:bool)->void:
	var h:IndependentBattleHost=a._engine6.host
	isolated=SubViewport.new()
	isolated.size=Vector2i(2560,1440)
	isolated.world_2d=World2D.new()
	isolated.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(isolated)
	native_canvas=Node2D.new()
	native_canvas.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	isolated.add_child(native_canvas)
	var view:Rect2=a._view_bounds()
	native_canvas.scale=Vector2(isolated.size)/view.size
	native_canvas.position=-view.position*native_canvas.scale
	RenderingServer.viewport_set_measure_render_time(isolated.get_viewport_rid(),true)
	var parent:RID=h.diagnostic_move_render_root(native_canvas.get_canvas_item())
	check(parent.is_valid(),"native root moved")
	a.hide()
	var results:Array=[]
	for advance in [0,30,90]:
		ticks(advance)
		for fraction in [.37,.83]:
			var state:String=h.statistics().checksum
			var images:Array[PackedByteArray]=[]
			var calls:Array=[]
			var ref:Array=[]
			for enabled in [false,false,true,false]:
				h.set_gpu_info(enabled)
				var gpu_before:int=h.work_statistics().gpu_info_frames
				h.present(fraction,true,view,batch)
				images.append(await capture_native())
				var st:Dictionary=h.statistics()
				var counts:Array=[st.fx_health_bars,st.fx_danger_bars,st.fx_cooldown_rings,st.presented_bodies,st.culled_bodies]
				check(not st.fx_gpu_info_failed,"GPU submission "+label)
				if enabled and st.fx_info_visible>0:
					check(h.work_statistics().gpu_info_frames==gpu_before+1,"actual GPU coverage "+label)
				if ref.is_empty():ref=counts
				else:check(counts==ref,"equal coverage "+label)
				check(st.checksum==state,"same simulation "+label)
				calls.append(RenderingServer.viewport_get_render_info(isolated.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
			var repeat:bool=images[0]==images[1] and images[1]==images[3]
			var exact:bool=images[1]==images[2]
			check(repeat,"reference repeat "+label)
			check(exact,"GPU exact raster "+label+" "+str(advance)+" "+str(fraction))
			if not exact:
				var im:=Image.create_from_data(isolated.size.x,isolated.size.y,false,Image.FORMAT_RGBA8,images[1])
				im.save_png("user://gpu_map_"+label+"_"+str(advance)+"_"+str(fraction)+"_ref.png")
				im=Image.create_from_data(isolated.size.x,isolated.size.y,false,Image.FORMAT_RGBA8,images[2])
				im.save_png("user://gpu_map_"+label+"_"+str(advance)+"_"+str(fraction)+"_gpu.png")
			total_hp+=int(ref[0])
			total_danger+=int(ref[1])
			total_cooldowns+=int(ref[2])
			results.append({"advance":advance,"fraction":fraction,"coverage":ref,"calls":calls,"exact":exact,"repeat":repeat})
	var st:=h.work_statistics()
	total_gpu+=int(st.gpu_info_frames)
	h.set_gpu_info(false)
	h.present(.5,true,view,batch)
	h.diagnostic_move_render_root(parent)
	a.show()
	isolated.free()
	var row:Dictionary={"label":label,"samples":results,"gpu_frames":st.gpu_info_frames,"gpu_style_builds":st.gpu_info_style_builds,"gpu_texture_bytes":st.gpu_info_texture_bytes}
	pairs.append(row)
	print("GPU_INFO_MAP ",JSON.stringify(row))
	print("GPU_INFO_COVERAGE hp=",total_hp," danger=",total_danger," cooldown=",total_cooldowns," gpu_frames=",total_gpu)
