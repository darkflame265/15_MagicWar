extends SceneTree

func _initialize() -> void:
	var inventory := ArtifactInventory.new()
	var ok := inventory.offer("lord") and inventory.pending.size() == 3
	ok = ok and inventory.choose(ArtifactInventory.Relic.CROWN)
	ok = ok and not inventory.offer("lord") and inventory.offer("next")
	ok = ok and not inventory.pending.has(ArtifactInventory.Relic.CROWN)
	var battle := BattalionBattle.new()
	battle.setup_prologue(Rect2(0,0,1200,900),BarrierSystem.new(),BattleSpells.new())
	battle._add_squad(0,BattalionBattle.Role.SKELETON,Vector2(300,400),Vector2.ZERO,1,true)
	battle._add_squad(1,BattalionBattle.Role.RANGED,Vector2(800,400),Vector2.ZERO,3)
	for unit in battle.squads[-1].soldiers:
		unit.hp = 0.0
	var raised := battle.raise_fallen_enemies(Vector2(600,450),PackedInt32Array(),true)
	ok = ok and raised.size() == 3 and battle.temporary_relic_count() == 3
	ok = ok and battle.raise_fallen_enemies(Vector2(600,450),PackedInt32Array(),true).is_empty()
	ok = ok and battle.legion_counts()[ArmyFormation.WEAK] == 1
	var roster := battle.send_survivors(Vector2(100,400))
	ok = ok and roster.size() == 1 and battle.temporary_relic_count() == 0
	print("PASS artifact inventory and temporary legion" if ok else "FAIL artifact inventory and temporary legion")
	quit(0 if ok else 1)
