extends SceneTree

var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var field := BulletField.new()
	root.add_child(field)
	var center := Vector2(500, 500)
	var bodies := PackedVector2Array([center, Vector2(900, 500)])
	var barriers := BarrierSystem.new()
	var start := center + Vector2(65, -50)
	var finish := center + Vector2(65, 50)
	_check(barriers.can_place(0, center, center + Vector2(-140, 30).limit_length(140), center + Vector2(140, 30).limit_length(140), bodies), "wall within range")
	_check(not barriers.can_place(0, center, start, center + Vector2(141, 0), bodies), "local enemy wall validation retains its reach")
	var field_bounds := BattalionBattle.FIELD
	_check(barriers.can_place_path(PackedVector2Array([Vector2(2700, 900), Vector2(2700, 1090)]), field_bounds), "player wall can be placed across the field")
	_check(not barriers.can_place_path(PackedVector2Array([Vector2(3190, 910), Vector2(3220, 950)]), field_bounds), "player wall clips at the field boundary")
	_check(not barriers.can_place(0, center, center - Vector2(0, 80), center + Vector2(0, 80), bodies), "wall overlaps body")
	_check(barriers.place(0, center, start, finish, bodies), "place wall")
	var wall := barriers.walls[0]
	wall.hp = 10
	field.spawn(Vector2(620, 500), Vector2(-1600, 0), 1, 4, 2)
	field.spawn(Vector2(590, 500), Vector2(-1600, 0), 1, 100, 2)
	barriers.advance(BarrierSystem.DEPLOY_DELAY)
	var hits := field.advance(0.1, barriers, bodies, false)
	_check(is_equal_approx(hits.x, 4.0) and wall.hp <= 0.0, "first arrival breaks wall, second reaches player")
	field.clear()
	barriers = BarrierSystem.new()
	barriers.place(0, center, start, finish, bodies)
	wall = barriers.walls[0]
	field.spawn(Vector2(565, 500), Vector2.ZERO, 1, 3, 2)
	field.advance(0.01, barriers, bodies, false)
	_check(is_equal_approx(wall.hp, wall.max_hp) and field.count == 1, "pending wall has no collision")
	barriers.advance(BarrierSystem.DEPLOY_DELAY)
	field.advance(0.01, barriers, bodies, false)
	_check(is_equal_approx(wall.hp, wall.max_hp - 3.0) and field.count == 0, "deploy catches overlapping hostile bullet")
	field.spawn(Vector2(530, 500), Vector2(5000, 0), 0, 7, 2)
	hits = field.advance(0.1, barriers, bodies, false)
	_check(is_equal_approx(hits.y, 7.0) and is_equal_approx(wall.hp, wall.max_hp - 3.0), "friendly bullet passes through")
	_test_mixed_teams(field)
	_test_formation_cover(field)
	_test_cover(field)
	_test_counter(field)
	_test_impact_points(field)
	_test_freeform_wall()
	var arena := preload("res://arena.tscn").instantiate()
	root.add_child(arena)
	_check(arena.tactics != null and arena.battle == null and arena.tactics.allies.size() == 8, "normal startup opens the two-squad trial")
	arena._reset(false)
	arena._begin_focus(Vector2(440, 560))
	_check(is_equal_approx(Engine.time_scale, 0.3), "focus slows game")
	arena._cancel_focus()
	_check(is_equal_approx(Engine.time_scale, 1.0) and is_equal_approx(arena.barriers.mana[0], 92.0), "cancel restores speed and charges mana")
	arena._cancel_focus()
	_check(is_equal_approx(arena.barriers.mana[0], 92.0), "focus cost charged only once")
	_test_tactical_spells(arena)
	_test_cleric_squad(arena)
	_test_golem_lifetime_and_aim()
	_test_support(arena, field)
	_test_battle(arena)
	_test_escort_and_boss(field)
	_test_unsupported_army(arena)
	print("MagicWar: %d failed checks" % failures)
	quit(failures)

