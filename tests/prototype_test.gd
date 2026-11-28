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
	_check(barriers.breaks.size() == 1 and barriers.breaks[0].origin.is_equal_approx(Vector2(565, 500)), "player wall break starts at the collision point")
	barriers.advance(0.01)
	_check(barriers.walls.is_empty() and barriers.breaks.size() == 1, "visual shards persist after the collision wall is removed")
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
	_test_local_volley_response(field)
	_test_rear_cover_and_roles(field)
	_test_individual_attack_range(field)
	_test_firing_around_ruins(field)
	_test_cover(field)
	_test_curved_ward_break(field)
	_test_counter(field)
	_test_impact_points(field)
	_test_freeform_wall()
	var arena := preload("res://arena.tscn").instantiate()
	root.add_child(arena)
	_check(arena.tactics == null and arena.battle != null and arena.battle.counts == Vector2i(61, 61), "normal startup opens the F3 battalion battle")
	arena._reset(false)
	arena._begin_focus(Vector2(440, 560))
	_check(is_equal_approx(Engine.time_scale, 0.3), "focus slows game")
	arena._cancel_focus()
	_check(is_equal_approx(Engine.time_scale, 1.0) and is_equal_approx(arena.barriers.mana[0], 92.0), "cancel restores speed and charges mana")
	arena._cancel_focus()
	_check(is_equal_approx(arena.barriers.mana[0], 92.0), "focus cost charged only once")
	_test_tactical_spells(arena)
	_test_cleric_squad(arena)
	_test_cleric_reservations(arena)
	_test_cleric_approaches_independently(arena)
	_test_cleric_knight_threat(arena)
	_test_knight_healing_channel(arena)
	_test_golem_lifetime_and_aim()
	_test_battle_golem(arena)
	_test_golem_keeps_formation_intent(field)
	_test_support(arena, field)
	_test_battle(arena)
	_test_battle_knights(arena)
	_test_troop_health_hover(arena)
	_test_knight_short_route()
	_test_knight_keeps_approaching()
	_test_knight_boss_targeting()
	_test_broken_fronts(field)
	_test_escort_and_boss(field)
	_test_boss_projectile_damage(field)
	_test_common_boss_charge()
	_test_individual_wards(field)
	_test_combined_troop_wards(field)
	_test_wards_protect_combatants(field)
	_test_wards_prioritize_both_outer_lanes(field)
	_test_ward_forecasts_remaining_wall_health(field)
	_test_unsupported_army(arena)
	print("MagicWar: %d failed checks" % failures)
	quit(failures)

func _test_curved_ward_break(field: BulletField) -> void:
	var barriers := BarrierSystem.new()
	var points := PackedVector2Array([Vector2(540, 460), Vector2(560, 500), Vector2(540, 540)])
	barriers.cast_curved_ward(0, points)
	var ward := barriers.walls[0]
	ward.hp = 4.0
	var bodies := PackedVector2Array([Vector2(500, 480), Vector2(990, 540)])
	field.spawn(Vector2(570, 480), Vector2.LEFT * 1000.0, 1, 8.0, 1.0)
	field.spawn(Vector2(590, 480), Vector2.LEFT * 1000.0, 1, 8.0, 1.0)
	var result := field.advance(0.11, barriers, bodies, false)
	_check(result.x == 8.0 and ward.hp <= 0.0, "curved ward shatters and the next bullet crosses the same tick")
	_check(barriers.breaks.size() == 1 and barriers.breaks[0].curved_ward and barriers.breaks[0].fragments.size() > 2, "curved ward emits a single segmented break effect")
	if not barriers.breaks.is_empty():
		_check(barriers.breaks[0].origin.distance_to(Vector2(550, 480)) < 8.0, "curved break begins at the struck segment")
	barriers.cast_curved_ward(0, points)
	barriers.advance(BarrierSystem.WARD_DURATION)
	_check(barriers.walls.size() == 1 and barriers.walls[0].hp == 96.0, "curved ward retains 96 HP past its old lifetime")
	barriers.advance(BarrierSystem.CURVED_WARD_DURATION - BarrierSystem.WARD_DURATION)
	_check(barriers.walls.is_empty() and barriers.breaks.size() <= 1, "normal expiration emits no break effect")
	field.clear()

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
	field.spawn(Vector2(620, 500), Vector2(-1500, 0), 1, 8.0, 1.0)
	var points := PackedVector2Array()
	for i in 9:
		points.append(ally + Vector2.from_angle(lerpf(-1.05, 1.05, i / 8.0)) * 48.0)
	var hp := barriers.health(barriers.path_length(points))
	var cost := barriers.cost(barriers.path_length(points))
	var caster := positions[0]
	_check(barriers.place_path(points, bounds, caster) and not barriers.can_place_path(points, bounds), "freeform walls share resource and cooldown")
	_check(barriers.walls[0].cast_origin == caster and barriers.walls[0].deploy_at == BarrierSystem.DEPLOY_DELAY, "accepted player wall records its source and original deployment time")
	_check(is_equal_approx(barriers.mana[0], 100.0 - cost), "arc charges path-length cost once")
	field.advance(0.01, barriers, positions, false, units, bounds)
	_check(field.count == 1, "cover does not block before deploying")
	barriers.advance(BarrierSystem.DEPLOY_DELAY)
	field.advance(0.10, barriers, positions, false, units, bounds)
	_check(is_zero_approx(field.damage_by_body[1]) and is_equal_approx(barriers.walls[0].hp, hp - 8.0), "arc blocks heavy shot and overlapping segments charge damage once")
	field.spawn(Vector2(500, 620), Vector2(0, -1500), 1, 8.0, 1.0)
	field.spawn(Vector2(640, 500), Vector2(1500, 0), 0, 10.0, 1.0)
	field.advance(0.10, barriers, positions, false, units, bounds, bounds)
	_check(is_equal_approx(field.damage_by_body[1], 8.0), "unprotected ally takes heavy damage from flank")
	_check(is_equal_approx(field.damage_by_body[2], 10.0), "allied shot keeps its base damage against the boss")
	field.spawn(Vector2(545, 620), Vector2(-1500, 0), 1, 8.0, 1.0)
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
	field.spawn(target - Vector2(60, 0), Vector2(900, 0), 0, 11.0, 1.0, CounterEncounter.COUNTER_KIND)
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

func _test_local_volley_response(field: BulletField) -> void:
	var battle := BattalionBattle.new()
	battle.setup(false)
	var guards := battle.squads[0]
	var front := battle.squads[9]
	var flank := battle.squads[10]
	var edge := guards.soldiers[0]
	var center := guards.soldiers[5]
	front.center = center.position + Vector2(420, 0)
	front.last_origin = front.center
	front.last_target = center.position
	front.warning_until = 1
	flank.center = edge.position + Vector2(-170, -170)
	flank.last_origin = flank.center
	flank.last_target = edge.position
	flank.warning_until = 1
	guards.target_index = 9
	battle._update_target(guards)
	battle._plan_cover(guards, field)
	battle._move_squad(guards, 1.0 / 60, field, Vector2(900, 1000), null)
	battle._move_soldier(guards, edge, 1.0 / 60, null)
	battle._move_soldier(guards, center, 1.0 / 60, null)
	_check(edge.danger == flank.last_origin and edge.guard_facing.dot(Vector2(-1, -1).normalized()) > 0.98, "edge shield turns to the local flank volley")
	_check(guards.target_index == 9 and center.danger == front.last_origin and center.guard_facing.dot(Vector2.RIGHT) > 0.98, "center shield holds against frontal fire")
	var archers := battle.squads[2]
	archers.escort = -1
	var threatened := archers.soldiers[0]
	var safe := archers.soldiers[1]
	threatened.position = Vector2(1100, 1460)
	safe.position = Vector2(1100, 1570)
	flank.last_origin = threatened.position + Vector2(-280, 0)
	flank.last_target = threatened.position
	battle._plan_soldier_cover(archers, threatened, threatened.position)
	battle._plan_soldier_cover(archers, safe, safe.position)
	_check(threatened.danger == flank.last_origin and threatened.evade_point.distance_to(threatened.position) < 60 and threatened.evade_point != Vector2.ZERO, "exposed archer takes a short step out of the lane")
	_check(safe.danger == Vector2.ZERO and safe.evade_point == Vector2.ZERO, "archer outside the lane stays in formation")
	var start := threatened.position
	var escape := start.direction_to(threatened.evade_point)
	battle._move_soldier(archers, threatened, 1.0 / 60, null)
	_check((threatened.position - start).dot(escape) > 0, "soldier steering follows the local escape point")
	battle.clock = 1.01
	battle._plan_soldier_cover(archers, threatened, threatened.position)
	_check(threatened.danger == Vector2.ZERO and threatened.evade_point == Vector2.ZERO, "expired volley releases the archer to its formation")

