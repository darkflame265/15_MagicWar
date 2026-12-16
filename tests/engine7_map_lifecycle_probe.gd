
extends "res://tests/engine7_campaign_route_probe.gd"
# Exercise actual entry transitions without manually stopping the previous
# renderer. Weak references must expire for the previous native owner,
# host, reference canvas, resident composition, and body renderer.
var previous:Array[WeakRef]=[]
var visits:Array=[]
func expired()->bool:
	for ref in previous:
		if ref.get_ref()!=null:return false
	return true
func run()->void:
	if DisplayServer.get_name()=="headless" or not "--engine7-resident" in OS.get_cmdline_user_args():quit(2);return
	set_physics_interpolation_enabled(false)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	Engine.max_fps=60
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false);a.set_physics_process(false)
	a._campaign_unlocks=BattleUnlocks.new();a._campaign_unlocks.saves_enabled=false
	if not check_route(a._development_maps!=null,"actual F10 menu"):a.free();quit(1);return
	for cycle in 2:
		for loc in Route.ORDER:
			for practice in [false,true]:
				setup_mode(a,loc,practice)
				a._begin_entry_combat()
				for i in 720:
					if is_instance_valid(a._engine6) or a._engine6_failed:break
					ticks(a,1)
				if not check_route(is_instance_valid(a._engine6),"native start"):continue
				ticks(a,20)
				var owner=a._engine6
				var checksum:String=owner.statistics().checksum
				for fraction in [.25,.75]:
					owner.present(fraction,Rect2(),true)
					check(owner.statistics().engine7_resident_active,"resident active")
					await RenderingServer.frame_post_draw
				await process_frame
				await process_frame
				var prior_released:=expired()
				check(prior_released,"previous native renderer owners freed")
				check(owner.statistics().checksum==checksum and owner.statistics().legacy_ai_ticks==0,"immutable single simulation")
				var stats:Dictionary=owner.statistics()
				check(stats.engine7_resident_fallback_frames==0,"no fallback")
				previous=[weakref(owner),weakref(owner.host),weakref(owner._resident_reference),weakref(owner._resident),weakref(owner._resident._body)]
				var sample:={"cycle":cycle,"location":loc,"practice":practice,"checksum":checksum,"previous_released":prior_released,"fallbacks":stats.engine7_resident_fallback_frames,"video_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)}
				if cycle==1 and visits.size()>=14:check(checksum==visits[visits.size()-14].checksum,"matched independent map visit")
				visits.append(sample)
				print("ENGINE7_MAP_LIFETIME ",JSON.stringify(sample))
	a.free()
	await process_frame
	await process_frame
	var final_released:=expired()
	check(final_released,"last map renderer owners freed")
	check(visits.size()==Route.ORDER.size()*4,"all 28 map visits")
	var data:=JSON.stringify({"complete":failures==0,"checks":checks,"failures":failures,"samples":visits,"final_released":final_released,"fps_certified":false,"production_activated":false})
	var file:=FileAccess.open("user://engine7_map_lifecycle_probe.json",FileAccess.WRITE)
	if file==null or data.to_utf8_buffer().size()>32768:quit(1);return
	file.store_string(data);file.close()
	print("ENGINE7_MAP_LIFECYCLE checks=",checks," failures=",failures)
	quit(int(failures>0))
