extends "res://tests/engine6_default_route_test.gd"
# Natural army action (no forced kills or fake release); stationary durable player.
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
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(DevelopmentMapMenu.Location.LORD_HALL)
	a.set_process(false)
	a.set_physics_process(false)
	a.player_target.max_hp=10000.0
	a.player_hp=10000.0
	var map: BattleStage=a._entry_map()
	var dep=map.deployment
	var staged: int=dep.pending()
	check(staged>0 and dep.use_live_portal_release,"native staged army")
	a.bodies[0]=Vector2(map.entry_safe_zone.end.x+32.0,map.entry_safe_zone.get_center().y)
	ticks(a,2)
	check(is_instance_valid(a._engine6) and map.combat_started and dep.arrival_count==0,"native starts before first release")
	var last:=0
	var drain_at:=-1
	var cleared_at:=-1
	for i in 3600:
		ticks(a,1)
		if dep.arrival_count!=last:
			for j in range(dep.arrivals.size()-(dep.arrival_count-last),dep.arrivals.size()):
				var event=dep.arrivals[j]
				check(dep.portals.has(event.portal) and event.landing.distance_to(event.portal)<=67.0,"real portal mouth")
			last=dep.arrival_count
		if i%600==599:
			print("HALL_LONG t=",(i+1)/60.0," released=",last," pending=",dep.pending()," carried=",dep.live_carried_reserve," enemies=",a.battle.counts.y," allies=",a.battle.counts.x)
		if drain_at<0 and dep.pending()==0:drain_at=i+1
		if map.cleared:
			cleared_at=i+1
			break
		if not is_instance_valid(a._engine6):
			check(false,"native owner ended before victory")
			break
	check(dep.pending()+dep.arrival_count+dep.live_carried_reserve==staged,"all reserves accounted for")
	check(dep.pending()==0,"no permanently stalled reserve in 60-second fixture")
	check(not a._engine6_failed and dep.march_steps==0,"no failed import or muster")
	if is_instance_valid(a._engine6):
		check(a._engine6.statistics().legacy_ai_ticks==0 and a._engine6.import_count==1,"single native owner")
	else:
		check(a._engine6_last_stats.get("exports",0)==1,"single handoff")
	print("HALL_LONG_RESULT staged=",staged," released=",dep.arrival_count," pending=",dep.pending()," carried=",dep.live_carried_reserve," drain_tick=",drain_at," natural_clear_tick=",cleared_at," enemies=",a.battle.counts.y," checks=",checks," failures=",failures)
	a.free()
	quit(int(failures>0))
