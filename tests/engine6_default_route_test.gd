extends SceneTree
# F5 startup plus the real campaign transition/recruitment pipeline.
# Force kills only to advance stages; this is not a playable balance test.
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func ticks(a,n: int) -> void:
	for i in n:
		a._physics_process(1.0/60.0)

func clear_special(a,label: String) -> bool:
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:
			break
		ticks(a,1)
	var started: bool=is_instance_valid(a._engine6)
	check(started,label+" auto native start")
	if not started:
		return false
	ticks(a,45)
	var stats: Dictionary=a._engine6.statistics()
	check(stats.legacy_ai_ticks==0 and stats.specialist_mirrors>0 and stats.civilian_count>0,label+" native ownership with civilian adapter")
	for unit in a._engine6.records:
		if unit.team==1:
			a._engine6.host.queue_command(1,a._engine6.ids_by_unit[unit],100000,Vector2.RIGHT)
	ticks(a,1)
	check(a.battle.counts.y==0 and not is_instance_valid(a._engine6),label+" native defeat and handoff")
	check(not a._entry_map().cleared and a._engine6_last_stats.get("exports",0)==1,label+" requires E after native export")
	a._handle_resurrection_input(true,a.bodies[0])
	ticks(a,90)
	var cleared: bool=a._entry_map().cleared
	check(cleared,label+" E recruits and clears")
	print("ROUTE ",label," allies=",a.battle.counts.x," cleared=",cleared)
	return cleared

func clear_native(a,label: String) -> bool:
	if label=="gate":
		a._engine6_lightning_input(true,a.bodies[0]+Vector2.RIGHT*300)
		check(a._entry_map().combat_started,"Q begins native entry combat")
	else:
		a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:
			break
		ticks(a,1)
	var started: bool=is_instance_valid(a._engine6)
	check(started,label+" auto native start")
	if not started:
		return false
	if label=="gate":
		check(not a._engine6_pending_q.is_finite() and a.spells.ready[1]>a.barriers.clock,"entry Q transferred to native owner")
	ticks(a,60)
	check(a._engine6.statistics().legacy_ai_ticks==0,label+" zero legacy ticks")
	# Exercise native spell and held shield without opening a window.
	a.player_shield.press(a.barriers.mana[0])
	a._engine6_lightning_input(true,a.bodies[0]+Vector2.RIGHT*300)
	ticks(a,12)
	a.player_shield.release()
	for unit in a._engine6.records:
		if unit.team==1:
			a._engine6.host.queue_command(1,a._engine6.ids_by_unit[unit],100000,Vector2.RIGHT)
	ticks(a,1)
	var map: BattleStage=a._active_map()
	check(map.cleared and not is_instance_valid(a._engine6),label+" native clear/export")
	check(a._engine6_last_stats.get("exports",0)==1,label+" one export")
	ticks(a,180)
	check(a.village.ready_to_leave(),label+" exit ready")
	print("ROUTE ",label," allies=",a.battle.counts.x," recruits=",map.victory_recruits," cleared=",map.cleared)
	return map.cleared and a.village.ready_to_leave()

func run() -> void:
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	check(a.forest_start and a._engine6_selected,"F5 starts forest and selects Engine 6")
	if clear_special(a,"forest"):
		a._enter_village_entrance()
		check(a.village is VillageEntrance,"real forest to entrance")
		if clear_special(a,"entrance"):
			a._leave_village()
			check(a.village is VillageA and not a.village is VillageEntrance,"real entrance to village")
			if clear_special(a,"village"):
				a._leave_village()
				check(a.village is LordGate and not a.village.inside,"real village to gate")
				if clear_native(a,"gate"):
					var gate: LordGate=a.village
					a.bodies[0]=Vector2(gate.door_hinges[1].x+40,(gate.door_hinges[0].y+gate.door_hinges[1].y)*0.5)
					a._leave_village()
					check(a.village is LordGate and a.village.inside and not a.village.hall,"real gate to courtyard")
					if clear_native(a,"courtyard"):
						a._leave_village()
						check(a.village is LordGate and a.village.hall,"real courtyard to hall")
						if clear_native(a,"hall"):
							a._leave_village()
							check(a.field_boss!=null and a._engine6_wants_map(),"real hall to native boss adapter")
							for i in 720:
								if is_instance_valid(a._engine6) or a._engine6_failed:
									break
								ticks(a,1)
							check(is_instance_valid(a._engine6),"boss native army starts")
							ticks(a,120)
							check(a.field_boss!=null and a.field_boss.hp>0.0 and a.player_hp>0.0,"boss encounter advances")
							if is_instance_valid(a._engine6):
								check(a._engine6.statistics().legacy_ai_ticks==0 and a._engine6.bullet_count==0,"boss native army, one projectile owner")
								print("ROUTE boss active=",a.field_boss.active," hp=",a.field_boss.hp," stats=",a._engine6.statistics())
	a.free()
	print("ENGINE6_DEFAULT_ROUTE checks=",checks," failures=",failures)
	quit(int(failures>0))
