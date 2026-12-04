extends SceneTree

var failures := 0
var arena

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)

func eliminate_enemies() -> void:
	for squad in arena.battle.squads:
		if squad.team != 1:
			continue
		squad.count = 0
		for soldier in squad.soldiers:
			soldier.hp = 0.0
	arena.battle.counts.y = 0
	if arena.field_boss != null:
		arena.field_boss.hp = 0.0
	arena.battle.collect_bodies(arena.bodies[0])

func step(dt := 1.0/60.0) -> void:
	arena._physics_process(dt)

func weapons_test(label: String) -> void:
	var aim: Vector2 = arena.bodies[0] + Vector2(300, 0)
	check(arena._can_use_abilities() and not arena._combat_active(), label + " abilities available after clear")
	var xp: float = arena.battle.xp
	var allies: int = arena.battle.counts.x
	var gold: int = arena.unlocks.gold
	var mastery: int = arena.battle.army_participation
	arena.weapons.selected = BattleWeapons.Weapon.VOLLEY
	arena.weapons.volley.rank = 0
	arena.weapons.volley.beam_rank = 0
	arena.weapons.volley.shell_rank = 0
	arena.weapons.volley.auto_tracking = true
	arena.weapons.volley.cancel_pending()
	arena.fire_at = arena.barriers.clock
	arena.bullets.clear()
	arena._advance_battle_weapons(1.0/60.0, true, aim, null, 0.0, true)
	check(arena.bullets.count > 0 and arena._arcane_lock_target == null, label + " volley with cursor fallback")
	for i in 150:
		step()
	check(arena.bullets.count == 0, label + " projectiles update and expire")
	for weapon in [BattleWeapons.Weapon.LASER, BattleWeapons.Weapon.FLAME]:
		arena.weapons.selected = weapon
		arena.fire_at = arena.barriers.clock
		arena.barriers.mana[0] = 30.0
		arena._advance_battle_weapons(1.0/60.0, true, aim, null, 0.0, true)
		check(arena.weapons._effect_points.size() >= 2 and arena.barriers.mana[0] < 30.0, label + " weapon %d fires with mana cost" % weapon)
	arena.weapons.selected = BattleWeapons.Weapon.VOLLEY
	arena.weapons.volley.beam_rank = 1
	arena.fire_at = arena.barriers.clock
	arena._advance_battle_weapons(1.0/60.0, true, aim, null, 0.0, true)
	for i in 8:
		step()
	check(not arena.weapons.beam._active.is_empty(), label + " arcane beam after clear")
	arena.weapons.volley.beam_rank = 0
	arena.weapons.volley.shell_rank = 1
	arena.weapons.volley.cancel_pending()
	arena.fire_at = arena.barriers.clock
	arena._advance_battle_weapons(1.0/60.0, true, aim, null, 0.0, true)
	check(arena.bullets.count > 0, label + " shell after clear")
	arena.weapons.volley.shell_rank = 0
	arena.spells.ready[1] = arena.barriers.clock - 0.1
	arena.lightning_field_enabled = false
	arena._handle_lightning_input(true, aim)
	check(arena.spells.ready[1] > arena.barriers.clock, label + " lightning cooldown")
	arena.spells.ready[1] = arena.barriers.clock - 0.1
	arena.lightning_field_enabled = true
	arena._handle_lightning_input(true, aim)
	check(arena.lightning_aiming, label + " lightning targeting")
	arena._handle_lightning_input(false, aim)
	check(not arena.lightning_aiming and arena.spells.ready[1] > arena.barriers.clock, label + " lightning field")
	var rhs := InputEventMouseButton.new()
	rhs.button_index = MOUSE_BUTTON_RIGHT
	rhs.pressed = true
	arena.barriers.mana[0] = 30.0
	arena._input(rhs)
	check(arena.player_shield.active, label + " shield input")
	var mana: float = arena.barriers.mana[0]
	step()
	check(arena.barriers.mana[0] < mana, label + " shield drain")
	rhs.pressed = false
	arena._input(rhs)
	check(not arena.player_shield.active, label + " shield release")
	var original: Vector2 = arena.bodies[0]
	arena.spells.ready[3] = arena.barriers.clock - 0.1
	check(arena._try_blink(original + Vector2(80, 0)) and arena.bodies[0] != original, label + " blink")
	arena.dash.ready_at = arena.barriers.clock - 0.1
	arena.dash.try_start(Vector2.RIGHT, arena.bodies[0], arena.barriers.clock)
	check(arena.dash.remaining > 0.0, label + " dash")
	arena.dash.cancel()
	arena.barriers.mana[0] = 15.0
	step()
	check(arena.barriers.mana[0] > 15.0, label + " mana regen")
	var hp: float = arena.player_hp
	for i in 120:
		step()
	check(arena.battle.xp == xp and arena.unlocks.gold == gold and arena.battle.army_participation == mastery, label + " no additional rewards")
	check(arena.battle.counts.y == 0 and arena.battle.counts.x == allies and arena.player_hp >= hp, label + " no enemy respawn or friendly damage")
	arena.player_hp = 0.0
	check(not arena._can_use_abilities() and not arena._try_lightning_field(aim), label + " death blocks spells")
	arena.player_hp = hp

