extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(0,0,1600,960),BarrierSystem.new(),null)
	battle._add_squad(0,BattalionBattle.Role.KNIGHT,Vector2(300,300),Vector2.ZERO,1)
	battle._add_squad(1,BattalionBattle.Role.RANGED,Vector2(800,300),Vector2.ZERO,1)
	var squad := battle.knights[0]
	var unit := squad.soldiers[0]
	var knight := squad.knight
	var target := battle.squads[1].soldiers[0]
	var origin := unit.position
	battle.clock = 1.0
	knight._move(battle,squad,origin+Vector2.RIGHT*500.0,0.1)
	assert(is_equal_approx(unit.position.distance_to(origin),22.0))
	assert(knight.pursuit_dash.remaining==0.0)
	target.position = unit.position+Vector2.RIGHT*170.0
	var goal := target.position-Vector2.RIGHT*BattleKnight.approach_distance(target)
	assert(knight._can_dash_to_attack(battle,unit,target,goal,PackedVector2Array(),Vector2.INF))
	knight.recovery_until = battle.clock+0.2
	assert(not knight._can_dash_to_attack(battle,unit,target,goal,PackedVector2Array(),Vector2.INF))
	knight.recovery_until = 0.0
	origin = unit.position
	knight._move(battle,squad,goal,0.05,PackedVector2Array(),Vector2.INF,true)
	assert(is_equal_approx(unit.position.distance_to(origin),50.0))
	knight.pursuit_dash.stop(battle.clock)
	knight.target = target
	target.position = unit.position+Vector2.RIGHT*70.0
	origin = unit.position
	knight._begin(BattleKnight.Attack.WHIRL,origin,Vector2.RIGHT,battle.clock)
	battle.clock += 0.1
	knight._track_whirl(battle,squad,0.1,null)
	assert(is_equal_approx(unit.position.distance_to(origin),18.0))
	assert(knight.attack_origin.is_equal_approx(unit.position))
	var locked_origin := unit.position
	battle.clock = knight.attack_resolves-0.05
	knight._track_whirl(battle,squad,0.01,null)
	assert(unit.position.is_equal_approx(locked_origin))
	assert(knight.attack_origin.is_equal_approx(locked_origin))
	print("KNIGHT MOBILITY PASS")
	quit()
