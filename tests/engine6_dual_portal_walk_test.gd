extends "res://tests/engine6_run_progression_test.gd"
const LOC=DevelopmentMapMenu.Location
func walk_to_portal(shop:bool,y_offset:=0.0)->void:
	a._start_development_map(LOC.LORD_HALL)
	a.player_hp=10000
	a.player_target.max_hp=10000
	if not defeat_current():return
	var source:BattleStage=a._entry_map()
	var zones:Array[Rect2]=a._stage_exit_regions()
	if not check(zones.size()==1 and a._exchange_portal_available(),"both available"):return
	var target:Vector2=a.EXCHANGE_PORTAL_CENTER if shop else zones[0].get_center()+Vector2(0,y_offset)
	var start:=target-Vector2(185,0)
	check(a.battle.cover.clear_travel(start,target,14),"clear walking path")
	a.bodies[0]=start
	a.old_player=start
	var moved:=0.0
	for i in 360:
		if a.exchange_room.visible or a._entry_map()!=source:break
		if a.run_exchange.visible:
			a.test_move=Vector2.ZERO
			a._close_run_exchange()
		var before:Vector2=a.bodies[0]
		a.test_move=before.direction_to(target) if before.distance_to(target)>6.0 else Vector2.ZERO
		a._physics_process(1.0/60.0)
		if a._entry_map()==source:moved+=before.distance_to(a.bodies[0])
	a.test_move=Vector2.ZERO
	check(moved>100.0,"actual movement reaches visible ground")
	check(a.exchange_room.visible and a._entry_map()==source if shop else a.field_boss!=null and a._entry_map()!=source and not a.exchange_room.visible,"correct route from movement")
	if shop and a.exchange_room.visible:
		a.exchange_room.point=a.exchange_room.POINTS.exit
		a.exchange_room._input(key(KEY_G))
		check(a.field_boss!=null and not paused,"room exit preserved")
func run()->void:
	if DisplayServer.get_name()!="headless":quit(2);return
	a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	if a._development_maps!=null:
		a._development_maps._campaign_ai.select(5)
		a._development_maps._campaign_record.button_pressed=false
	walk_to_portal(false,-220.0)
	walk_to_portal(false)
	walk_to_portal(false,220.0)
	walk_to_portal(true)
	a.free()
	await process_frame
	print("DUAL_PORTAL_WALK checks=",checks," failures=",failures)
	quit(int(failures>0))
