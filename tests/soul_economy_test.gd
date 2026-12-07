extends SceneTree

func _initialize() -> void:
	var souls := SoulEconomy.new()
	var ledger := SoulEconomy.StageLedger.new()
	var ok := true
	for i in 20:
		souls.award_kill(ledger,3)
	ok = ok and souls.balance == 30 and ledger.kill_earned == 30
	ok = ok and souls.award_clear(ledger) == 10 and souls.award_clear(ledger) == 0
	ok = ok and souls.award_boss(ledger) == 50 and souls.award_boss(ledger) == 0
	var roster := LegionRoster.new()
	ok = ok and roster.upgrade(souls) and roster.capacity == 8 and souls.balance == 70
	ok = ok and roster.upgrade(souls) and roster.capacity == 11 and souls.balance == 40
	ok = ok and not roster.upgrade(souls) and souls.balance == 40
	var map := BattleStage.new()
	map.battle = BattalionBattle.new()
	map.battle.setup_prologue(Rect2(0,0,1200,900),BarrierSystem.new(),BattleSpells.new())
	map.bind_souls(souls)
	map.battle._add_squad(1,BattalionBattle.Role.SHIELD,Vector2(900,400),Vector2.ZERO,1)
	var enemy := map.battle.squads[-1].soldiers[0]
	enemy.take_damage(10000,1.0)
	enemy.take_damage(10000,2.0)
	ok = ok and souls.balance == 43
	enemy.hp = enemy.max_hp
	enemy.take_damage(10000,3.0)
	ok = ok and souls.balance == 43
	map.battle._add_squad(0,BattalionBattle.Role.SKELETON,Vector2(300,400),Vector2.ZERO,1,true)
	var ally := map.battle.squads[-1].soldiers[0]
	ally.take_damage(10000,4.0)
	ok = ok and souls.balance == 43
	var retry := BattleStage.new()
	retry.battle = BattalionBattle.new()
	retry.battle.setup_prologue(Rect2(0,0,1200,900),BarrierSystem.new(),BattleSpells.new())
	retry.soul_ledger = map.soul_ledger
	retry.bind_souls(souls)
	retry.battle._add_squad(1,BattalionBattle.Role.SHIELD,Vector2(900,400),Vector2.ZERO,1)
	retry.battle.squads[-1].soldiers[0].take_damage(10000,5.0)
	ok = ok and souls.balance == 43
	map.cleared = true
	map.award_soul_clear()
	map.award_soul_clear()
	ok = ok and souls.balance == 53
	print("PASS soul economy and dominion" if ok else "FAIL soul economy and dominion")
	quit(0 if ok else 1)
