extends SceneTree

func _initialize() -> void:
	var roster := LegionRoster.new()
	roster.credit(ArmyFormation.WEAK, 30)
	roster.credit(ArmyFormation.GIANT, 5)
	var ok := roster.used() == 0 and roster.capacity == 5
	roster.set_count(ArmyFormation.WEAK, 99)
	ok = ok and roster.used() == 5 and roster.assigned[ArmyFormation.WEAK] == 5
	ok = ok and not roster.set_count(ArmyFormation.GIANT, 1)
	roster.set_count(ArmyFormation.WEAK, 1)
	roster.set_count(ArmyFormation.GIANT, 5)
	ok = ok and roster.used() == 5 and roster.assigned[ArmyFormation.GIANT] == 1
	roster.set_count(ArmyFormation.GIANT, -1)
	ok = ok and roster.used() == 1 and roster.owned[ArmyFormation.GIANT] == 5
	ok = ok and not roster.set_count(ArmyFormation.MAGE, 1)
	for i in 20:
		roster.advance_clear()
	ok = ok and roster.capacity == 10
	var souls := SoulEconomy.new()
	souls.grant(50)
	ok = ok and roster.upgrade(souls) and roster.upgrade(souls)
	ok = ok and roster.capacity == 16 and souls.balance == 0
	var battle := BattalionBattle.new()
	battle.setup_prologue(Rect2(0,0,1200,900),BarrierSystem.new(),BattleSpells.new())
	roster.set_count(ArmyFormation.WEAK, 7)
	roster.set_count(ArmyFormation.GIANT, 2)
	var ranks := PackedInt32Array([0,0,0,0,0])
	battle.reconcile_legion(roster.assigned,ranks,Vector2(600,450),true)
	ok = ok and battle.legion_counts() == roster.assigned and battle.counts.x == 9
	roster.set_count(ArmyFormation.GIANT,0)
	battle.reconcile_legion(roster.assigned,ranks,Vector2(600,450),true)
	ok = ok and battle.legion_counts() == roster.assigned and battle.counts.x == 7
	for squad in battle.squads:
		for unit in squad.soldiers:
			if unit.hp <= 0.0:
				ok = ok and not battle.has_grave(unit)
	var map := BattleStage.new()
	map.battle = battle
	map.legion = roster
	map.cleared = true
	battle._add_squad(1,BattalionBattle.Role.RANGED,Vector2(900,450),Vector2.ZERO,3)
	for unit in battle.squads[-1].soldiers:
		unit.hp = 0.0
	var before := battle.counts.x
	map.recruit_fallen_enemies(Vector2(600,450))
	map.recruit_fallen_enemies(Vector2(600,450))
	ok = ok and roster.owned[ArmyFormation.ARCHER] == 3 and battle.counts.x == before
	print("PASS legion roster and deployment limits" if ok else "FAIL legion roster and deployment limits")
	quit(0 if ok else 1)