func _test_mixed_teams(field: BulletField) -> void:
	field.clear()
	var positions := PackedVector2Array([Vector2(500, 500), Vector2(2900, 600), Vector2(3050, 600)])
	var units := PackedVector4Array([Vector4.ZERO, Vector4(0, 1, 0, 0.82), Vector4(1, -1, 0, 0)])
	var bounds := BattalionBattle.FIELD
	field.spawn(Vector2(3000, 600), Vector2(-1000, 0), 1, 10.0, 1.0)
	field.spawn(Vector2(2800, 600), Vector2(1500, 0), 0, 10.0, 1.0)
	field.advance(0.20, BarrierSystem.new(), positions, false, units, bounds)
	_check(is_equal_approx(field.damage_by_body[1], 1.8), "shield reduces frontal enemy damage")
	_check(is_equal_approx(field.damage_by_body[2], 10.0), "friendly shot passes through shield beyond duel bounds")
	field.spawn(Vector2(2800, 600), Vector2(1000, 0), 1, 10.0, 1.0)
	field.advance(0.15, BarrierSystem.new(), positions, false, units, bounds)
	_check(is_equal_approx(field.damage_by_body[1], 10.0), "rear shot bypasses directional protection")

func _test_cover(field: BulletField) -> void:
	field.clear()
	var barriers := BarrierSystem.new()
	var ally := Vector2(500, 500)
	var positions := PackedVector2Array([Vector2(400, 620), ally, Vector2(750, 500)])
	var units := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4(1, 0, 0, 0)])
	var bounds := BattalionBattle.FIELD
	field.spawn(Vector2(620, 500), Vector2(-1500, 0), 1, 8.0, 1.0, 6.0)
	var points := PackedVector2Array()
	for i in 9:
		points.append(ally + Vector2.from_angle(lerpf(-1.05, 1.05, i / 8.0)) * 48.0)
	var hp := barriers.health(barriers.path_length(points))
	var cost := barriers.cost(barriers.path_length(points))
	_check(barriers.place_path(points, bounds) and not barriers.can_place_path(points, bounds), "freeform walls share resource and cooldown")
	_check(is_equal_approx(barriers.mana[0], 100.0 - cost), "arc charges path-length cost once")
	field.advance(0.01, barriers, positions, false, units, bounds)
	_check(field.count == 1, "cover does not block before deploying")
	barriers.advance(BarrierSystem.DEPLOY_DELAY)
	field.advance(0.10, barriers, positions, false, units, bounds)
	_check(is_zero_approx(field.damage_by_body[1]) and is_equal_approx(barriers.walls[0].hp, hp - 8.0), "arc blocks heavy shot and overlapping segments charge damage once")
	field.spawn(Vector2(500, 620), Vector2(0, -1500), 1, 8.0, 1.0, 6.0)
	field.spawn(Vector2(640, 500), Vector2(1500, 0), 0, 10.0, 1.0, 1.0, BattalionBattle.ALLIED_BOSS_DAMAGE)
	field.advance(0.10, barriers, positions, false, units, bounds, bounds, 2)
	_check(is_equal_approx(field.damage_by_body[1], 48.0), "unprotected ally takes heavy damage from flank")
	_check(is_equal_approx(field.damage_by_body[2], 10.0 * BattalionBattle.ALLIED_BOSS_DAMAGE), "allied shot uses reduced damage against boss body")
	field.spawn(Vector2(545, 620), Vector2(-1500, 0), 1, 8.0, 1.0, 6.0)
	field.advance(0.10, barriers, positions, false, units, bounds)
	_check(is_equal_approx(field.damage_by_body[0], 8.0), "boss heavy shot retains player damage")

	field.clear()
	barriers = BarrierSystem.new()
	var tie_wall := PackedVector2Array([Vector2(490, 465), Vector2(490, 535)])
	barriers.place_path(tie_wall, bounds)
	barriers.advance(BarrierSystem.DEPLOY_DELAY)
	field.spawn(Vector2(435, 500), Vector2(1000, 0), 1, 9.0, 1.0)
	field.advance(0.10, barriers, positions, false, units, bounds)
	_check(is_zero_approx(field.damage_by_body[1]) and barriers.walls[0].hp < barriers.walls[0].max_hp, "simultaneous body and wall contact favors wall")

