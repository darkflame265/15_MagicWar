extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_check_nearby_shield()
	_check_blocked_route()
	_check_whirl_windup()
	print("KNIGHT ENGAGEMENT FAILURES: ", failures)
	quit(failures)

func _battle() -> BattalionBattle:
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(0, 0, 1000, 800), BarrierSystem.new(), null)
	battle._add_squad(0, BattalionBattle.Role.KNIGHT, Vector2(300, 300), Vector2.ZERO, 1)
	return battle

func _check_nearby_shield() -> void:
	var battle := _battle()
	var order := battle.knights[0]
	var knight := order.knight
	battle._add_squad(1, BattalionBattle.Role.SHIELD, Vector2(339, 300), Vector2.ZERO, 1)
	battle._add_squad(1, BattalionBattle.Role.RANGED, Vector2(485, 300), Vector2.ZERO, 1)
	var guard := battle.squads[1].soldiers[0]
	var rear := battle.squads[2].soldiers[0]
	knight.target = rear
	knight.flank_path = PackedVector2Array([Vector2(445, 300)])
	knight.advance(battle, order, 1.0 / 60.0, null)
	_check(knight.target == guard and knight.attack != BattleKnight.Attack.NONE and knight.flank_path.is_empty(),
		"nearby shield is attacked even when an old rear-unit route exists")

func _check_blocked_route() -> void:
	var battle := _battle()
	var order := battle.knights[0]
	var knight := order.knight
	battle._add_squad(1, BattalionBattle.Role.RANGED, Vector2(405, 300), Vector2.ZERO, 1)
	battle._add_squad(1, BattalionBattle.Role.MAGE, Vector2(130, 300), Vector2.ZERO, 1)
	var near := battle.squads[1].soldiers[0]
	var open := battle.squads[2].soldiers[0]
	knight.target = near
	knight.flank_path = PackedVector2Array([Vector2(365, 300)])
	battle.cover.add_footprint(PackedVector2Array([
		Vector2(345, 125), Vector2(355, 125), Vector2(355, 500), Vector2(345, 500),
	]))
	knight.advance(battle, order, 1.0 / 60.0, null)
	_check(knight.target == open and not knight.flank_path.is_empty() and knight.flank_path[0].x < 300.0,
		"blocked route is discarded and a reachable target is selected")

func _check_whirl_windup() -> void:
	var battle := _battle()
	var order := battle.knights[0]
	var knight := order.knight
	var origin := order.soldiers[0].position
	battle._add_squad(1, BattalionBattle.Role.RANGED, origin + Vector2(40, 0), Vector2.ZERO, 1)
	battle._add_squad(1, BattalionBattle.Role.MAGE, origin + Vector2(250, 0), Vector2.ZERO, 1)
	var runner := battle.squads[1].soldiers[0]
	var alternate := battle.squads[2].soldiers[0]
	knight.target = runner
	knight._begin(BattleKnight.Attack.WHIRL, origin, Vector2.RIGHT, battle.clock)
	runner.position += Vector2(180, 0)
	runner.previous = runner.position
	battle.clock = knight.attack_resolves
	knight.advance(battle, order, 1.0 / 60.0, null)
	_check(knight.attack == BattleKnight.Attack.NONE and knight.last_swing == BattleKnight.Attack.NONE
		and knight.recovery_until < battle.clock and not knight.flank_path.is_empty(),
		"empty whirl windup returns to pursuit without recovery")
	alternate.position = origin + Vector2(70, 0)
	alternate.previous = alternate.position
	knight._begin(BattleKnight.Attack.WHIRL, origin, Vector2.RIGHT, battle.clock)
	battle.clock = knight.attack_resolves
	knight.advance(battle, order, 1.0 / 60.0, null)
	_check(knight.attack == BattleKnight.Attack.WHIRL and knight.last_swing == BattleKnight.Attack.WHIRL,
		"whirl continues when another enemy can be hit")
	alternate.position += Vector2(200, 0)
	battle.clock = knight.swing_end()
	knight.advance(battle, order, 1.0 / 60.0, null)
	_check(knight.attack == BattleKnight.Attack.NONE and knight.recovery_until > battle.clock,
		"committed swing keeps its normal recovery even after enemies leave")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)