func _test_rear_cover_and_roles(field: BulletField) -> void:
	var battle := BattalionBattle.new()
	battle.setup(false)
	var guards := battle.squads[0]
	var archers := battle.squads[2]
	var enemy := battle.squads[9]
	var exposed := archers.soldiers[0]
	var protected := archers.soldiers[1]
	for guard in guards.soldiers:
		guard.hp = 0
	var surviving_guard := guards.soldiers[1]
	surviving_guard.hp = surviving_guard.max_hp
	surviving_guard.position = Vector2(1200, 935)
	surviving_guard.guard_facing = Vector2.RIGHT
	archers.escort = 0
	archers.rear_depth = 92.0
	exposed.position = Vector2(1100, 900)
	protected.position = Vector2(1108, 935)
	enemy.last_origin = Vector2(1560, 900)
	enemy.last_target = exposed.position
	enemy.warning_until = 1.0
	battle._plan_soldier_cover(archers, exposed, exposed.position)
	battle._plan_soldier_cover(archers, protected, protected.position)
	_check(exposed.evade_point == protected.position and protected.evade_point == Vector2.ZERO, "exposed rear unit chooses a live guard while the screened unit holds")

	enemy.warning_until = -1.0
	var ruin := battle.cover.ruins[0]
	var threat := (ruin.points[0] + ruin.points[1]) * 0.5 + Vector2(220, 0)
	archers.aiming_at = threat
	archers.last_target = threat
	archers.state = BattalionBattle.State.AIM
	archers.volley_at = 0.5
	exposed.cover_slot = 0
	exposed.evade_point = Vector2.ZERO
	exposed.danger = Vector2.ZERO
	exposed.position = battle.cover.cover_point(0, threat, false)
	battle._move_soldier(archers, exposed, 0.0, null)
	_check(exposed.peeking, "archer prepares to peek when the firing position is safe")
	battle._fire_volley(archers, threat, field)
	_check(exposed.shot_flash_until == 0.0, "archer with rock in its firing path holds its shot")
	exposed.position = battle.cover.cover_point(0, threat, true)
	battle._fire_volley(archers, threat, field)
	_check(exposed.shot_flash_until > 0, "archer fires from the clear peek point")
	battle.clock = 0.6
	battle._move_soldier(archers, exposed, 0.0, null)
	_check(not exposed.peeking, "archer returns to hiding after the volley")

	field.clear()

func _test_firing_around_ruins(field: BulletField) -> void:
	var battle := BattalionBattle.new()
	battle.setup(false)
	var wall := battle.cover.barriers.add_ruin(Vector2(1200, 1450), Vector2(1200, 1550))
	battle.cover.ruins.append(wall)
	var archers := battle.squads[2]
	archers.escort = -1
	archers.state = BattalionBattle.State.AIM
	archers.aiming_at = Vector2(1460, 1500)
	archers.volley_at = 1.10
	var blocked := archers.soldiers[0]
	var clear := archers.soldiers[1]
	blocked.position = Vector2(1150, 1500)
	clear.position = Vector2(1150, 1400)
	archers.center = blocked.position - battle._slot_offset(archers, blocked)
	for i in range(2, archers.soldiers.size()):
		archers.soldiers[i].hp = 0
	battle._fire_volley(archers, archers.aiming_at, field)
	_check(blocked.cover_slot == -1 and blocked.firing_blocked and blocked.shot_flash_until == 0.0, "unassigned archer holds fire at a wall")
	_check(clear.shot_flash_until > 0.0, "other archer in the same volley shoots through a clear lane")
	var seat := blocked.position
	battle._plan_firing_position(archers, blocked, seat)
	var firing_point := blocked.firing_point
	_check(firing_point != Vector2.ZERO and battle.cover.firing_obstacle(firing_point, archers.aiming_at) == -1, "blocked archer selects a clear firing position")
	for step in 61:
		battle.clock += 1.0 / 60.0
		battle._move_soldier(archers, blocked, 1.0 / 60.0, null)
	_check(blocked.position.distance_to(firing_point) < 12.0, "archer reaches the firing position by steering")
	battle._fire_volley(archers, archers.aiming_at, field)
	_check(blocked.shot_flash_until > battle.clock and blocked.firing_point == Vector2.ZERO, "archer shoots from the clear lane and releases its temporary position")
	_check(battle.cover.firing_obstacle(Vector2(1150, 1556), Vector2(1460, 1556)) >= 0 and battle.cover.firing_obstacle(Vector2(1150, 1560), Vector2(1460, 1560)) == -1, "wall grazing uses the projectile radius")

	wall.points = PackedVector2Array([Vector2(1200, 1250), Vector2(1200, 1750)])
	blocked.position = seat
	archers.volley_at = battle.clock + 0.9
	battle._plan_firing_position(archers, blocked, seat)
	_check(blocked.firing_blocked and blocked.firing_point == Vector2.ZERO, "archer waits when no local firing position is available")
	var mages := battle.squads[5]
	var mage := mages.soldiers[0]
	mage.position = seat
	battle._fire_volley(mages, archers.aiming_at, field)
	_check(mage.firing_blocked and mage.shot_flash_until == 0.0, "mage uses the same firing obstruction rule")

	wall.points = PackedVector2Array([Vector2(1200, 1200), Vector2(1200, 1250)])
	battle.cover.barriers.cast_ward(1, Vector2(1200, 1500), seat)
	battle._fire_volley(archers, archers.aiming_at, field)
	_check(not blocked.firing_blocked and blocked.shot_flash_until > battle.clock, "destructible enemy ward is still an attackable obstacle")
	field.clear()

func _test_individual_attack_range(field: BulletField) -> void:
	for squad_index in [2, 5]:
		var battle := BattalionBattle.new()
		battle.setup(false)
		var squad := battle.squads[squad_index]
		for soldier in squad.soldiers:
			soldier.hp = 0.0
		var inside := squad.soldiers[0]
		var outside := squad.soldiers[1]
		var aim := Vector2(1950, 1510)
		inside.position = aim - Vector2.RIGHT * BattalionBattle.RANGED_ATTACK_REACH
		outside.position = inside.position - Vector2.RIGHT
		inside.hp = inside.max_hp
		outside.hp = outside.max_hp
		battle.clock = 1.0
		battle._warn_volley(squad, aim)
		_check(squad.volley_warning.rays.size() == 1, "only the soldier at or within individual range contributes an attack warning")
		battle._fire_volley(squad, aim, field)
		_check(inside.shot_flash_until > battle.clock and outside.shot_flash_until == 0.0, "individual range agrees with the displayed ring at the boundary")
		field.clear()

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

