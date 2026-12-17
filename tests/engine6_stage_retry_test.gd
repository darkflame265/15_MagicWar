extends "res://tests/engine6_campaign_practice_parity_test.gd"
# Stage retry uses the real F5/F10 route and authored encounter factories.
func roster_state(a) -> Array:
	var result: Array=[]
	for squad in a.battle.squads:
		for unit in squad.soldiers:
			result.append([unit.team,unit.field_role,unit.hp,unit.max_hp,unit.undead,unit.army_rank])
	return result

func exercise_retry(a,loc:int,practice:bool) -> void:
	setup_mode(a,loc,practice)
	var label: String="%s/%s" % [loc,practice]
	var start: BattleStage=a._entry_map()
	var start_roster:=roster_state(a)
	var entry: Vector2=a.bodies[0]
	var souls:=Vector3i(a._souls.balance,a._souls.earned,a._souls.spent)
	var seed_value: int=start.recruitment_seed
	var stage_index: int=a._recruitment_stage_index
	var profile: BattleUnlocks=a.unlocks
	# Preserve earned loadout, including a test-only upgrade obtained on this map.
	check(a.run_items.acquire("health"),label+" max HP fixture")
	a._apply_run_item("health")
	check(a.run_items.acquire("tracking"),label+" tracking fixture")
	a._apply_run_item("tracking")
	var max_hp: float=a.player_target.max_hp
	var owned: Array=a.run_items.owned.duplicate()
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:break
		ticks(a,1)
	check(is_instance_valid(a._engine6),label+" native before death")
	if not is_instance_valid(a._engine6):return
	# Model a failed attempt's earned currency and combat state.
	a._souls.award_enemy(5,Vector2i(-99,0),start.soul_ledger)
	for squad in a.battle.squads:
		if squad.team==0 and not squad.soldiers.is_empty():
			squad.soldiers[0].hp=0.0
			break
	a.barriers.mana[0]=3.0
	a.spells.ready[2]=a.barriers.clock+20.0
	a.dash.ready_at=a.barriers.clock+5.0
	var old_host: WeakRef=weakref(a._engine6)
	var old_bullets: WeakRef=weakref(a.bullets)
	if loc in [LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL,LOC.LORD_DUEL]:
		# ExternalHit is civilian-only in the native engine. Inject the
		# terminal HP through the common damage path for these encounters.
		if loc==LOC.LORD_DUEL:a.field_boss.hp=17.0
		a._player_hit_immune_until=-INF
		a._hurt_player(10000.0)
		check(a.player_hp==0.0,label+" lethal terminal state")
	else:
		var enemy_id:=0
		for unit in a._engine6.records:
			if unit.team==1:
				enemy_id=a._engine6.ids_by_unit[unit]
				break
		check(enemy_id>0 and a._engine6.host.campaign_external_hit(enemy_id,0,1000.0,a.bodies[0],Vector2.RIGHT),label+" native lethal contact queued")
	a._physics_process(1.0/60.0)
	check(a.player_hp==0.0 and a._entry_map()==start and a._campaign_defeat_frozen,label+" death freezes same stage")
	var frozen_clock: float=a.barriers.clock
	var frozen_pos: Vector2=a.bodies[0]
	var frozen_bullets: int=a.bullets.count
	var frozen_state: Dictionary=a._engine6.statistics()
	ticks(a,5)
	check(a.barriers.clock==frozen_clock and a.bodies[0]==frozen_pos and a.bullets.count==frozen_bullets and a._engine6.statistics().checksum==frozen_state.checksum,label+" combat snapshot frozen")
	check("[R]" in a._campaign_notice() and not a._can_use_abilities(),label+" retry HUD and input lock")
	var restart:=InputEventKey.new()
	restart.physical_keycode=KEY_R
	restart.pressed=true
	restart.echo=true
	a._input(restart)
	check(a.player_hp==0.0 and a._entry_map()==start,label+" repeat R ignored")
	restart.echo=false
	a._input(restart)
	restart.pressed=false
	a._input(restart)
	var retry: BattleStage=a._entry_map()
	check(retry!=start and a._campaign_location()==loc and not a._campaign_defeat_frozen,label+" same stage rebuilt by R")
	check(a._practice==practice and a.unlocks==profile,label+" same mode and profile")
	check(a._entry_preparing() and retry.entry_safe_zone.has_point(a.bodies[0]) and a.bodies[0]==entry,label+" safe preparation at entry")
	check(not is_instance_valid(a._engine6) and a.bullets.count==0,label+" old owner and bullets cleared")
	check(a.player_hp==max_hp and a.barriers.mana[0]==100.0 and a.player_target.max_hp==max_hp,label+" full health and mana")
	check(a.spells.ready[2]==0.0 and a.dash.ready_at==0.0 and not a.player_shield.active,label+" cooldowns and shield reset")
	check(a.run_items.owned==owned and a.weapons.volley.auto_tracking,label+" item and weapon growth retained")
	check(roster_state(a)==start_roster,label+" authored enemies and entry allies restored")
	check(Vector3i(a._souls.balance,a._souls.earned,a._souls.spent)==souls and retry.soul_ledger.claimed_slots.is_empty(),label+" failed rewards rolled back")
	check(retry.recruitment_seed==seed_value and a._recruitment_stage_index==stage_index,label+" unchanged recruitment seed and ordinal")
	if loc==LOC.LORD_DUEL:check(a.field_boss.phase==1 and a.field_boss.hp==a.field_boss.max_hp,label+" boss phase one")
	start=null
	await process_frame
	await process_frame
	check(old_host.get_ref()==null and old_bullets.get_ref()==null,label+" old resources released")
	ticks(a,5)
	check(a._entry_preparing() and not is_instance_valid(a._engine6),label+" no immediate combat restart")
	# Actual re-entry resumes the same native combat path.
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:break
		ticks(a,1)
	check(is_instance_valid(a._engine6) and not a._engine6_failed,label+" next attempt native")
	if loc==LOC.LORD_HALL or loc==LOC.LORD_DUEL:
		a._souls.award_enemy(5,Vector2i(-99,0),retry.soul_ledger)
		a.player_hp=0.0
		a._physics_process(1.0/60.0)
		check(a._entry_map()==retry and a.player_hp==0.0,label+" second defeat waits")
		restart.pressed=true
		a._input(restart)
		restart.pressed=false
		a._input(restart)
		check(a._entry_map()!=retry and a._entry_preparing() and roster_state(a)==start_roster,label+" repeat restores same checkpoint")
		check(Vector3i(a._souls.balance,a._souls.earned,a._souls.spent)==souls and a._entry_map().recruitment_seed==seed_value,label+" no repeated reward or seed advancement")

func run() -> void:
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a._campaign_unlocks=BattleUnlocks.new()
	a._campaign_unlocks.saves_enabled=false
	for loc in Route.ORDER:
		for practice in [false,true]:
			await exercise_retry(a,loc,practice)
	a.free()
	await process_frame
	print("STAGE_RETRY checks=",checks," failures=",failures)
	quit(int(failures>0))
