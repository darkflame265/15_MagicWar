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

# Exercise the actual exit dispatcher, not just the destination constructor.
# Teleport only to place the fixture on the marked zone; no pathing claim.
func walk_exit(a,label: String) -> bool:
	var zones: Array[Rect2]=a._stage_exit_regions()
	check(zones.size()==1,label+" exactly one forward exit")
	if zones.size()!=1:
		return false
	var previous_id: int=a._entry_map().get_instance_id()
	var center: Vector2=zones[0].get_center()
	a.bodies[0]=center
	check(not a._advance_stage_exit(0.15) and a._entry_map().get_instance_id()==previous_id,label+" short dwell does not leave")
	a.bodies[0]=zones[0].position-Vector2.ONE*40.0
	check(not a._advance_stage_exit(0.15) and a._exit_zone.active_index==-1,label+" leaving zone resets dwell")
	a.bodies[0]=center
	check(not a._advance_stage_exit(0.15),label+" re-entry starts new dwell")
	a._open_pause_menu()
	check(not a._advance_stage_exit(1.0) and a._exit_zone.active_index==-1,label+" pause blocks transition")
	a._close_pause_menu()
	check(not a._advance_stage_exit(0.15),label+" resume starts new dwell")
	var changed: bool=a._advance_stage_exit(0.11)
	check(changed and a._entry_map().get_instance_id()!=previous_id,label+" sustained dwell advances once")
	check(a._exit_zone.active_index==-1 and a._stage_exit_regions().is_empty(),label+" destination starts with exit closed")
	return changed

func clear_special(a,label: String) -> bool:
	check(a._stage_exit_regions().is_empty(),label+" uncleared exit blocked")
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
	check(a._stage_exit_regions().is_empty(),label+" uncleared exit blocked")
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

func finish_route_checks() -> void:
	pass

func run() -> void:
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	check(a.forest_start and a._engine6_selected,"F5 starts forest and selects Engine 6")
	if clear_special(a,"forest"):
		walk_exit(a,"forest")
		check(a.village is VillageEntrance,"real forest to entrance")
		if clear_special(a,"entrance"):
			walk_exit(a,"entrance")
			check(a.village is VillageA and not a.village is VillageEntrance,"real entrance to village")
			if clear_special(a,"village"):
				walk_exit(a,"village")
				check(a.village is LordGate and not a.village.inside,"real village to gate")
				if clear_native(a,"gate"):
					walk_exit(a,"gate")
					check(a.village is LordGate and a.village.inside and not a.village.hall,"real gate to courtyard")
					if clear_native(a,"courtyard"):
						walk_exit(a,"courtyard")
						check(a.village is LordGate and a.village.hall,"real courtyard to hall")
						if clear_native(a,"hall"):
							walk_exit(a,"hall")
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
	finish_route_checks()
	a.free()
	print("ENGINE6_DEFAULT_ROUTE checks=",checks," failures=",failures)
	quit(int(failures>0))
