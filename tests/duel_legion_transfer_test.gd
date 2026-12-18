extends SceneTree
const DT:=1.0/60.0
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func ticks(a,n: int) -> void:
	for i in n:
		a._physics_process(DT)

func wait_native(a) -> bool:
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:
			break
		ticks(a,1)
	return is_instance_valid(a._engine6)

# Include every legion role, including those outside the legacy five upgrade slots.
func roster(battle: BattalionBattle) -> Dictionary:
	var result: Dictionary={}
	for squad in battle.squads:
		if squad.team!=0:continue
		for unit in squad.soldiers:
			if not unit.undead:continue
			result[unit.field_role]=result.get(unit.field_role,0)+1
			check(unit.hp==unit.max_hp,"full allied HP for role "+str(unit.field_role))
	return result

func run() -> void:
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	var loc:=DevelopmentMapMenu.Location
	a._development_maps._campaign_ai.select(5)
	a._start_development_map(loc.LORD_DUEL)
	var expected:=roster(a.battle)
	a._begin_entry_combat()
	check(wait_native(a),"duel native")
	if not is_instance_valid(a._engine6):
		a.free()
		quit(1)
		return
	var live: Array[BattalionBattle.Soldier]=[]
	for i in 120:
		live.clear()
		for unit in a._engine6.records:
			if unit.team==0 and unit.undead and unit.active and unit.hp>0.0 and not unit.deployment_pending:
				live.append(unit)
		if live.size()>=2:break
		ticks(a,1)
	check(live.size()>=2,"duel deployed allies")
	if live.size()<2:
		a.free()
		quit(1)
		return
	var grave:=live[0]
	var wounded:=live[1]
	var reserve: int=a._entry_map().deployment.pending()
	print("DUEL_INITIAL roles=",expected," reserve=",reserve)
	grave.take_damage(grave.hp,a.battle.clock)
	wounded.take_damage(wounded.hp*0.5,a.battle.clock)
	var balance: int=a._souls.balance
	a.field_boss.hp=0.0
	ticks(a,1)
	check(a._active_map().cleared,"duel cleared")
	check(a._active_map().victory_revived>0 and grave.hp==grave.max_hp,"duel victory revives fallen allies")
	check(wounded.hp==wounded.max_hp,"duel victory heals survivors")
	check(roster(a.battle)==expected,"duel restores all roles before departure")
	check(a._souls.balance==balance+SoulEconomy.BOSS_REWARD,"boss soul award")
	if a.run_exchange.visible:a._close_run_exchange()
	ticks(a,2)
	check(a._souls.balance==balance+SoulEconomy.BOSS_REWARD,"boss award not repeated")
	check(a.battle._rising.has(grave),"depart during revival")
	a._leave_village()
	check(a._campaign_location()==loc.IMPERIAL_ROAD,"duel exits to Imperial Road")
	check(roster(a.battle)==expected,"duel transfers every role including rising allies")
	a.free()
	print("DUEL_LEGION checks=",checks," failures=",failures)
	quit(int(failures>0))
