extends SceneTree
# F5 startup plus the real campaign transition/recruitment pipeline.
# Force kills only to advance stages; this is not a playable balance test.
var checks := 0
var failures := 0
var native_verified: Array[String]=[]

func require_native_owner() -> bool:
	return "--require-native-owner" in OS.get_cmdline_user_args()

func verify_native_owner(a,label: String) -> void:
	if not require_native_owner():return
	var valid: bool=is_instance_valid(a._engine6) and not a._engine6_failed
	if valid:
		var stats: Dictionary=a._engine6.statistics()
		valid=a._engine6.step_count>0 and stats.get("imports",0)==1 and stats.get("legacy_ai_ticks",-1)==0
	check(valid,label+" required native simulation owner")
	if valid:native_verified.append(label)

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
	check(a._exchange_portal_available()==(label=="hall"),label+" only preboss portal")
	check(a._forward_destination(0)==(StageExitZone.Destination.BOSS if label=="hall" else StageExitZone.Destination.BATTLE),label+" correct next room color type")
	check(not a.exchange_room.visible,label+" no forced room")
	var previous_id: int=a._entry_map().get_instance_id()
	var center: Vector2=zones[0].get_center()
	check(zones[0].size.x<=130.0 and zones[0].size.y<=500.0,label+" bounded passage")
	check(a.battle.cover.clear_travel(center,center+Vector2(.1,0),14),label+" portal ground clearance")
	check(a._exit_zone.index_at(zones[0].position+Vector2(.1,.1),zones)==0 and a._exit_zone.index_at(zones[0].position-Vector2.ONE,zones)==-1,label+" passage boundary")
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
	if a.run_exchange.visible:
		check(not changed and a._entry_map().get_instance_id()==previous_id and paused,label+" progression blocks exit")
		a._close_run_exchange()
		if a.run_exchange.visible:a._close_run_exchange()
		check(not paused and not a.run_exchange.visible,label+" progression closes")
		changed=a._advance_stage_exit(0.26)
	check(changed and a._entry_map().get_instance_id()!=previous_id,label+" sustained dwell advances once")
	check(a._exit_zone.active_index==-1 and a._stage_exit_regions().is_empty(),label+" destination starts with exit closed")
	check(not a.exchange_room.visible and not a.run_exchange.visible,label+" direct exit never requires shop")
	return changed

func clear_special(a,label: String) -> bool:
	check(a._stage_exit_regions().is_empty(),label+" uncleared exit blocked")
	var map: BattleStage=a._entry_map()
	var dep=map.deployment
	var staged: int=dep.pending()
	check(dep.use_live_portal_release or "--historical-hall-march" in OS.get_cmdline_user_args(),label+" common native entry policy")
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:break
		ticks(a,1)
	var started: bool=is_instance_valid(a._engine6)
	check(started,label+" auto native start")
	if not started:return false
	if staged>0 and dep.use_live_portal_release:
		check(dep.pending()==staged and dep.arrival_count==0,label+" import before first allied release")
		for i in 180:
			if dep.arrival_count>0:break
			ticks(a,1)
		check(dep.arrival_count>0,label+" live portal releases")
	ticks(a,45)
	verify_native_owner(a,label)
	var stats: Dictionary=a._engine6.statistics()
	check(stats.legacy_ai_ticks==0 and stats.specialist_mirrors>0 and stats.civilian_count>0,label+" native ownership with civilian adapter")
	for unit in a._engine6.records:
		if unit.team==1:
			a._engine6.host.queue_command(1,a._engine6.ids_by_unit[unit],100000,Vector2.RIGHT)
	for i in 720:
		ticks(a,1)
		if not is_instance_valid(a._engine6):break
	check(dep.arrival_count+dep.live_carried_reserve==staged and dep.pending()==0,label+" reserve accounting")
	check(a.battle.counts.y==0 and not is_instance_valid(a._engine6),label+" native defeat and handoff")
	check(a._entry_map().cleared and a._engine6_last_stats.get("exports",0)==1,label+" automatic clear after native export")
	ticks(a,90)
	var cleared: bool=a._entry_map().cleared
	check(cleared,label+" recruits and clears without E")
	print("ROUTE ",label," allies=",a.battle.counts.x," cleared=",cleared)
	return cleared

