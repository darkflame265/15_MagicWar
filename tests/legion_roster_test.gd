extends SceneTree

func _initialize() -> void:
	var battle := BattalionBattle.new()
	battle.setup_prologue(Rect2(0,0,1600,1200),BarrierSystem.new(),BattleSpells.new())
	var expected := {}
	for role in [BattalionBattle.Role.TRAVELER,BattalionBattle.Role.RANGED,BattalionBattle.Role.SHIELD,BattalionBattle.Role.MAGE,BattalionBattle.Role.KNIGHT,BattalionBattle.Role.CLERIC]:
		var count := 8
		battle._add_squad(1,role,Vector2(900,500),Vector2.ZERO,count)
		var squad := battle.squads[-1]
		for unit in squad.soldiers:
			unit.hp = 0.0
		squad.count = 0
		expected[BattalionBattle.recruited_role(role)] = count
	battle.counts.y = 0
	var map := BattleStage.new()
	map.battle = battle
	map.cleared = true
	map.recruit_fallen_enemies(Vector2(600,450))
	var ok := map.victory_recruits == 48 and battle.counts.x == 48
	map.recruit_fallen_enemies(Vector2(600,450))
	ok = ok and battle.counts.x == 48
	var roster := battle.send_survivors(Vector2(300,500))
	var next := BattalionBattle.new()
	next.setup_prologue(Rect2(0,0,1600,1200),BarrierSystem.new(),BattleSpells.new())
	next.deploy_survivors(roster,PackedInt32Array([0,0,0,0,0]))
	var actual := {}
	for squad in next.squads:
		if squad.team == 0:
			actual[squad.role] = int(actual.get(squad.role,0))+squad.count
	ok = ok and next.counts.x == 48 and actual == expected
	print("PASS unrestricted recruitment and transfer" if ok else "FAIL unrestricted recruitment and transfer")
	quit(0 if ok else 1)