func _test_counter(field: BulletField) -> void:
	field.clear()
	var trial := CounterEncounter.new()
	var barriers := BarrierSystem.new()
	var player := Vector2(480, 510)
	trial.advance(0.0, 1.8, player, field)
	_check(trial.aiming and trial.attack_target == CounterEncounter.ARTILLERY, "first attack warns toward artillery")
	trial.advance(0.0, 2.8, player, field)
	trial.collect(player)
	var point := trial.attack_target + trial.attack_target.direction_to(trial.attack_from) * 110.0
	var side := trial.attack_from.direction_to(trial.attack_target).orthogonal() * 23.0
	barriers.place_path(PackedVector2Array([point - side, point + side]), BattalionBattle.FIELD)
	barriers.advance(BarrierSystem.DEPLOY_DELAY)
	field.advance(2.0, barriers, trial.positions, false, trial.units)
	trial.apply_hits(field.damage_by_body, 2.8)
	_check(trial.artillery_health >= CounterEncounter.ARTILLERY_HP - 13.0, "short wall absorbs the majority of the artillery volley")
	_check(trial.claim_counter(barriers.walls, 2.8) and trial.charge_position.is_equal_approx(point), "marked hit charges the position of the wall")
	_check(not trial.claim_counter(barriers.walls, 2.9), "same barrage cannot charge twice")
	field.clear()
	_check(trial.fire_counter(trial.enemies[0].position, 3.0, field) and not trial.has_charge(3.0), "counter consumes charge")
	field.advance(1.0, barriers, trial.positions, false, trial.units)
	var health := trial.enemies[0].hp
	trial.apply_hits(field.damage_by_body, 4.0)
	_check(trial.enemies[0].hp < health, "counter actually hits the enemy")
	trial.advance(0.0, 4.0, player, field)
	trial.collect(player)
	field.advance(1.0, barriers, trial.positions, false, trial.units)
	var allied_return_fire := false
	for i in range(2, field.damage_by_body.size()):
		allied_return_fire = allied_return_fire or field.damage_by_body[i] > 0.0
	_check(allied_return_fire, "saved artillery returns fire")

func _test_impact_points(field: BulletField) -> void:
	field.clear()
	var barriers := BarrierSystem.new()
	var player := Vector2(480, 510)
	var target := Vector2(900, 510)
	var positions := PackedVector2Array([player, target])
	field.spawn(target - Vector2(60, 0), Vector2(900, 0), 0, 11.0, 1.0, 1.0, 1.0, CounterEncounter.COUNTER_KIND)
	field.advance(0.10, barriers, positions, false)
	var hit := field.impacts
	_check(hit.size() == 6, "counter hit publishes one impact")
	if hit.size() == 6:
		_check(Vector2(hit[0], hit[1]).is_equal_approx(target - Vector2(14, 0)) and int(hit[4]) == CombatEffects.COUNTER, "counter effect starts at the contact surface")
	field.spawn(player + Vector2(60, 0), Vector2(-900, 0), 1, 11.0, 1.0)
	field.advance(0.10, barriers, positions, false)
	hit = field.impacts
	_check(hit.size() == 6 and hit[2] == -1.0 and int(hit[4]) == CombatEffects.PLAYER, "player impact retains incoming direction")
	field.clear()
	_check(field.impacts.is_empty(), "restart discards pending impact feedback")