func _test_battle_golem(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	var spells: BattleSpells = arena.spells
	var enemy := battle.squads[9]
	var first := enemy.soldiers[0]
	var next := enemy.soldiers[1]
	var spawn := Vector2(1110, 760)
	_check(spells.summon(spawn, 0, BattalionBattle.FIELD, battle.cover), "battle golem summons far from enemies")
	battle.clock = 0.3
	battle._advance_golem(0.1, null)
	_check(spells.target_id != 0 and spells.point != spawn, "golem pursues an enemy beyond its former leash")
	for squad in battle.squads:
		if squad.team == 1:
			for soldier in squad.soldiers:
				soldier.hp = 0
	first.hp = 15
	first.position = Vector2(1430, 760)
	next.hp = next.max_hp
	next.position = Vector2(1530, 780)
	for step in 220:
		battle.clock += 1.0 / 60
		battle._advance_golem(1.0 / 60, null)
		if first.hp <= 0:
			break
	_check(first.hp <= 0 and next.hp == next.max_hp, "golem attacks the nearest enemy first")
	for step in 180:
		battle.clock += 1.0 / 60
		battle._advance_golem(1.0 / 60, null)
		if next.hp < next.max_hp:
			break
	_check(next.hp < next.max_hp and spells.target_id == next.get_instance_id(), "golem pursues and strikes the next enemy after a kill")
	enemy.center = spells.point + Vector2(125, 0)
	enemy.escort = -1
	enemy.target_index = 0
	enemy.state = BattalionBattle.State.ADVANCE
	battle._move_squad(enemy, 0.0, arena.bullets, arena.bodies[0], null)
	battle.clock += 0.60
	battle._move_squad(enemy, 0.0, arena.bullets, arena.bodies[0], null)
	_check(enemy.state == BattalionBattle.State.AIM and enemy.last_target == spells.point, "a nearby archer squad locks its next volley onto the golem")
	battle.clock = enemy.volley_at
	battle._move_squad(enemy, 0.0, arena.bullets, arena.bodies[0], null)
	battle.collect_bodies(arena.bodies[0])
	arena.bullets.advance(0.3, arena.barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD)
	var health := spells.hp
	battle.apply_damage(arena.bullets.damage_by_body, arena.bullets.absorbed, arena.bodies[0])
	_check(spells.hp < health, "enemy volley inflicts damage on the taunting golem")
	spells.hp = 0
	enemy.state = BattalionBattle.State.ADVANCE
	battle._move_squad(enemy, 0.0, arena.bullets, arena.bodies[0], null)
	_check(enemy.aiming_at != spells.point, "enemy drops golem aggro when it is destroyed")

func _test_golem_keeps_formation_intent(field: BulletField) -> void:
	var movements: Array[Vector2] = []
	var golem_point := Vector2(1810, 1220)
	for summon_golem in [false, true]:
		var battle := BattalionBattle.new()
		var spells := BattleSpells.new()
		battle.setup(false, null, spells)
		var front := battle.squads[0]
		var guards := battle.squads[7]
		var archers := battle.squads[9]
		front.center = Vector2(1420, 900)
		guards.center = Vector2(1810, 900)
		archers.center = Vector2(1900, 900)
		guards.target_index = 0
		archers.target_index = 0
		archers.escort = -1
		archers.state = BattalionBattle.State.FIRE
		archers.volley_at = 0.8
		battle.clock = 0.6
		if summon_golem:
			_check(spells.summon(golem_point, 0.1, BattalionBattle.FIELD, battle.cover), "flank golem is in range of both squads")
		var guard_start := guards.center
		var archer_start := archers.center
		battle._move_squad(guards, 0.1, field, front.center, null)
		battle._move_squad(archers, 0.1, field, front.center, null)
		movements.append(guards.center - guard_start)
		movements.append(archers.center - archer_start)
		_check(guards.aiming_at == front.center, "shield squad retains the opposing line as its formation reference")
		_check(archers.state == BattalionBattle.State.AIM and archers.last_target == (golem_point if summon_golem else front.center), "golem redirects the upcoming archer volley only")
	_check(movements[0].x < 0.0, "shield squad still advances on its opposing line")
	_check(movements[0].is_equal_approx(movements[2]) and movements[1].is_equal_approx(movements[3]), "flank golem does not alter either squad's movement intent")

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
	var squad := battle.squads[15]
	_check(battle.counts == Vector2i(61, 61) and squad.count == 3 and squad.escort >= 0, "three clerics deploy with a shield escort")
	var patient := battle.squads[7].soldiers[1]
	squad.center = patient.position + Vector2.RIGHT * 120.0
	for cleric in squad.soldiers:
		cleric.position = squad.center + battle._slot_offset(squad, cleric)
	patient.hp = patient.max_hp - 28.0
	var wound := patient.hp
	var guard_slot := patient.position
	battle._advance_clerics(squad)
	var caster: BattalionBattle.Soldier = battle._treatment_reservations.get(patient)
	_check(caster != null and caster.heal_at > 0.0 and battle._treatment_reservations.size() == 1, "only one of three clerics casts on a lone patient")
	if caster == null:
		return
	_check(caster.heal_position == caster.position and caster.position.x > patient.position.x, "cleric starts from a safe current position")
	battle._move_soldier(battle.squads[7], patient, 1.0 / 60.0, null)
	_check(patient.position.distance_to(guard_slot) < 0.01, "the wounded shield keeps its own position")
	battle.collect_bodies(arena.bodies[0])
	battle.hit_lightning(battle._body_owners.find(caster) + 1, battle.clock)
	_check(caster.heal_patient == null and caster.heal_ready == 0.0 and patient.hp == wound, "lightning releases a pending treatment without cooldown")
	battle.clock += BattalionBattle.HEAL_PLAN_INTERVAL
	battle._advance_clerics(squad)
	var replacement: BattalionBattle.Soldier = battle._treatment_reservations.get(patient)
	_check(replacement != null and replacement != caster and replacement.heal_at > 0.0, "a ready cleric takes over the released patient")
	if replacement == null:
		return
	battle.clock = replacement.heal_at
	battle._advance_clerics(squad)
	_check(patient.hp == wound, "windup gives no health")
	battle.clock += 0.5
	battle._advance_clerics(squad)
	_check(is_equal_approx(patient.hp, wound + 9.0), "ordinary soldier receives 18 HP per second")
	battle.clock += 2.0
	battle._advance_clerics(squad)
	_check(patient.hp == patient.max_hp and replacement.heal_patient == null and is_equal_approx(replacement.heal_ready, battle.clock + 3.0), "only the caster starts a cooldown after reaching full HP")

func _test_cleric_reservations(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	var patient := battle.squads[0].soldiers[2]
	var first := battle.squads[14]
	first.center = patient.position - Vector2(78, 0)
	for cleric in first.soldiers:
		cleric.position = first.center + battle._slot_offset(first, cleric)
	battle._add_squad(0, BattalionBattle.Role.CLERIC, first.center, Vector2.ZERO, 3)
	var second := battle.squads[-1]
	patient.hp = patient.max_hp * 0.75
	battle._advance_clerics(first)
	battle._advance_clerics(second)
	var caster: BattalionBattle.Soldier = battle._treatment_reservations.get(patient)
	_check(caster != null and caster in first.soldiers and battle._treatment_reservations.size() == 1, "only one cleric reserves a patient across two squads")
	if caster == null:
		return
	arena.bodies[0] = patient.position
	arena._cast_support(SupportStatus.Skill.HEAL)
	battle.clock = caster.heal_at
	battle._advance_clerics(first)
	_check(patient.hp == patient.max_hp and caster.heal_patient == null and caster.heal_ready == 0.0, "player heal cancels a pending redundant beam without cooldown")
	patient.hp -= 12.0
	battle._advance_clerics(second)
	var new_caster: BattalionBattle.Soldier = battle._treatment_reservations.get(patient)
	_check(new_caster != null and new_caster in second.soldiers, "another squad can take a new wound on the released patient")
	patient.hp = 0.0
	battle._advance_clerics(second)
	_check(not battle._treatment_reservations.has(patient), "a fallen patient no longer holds a reservation")

func _test_cleric_approaches_independently(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	var squad := battle.squads[14]
	var patient := battle.squads[0].soldiers[0]
	squad.center = Vector2(1400, 530)
	for cleric in squad.soldiers:
		cleric.position = squad.center + battle._slot_offset(squad, cleric)
	var healer := squad.soldiers[0]
	var origin := healer.position
	patient.position = origin + squad.facing * 520.0
	patient.hp -= 20.0
	battle._advance_clerics(squad)
	_check(healer.heal_patient == patient and healer.heal_at < 0.0 and healer.heal_position != origin, "out-of-range patient gets an individual approach point")
	var anchor := squad.center
	for frame in 225:
		battle.clock += 1.0 / 60.0
		for cleric in squad.soldiers:
			battle._move_soldier(squad, cleric, 1.0 / 60.0, null)
		battle._advance_clerics(squad)
		if healer.heal_at >= 0.0:
			break
	_check(healer.heal_at > 0.0 and healer.position.distance_to(patient.position) <= BattalionBattle.HEAL_RANGE, "the assigned cleric moves into range and starts casting")
	_check(squad.center == anchor and squad.soldiers[1].heal_patient == null and squad.soldiers[2].heal_patient == null, "treatment does not move the squad anchor or assign idle clerics the same patient")

func _test_cleric_knight_threat(arena: Node2D) -> void:
	for team in 2:
		arena._reset(false, true)
		var battle: BattalionBattle = arena.battle
		var clerics := battle.squads[14 + team]
		var line := battle.squads[team * 7]
		var patients: Array[BattalionBattle.Soldier] = line.soldiers.slice(0, 3)
		var knight := battle.knights[1 - team].soldiers[0]
		var origin := Vector2(1500.0, 520.0)
		clerics.center = origin + Vector2.DOWN * 170.0
		knight.position = origin + Vector2.UP * 400.0
		for i in patients.size():
			var cleric := clerics.soldiers[i]
			cleric.position = origin + Vector2.DOWN * (i * 170.0)
			patients[i].position = cleric.position + clerics.facing * 208.0
			patients[i].hp = patients[i].max_hp - 28.0
		_check(battle._cleric_knight_threat(clerics, knight.position + Vector2.LEFT * 200.0, knight.position + Vector2.RIGHT * 200.0) != Vector2.ZERO, "a path crossing the hostile knight is unsafe")
		battle._advance_clerics(clerics)
		for i in patients.size():
			var cleric := clerics.soldiers[i]
			_check(cleric.heal_patient == patients[i] and cleric.heal_at > 0.0 and cleric.heal_position == cleric.position, "each of the three clerics starts a separate long-range beam")
		var caster := clerics.soldiers[0]
		battle.clock = BattalionBattle.HEAL_WINDUP + 0.25
		battle._advance_clerics(clerics)
		var before := patients[0].hp
		for patient in patients:
			_check(is_equal_approx(patient.hp, patient.max_hp - 23.5), "all three beams heal at the same time")
		knight.position = caster.position + Vector2.UP * 165.0
		knight.velocity = Vector2.DOWN * BattleKnight.MOVE_SPEED
		battle.clock += 0.1
		battle._advance_clerics(clerics)
		_check(caster.heal_patient == null and not battle._treatment_reservations.has(patients[0]) and patients[0].hp == before and is_equal_approx(caster.heal_ready, battle.clock + 3.0), "a threatened cleric releases its patient and starts its own cooldown")
		for i in [1, 2]:
			_check(clerics.soldiers[i].heal_patient == patients[i] and patients[i].hp > before, "the other two clerics keep healing during the interruption")
		var old_distance := caster.position.distance_to(knight.position)
		battle._move_soldier(clerics, caster, 1.0 / 60.0, null)
		_check(caster.position.distance_to(knight.position) > old_distance, "only the threatened caster needs to retreat")
		knight.position = origin + Vector2.UP * 400.0
		knight.velocity = Vector2.ZERO
		battle.clock = caster.heal_ready
		battle._advance_clerics(clerics)
		_check(caster.heal_patient == patients[0] and caster.heal_at == battle.clock + BattalionBattle.HEAL_WINDUP, "cleric searches and starts a new cast on the exact cooldown boundary")
		battle.clock += BattalionBattle.HEAL_WINDUP + 2.0
		battle._advance_clerics(clerics)
		_check(patients.all(func(patient: BattalionBattle.Soldier) -> bool: return patient.hp == patient.max_hp) and battle._treatment_reservations.is_empty(), "all three patients eventually reach full health")

func _test_knight_healing_channel(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	var clerics := battle.squads[14]
	var knight_squad := battle.knights[0]
	var patient := knight_squad.soldiers[0]
	knight_squad.center = Vector2(1180, 1470)
	patient.position = knight_squad.center
	patient.hp = 720.0
	clerics.center = patient.position - Vector2(78, 0)
	for member in clerics.soldiers:
		member.position = clerics.center + battle._slot_offset(clerics, member)
	battle._advance_clerics(clerics)
	var healer: BattalionBattle.Soldier = battle._treatment_reservations.get(patient)
	_check(healer != null and healer.heal_at > 0.0, "cleric can reserve the knight")
	if healer == null:
		return
	battle.clock = healer.heal_at + 1.0
	battle._advance_clerics(clerics)
	_check(patient.hp == 738.0 and healer.heal_patient == patient and healer.heal_ready == 0.0, "knight receives the same 18 HP per second without ending the beam")
	battle.clock = healer.heal_at + 7.0
	battle._advance_clerics(clerics)
	_check(patient.hp == 846.0 and healer.heal_patient == patient, "channel outlasts the normal approach time limit")
	var shift := Vector2(0, 290)
	battle.teleport([patient], PackedVector2Array([patient.position + shift]), shift)
	_check(healer.heal_patient == null and not battle._treatment_reservations.has(patient) and healer.heal_ready == battle.clock + 3.0, "blink releases only the interrupted treatment and starts the caster cooldown")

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
	_check(arena.player_hp == 85.0 and nearby.hp == 20.0 + SupportStatus.HEAL_AMOUNT, "number keys heal player and nearby ally")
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
	_check(arena.encounter.artillery_health == 65.0, "F4 artillery receives nearby support")

func _test_battle(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	_check(battle.counts == Vector2i(61, 61) and arena.camera.enabled, "battle begins with two armies and tracking camera")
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

func _test_broken_fronts(field: BulletField) -> void:
	for broken_team in 2:
		var battle := BattalionBattle.new()
		battle.setup(false)
		var guard := battle.squads[7 if broken_team == 0 else 0]
		var support := battle.squads[9 if broken_team == 0 else 2]
		var survivors := battle.squads[2 if broken_team == 0 else 9]
		var direction := Vector2.LEFT if broken_team == 0 else Vector2.RIGHT
		var front := Vector2(1600, 980) - direction * 120.0
		var lineups := {guard: front, support: front - direction * 410.0, survivors: front + direction * 235.0}
		for squad in battle.squads:
			if lineups.has(squad):
				var shift: Vector2 = lineups[squad] - squad.center
				squad.center += shift
				for soldier in squad.soldiers:
					soldier.position += shift
			else:
				for soldier in squad.soldiers:
					soldier.hp = 0.0
		support.escort = battle.squads.find(guard)
		guard.target_index = battle.squads.find(survivors)
		battle.collect_bodies(Vector2(1600, 1400))
		var no_damage := PackedFloat32Array()
		no_damage.resize(battle.collision_positions.size())
		battle.apply_damage(no_damage, 0.0, Vector2(1600, 1400))
		battle.advance(1.0 / 60, field, Vector2(1600, 1400))
		var post := survivors.fallback_point
		var retreat_start: Vector2 = lineups[survivors]
		_check(battle._broken_line[broken_team] and (post - retreat_start).dot(direction) > 60.0, "both armies choose a local retreat after losing their shield line")
		var fired := false
		for tick in 420:
			battle.advance(1.0 / 60, field, Vector2(1600, 1400))
			if tick == 35:
				_check(guard.center.distance_to(front) < 2.0, "opposing shields hold during the withdrawal")
			if survivors.soldiers.any(func(soldier: BattalionBattle.Soldier) -> bool: return soldier.shot_flash_until > battle.clock):
				fired = true
		_check(survivors.fallback_point == post and not battle._withdrawing(survivors) and survivors.center.distance_to(post) < 40.0, "fallback destination stays fixed and the survivors stop retreating")
		_check(fired, "withdrawn units resume firing at the new line")
		_check((guard.center - front).dot(direction) > 18.0 and guard.center.distance_to(survivors.center) > 285.0, "shields advance with rear support and stop short of chasing")
		battle._add_squad(broken_team, BattalionBattle.Role.SHIELD, post + direction * 550.0, post)
		var relief := battle.squads[-1]
		battle._update_broken_lines()
		_check(battle._broken_line[broken_team] and survivors.fallback_point == post, "distant shield reinforcement does not pull survivors out of the firing line")
		relief.center = post + direction * 90.0
		battle._update_broken_lines()
		_check(not battle._broken_line[broken_team] and survivors.fallback_point == Vector2.ZERO, "survivors rejoin once reinforcing shields reach their position")
		field.clear()

func _test_battle_knights(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	_check(battle.knights.size() == 2 and battle.knights[0].team != battle.knights[1].team, "one knight per army")
	for tick in 540:
		arena._physics_process(1.0 / 60.0)
	for squad in battle.knights:
		_check(squad.soldiers[0].max_hp == 1440.0 and squad.soldiers[0].hp > 0.0 and squad.knight.last_swing != BattleKnight.Attack.NONE, "each knight reaches the enemy rear and survives its first attacks")
	_check(battle.knights[0].knight.swing_origin.y < 1000 and battle.knights[1].knight.swing_origin.y > 1000, "knights approach by opposite flanks")

	arena._reset(false, true)
	battle = arena.battle
	var enemy := battle.knights[1]
	var knight := enemy.knight
	var unit := enemy.soldiers[0]
	var origin := Vector2(980, 1480)
	enemy.center = origin
	unit.position = origin
	var rear := battle.squads[2]
	rear.center = origin + Vector2(40, 10)
	var exposed := rear.soldiers.slice(0, 3)
	for i in exposed.size():
		exposed[i].position = origin + Vector2(16 + i * 19, 10)
	knight.target = rear.soldiers[-1]
	knight.next_plan = 10.0
	knight.advance(battle, enemy, 0.0, null)
	_check(knight.attack == BattleKnight.Attack.WHIRL and knight.attack_origin == origin, "crowded rear triggers a whirl with fixed origin")
	exposed[2].position = origin + Vector2(120, 0)
	battle.clock = knight.attack_resolves
	knight.advance(battle, enemy, 0.0, null)
	_check(exposed[0].hp == 9.0 and exposed[1].hp == 9.0 and exposed[2].hp == 43.0, "whirl hits each remaining enemy once and misses the escaping soldier")
	_check(is_equal_approx(knight.whirl_ready, battle.clock + 8.0), "successful whirl starts the eight-second cooldown")
	knight._begin(BattleKnight.Attack.WHIRL, unit.position, Vector2.RIGHT, battle.clock)
	battle.collect_bodies(arena.bodies[0])
	battle.hit_lightning(battle._body_owners.find(unit) + 1, battle.clock)
	battle.clock += 0.70
	knight.advance(battle, enemy, 0.0, null)
	_check(knight.attack == BattleKnight.Attack.NONE and exposed[0].hp == 9.0, "lightning cancels a knight's pending attack")
	battle.clock = unit.stun_until
	knight.advance(battle, enemy, 0.0, null)
	_check(knight.attack == BattleKnight.Attack.SLASH, "enemy knight resumes attacking when the 1.4 second stun ends")

func _test_troop_health_hover(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	var ally := battle.squads[2].soldiers[0]
	var enemy := battle.squads[9].soldiers[0]
	ally.previous = Vector2(800, 700)
	ally.position = Vector2(840, 700)
	enemy.previous = Vector2(836, 700)
	enemy.position = enemy.previous
	_check(arena._troop_at(Vector2(820, 700), 0.5) == ally, "hover matches rendered interpolated soldier position")
	_check(arena._troop_at(Vector2(837, 700), 0.5) == enemy, "hover selects the closest soldier in either army")
	enemy.hp = 0.0
	_check(arena._troop_at(Vector2(837, 700), 0.5) == null, "hover skips dead soldiers and points outside the hit radius")

func _test_knight_short_route() -> void:
	var battle := BattalionBattle.new()
	battle.setup(false)
	var squad := battle.knights[0]
	var unit := squad.soldiers[0]
	var knight := squad.knight
	unit.position = Vector2(1470, 1210)
	for enemy in battle.squads:
		if enemy.team == 1:
			for soldier in enemy.soldiers:
				soldier.hp = 0.0
	var guards := battle.squads[7]
	for i in 6:
		guards.soldiers[i].position = Vector2(1600, 1290 + i * 48)
		guards.soldiers[i].hp = 72.0
	var rear := battle.squads[9]
	var nearby := rear.soldiers[0]
	nearby.position = Vector2(1688, 1250)
	nearby.hp = 43.0
	rear.soldiers[1].position = Vector2(1810, 1250)
	rear.soldiers[1].hp = 43.0
	var defenders := knight._living_guards(battle, 0)
	knight._plan_engagement(battle, squad, unit, defenders)
	_check(knight.target == nearby and not knight.flank_path.is_empty(), "knight picks the nearest reachable unshielded target")
	if knight.flank_path.is_empty():
		return
	var goal := knight.flank_path[-1]
	_check(goal.x <= nearby.position.x and goal.distance_to(nearby.position) <= BattleKnight.SLASH_RANGE, "attack route ends at melee range without an extra rear waypoint")
	var previous := unit.position
	for waypoint in knight.flank_path:
		_check(knight._safe_path(defenders, previous, waypoint, BattleKnight.GUARD_CLEARANCE), "knight route keeps clear of live shield soldiers")
		previous = waypoint

	var gate := battle.cover.barriers.add_ruin(Vector2(1600, 0), Vector2(1600, 1320))
	battle.cover.ruins.append(gate)
	knight._plan_engagement(battle, squad, unit, defenders)
	var crossed_south := false
	previous = unit.position
	for waypoint in knight.flank_path:
		if previous.x < 1600.0 and waypoint.x >= 1600.0:
			var crossing := previous.lerp(waypoint, (1600.0 - previous.x) / (waypoint.x - previous.x))
			crossed_south = crossing.y > 1580.0
		previous = waypoint
	_check(knight.target != null and crossed_south, "blocked northern route switches to the southern flank")

func _test_knight_keeps_approaching() -> void:
	for team in 2:
		var battle := BattalionBattle.new()
		battle.setup(false)
		battle.cover.ruins.clear()
		for other in battle.squads:
			if other.team != team:
				for soldier in other.soldiers:
					soldier.hp = 0.0
		var squad := battle.knights[team]
		var knight := squad.knight
		var unit := squad.soldiers[0]
		var enemy := battle.squads[(1 - team) * 7 + 2].soldiers[0]
		var origin := Vector2(1500, 500)
		squad.center = origin
		unit.position = origin
		enemy.position = origin + squad.facing * 57.0
		enemy.hp = enemy.max_hp
		for frame in 60:
			battle.clock += 1.0 / 60.0
			knight.advance(battle, squad, 1.0 / 60.0, null)
		_check(unit.position != origin and enemy.hp == enemy.max_hp - BattleKnight.SLASH_POWER, "both knights close a 57 pixel gap and land the first slash")
		var before := unit.position
		enemy.position += squad.facing * 40.0
		enemy.hp = enemy.max_hp
		for frame in 90:
			battle.clock += 1.0 / 60.0
			knight.advance(battle, squad, 1.0 / 60.0, null)
		_check(unit.position.distance_to(before) > 30.0 and enemy.hp < enemy.max_hp, "both knights close the new gap when their target moves away")

func _test_knight_boss_targeting() -> void:
	var battle := BattalionBattle.new()
	battle.setup(false)
	battle.cover.ruins.clear()
	for squad in battle.squads:
		if squad.role != BattalionBattle.Role.KNIGHT:
			for soldier in squad.soldiers:
				soldier.hp = 0.0
	var ally := battle.knights[0]
	var enemy := battle.knights[1]
	var unit := ally.soldiers[0]
	var fighter := ally.knight
	var origin := Vector2(1380, 500)
	unit.position = origin
	ally.center = origin
	var boss := FieldBoss.new(origin + Vector2.RIGHT * 160.0, 1.0)
	fighter.advance(battle, ally, 1.0 / 60.0, boss)
	_check(fighter.target != boss and boss.hp == FieldBoss.MAX_HP, "the knight ignores a boss still in its arrival warning")
	boss.active = true
	enemy.soldiers[0].position = boss.position + Vector2.DOWN * 45.0
	enemy.knight.advance(battle, enemy, 1.0 / 60.0, boss)
	_check(enemy.knight.target != boss and enemy.knight.attack == BattleKnight.Attack.NONE, "a knight does not attack a boss on its own team")
	enemy.soldiers[0].hp = 0.0
	for frame in 120:
		battle.clock += 1.0 / 60.0
		fighter.advance(battle, ally, 1.0 / 60.0, boss)
		if boss.hp < FieldBoss.MAX_HP:
			break
	var after_first := boss.hp
	var expected_hit := BattleKnight.SLASH_POWER
	_check(fighter.target == boss and unit.position.distance_to(origin) > 90.0 and is_equal_approx(after_first, FieldBoss.MAX_HP - expected_hit), "the allied knight approaches the boss and deals full melee damage")

	boss.pattern = FieldBoss.Pattern.CHARGE
	boss.aiming = true
	boss.aim = Vector2.LEFT
	boss.charge_start = boss.position
	boss.charge_end = boss.position + Vector2.LEFT * 630.0
	var old_position := unit.position
	for frame in 20:
		battle.clock += 1.0 / 60.0
		fighter.advance(battle, ally, 1.0 / 60.0, boss)
	_check(absf(unit.position.y - old_position.y) > 20.0 and boss.hp == after_first, "the knight moves out of the boss charge lane before attacking again")
	boss.aiming = false
	for frame in 120:
		battle.clock += 1.0 / 60.0
		fighter.advance(battle, ally, 1.0 / 60.0, boss)
		if boss.hp < after_first:
			break
	_check(is_equal_approx(boss.hp, after_first - expected_hit), "the knight resumes attacks after the charge warning")

	var health := boss.hp
	var guard_gap := Vector2.RIGHT * 48.0
	unit.position = boss.position - guard_gap
	unit.velocity = Vector2.ZERO
	battle.clock = fighter.attack_ready
	fighter.advance(battle, ally, 0.0, boss)
	_check(fighter.attack == BattleKnight.Attack.SLASH, "the knight starts a slash against a boss within range")
	var wall_center := unit.position.lerp(boss.position, 0.5)
	battle.cover.ruins.append(battle.cover.barriers.add_ruin(wall_center + Vector2.UP * 40.0, wall_center + Vector2.DOWN * 40.0))
	battle.clock = fighter.attack_resolves
	fighter.advance(battle, ally, 0.0, boss)
	_check(boss.hp == health, "a wall blocks the boss slash even if it appears during windup")

	battle.cover.ruins.clear()
	var exposed := battle.squads[9].soldiers[0]
	exposed.position = unit.position + Vector2.DOWN * 32.0
	exposed.hp = exposed.max_hp
	battle.clock = fighter.attack_ready
	fighter.advance(battle, ally, 0.0, boss)
	_check(fighter.target == exposed and fighter.attack == BattleKnight.Attack.SLASH, "an exposed backline soldier takes priority over a boss in melee range")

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

func _test_boss_projectile_damage(field: BulletField) -> void:
	var target := Vector2(1050, 1000)
	var source := target + Vector2(700, 0)
	var boss := FieldBoss.new(source, 0.0)
	boss.aim = Vector2.LEFT
	boss.locked_target = target
	boss.wing_origins = PackedVector2Array([source])
	var barriers := BarrierSystem.new()
	for pattern in [FieldBoss.Pattern.SPEAR, FieldBoss.Pattern.FLANK]:
		boss.pattern = pattern
		var expected := FieldBoss.PROJECTILE_DAMAGE * 3.0 if pattern == FieldBoss.Pattern.SPEAR else FieldBoss.FLANK_PROJECTILE_DAMAGE
		for defense in ["player", "front", "back"]:
			field.clear()
			var player := target if defense == "player" else Vector2(90, 90)
			var troop := Vector2(120, 90) if defense == "player" else target
			var facing := 1.0 if defense == "front" else -1.0
			var units := PackedVector4Array([Vector4.ZERO, Vector4(0, facing, 0, 0.82)])
			boss._release(field)
			var damage := 0.0
			for tick in 120:
				field.advance(1.0 / 60.0, barriers, PackedVector2Array([player, troop]), false, units, BattalionBattle.FIELD)
				damage += field.damage_by_body[0 if defense == "player" else 1]
			var multiplier := 0.18 if defense == "front" else 1.0
			_check(is_equal_approx(damage, expected * multiplier), "boss projectile uses base damage and standard directional shield: %s / %s" % [pattern, defense])
			if defense == "front":
				_check(72.0 - damage > 0.0, "healthy shield survives the boss volley")
	field.clear()

func _test_common_boss_charge() -> void:
	var spells := BattleSpells.new()
	var battle := BattalionBattle.new()
	battle.setup(false, null, spells)
	var boss := FieldBoss.new(Vector2(1300, 1500), 0.0)
	boss.active = true
	boss.dashing = true
	boss.dash_path_active = true
	boss.previous = Vector2(1000, 1500)
	boss.aim = Vector2.RIGHT
	var player := Vector2(1120, 1500)
	var soldier := battle.squads[0].soldiers[0]
	soldier.position = Vector2(1160, 1500)
	spells.point = Vector2(1240, 1500)
	spells.hp = BattleSpells.GOLEM_HP
	battle.collect_bodies(player, boss)
	battle.apply_charge(boss, player)
	_check(soldier.max_hp - soldier.hp == FieldBoss.CHARGE_DAMAGE and BattleSpells.GOLEM_HP - spells.hp == FieldBoss.CHARGE_DAMAGE and battle.charge_damage == FieldBoss.CHARGE_DAMAGE, "one charge damage applies to player, shield soldier and golem")
	boss.hit_lightning(1.0)
	_check(not boss.dashing and not boss.dash_path_active and is_equal_approx(boss.stun_until - 1.0, BattleSpells.LIGHTNING_STUN), "boss takes the same lightning stun during a charge")

func _test_individual_wards(field: BulletField) -> void:
	var baseline_damage := 0.0
	for case in ["unprotected", "one_side", "two_sides", "player_wall"]:
		var battle := BattalionBattle.new()
		battle.setup(false)
		var targets := battle.squads[2]
		var mages := battle.squads[5]
		for squad in battle.squads:
			for soldier in squad.soldiers:
				if squad != targets and squad != mages:
					soldier.hp = 0.0
		var impact := Vector2(1400, 1510)
		for i in targets.soldiers.size():
			targets.soldiers[i].position = impact + Vector2(0, -32 if i == 0 else 32)
			if i > 1:
				targets.soldiers[i].hp = 0.0
		for i in mages.soldiers.size():
			mages.soldiers[i].position = impact + Vector2(-70 + i * 70, 144)
		# Left and right use the same trajectories that the boss actually fires.
		var boss := FieldBoss.new(Vector2(1800, 1510), 0)
		boss.pattern = FieldBoss.Pattern.FLANK
		boss.locked_target = impact
		boss._fire_at = 0.1
		boss.wing_origins = PackedVector2Array([impact + Vector2(-340, 0)])
		if case == "two_sides":
			boss.wing_origins.append(impact + Vector2(340, 0))
		boss.projectile_warnings = boss._build_projectile_warnings()
		for warning in boss.projectile_warnings:
			warning.damage.fill(FieldBoss.PROJECTILE_DAMAGE)
			battle.wards.watch(warning)
		battle.clock = 0.18
		battle.cover.barriers.clock = battle.clock
		if case != "unprotected":
			battle.wards.advance(battle)
		var casters := mages.soldiers.filter(func(mage: BattalionBattle.Soldier) -> bool: return not mage.ward_points.is_empty())
		var desired := 2 if case == "two_sides" else (0 if case == "unprotected" else 1)
		_check(casters.size() == desired, "%s reserves distinct firing lanes across individual mages" % case)
		if case == "player_wall":
			var guard := PackedVector2Array([impact + Vector2(-145, -110), impact + Vector2(-145, 110)])
			_check(battle.cover.barriers.place_path(guard, BattalionBattle.FIELD), "player covers the scheduled lane")
			battle.cover.barriers.walls[-1].hp = 200.0
		boss._release(field)
		battle.collect_bodies(Vector2(750, 1800))
		var damage := _advance_ward_fixture(field, battle, 0.1, 0.49)
		battle.clock = 0.49
		battle.cover.barriers.clock = battle.clock
		if case != "unprotected":
			battle.wards.advance(battle)
		var walls := battle.cover.barriers.walls.filter(func(wall: BarrierSystem.Wall) -> bool: return wall.squad_ward)
		if case == "player_wall":
			_check(walls.is_empty() and not casters.is_empty() and casters[0].ward_ready == 0.0 and casters[0].ward_points.is_empty(), "already blocked lane cancels without cooldown")
		else:
			_check(walls.size() == desired and mages.soldiers.filter(func(mage: BattalionBattle.Soldier) -> bool: return mage.ward_ready > battle.clock).size() == desired, "only successful casts consume each mage's cooldown")
			if not walls.is_empty():
				var points: PackedVector2Array = walls[0].points
				_check(points.size() == 9 and not is_zero_approx((points[-1] - points[0]).cross(points[4] - points[0])), "ward collider is a curved polyline")
				_check(casters.any(func(mage: BattalionBattle.Soldier) -> bool: return mage.ward_cast_origin == walls[0].cast_origin), "deployed mage ward retains the individual caster origin")
		damage += _advance_ward_fixture(field, battle, 0.49, 1.35)
		if case == "unprotected":
			baseline_damage = damage
			_check(baseline_damage > 0.0, "boss flank reaches the unprotected rear line")
		elif case == "one_side":
			_check(damage < baseline_damage, "the curved collider stops actual boss projectiles before the rear line")
		field.clear()

func _advance_ward_fixture(field: BulletField, battle: BattalionBattle, from: float, to: float) -> float:
	var clock := from
	var damage := 0.0
	while clock < to:
		var step := minf(1.0 / 120.0, to - clock)
		clock += step
		battle.cover.barriers.clock = clock
		field.advance(step, battle.cover.barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD)
		battle.wards.observe_impacts(field.impacts, battle.collision_units, clock, step)
		damage += field.damage_by_body[1] + field.damage_by_body[2]
	return damage

func _test_combined_troop_wards(field: BulletField) -> void:
	for defense_team in 2:
		var single_arrow := defense_team == 0
		var battle := BattalionBattle.new()
		battle.setup(false)
		var defenders := battle.squads[2 + defense_team * 7]
		var mages := battle.squads[5 + defense_team * 7]
		var bow := battle.squads[2 + (1 - defense_team) * 7]
		var staff := battle.squads[5 + (1 - defense_team) * 7]
		var target := defenders.soldiers[0]
		var aim := Vector2(1400, 1510)
		var toward_source := Vector2.RIGHT if defense_team == 0 else Vector2.LEFT
		for squad in battle.squads:
			for soldier in squad.soldiers:
				soldier.hp = 0.0
		target.hp = target.max_hp
		target.position = aim
		for i in mages.soldiers.size():
			var mage := mages.soldiers[i]
			mage.hp = mage.max_hp
			mage.position = aim + Vector2((i - 1) * 25, 125)
		var attackers := [bow] if single_arrow else [bow, staff]
		for shooter in attackers:
			shooter.center = aim + toward_source * 300.0
			shooter.soldiers[0].position = shooter.center
			shooter.soldiers[0].hp = shooter.soldiers[0].max_hp
			shooter.state = BattalionBattle.State.FIRE
			shooter.volley_at = 0.65
			shooter.state = battle._advance_volley(shooter, aim, field)
			_check(shooter.state == BattalionBattle.State.FIRE and shooter.volley_warning != null, "ordinary soldier warns before aim is locked")
		battle.clock = 0.54
		battle.wards.advance(battle)
		var count := mages.soldiers.filter(func(mage: BattalionBattle.Soldier) -> bool: return not mage.ward_points.is_empty()).size()
		_check(count == 1, "ordinary fire reserves only one wall for a healthy target")
		battle.clock = 0.65
		bow.state = battle._advance_volley(bow, aim, field)
		if not single_arrow:
			staff.state = battle._advance_volley(staff, aim, field)
		battle.clock = 0.85
		battle.cover.barriers.clock = battle.clock
		battle.wards.advance(battle)
		_check(battle.cover.barriers.walls.any(func(wall: BarrierSystem.Wall) -> bool: return wall.squad_ward and wall.team == defense_team), "both teams deploy a ward against ordinary troop projectiles")
		battle.collect_bodies(Vector2(750, 1800))
		var body := battle._body_owners.find(target) + 1
		var damage := 0.0
		for tick in 60:
			battle.cover.barriers.clock = 0.65 + (tick + 1) / 60.0
			field.advance(1.0 / 60.0, battle.cover.barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD)
			damage += field.damage_by_body[body]
		_check(is_zero_approx(damage), "reserved ward blocks ordinary projectiles before the healthy soldier")
		field.clear()

func _test_wards_protect_combatants(field: BulletField) -> void:
	for kind in ["knight", "golem", "player", "moving_player"]:
		field.clear()
		var spells := BattleSpells.new()
		var battle := BattalionBattle.new()
		battle.setup(false, null, spells)
		var impact := Vector2(1550, 1510)
		var mage := battle.squads[5].soldiers[0]
		var knight := battle.knights[0].soldiers[0]
		var rear := battle.squads[2].soldiers[0]
		for squad in battle.squads:
			for soldier in squad.soldiers:
				if soldier != mage:
					soldier.hp = 0.0
		var player := Vector2(750, 1800)
		mage.position = impact + Vector2(-90, 100)
		if kind == "knight":
			knight.position = impact
			knight.hp = knight.max_hp
			mage.position = impact + Vector2(-WardPlanner.CAST_REACH - 140.0, 80.0)
		elif kind == "golem":
			spells.point = impact
			spells.hp = BattleSpells.GOLEM_HP
			rear.position = impact + Vector2.RIGHT * 110.0
			rear.hp = rear.max_hp
		else:
			player = impact
		var origin := impact - Vector2.RIGHT * 450.0
		var velocity := Vector2.RIGHT * 760.0
		var warning := VolleyWarning.new(1, origin, 0.0, 1.0)
		warning.add_ray(origin, velocity, 12.0)
		warning.released = true
		battle.wards.watch(warning)
		battle.wards.advance(battle, player, 100.0)
		_check(not mage.ward_points.is_empty(), "%s alone is a ward candidate" % kind)
		if kind == "knight" and not mage.ward_points.is_empty():
			var direct_center := impact - Vector2.RIGHT * (42.0 + WardPlanner.WALL_DEPTH)
			var center := mage.ward_points[mage.ward_points.size() >> 1]
			_check(mage.position.distance_to(direct_center) > WardPlanner.CAST_REACH and mage.position.distance_to(center) < WardPlanner.CAST_REACH and center.x < direct_center.x, "knight protection intercepts the same ray earlier within mage reach")
		if kind == "golem":
			var threats := battle.wards._collect_threats(battle, 0)
			_check(threats.size() == 1 and threats[0].victim.position == spells.point, "the front golem takes precedence over a soldier farther along the same ray")
		if kind == "moving_player":
			player += Vector2.DOWN * 210.0
		battle.collect_bodies(player)
		var target_index := 0
		if kind == "knight":
			target_index = battle._body_owners.find(knight) + 1
		elif kind == "golem":
			target_index = battle.golem_body
		var damage := 0.0
		field.spawn(origin, velocity, 1, 12.0, 1.0)
		for frame in 96:
			battle.clock += 1.0 / 120.0
			battle.cover.barriers.clock = battle.clock
			battle.wards.advance(battle, player, 100.0)
			field.advance(1.0 / 120.0, battle.cover.barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD)
			battle.wards.observe_impacts(field.impacts, battle.collision_units, battle.clock, 1.0 / 120.0)
			damage += field.damage_by_body[target_index]
		if kind == "moving_player":
			_check(mage.ward_ready == 0.0 and mage.ward_points.is_empty(), "a player who leaves the trajectory releases the ward without cooldown")
		else:
			_check(mage.ward_ready > battle.clock and is_zero_approx(damage) and field.count == 0, "%s receives no damage because the deployed ward blocks the projectile" % kind)
	field.clear()

func _test_wards_prioritize_both_outer_lanes(field: BulletField) -> void:
	field.clear()
	var battle := BattalionBattle.new()
	battle.setup(false)
	var casters := battle.squads[5].soldiers.slice(0, 2)
	var defenders := battle.squads[2].soldiers.slice(0, 4)
	for squad in battle.squads:
		for soldier in squad.soldiers:
			if soldier not in casters and soldier not in defenders:
				soldier.hp = 0.0
	for side in 2:
		var direction := 1.0 if side == 0 else -1.0
		var source_x := 1600.0 - direction * 600.0
		defenders[side].position = Vector2(1600.0 - direction * 240.0, 1420.0)
		defenders[side + 2].position = Vector2(1600.0 - direction * 120.0, 1580.0)
		casters[side].position = Vector2(1600.0 - direction * 200.0, 1500.0)
		var warning := VolleyWarning.new(1, Vector2(source_x, 1500.0), 0.0, 1.0)
		warning.add_ray(Vector2(source_x, 1420.0), Vector2.RIGHT * direction * 800.0, 8.0)
		for i in 3:
			warning.add_ray(Vector2(source_x, 1570.0 + i * 10.0), Vector2.RIGHT * direction * 800.0, 18.0)
		for i in warning.rays.size():
			var ray := warning.rays[i]
			field.spawn(Vector2(ray.x, ray.y), Vector2(ray.z, ray.w), 1, warning.damage[i], warning.lifetime)
		warning.released = true
		battle.wards.watch(warning)
	battle.wards.advance(battle)
	for side in 2:
		var ward: PackedVector2Array = casters[side].ward_points
		_check(not ward.is_empty(), "separate mages reserve both exposed sides")
		if not ward.is_empty():
			var center := ward[ward.size() >> 1]
			_check(absf(center.y - 1420.0) < 5.0 and (center.x - 1600.0) * (defenders[side].position.x - center.x) < 0.0, "each ward covers the first exposed rank before the higher-damage inner lane")
	battle.collect_bodies(Vector2(750, 1800))
	var left := battle._body_owners.find(defenders[0]) + 1
	var right := battle._body_owners.find(defenders[1]) + 1
	var outer_damage := Vector2.ZERO
	for frame in 80:
		battle.clock = (frame + 1) / 120.0
		battle.cover.barriers.clock = battle.clock
		battle.wards.advance(battle)
		field.advance(1.0 / 120.0, battle.cover.barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD)
		battle.wards.observe_impacts(field.impacts, battle.collision_units, battle.clock, 1.0 / 120.0)
		outer_damage += Vector2(field.damage_by_body[left], field.damage_by_body[right])
	_check(outer_damage == Vector2.ZERO, "both exposed flanks avoid damage from real crossing projectiles")
	field.clear()

func _test_ward_forecasts_remaining_wall_health(field: BulletField) -> void:
	for remaining_hp in [4.0, 96.0]:
		field.clear()
		var battle := BattalionBattle.new()
		battle.setup(false)
		var mage := battle.squads[5].soldiers[0]
		var patient := battle.squads[2].soldiers[0]
		for squad in battle.squads:
			for soldier in squad.soldiers:
				if soldier != mage and soldier != patient:
					soldier.hp = 0.0
		patient.position = Vector2(1500, 1510)
		mage.position = Vector2(1440, 1620)
		battle.cover.barriers.cast_curved_ward(0, PackedVector2Array([Vector2(1270, 1430), Vector2(1270, 1590)]))
		var old_wall := battle.cover.barriers.walls[-1]
		old_wall.hp = remaining_hp
		var warning := VolleyWarning.new(1, Vector2(1000, 1510), 0.0, 1.0)
		var glancing_origin := Vector2(1000, 1570)
		var aimed_origin := warning.source
		warning.add_ray(glancing_origin, Vector2.RIGHT * 1200.0, 8.0)
		warning.add_ray(aimed_origin, Vector2.RIGHT * 930.0, 8.0)
		warning.released = true
		battle.wards.watch(warning)
		battle.wards.advance(battle)
		var needs_reinforcement: bool = remaining_hp == 4.0
		_check((not mage.ward_points.is_empty()) == needs_reinforcement and old_wall.hp == remaining_hp, "the planner budgets existing wall HP without mutating it, including a grazing shot")
		if not needs_reinforcement:
			_check(mage.ward_status == WardPlanner.Status.COVERED, "tooltip distinguishes an already protected lane")
		battle.collect_bodies(Vector2(750, 1800))
		var patient_index := battle._body_owners.find(patient) + 1
		field.spawn(glancing_origin, Vector2.RIGHT * 1200.0, 1, 8.0, 1.0)
		field.spawn(aimed_origin, Vector2.RIGHT * 930.0, 1, 8.0, 1.0)
		var damage := 0.0
		for frame in 96:
			battle.clock = (frame + 1) / 120.0
			battle.cover.barriers.clock = battle.clock
			battle.wards.advance(battle)
			field.advance(1.0 / 120.0, battle.cover.barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD)
			battle.wards.observe_impacts(field.impacts, battle.collision_units, battle.clock, 1.0 / 120.0)
			damage += field.damage_by_body[patient_index]
		_check(is_zero_approx(damage) and field.count == 0, "the original wall or its reinforcement stops the aimed shot before impact")
		if needs_reinforcement:
			_check(is_equal_approx(mage.ward_ready - mage.ward_deploy_at, 4.0), "only the mage who reinforces enters a four-second cooldown")
		else:
			_check(mage.ward_ready == 0.0, "the original wall saves an unnecessary cast")
	field.clear()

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
	for i in 16800:
		arena._physics_process(1.0 / 60.0)
		arena.player_hp = 100.0
		if i == 179:
			_check(battle.squads[0].count > 0 and battle.squads[1].count > 0, "both shield squads survive the opening boss volley")
		if battle.counts.x == 0 or arena.field_boss.hp <= 0.0:
			break
	_check(battle.counts.x == 0 and arena.field_boss.hp > 0.0 and arena.field_boss.hp < FieldBoss.MAX_HP, "unassisted troops including the knight pressure the boss but lose")

func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
