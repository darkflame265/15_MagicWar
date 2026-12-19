extends SceneTree
# Run in a disposable project with one enabled warrior squad per expedition map.
# Never overwrite the developer's layouts from a test.
const LOC=DevelopmentMapMenu.Location
const STAGES=[LOC.IMPERIAL_ROAD,LOC.ADVENTURER_GUILD,LOC.IMPERIAL_BRIDGE,LOC.EXPEDITION_CAMP,LOC.DUEL_PLAIN]
func _initialize():run.call_deferred()

func run():
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	var failed:=0
	for id in STAGES:
		a._open_development_maps()
		a._development_maps._select(id)
		var map:BattleStage=a._entry_map()
		if not a._practice or map.cleared or not a._engine6_wants_map() or a.battle.counts.y!=1 or not a._stage_exit_regions().is_empty():
			printerr("FAIL deployment ",id," enemies=",a.battle.counts.y)
			failed+=1
			continue
		a._begin_entry_combat()
		for i in 180:
			a._physics_process(1.0/60.0)
			if is_instance_valid(a._engine6) or a._engine6_failed:break
		if a._engine6_failed or not is_instance_valid(a._engine6):
			printerr("FAIL native owner ",id)
			failed+=1
		else:
			a._physics_process(1.0/60.0)
			print("OK native owner ",id)
			a.test_aim=Vector2(800,720)
			a.test_fire=true
			for i in 600:
				a._physics_process(1.0/60.0)
				if map.cleared or a._engine6_failed:break
			a.test_fire=false
			if not map.cleared or a._engine6_failed or is_instance_valid(a._engine6):
				printerr("FAIL victory ",id)
				failed+=1
	a.free()
	quit(int(failed>0))
