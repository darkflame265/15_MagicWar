extends "res://tests/engine6_default_route_test.gd"
# Ordinary active combat, not a forced early-clear route.
func run() -> void:
	if not "--dev-maps" in OS.get_cmdline_user_args():
		quit(2)
		return
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	for loc in [DevelopmentMapMenu.Location.FOREST_PATH,DevelopmentMapMenu.Location.VILLAGE_ENTRANCE,DevelopmentMapMenu.Location.VILLAGE_A,DevelopmentMapMenu.Location.LORD_GATE,DevelopmentMapMenu.Location.LORD_COURTYARD,DevelopmentMapMenu.Location.LORD_HALL]:
		a._development_maps._campaign_ai.select(5)
		a._development_maps._campaign_record.button_pressed=false
		a._start_development_map(loc)
		a.set_process(false)
		a.set_physics_process(false)
		a.player_target.max_hp=10000.0
		a.player_hp=10000.0
		var map: BattleStage=a._entry_map()
		var dep=map.deployment
		var staged: int=dep.pending()
		if dep.queue.any(func(u): return u.field_role == BattalionBattle.Role.WARRIOR):
			check(dep.queue.front().field_role == BattalionBattle.Role.WARRIOR, "warrior leads "+str(loc))
		check(dep.use_live_portal_release and not dep.march_enabled and not dep.use_portal_march,"ordinary policy "+str(loc))
		var grid:=BattleSpells.LandingGrid.new(PackedVector3Array())
		var roles: Dictionary={}
		for u in dep.queue:
			if roles.has(u.field_role):continue
			roles[u.field_role]=true
			var radius: float=maxf(u.hit_radius,u.movement_clearance)
			var legal:=false
			for row in dep._live_mouth_points(u,true):
				if BattleSpells._grid_landing_free(row[1],grid,a.battle.field.grow(-(radius+3.0)),a.battle.cover,radius):
					legal=true
					break
			check(legal,"terrain-valid mouth for role "+str(loc)+"/"+str(u.field_role))
		ticks(a,10)
		check(not map.combat_started and dep.arrival_count==0,"peaceful preparation "+str(loc))
		a.bodies[0]=Vector2(map.entry_safe_zone.end.x+32.0,map.entry_safe_zone.get_center().y)
		ticks(a,2)
		check(map.combat_started and is_instance_valid(a._engine6) and dep.pending()==staged and dep.arrival_count==0,"boundary before deployment "+str(loc))
		if not is_instance_valid(a._engine6):continue
		var last:=0
		var waves:=0
		var first_tick:=-1
		var release_at_3s:=0
		var max_offset:=0.0
		for i in 360:
			if not is_instance_valid(a._engine6):break
			ticks(a,1)
			if dep.arrival_count>last:
				if first_tick<0:first_tick=i+1
				waves+=1
				for j in range(dep.arrivals.size()-(dep.arrival_count-last),dep.arrivals.size()):
					var event=dep.arrivals[j]
					max_offset=maxf(max_offset,event.portal.distance_to(event.landing))
					check(dep.portals.has(event.portal) and absf((event.landing-event.portal).dot(dep.forward.orthogonal()))<=dep.mouth_half+0.01 and is_equal_approx((event.landing-event.portal).dot(dep.forward),8.0) and a.battle.field.has_point(event.landing),"authored mouth "+str(loc))
				last=dep.arrival_count
			if i==179:release_at_3s=last
		check(staged==0 or (last>0 and first_tick>0 and first_tick<=180),"live release "+str(loc))
		check(last+dep.pending()+dep.live_carried_reserve==staged,"reserve count "+str(loc))
		check(not a._engine6_failed and dep.march_steps==0,"no muster or import failure "+str(loc))
		if is_instance_valid(a._engine6):
			check(a._engine6.statistics().legacy_ai_ticks==0 and a._engine6.import_count==1,"single live native owner "+str(loc))
		print("COMMON_IMMEDIATE_DEV map=",loc," staged=",staged," first_tick=",first_tick," at3s=",release_at_3s," at6s=",last," pending=",dep.pending()," waves=",waves," offset=",max_offset)
	a.free()
	print("COMMON_IMMEDIATE_DEV checks=",checks," failures=",failures)
	quit(int(failures>0))
