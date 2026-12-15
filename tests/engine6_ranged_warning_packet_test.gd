extends "res://tests/engine6_unit_fx_test.gd"
# Isolated native canvas: no HUD, camera tween, or script effect clocks.
func compare(label: String, view: Rect2, fraction: float, limit: int) -> void:
	h.set_ranged_warning_limit(limit)
	h.set_fx_geometry_trace(true)
	var trace: PackedByteArray
	var pixels_before: PackedByteArray
	var checksum: String=h.statistics().checksum
	for enabled in [false,true]:
		h.set_ranged_warning_packet_reuse(enabled)
		h.present(fraction,true,view)
		var value:=var_to_bytes(h.fx_geometry_trace()[2])
		if not enabled:trace=value
		else:check(trace==value,"exact warning commands "+label)
		if rendered:
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var im:=viewport.get_texture().get_image().get_data()
			if not enabled:pixels_before=im
			else:check(pixels_before==im,"native canvas pixels "+label)
		check(h.statistics().checksum==checksum,"immutable snapshot "+label)
	h.set_fx_geometry_trace(false)

func run() -> void:
	rendered=DisplayServer.get_name()!="headless"
	viewport=SubViewport.new()
	viewport.size=Vector2i(900,700)
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas=Node2D.new()
	viewport.add_child(canvas)
	for atlas: Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:
		atlases.append(atlas.get_rid())
	if rendered:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
		Engine.max_fps=120
	var positions:=PackedVector2Array([Vector2(200,300),Vector2(200,350),Vector2(200,250),Vector2(250,300)])
	var meta:=PackedFloat64Array()
	for i in positions.size():meta.append_array(PackedFloat64Array([1,ROLE.MAGE,i,0,0,100,14,100,1,1]))
	if not setup(positions,meta):
		viewport.free()
		quit(1)
		return
	h.campaign_player_init(Vector2(500,300),10000,14)
	h.configure_terrain(PackedVector2Array(),true,true,true)
	check(h.campaign_set_mage_projectiles(true),"actual mage projectiles")
	var active:=false
	for i in 900:
		tick(1)
		h.present(.5,true,FIELD)
		if int(h.statistics().fx_warning_packet_vertices)>0:
			active=true
			break
	check(active,"real ranged warning geometry produced")
	if active:
		await compare("full",FIELD,.37,4)
		await compare("interpolated",FIELD,.83,4)
		await compare("limit one",FIELD,.37,1)
		await compare("limit zero",FIELD,.83,0)
		await compare("view outside",Rect2(0,0,40,40),.37,4)
		await compare("view restored",FIELD,.83,4)
		h.set_ranged_warning_limit(4)
		var totals: Array=[{},{}]
		for enabled in [false,true,true,false]:
			h.set_ranged_warning_packet_reuse(enabled)
			h.present(.5,true,FIELD)
			h.set_work_profiling(true)
			var w0: Dictionary=h.work_statistics()
			var s0: Dictionary=h.statistics()
			for i in 240:h.present(float(i%4)*.25,true,FIELD)
			var w1: Dictionary=h.work_statistics()
			var s1: Dictionary=h.statistics()
			h.set_work_profiling(false)
			var idx:=int(enabled)
			for key in ["present_cycles","present_cycle_samples","render_draw_commands","render_clears","render_lines","render_polylines"]:
				totals[idx][key]=int(totals[idx].get(key,0))+int(w1[key])-int(w0[key])
			for key in ["fx_warning_packet_builds","fx_warning_packet_hits","fx_warning_packet_vertices"]:
				totals[idx][key]=int(totals[idx].get(key,0))+int(s1[key])-int(s0[key])
			check(s1.checksum==s0.checksum,"fixed native work immutable")
		print("WARNING_PACKET_COST ",JSON.stringify(totals))
		check(totals[0].fx_warning_packet_builds==480 and totals[1].fx_warning_packet_builds==0 and totals[1].fx_warning_packet_hits==480,"unchanged warning packet retained")
		check(totals[0].fx_warning_packet_vertices>0 and totals[1].fx_warning_packet_vertices==0,"no repeated vertex generation")
		check(totals[0].render_draw_commands==totals[1].render_draw_commands and totals[0].render_lines==totals[1].render_lines,"same render submission work")
		# Key must change when view, limit or published tick changes.
		h.set_ranged_warning_packet_reuse(true)
		h.present(.5,true,FIELD)
		var before: int=h.statistics().fx_warning_packet_builds
		h.present(.5,true,Rect2(0,0,40,40))
		h.set_ranged_warning_limit(0)
		h.present(.5,true,Rect2(0,0,40,40))
		tick(1)
		h.present(.5,true,Rect2(0,0,40,40))
		check(int(h.statistics().fx_warning_packet_builds)-before==3,"view limit tick invalidate")
		await compare("next tick",FIELD,.5,4)
	h.shutdown()
	viewport.free()
	print("RANGED_WARNING_PACKET checks=",checks," failures=",failures," rendered=",rendered)
	quit(int(failures>0))