func _test_formation_cover(field: BulletField) -> void:
	var barriers := BarrierSystem.new()
	var bodies := PackedVector2Array([Vector2(400, 700), Vector2(500, 500), Vector2(450, 520)])
	var units := PackedVector4Array([Vector4.ZERO, Vector4(0, 1, 0, 0.82), Vector4.ZERO])
	field.clear()
	field.spawn(Vector2(630, 520), Vector2(-1000, 0), 1, 10, 1)
	field.advance(0.25, barriers, bodies, false, units)
	_check(is_equal_approx(field.damage_by_body[1], 1.8) and field.damage_by_body[2] == 0, "front shield edge catches a shot outside the soldier body")
	units[1] = Vector4(0, -1, 0, 0.82)
	field.spawn(Vector2(630, 520), Vector2(-1000, 0), 1, 10, 1)
	field.advance(0.25, barriers, bodies, false, units)
	_check(field.damage_by_body[1] == 0 and field.damage_by_body[2] == 10, "turning the shield away opens the same lane")
	var cover := FormationCover.new(barriers, true)
	var ruin := cover.ruins[0]
	var center := ruin.midpoint()
	var axis := ruin.points[0].direction_to(ruin.points[1]).orthogonal()
	for team in 2:
		field.spawn(center + axis * 55, -axis * 800, team, 10, 1)
		axis = -axis
	field.advance(0.15, barriers, bodies, false, units)
	_check(field.count == 0 and is_inf(ruin.hp), "solid ruin blocks projectiles from both teams")
	var threat := center + axis * 270
	var hide := cover.cover_point(0, threat, false)
	var peek := cover.cover_point(0, threat, true)
	_check(cover.screened_by_ruin(0, threat, hide) and not cover.screened_by_ruin(0, threat, peek), "cover seat hides the archer and its peek position clears the same edge")
	var first := cover.assign(1, -1, hide, threat)
	var second := cover.assign(2, -1, hide, threat)
	_check(first >= 0 and second != first, "living soldiers reserve distinct cover positions")
	cover.release(first, 1)
	_check(cover.assign(3, -1, hide, threat) == first, "vacated cover can be reused")
	barriers.cast_ward(0, Vector2(540, 520), Vector2(680, 520))
	for i in 5:
		field.spawn(Vector2(600 + i * 2, 520), Vector2(-1000, 0), 1, 12, 1)
	field.advance(0.25, barriers, bodies, false, units)
	_check(field.damage_by_body[2] == 12 and field.absorbed == 0, "mage ward breaks on the fourth arrow and gives no player support XP")
	_check(barriers.mana[0] == 100 and barriers.ready_at[0] == 0, "squad ward uses its own cooldown")
	field.clear()
	var trial := TacticalTrial.new()
	trial.phase = 1
	trial._start_phase(0)
	var player := Vector2(515, 638)
	var saw_ward := false
	var saw_hide := false
	for frame in 180:
		var clock := (frame + 1) / 60.0
		trial.advance(clock, player, field)
		saw_ward = saw_ward or trial.ward_ready > clock
		for ally in trial.allies:
			saw_hide = saw_hide or ally.hiding
		trial.collect(player)
		field.advance(1.0 / 60, trial.cover.barriers, trial.positions, false, trial.units, TacticalTrial.FIELD, TacticalTrial.FIELD)
		trial.apply_hits(field.damage_by_body, clock)
	_check(saw_ward and saw_hide, "flanking volleys trigger a squad ward and retreat to cover")
	field.clear()

func _test_freeform_wall() -> void:
	var barriers := BarrierSystem.new()
	var closed := BarrierStroke.new(Vector2(500, 500))
	for point in [Vector2(550, 500), Vector2(550, 550), Vector2(500, 550), Vector2(500, 500)]:
		closed.sample(point)
	_check(closed.length == 200.0 and closed.points[0] == closed.points[-1], "closed stroke uses its perimeter")
	_check(barriers.place_path(closed.points, BattalionBattle.FIELD), "freeform wall can begin on a character")
	closed.points.clear()
	_check(barriers.walls[0].points.size() == 5, "installed shape survives clearing the input buffer")
	var capped := BarrierStroke.new(Vector2(600, 600))
	capped.sample(Vector2(770, 600))
	capped.sample(Vector2(770, 800))
	capped.sample(Vector2(900, 900), true)
	_check(capped.length == BarrierSystem.MAX_LENGTH and capped.points[-1].is_equal_approx(Vector2(770, 710)), "stroke freezes at length cap along segment rather than endpoint distance")

