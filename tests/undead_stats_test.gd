extends SceneTree

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)

func make_battle() -> BattalionBattle:
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(-1000,-1000,4000,3000),BarrierSystem.new(),null)
	return battle

func _run() -> void:
	var role := BattalionBattle.Role
	var battle := make_battle()
	for kind in [role.SKELETON,role.GIANT_SKELETON,role.SHIELD,role.RANGED,role.MAGE,role.CLERIC,role.KNIGHT]:
		battle._add_squad(1,kind,Vector2(1200,100),Vector2.ZERO,1)
		var enemy := battle.squads[-1].soldiers[0]
		check(enemy.max_hp == BattalionBattle.role_health(kind),"enemy unchanged "+str(kind))
		enemy.take_damage(enemy.hp,0.0)
		battle.squads[-1].count = 0
		battle.counts.y -= 1
	var recruited := battle.raise_fallen_enemies(Vector2(-500,-500))
	check(recruited.size() == 7 and battle.counts.x == 7,"one recruit per fallen enemy")
	check(battle.raise_fallen_enemies(Vector2.ZERO).is_empty(),"no duplicate recruits")
	for squad in battle.squads:
		if squad.team != 0:
			continue
		var soldier := squad.soldiers[0]
		var expected := maxf(1.0,roundf(BattalionBattle.role_health(squad.role)*0.5))
		check(soldier.undead and soldier.max_hp == expected and soldier.hp == expected,"raised stats "+str(squad.role))
		check(soldier.rise_until > 0.0,"original rise animation retained")
		battle.advance_victory(SkeletonInfantry.RISE_TIME+0.1)
		soldier.take_damage(soldier.hp,battle.clock)
		squad.count -= 1
		battle.counts.x -= 1
		battle.clock += SkeletonInfantry.FALL_TIME+0.1
		check(battle.resurrect(soldier,soldier.position),"normal resurrection "+str(squad.role))
		check(soldier.max_hp == expected and soldier.hp == expected,"repeat raise not halved")
	# Separate controlled transfer including wounded/full/dead, item and rank changes.
	var source := make_battle()
	source._add_squad(0,role.GIANT_SKELETON,Vector2.ZERO,Vector2.ZERO,1,true)
	source._add_squad(0,role.SHIELD,Vector2(200,0),Vector2.ZERO,1,true)
	source._add_squad(0,role.RANGED,Vector2(400,0),Vector2.ZERO,1,true)
	source._add_squad(0,role.MAGE,Vector2(600,0),Vector2.ZERO,1,true)
	var giant := source.squads[0].soldiers[0]
	var shield := source.squads[1].soldiers[0]
	var archer := source.squads[2].soldiers[0]
	var mage := source.squads[3].soldiers[0]
	check(giant.max_hp == 40 and shield.max_hp == 7 and archer.max_hp == 4 and mage.max_hp == 4,"expected base HP")
	check(SoldierFire.power(archer,false,0.0) == 1 and SoldierFire.power(mage,true,0.0) == 1,"integer projectile floor")
	var target := CombatTarget.new()
	target.team = 1
	target.hp = 100
	target.max_hp = 100
	BattleMelee.apply_contact(source,giant,target,4.0,Vector2.ZERO,Vector2.RIGHT,false)
	check(target.hp == 98,"melee half damage")
	BattleMelee.apply_contact(source,giant,target,7.0,Vector2.ZERO,Vector2.RIGHT,false)
	check(target.hp == 95,"odd power rounds down")
	source.set_item_damage(2.0)
	check(SoldierFire.power(mage,true,0.0) == 2,"item damage multiplies reduced power")
	BattleMelee.apply_contact(source,giant,target,4.0,Vector2.ZERO,Vector2.RIGHT,false)
	check(target.hp == 91,"melee item damage retained")
	source.set_item_health(2.0)
	check(giant.max_hp == 80 and giant.hp == 80,"item health multiplies half base")
	giant.hp = 20.0
	var ranks := PackedInt32Array([0,2,0,0,2])
	source.apply_army_ranks(ranks)
	check(giant.max_hp == 96 and giant.hp == 24,"rank recalculation retains ratio and penalty")
	source.set_item_health(2.0)
	check(giant.max_hp == 96 and giant.hp == 24,"repeated item update does not compound")
	var roster := source.send_survivors(Vector2.ZERO)
	var destination := make_battle()
	destination.set_item_health(2.0)
	destination.deploy_survivors(roster,ranks)
	var moved := destination.squads[0].soldiers[0]
	check(moved.max_hp == 96 and is_equal_approx(moved.hp,24),"stage transfer preserves wounded ratio")
	check(destination.squads[1].soldiers[0].hp == destination.squads[1].soldiers[0].max_hp,"full unit transfers full")
	destination._raise_soldier(moved,moved.position)
	check(moved.max_hp == 96 and moved.hp == 96,"resurrection restores only reduced max")
	destination.set_item_health(1.0)
	check(moved.max_hp == 48 and moved.hp == 48,"removing item restores reduced base")
	var human := make_battle()
	human._add_squad(0,role.RANGED,Vector2.ZERO,Vector2.ZERO,1,false)
	human._add_squad(1,role.MAGE,Vector2(100,0),Vector2.ZERO,1,false)
	check(human.squads[0].soldiers[0].max_hp == 8.6 and SoldierFire.power(human.squads[0].soldiers[0],false,0.0) == 1,"human ally unchanged")
	check(human.squads[1].soldiers[0].max_hp == 7.6 and SoldierFire.power(human.squads[1].soldiers[0],true,0.0) == 2,"enemy mage unchanged")
	check(BattalionBattle.unit_base_power(0.0,0,true) == 0.0,"no artificial damage on zero-power action")
	print("UNDEAD_STATS_TEST checks=",checks," failures=",failures)
	quit(int(failures>0))
