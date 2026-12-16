extends "res://tests/engine6_campaign_practice_parity_test.gd"
var route_samples:Array=[]
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	var reference_mode:bool="--engine6-renderer" in OS.get_cmdline_user_args()
	set_physics_interpolation_enabled(false)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	Engine.max_fps=60
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false);a.set_physics_process(false)
	a._campaign_unlocks=BattleUnlocks.new();a._campaign_unlocks.saves_enabled=false
	if not check_route(a._development_maps!=null,"actual F10 menu"):a.free();quit(1);return
	for loc in Route.ORDER:
		for practice in [false,true]:
			setup_mode(a,loc,practice)
			a._begin_entry_combat()
			for i in 720:
				if is_instance_valid(a._engine6) or a._engine6_failed:break
				ticks(a,1)
			if not check_route(is_instance_valid(a._engine6),"native start"):
				continue
			ticks(a,20)
			var owner=a._engine6
			var checksum:String=owner.statistics().checksum
			var hud:=Rect2(a.bodies[0]-Vector2(30,30),Vector2(60,60))
			owner.host.set_hud_occlusion_rect(hud)
			# Exercise both real body modes and verify external actors are
			# never parented under either hidden renderer root.
			for batch in [false,true]:
				owner.present(.37,Rect2(),batch)
				var stats:Dictionary=owner.statistics()
				if reference_mode:
					check(not stats.get("engine7_resident_requested",false) and not is_instance_valid(owner._resident) and not is_instance_valid(owner._resident_reference),"explicit reference renderer")
					check(owner.visible and a.visible,"reference parent remains visible")
					continue
				check(stats.get("engine7_resident_requested",false) and stats.get("engine7_resident_active",false),"shared default admitted "+str(loc)+" "+str(practice)+" "+str(batch)+" "+str(stats.get("engine7_resident_error","")))
				var expected:bool=owner.host.is_hud_occluded()
				check(is_instance_valid(owner._resident_reference) and not owner._resident_reference.visible and owner._resident.visible,"exclusive route visibility")
				check(owner.visible and a.visible,"external parent remains visible")
				owner._resident.fallback(.37,Rect2(),"test")
				check(owner.host.is_hud_occluded()==expected,"actual HUD parity")
				check(owner._resident_reference.visible and not owner._resident.visible,"reference restored")
				owner.present(.83,Rect2(),batch)
				check(owner.statistics().engine7_resident_active,"readmission")
			check(owner.statistics().checksum==checksum and owner.statistics().legacy_ai_ticks==0,"simulation owner unchanged")
			route_samples.append({"location":loc,"practice":practice,"accepted":owner.statistics().get("engine7_resident_accepted_frames",0),"fallbacks":owner.statistics().get("engine7_resident_fallback_frames",0),"checksum":checksum})
			print("ENGINE7_ROUTE ",loc," practice=",practice," accepted=",owner.statistics().get("engine7_resident_accepted_frames",0))
			a._stop_engine6()
			await process_frame
			check(not is_instance_valid(a._engine6),"stage owner released")
			check(not is_instance_valid(owner),"prior stage owner freed")
	a.free()
	check(route_samples.size()==Route.ORDER.size()*2,"all fourteen common route visits")
	var file:=FileAccess.open("user://engine7_campaign_route_probe.json",FileAccess.WRITE)
	if file==null:quit(1);return
	file.store_string(JSON.stringify({"complete":failures==0 and route_samples.size()==Route.ORDER.size()*2,"checks":checks,"failures":failures,"samples":route_samples,"fps_certified":false,"reference_mode":reference_mode,"production_activated":not reference_mode}));file.close()
	print("ENGINE7_CAMPAIGN_ROUTE checks=",checks," failures=",failures)
	quit(int(failures>0))
func check_route(ok:bool,label:String)->bool:
	check(ok,label);return ok
