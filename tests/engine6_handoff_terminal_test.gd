extends SceneTree
const DT:=1.0/60.0
var a
var checks:=0
var failures:=0
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func tick(n: int) -> void:
	for i in n:
		a._physics_process(DT)
func wait_native() -> bool:
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:
			break
		tick(1)
	return is_instance_valid(a._engine6)
func key(code: Key) -> InputEventKey:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=true
	return e
func roster() -> Dictionary:
	var result: Dictionary={}
	for squad in a.battle.squads:
		if squad.team!=0:
			continue
		for u in squad.soldiers:
			if u.hp>0:
				var role: int=u.field_role
				result[role]=int(result.get(role,0))+1
	return result
func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	check(a.forest_start and a._engine6_selected,"native forest")
	a._begin_entry_combat()
	check(wait_native(),"native forest starts")
	if is_instance_valid(a._engine6):
		var enemy_id:=0
		for u in a._engine6.records:
			if u.team==1:
				enemy_id=a._engine6.ids_by_unit[u]
				break
		a.player_shield.press(a.barriers.mana[0])
		a.lightning_aiming=true
		check(a._engine6.host.campaign_external_hit(enemy_id,0,1000,a.bodies[0],Vector2.RIGHT),"native lethal external contact queued")
		tick(1)
		check(a.player_hp==0.0 and a._campaign_defeat_frozen,"native lethal contact freezes combat")
		check(not a.player_shield.active and not a.lightning_aiming,"native defeat cancels held shield and targeting")
		tick(5)
		check(a.player_hp==0.0 and is_instance_valid(a._engine6) and not a._can_use_abilities(),"defeat waits for R")
	a._input(key(KEY_R))
	check(a.forest_start and a.player_hp==a.player_target.max_hp,"fresh run after native defeat")
	var forest_ref: WeakRef=weakref(a.forest)
	var map_ref: WeakRef=weakref(a.forest.area)
	var battle_ref: WeakRef=weakref(a.battle)
	var bullet_ref: WeakRef=weakref(a.bullets)
	# Small transfer fixture; carry real surviving HP and player deadlines.
	a.battle._add_squad(0,BattalionBattle.Role.SKELETON,Vector2(240,400),Vector2.ZERO,2,true)
	var unit: BattalionBattle.Soldier=a.battle.squads[-1].soldiers[0]
	unit.hp=unit.max_hp*0.5
	var source_roster:=roster()
	unit=null
	a.barriers.clock=17.0
	a.barriers.mana[0]=42.0
	a.spells.ready[1]=19.0
	a.spells.ready[2]=20.0
	a.spells.ready[3]=21.0
	a.fire_at=17.5
	a.dash.ready_at=17.3
	a.player_hp=11.0
	a._souls.grant(23)
	a.weapons.selected=BattleWeapons.Weapon.FLAME
	a.weapons.volley.auto_tracking=true
	a.player_shield.press(42)
	a._activate_village_from(a.forest.area, LordGate.new(), LordGate.APPROACH_START)
	check(roster()==source_roster,"same living roster transfers")
	var partial_hp:=false
	for squad in a.battle.squads:
		if squad.team==0:
			for u in squad.soldiers:
				partial_hp=partial_hp or is_equal_approx(u.hp/u.max_hp,0.5)
	check(partial_hp,"wounded survivor ratio transfers")
	check(a.player_hp==11.0 and a.barriers.mana[0]==42.0 and a._souls.balance==23,"HP mana souls retained")
	check(is_equal_approx(a.spells.ready[1]-a.barriers.clock,2.0) and is_equal_approx(a.spells.ready[2]-a.barriers.clock,3.0) and is_equal_approx(a.spells.ready[3]-a.barriers.clock,4.0),"spell deadlines rebased")
	check(is_equal_approx(a.fire_at-a.barriers.clock,0.5) and is_equal_approx(a.dash.ready_at-a.barriers.clock,0.3),"weapon dash deadlines rebased")
	check(a.weapons.selected==BattleWeapons.Weapon.FLAME and a.weapons.volley.auto_tracking,"upgrades and weapon retained")
	check(not a.player_shield.active and not a.lightning_aiming and a.bullets.count==0,"old combat presentation cleared")
	await process_frame
	await process_frame
	check(forest_ref.get_ref()==null and map_ref.get_ref()==null and battle_ref.get_ref()==null and bullet_ref.get_ref()==null,"departed forest and battle released")
	a._input(key(KEY_R))
	check(a.forest_start and a.forest!=null and a._souls.balance==0,"R still starts forest after release")
	# Minimal ordinary duel fixture; no durable roster or performance capture.
	a.battle._add_squad(0,BattalionBattle.Role.SKELETON,Vector2(240,400),Vector2.ZERO,2,true)
	a._activate_village_from(a.forest.area,preload("res://battlefield/lord_duel_arena.gd").new(),Vector2.ZERO)
	check(wait_native(),"native duel starts")
	if is_instance_valid(a._engine6):
		var initial:=roster()
		var boss: FieldBoss=a.field_boss
		var before: int=a._souls.balance
		var ledger: SoulEconomy.StageLedger=a._active_map().soul_ledger
		var old_host: WeakRef=weakref(a._engine6)
		var old_boss: WeakRef=weakref(boss)
		# Direct terminal phase fixture, not an attack balance test.
		boss.hp=0.0
		tick(1)
		check(a._active_map().cleared and not is_instance_valid(a._engine6),"duel victory finalizes native owner")
		check(a._souls.balance==before+SoulEconomy.BOSS_REWARD and ledger.boss_paid,"boss reward paid once")
		tick(3)
		check(a._souls.balance==before+SoulEconomy.BOSS_REWARD and a._stage_exit_regions().is_empty(),"no repeated reward or forward exit")
		boss=null
		# Dismiss the existing victory reward modal before the manual R replay.
		if a.run_exchange.visible:a._close_run_exchange()
		a._input(key(KEY_R))
		check(a._practice and a.player_hp==a.player_target.max_hp and a.barriers.mana[0]==100.0,"duel retry restores HP mana")
		check(roster()==initial and a.field_boss.phase==1 and a.field_boss.hp==a.field_boss.max_hp,"duel retry restores entry roster and phase")
		check(a._active_map().soul_ledger==ledger and a._souls.balance==before+SoulEconomy.BOSS_REWARD,"retry retains once-only ledger")
		await process_frame
		await process_frame
		check(old_host.get_ref()==null and old_boss.get_ref()==null,"previous duel objects released")
		check(wait_native(),"retry native owner")
		a._open_pause_menu()
		a._handle_resurrection_input(true,a.bodies[0])
		check(not a._engine6_duel_raise_requested,"paused duel E cannot queue a resurrection")
		a._close_pause_menu()
		a.player_hp=0.0
		a._handle_resurrection_input(true,a.bodies[0])
		check(not a._engine6_duel_raise_requested,"defeated duel E cannot queue a resurrection")
		tick(3)
		check(a.player_hp==0.0 and a._campaign_defeat_frozen and not a._active_map().cleared,"defeated duel stays frozen")
		a._input(key(KEY_R))
		check(a._entry_preparing(),"R returns to preparation")
		check(a.player_hp==a.player_target.max_hp and roster()==initial,"defeated duel restores roster and HP")
		a._begin_entry_combat()
		check(wait_native(),"defeat retry native owner")
		a.field_boss.hp=0.0
		tick(1)
		check(a._active_map().cleared and a._souls.balance==before+SoulEconomy.BOSS_REWARD,"second victory does not pay again")
	a.free()
	await process_frame
	print("HANDOFF_TERMINAL checks=",checks," failures=",failures)
	quit(int(failures>0))