func _run() -> void:
	arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	await process_frame
	arena.set_physics_process(false)
	arena._reset_forest()
	eliminate_enemies()
	weapons_test("forest")
	arena._handle_resurrection_input(true, arena.bodies[0])
	arena.battle.clock += 2.0
	arena.battle._finish_resurrections()
	arena._activate_village_from(arena.forest.area, VillageA.new(), VillageA.ENTRY)
	check(arena.battle.counts.y == 28 and arena.bullets.count == 0, "forest to village no old bullets")
	eliminate_enemies()
	weapons_test("village")
	arena._handle_resurrection_input(true, arena.bodies[0])
	arena.battle.clock += 2.0
	arena.battle._finish_resurrections()
	check(arena.battle.counts.x == 33 and not arena._resurrection_available(), "village one-time resurrection")
	arena._leave_village()
	check(arena.village is LordGate and arena.battle.counts.x == 33 and arena.bullets.count == 0 and arena._entry_preparing(), "village to gate")
	eliminate_enemies()
	step()
	weapons_test("lord's gate")
	_enter_legacy_battlefield()
	arena._practice = true
	var map_a: BattleStage = arena._active_map()
	var role := BattalionBattle.Role
	check(role.values().all(func(enemy_role): return BattalionBattle.RECRUITED_ROLES.has(enemy_role)),
		"every battlefield role defines its recruitment result")
	var before: Vector2i = arena.battle.counts
	var roster := undead_roster()
	map_a.recruit_fallen_enemies(arena.bodies[0])
	check(map_a.victory_recruits == 0 and arena.battle.counts == before,
		"recruitment is gated by stage clear")
	eliminate_enemies()
	arena._clear_current_map()
	weapons_test("map A")
	check(arena._active_map().cleared and arena._can_switch_map(BattleStage.Stage.MAP_B), "map A victory and gate preserved")
	for recruited_role in [role.SHIELD, role.RANGED, role.MAGE, role.CLERIC, role.KNIGHT]:
		roster[recruited_role] = int(roster.get(recruited_role, 0)) + (2 if recruited_role in [role.SHIELD, role.RANGED] else 1)
	check(map_a.victory_recruits == 7 and undead_roster() == roster, "Map A uses common recruitment for all seven defenders")
	map_a.recruit_fallen_enemies(arena.bodies[0])
	check(undead_roster() == roster, "repeating recruitment leaves the cleared roster intact")
	arena._route_choice = CampaignGates.Kind.ELITE
	arena._enter_side_room()
	check(undead_roster() == roster, "transition to the elite stage carries every recruited role")
	eliminate_enemies()
	arena._clear_current_map()
	weapons_test("elite")
	arena._reset_forest()
	eliminate_enemies()
	arena._handle_resurrection_input(true, arena.bodies[0])
	arena.battle.clock += 2.0
	arena.battle._finish_resurrections()
	arena._activate_village_from(arena.forest.area, VillageA.new(), VillageA.ENTRY)
	eliminate_enemies()
	arena._handle_resurrection_input(true, arena.bodies[0])
	arena.battle.clock += 2.0
	arena.battle._finish_resurrections()
	arena._leave_village()
	_enter_legacy_battlefield()
	arena._practice = true
	eliminate_enemies()
	arena._clear_current_map()
	arena._route_choice = CampaignGates.Kind.TREASURE
	arena._enter_side_room()
	weapons_test("treasure")
	check(not arena._chest_opened, "treasure chest remains unopened")
	arena._reset(false, true, false, false, BattleStage.Stage.MAP_B)
	arena._practice = true
	eliminate_enemies()
	arena._clear_current_map()
	weapons_test("map B")
	arena._reset(false, true, false, false, BattleStage.Stage.MAP_A, true)
	check(not arena._can_use_abilities() and not arena._try_lightning_field(arena.bodies[0] + Vector2(100,0)), "camp remains restricted")
	print("POST VICTORY TEST FAILURES: ", failures)
	quit(1 if failures else 0)

func _enter_legacy_battlefield() -> void:
	var source: BattleStage = arena.village.area
	arena._village_active = false
	var destination: BattleStage = arena._new_map(BattleStage.Stage.MAP_A, false, false)
	arena.maps[BattleStage.Stage.MAP_A] = destination
	arena._move_village_army(source, destination, BattleStage.MAP_A_ALLY_START)
	arena._activate_area(destination, BattleStage.STARTS[BattleStage.Stage.MAP_A], Vector2.RIGHT)

func undead_roster() -> Dictionary:
	var roster := {}
	for squad in arena.battle.squads:
		if squad.team == 0:
			for soldier in squad.soldiers:
				if soldier.undead and soldier.hp > 0.0:
					roster[soldier.field_role] = int(roster.get(soldier.field_role, 0)) + 1
	return roster