func clear_native(a,label: String) -> bool:
	if require_native_owner() or not "--historical-hall-march" in OS.get_cmdline_user_args():
		var dep=a._entry_map().deployment
		if not dep.use_live_portal_release or dep.march_enabled or dep.use_portal_march:
			check(false,label+" requires native immediate portal owner; compatibility/muster forbidden")
			return false
		return clear_native_live_hall(a,label)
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
	verify_native_owner(a,label)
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

func clear_native_live_hall(a,label: String="hall") -> bool:
	var map: BattleStage=a._entry_map()
	var dep=map.deployment
	var staged: int=dep.pending()
	var enemy_initial: Dictionary={}
	for squad in a.battle.squads:
		if squad.team==1:
			for u in squad.soldiers:
				if u.active and u.hp>0.0:enemy_initial[u]=u.position
	check(dep.use_live_portal_release and not dep.march_enabled and staged>0,label+" uses immediate portal scheduler")
	if label=="gate":
		a._engine6_lightning_input(true,a.bodies[0]+Vector2.RIGHT*300)
		check(map.combat_started,"Q begins native entry combat")
	else:
		a.bodies[0]=Vector2(map.entry_safe_zone.end.x+32.0,map.entry_safe_zone.get_center().y)
	ticks(a,1)
	# The boundary transition runs in the common movement tick; the native
	# host is advanced at the next physics tick, before any portal release.
	ticks(a,1)
	check(map.combat_started and is_instance_valid(a._engine6) and dep.arrival_count==0 and dep.pending()==staged,label+" native combat starts before first release")
	if label=="gate":check(not a._engine6_pending_q.is_finite() and a.spells.ready[1]>a.barriers.clock,"entry Q transferred to native owner")
	var enemy_acted:=false
	for i in 12:
		if not is_instance_valid(a._engine6):break
		for u in enemy_initial:
			var row: Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])
			if row[5] and (row[1]!=enemy_initial[u] or row[2].length_squared()>0.0):enemy_acted=true
		if enemy_acted:break
		ticks(a,1)
	check(enemy_acted and dep.arrival_count==0,"native enemy acts before first allied emergence")
	for i in 120:
		ticks(a,1)
		if is_instance_valid(a._engine6) and dep.arrival_count>0:break
	if not is_instance_valid(a._engine6):
		check(false,label+" native ownership")
		return false
	check(dep.arrival_count>0 and dep.pending()>0,"first release precedes queue drain")
	check(a._engine6.statistics().legacy_ai_ticks==0 and a._engine6.import_count==1,"single native owner")
	verify_native_owner(a,label)
	var acted:=false
	for i in 20:
		ticks(a,1)
		for u in a._engine6.records:
			if u.team!=0 or u.deployment_pending:continue
			var row: Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])
			if row[5] and (row[1]!=u.position or row[2].length_squared()>0.0):acted=true
		if acted:break
	check(acted and dep.pending()>0,"released unit moves before reserve drain")
	# Force-clear fixture only: the first real hit can trigger priest escape.
	# A second distinct hit must still kill; do not bypass the combat skill.
	for u in a._engine6.records:
		if u.team==1:
			a._engine6.host.queue_command(1,a._engine6.ids_by_unit[u],100000,Vector2.RIGHT)
			if u.field_role==BattalionBattle.Role.CLERIC:
				a._engine6.host.queue_command(1,a._engine6.ids_by_unit[u],100000,Vector2.RIGHT)
	ticks(a,1)
	check(a.battle.counts.y==0,"early enemy defeat")
	for i in 720:
		if map.cleared:break
		ticks(a,1)
	check(map.cleared and not is_instance_valid(a._engine6),"early victory cannot deadlock")
	check(dep.arrival_count+dep.live_carried_reserve==staged and dep.pending()==0,"all reserves released or preserved")
	check(a._engine6_last_stats.get("exports",0)==1,"single export")
	ticks(a,180)
	check(a.village.ready_to_leave(),label+" exit ready")
	print("RECRUIT_ROUTE ",label," allies=",a.battle.counts.x," recruits=",map.victory_recruits," eligible=",map.victory_eligible," roles=",map.victory_recruit_roles)
	print("LIVE_PORTAL ",label," staged=",staged," released=",dep.arrival_count," carried=",dep.live_carried_reserve," probes=",dep.live_probes," yields=",dep.live_yield_requests)
	return map.cleared and a.village.ready_to_leave()

