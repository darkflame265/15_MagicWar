extends "res://tests/engine6_default_route_test.gd"

func run() -> void:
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
	check(dep.script_live_portal and staged>0 and not dep.march_enabled,"development hall uses default compatibility owner")
	var enemies: Array[BattalionBattle.Soldier]=[]
	var initial:=PackedVector2Array()
	for squad in a.battle.squads:
		if squad.team==1:
			for u in squad.soldiers:
				enemies.append(u)
				initial.append(u.position)
	ticks(a,10)
	check(not map.combat_started and dep.arrival_count==0,"preparation stays peaceful")
	a.bodies[0]=Vector2(map.entry_safe_zone.end.x+32.0,map.entry_safe_zone.get_center().y)
	ticks(a,1)
	var moved:=false
	for j in enemies.size():moved=moved or enemies[j].position!=initial[j]
	check(map.combat_started and a._combat_active() and dep.pending()==staged and not is_instance_valid(a._engine6),"actual boundary starts role AI without reserve drain")
	check(moved,"enemy movement on first boundary tick")
	var last:=0
	var waves:=0
	var max_offset:=0.0
	for i in 180:
		if map.cleared:break
		ticks(a,1)
		if dep.arrival_count>last:
			waves+=1
			for j in range(dep.arrivals.size()-(dep.arrival_count-last),dep.arrivals.size()):
				var event=dep.arrivals[j]
				max_offset=maxf(max_offset,event.landing.distance_to(event.portal))
				check(dep.portals.has(event.portal) and event.landing.distance_to(event.portal)<=67.0,"real mouth spawn")
			last=dep.arrival_count
	check(waves>=2 and last>0,"multiple waves during ordinary live combat")
	check(dep.march_steps==0 and dep.march_targets.is_empty() and not is_instance_valid(a._engine6),"no artificial march or dual army owner")
	print("HALL_IMMEDIATE_DEV staged=",staged," released_after_3s=",last," waves=",waves," max_offset=",max_offset," enemy_first_tick=",moved)
	a.free()
	print("HALL_IMMEDIATE_DEV checks=",checks," failures=",failures)
	quit(int(failures>0))