func _test_golem_lifetime_and_aim() -> void:
	var spells := BattleSpells.new()
	var cover := FormationCover.new(BarrierSystem.new(), true)
	var home := Vector2(420, 450)
	_check(spells.summon(home, 0.0, TacticalTrial.FIELD, cover) and spells.hp == 520.0, "golem spawns with five times its former HP")
	var chosen := home + Vector2(45, 0)
	var other := home + Vector2(0, 50)
	spells.advance(0.01, 0.3, cover, PackedVector2Array([chosen, other]), PackedInt64Array([11, 12]))
	var result := spells.advance(0.01, 0.6, cover, PackedVector2Array([home + Vector2(18, 0), chosen]), PackedInt64Array([12, 11]))
	_check(result == 1 and spells.facing == Vector2.RIGHT, "golem strikes its locked target when enemies reorder")
	spells.advance(0.01, 1.4, cover, PackedVector2Array([chosen]), PackedInt64Array([11]))
	result = spells.advance(0.01, 1.7, cover, PackedVector2Array([home + Vector2(80, 0), chosen]), PackedInt64Array([11, 12]))
	_check(result == -1 and spells.slam_at == 1.7, "golem misses when its target retreats and still shows a slam")
	spells.hp -= 68
	spells.point += Vector2(50, 0)
	spells.advance(0.6, 35.0, cover, PackedVector2Array(), PackedInt64Array())
	_check(spells.hp == 452.0 and spells.point == home, "golem keeps damage and returns home after its former expiration")
	var replacement := home + Vector2(120, 0)
	_check(spells.summon(replacement, 35.0, TacticalTrial.FIELD, cover) and spells.point == replacement and spells.hp == 520.0, "recast replaces the active golem")
	spells.hp = 0
	_check(not spells.taunts(replacement), "destroyed golem stops drawing attacks")

func _test_tactical_spells(arena: Node2D) -> void:
	arena._reset(false, false, false, true)
	var trial: TacticalTrial = arena.tactics
	var mage := trial.enemies[0]
	for i in 44:
		arena._physics_process(1.0 / 60)
	_check(trial.attacks.size() == 1, "mage starts ground cast")
	arena.spells.shoot(arena.bodies[0], mage.point, arena.barriers.clock, arena.bullets)
	_check(mage.stopped_until == 0 and trial.attacks.size() == 1, "lightning waits for projectile contact")
	for i in 36:
		arena._physics_process(1.0 / 60)
	_check(mage.stopped_until > arena.barriers.clock and trial.attacks.is_empty(), "lightning impact interrupts the pending cast")
	arena._reset(false, false, false, true)
	trial = arena.tactics
	trial.phase = 1
	trial._start_phase(0)
	var bait := Vector2(1292, 455)
	_check(arena.spells.summon(bait, 0.10, TacticalTrial.FIELD, trial.cover), "golem spawns on valid point")
	var first_foe := trial.enemies[0]
	for i in 82:
		arena._physics_process(1.0 / 60)
	_check(first_foe.hp < first_foe.max_hp and trial.attacks[0].target_group == 3, "golem strikes and draws the next volley")
	var source: Vector2 = arena.bodies[0]
	var recipients: Array = trial.spell_targets(source)[0]
	var distant := trial.allies[0].point
	arena._release_blink(Vector2(435, 440))
	_check(arena.bodies[0] == Vector2(435, 440) and recipients[0].blink_until > arena.barriers.clock and trial.allies[0].point == distant, "blink moves only nearby allies")
	_check(trial.attacks[0].target.distance_to(bait) < 55.0, "blink leaves the committed enemy volley in place")
	arena._reset(false, false, false, true)
	var start := Vector2(1550, 500)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_RIGHT
	down.pressed = true
	down.position = start
	arena._input(down)
	arena._sample_stroke(start + Vector2(45, 72))
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_RIGHT
	up.position = start + Vector2(110, 85)
	arena._input(up)
	arena._physics_process(1.0 / 60)
	_check(arena.barriers.walls.size() == 3 and arena.barriers.walls[-1].points.size() == 3 and Engine.time_scale == 1.0, "F5 right-drag commits curved wall using shared focus")