func finish_route_checks() -> void:
	pass

func run() -> void:
	# A strict gate must exercise the production defaults, not an opt-in
	# candidate, historical fixture, or alternate engine selection.
	if require_native_owner() and OS.get_cmdline_user_args()!=PackedStringArray(["--require-native-owner"]):
		check(false,"native ownership gate forbids alternate user flags")
		quit(1)
		return
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	check(a._reaper_corridor!=null and a._engine6_selected,"F5 starts the noncombat prefix and selects Engine 6")
	# Exercise real flight and projectile contacts, not a debug stage skip.
	if a._reaper_corridor==null:a.free();quit(1);return
	var corridor= a._reaper_corridor
	a._finish_reaper_opening()
	for i in 195:a._advance_reaper_corridor(1.0/60.0,Vector2.RIGHT,false,corridor.SEAL)
	for i in 180:a._advance_reaper_corridor(1.0/60.0,Vector2.ZERO,true,corridor.SEAL)
	check(corridor.seal.hp==0.0,"actual projectiles open prefix seal")
	for i in 220:
		if a._reaper_corridor==null:break
		a._advance_reaper_corridor(1.0/60.0,Vector2.RIGHT,false,corridor.SEAL)
	check(a.forest_start and a._engine6_selected,"prefix leads to canonical forest")
	if not a.forest_start:a.free();quit(1);return
	for i in 40:a._advance_reaper_arrival(1.0/60.0)
	check(a._can_use_abilities() and a._reaper_presentation.fade==0.0,"arrival completes before forest play")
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
							check(a._entry_preparing() and not a.field_boss.active,"boss route enters preparation")
							var boss_pos:Vector2=a.field_boss.position
							ticks(a,180)
							check(a._entry_preparing() and not a.field_boss.active and a.field_boss.position==boss_pos and a.bullets.count==0 and not is_instance_valid(a._engine6),"boss idle during preparation")
							a._begin_entry_combat()
							for i in 720:
								if is_instance_valid(a._engine6) or a._engine6_failed:
									break
								ticks(a,1)
							check(is_instance_valid(a._engine6),"boss native army starts")
							ticks(a,120)
							check(a.field_boss!=null and a.field_boss.hp>0.0 and a.player_hp>0.0,"boss encounter advances")
							if is_instance_valid(a._engine6):
								verify_native_owner(a,"boss")
								check(a._engine6.statistics().legacy_ai_ticks==0 and a._engine6.bullet_count==0,"boss native army, one projectile owner")
								print("ROUTE boss active=",a.field_boss.active," hp=",a.field_boss.hp," stats=",a._engine6.statistics())
	finish_route_checks()
	if require_native_owner():
		check(native_verified==["forest","entrance","village","gate","courtyard","hall","boss"],"all seven actual campaign owners verified in default route")
		print("NATIVE_OWNERSHIP_GATE maps=",native_verified.size()," failures=",failures)
	a.free()
	print("ENGINE6_DEFAULT_ROUTE checks=",checks," failures=",failures)
	quit(int(failures>0))