func _test_cleric_squad(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	var cleric_squads := battle.squads.filter(func(squad: BattalionBattle.Squad) -> bool: return squad.role == BattalionBattle.Role.CLERIC)
	_check(battle.counts == Vector2i(60, 60) and cleric_squads.size() == 2, "each army fields a cleric squad within its original population")
	var squad: BattalionBattle.Squad = cleric_squads[1]
	_check(squad.count == 3 and squad.escort >= 0, "three clerics travel with a shield escort")
	var patient := battle.squads[11].soldiers[1]
	patient.position = squad.center + Vector2(45, 0)
	patient.hp = patient.max_hp * 0.3
	battle._advance_cleric(squad)
	var interrupted := squad.healer
	_check(interrupted != null and squad.patient == patient, "squad selects one caster and one wounded ally")
	if interrupted == null:
		return
	battle.collect_bodies(arena.bodies[0])
	battle.hit_lightning(battle._body_owners.find(interrupted) + 1, battle.clock)
	battle._advance_cleric(squad)
	_check(squad.healer == null and is_equal_approx(patient.hp, patient.max_hp * 0.3), "stun interrupts the pending heal")
	battle.clock = 0.5
	battle._advance_cleric(squad)
	_check(squad.healer != null and squad.healer != interrupted, "another cleric can take over")
	battle.clock = 1.2
	battle._advance_cleric(squad)
	_check(is_equal_approx(patient.hp, patient.max_hp * 0.5) and is_equal_approx(squad.heal_ready, 6.2), "squad heals once and starts the shared cooldown")
	battle.clock = 2.0
	battle._advance_cleric(squad)
	_check(squad.healer == null, "remaining squad members honor the shared cooldown")

func _test_support(arena: Node2D, field: BulletField) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	var nearby := battle.squads[0].soldiers[0]
	var outside := battle.squads[0].soldiers[1]
	var fallen := battle.squads[0].soldiers[2]
	var opponent := battle.command_squad.soldiers[0]
	var center: Vector2 = arena.bodies[0]
	nearby.position = center + Vector2(100, 0)
	outside.position = center + Vector2(231, 0)
	opponent.position = center + Vector2(25, 0)
	fallen.position = center
	fallen.hp = 0.0
	nearby.hp = 20.0
	arena.player_hp = 60.0
	for key in [KEY_1, KEY_2, KEY_3]:
		var press := InputEventKey.new()
		press.physical_keycode = key
		press.pressed = true
		arena._input(press)
	_check(arena.player_hp == 85.0 and nearby.hp == 20.0 + nearby.max_hp * 0.25, "number keys heal player and nearby ally")
	_check(outside.support.shield == 0.0 and opponent.support.shield == 0.0 and fallen.hp == 0.0, "support leaves enemies, out-of-range and fallen units alone")
	arena._hurt_player(30.0)
	_check(arena.player_hp == 77.0 and arena.player_support.shield == 0.0, "shield absorbs before health and excess damage carries over")
	arena._cast_support(SupportStatus.Skill.SHIELD)
	_check(arena.player_support.shield == 0.0 and arena.barriers.mana[0] == 100.0, "cooldown blocks early reuse and support costs no wall mana")
	nearby.position = center + Vector2(400, 0)
	_check(nearby.support.shielded(1.0) and not nearby.support.shielded(2.5), "shield is attached to cast recipient and expires")
	field.clear()
	CounterEncounter.launch_counter(Vector2(600, 500), Vector2.RIGHT, field, arena.player_support.attack_multiplier(4.0))
	var hits := field.advance(0.2, BarrierSystem.new(), PackedVector2Array([Vector2(400, 500), Vector2(730, 500)]), false)
	_check(hits.y > 42.0 * 5.0 and arena.player_support.attack_multiplier(5.0) == 1.0, "boosted projectiles retain damage set at firing")
	arena._reset(false, false, true)
	arena.bodies[0] = CounterEncounter.ARTILLERY
	arena.encounter.artillery_health = 40.0
	arena._cast_support(SupportStatus.Skill.HEAL)
	_check(arena.encounter.artillery_health == 66.25, "F4 artillery receives nearby support")

func _test_battle(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	_check(battle.counts == Vector2i(60, 60) and arena.camera.enabled, "battle begins with two armies and tracking camera")
	var first_position := battle.squads[0].center
	var saw_aim := false
	for i in 540:
		arena._physics_process(1.0 / 60.0)
		for squad in battle.squads:
			saw_aim = saw_aim or squad.state == BattalionBattle.State.AIM
	_check(battle.squads[0].center.distance_to(first_position) > 100.0 and saw_aim, "formations advance and aim")
	_test_field_boss(arena)

func _test_field_boss(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	arena.player_hp = 43.0
	var player_position: Vector2 = arena.bodies[0]
	var live_soldier := battle.squads[0].soldiers[0]
	var command := battle.command_squad
	battle.rally(battle.squads[0].center)
	var ordered := 0
	for squad in battle.squads:
		if squad.rally_rank >= 0:
			ordered += 1
	_check(ordered == 3, "rally orders only the three nearest allied squads")
	for soldier in command.soldiers:
		soldier.hp = 0.0
	arena._physics_process(1.0 / 60.0)
	var boss: FieldBoss = arena.field_boss
	_check(boss != null and not boss.active and boss.position.is_equal_approx(command.center), "command defeat starts warning at its position")
	_check(arena.bodies[0] == player_position and arena.battle == battle and arena.camera.enabled, "boss warning preserves battlefield and player")
	_check(is_equal_approx(arena.player_hp, 43.0) and live_soldier.hp > 0, "boss warning keeps current health and survivors")
	arena.barriers.clock = boss.arrives_at
	arena._physics_process(1.0 / 60.0)
	_check(boss.active and battle.boss_body > 0, "boss joins battlefield collision after warning")
	arena.bullets.spawn(boss.position + Vector2(28, 0), Vector2(-1500, 0), 0, 11, 1)
	arena._physics_process(1.0 / 60.0)
	_check(boss.hp < FieldBoss.MAX_HP, "boss takes projectile damage through shared collision")
	arena._reset(false, true)
	arena.battle.clock = BattalionBattle.DURATION - FieldBoss.WARNING_TIME
	arena.barriers.clock = arena.battle.clock
	arena._physics_process(1.0 / 60.0)
	_check(arena.field_boss != null and is_equal_approx(arena.field_boss.arrives_at, BattalionBattle.DURATION), "boss is scheduled by 75 seconds with command alive")
	arena._reset(false)
	_check(not arena.camera.enabled and arena.battle == null and arena.field_boss == null, "practice duel uses fixed camera")

func _test_escort_and_boss(field: BulletField) -> void:
	var battle := BattalionBattle.new()
	battle.setup(false)
	field.clear()
	var player := Vector2(1240.0, 1000.0)
	battle.rally(Vector2(300.0, 300.0))
	_check(battle.rally_count == 0, "rally cannot call distant troops")
	battle.rally(player)
	_check(battle.rally_count == 3, "rally takes up to three local squads")
	battle.advance(1.0 / 60.0, field, player + Vector2(25, 0))
	_check(battle.rally_point == player + Vector2(25, 0) and battle.squads[0].soldiers[0].guard_facing != Vector2.ZERO, "escort follows player with outward shields")
	battle.rally(player)
	_check(battle.rally_count == 0 and battle.squads[0].rally_rank < 0, "second order releases escort")
	var commander := FieldBoss.new(Vector2(1800, 1000), 0.0)
	var barriers := BarrierSystem.new()
	var bodies := PackedVector2Array([player, commander.position])
	commander.advance(0.0, player, player, player, barriers, field, bodies)
	commander._attack_index = 1
	commander._lock_attack(player, player, player, false)
	var end := commander.charge_end
	barriers.clock = 2.1
	commander.advance(0.01, player + Vector2(0, 450), player, player, barriers, field, bodies)
	_check(commander.dashing and commander.charge_end == end, "charge keeps its telegraphed destination")
	commander.advance(0.1, player, player, player, barriers, field, bodies)
	_check(commander.charge_hits(commander.position, 11) and not commander.charge_hits(commander.position, 11), "charge hits a target once")
	commander.hp = FieldBoss.MAX_HP * 0.5
	commander._attack_index = 0
	commander._lock_attack(player, player, player, true)
	_check(commander.pattern == FieldBoss.Pattern.FLANK and commander.wing_origins[0].distance_to(commander.wing_origins[1]) > 300.0, "half health opens the two-wing volley")

func _test_unsupported_army(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	battle._reinforcements = Vector2i.ONE
	for squad in battle.squads:
		if squad.team == 1:
			for soldier in squad.soldiers:
				soldier.hp = 0.0
	arena.field_boss = FieldBoss.new(Vector2(1520, 1000), 0.0)
	arena.bodies[0] = Vector2(70, 1900)
	for i in 7200:
		arena._physics_process(1.0 / 60.0)
		arena.player_hp = 100.0
		if battle.counts.x == 0 or arena.field_boss.hp <= 0.0:
			break
	_check(battle.counts.x == 0 and arena.field_boss.hp > 0.0 and arena.field_boss.hp < FieldBoss.MAX_HP, "unassisted 60 troops pressure boss but lose")

func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
