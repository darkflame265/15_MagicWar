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

func step(dt := 1.0/60.0) -> void:
	arena._physics_process(dt)

func eliminate_enemies() -> void:
	for squad in arena.battle.squads:
		if squad.team != 1:
			continue
		squad.count = 0
		for soldier in squad.soldiers:
			soldier.hp = 0.0
	arena.battle.counts.y = 0

func enter_village() -> void:
	arena._reset_forest()
	eliminate_enemies()
	arena._entry_map().combat_started = true
	arena._auto_civilian_victory()
	arena.battle.clock += 2.0
	arena.battle._finish_resurrections()
	arena._activate_village_from(arena.forest.area, VillageA.new(), VillageA.ENTRY)

func _run() -> void:
	arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	await process_frame
	arena.set_physics_process(false)
	arena._reset_forest()
	check(arena._entry_preparing() and not arena._combat_active(), "forest starts protected")
	var entry: Vector2 = arena.bodies[0]
	arena.bodies[0] = entry + Vector2(100, 0)
	for i in 120:
		step()
	check(arena._entry_preparing() and not arena.forest.alerted, "movement within zone remains safe")
	arena.bodies[0] = entry + Vector2(130, 0)
	step()
	check(not arena._entry_preparing() and arena._combat_active(), "leaving zone starts combat")
	arena.bodies[0] = entry
	step()
	check(not arena._entry_preparing(), "returning does not rearm safety")

	enter_village()
	check(arena._entry_preparing() and arena.battle.counts == Vector2i(5, 28), "village arrives with five allies and preparation")
	var villager: BattalionBattle.Soldier = arena.village.civilians[0].body
	var start: Vector2 = arena.bodies[0]
	villager.position = start + Vector2(60, 0)
	var resident: BattalionBattle.Soldier = arena.village.civilians[6].body
	var resident_start := resident.position
	var xp: float = arena.battle.xp
	var hp: float = arena.player_hp
	var villager_hp := villager.hp
	var initial_counts: Vector2i = arena.battle.counts
	for i in 600:
		step()
	check(arena._entry_preparing() and not arena.village.alerted, "villagers ignore nearby player and skeletons during preparation")
	check(arena.battle.counts == initial_counts and villager.hp == villager_hp and arena.player_hp == hp and arena.bullets.count == 0, "ten seconds without attack, damage or deaths")
	check(resident.position.distance_to(resident_start) > 1.0, "resident daily movement continues")
	check(is_equal_approx(arena.battle.combat_elapsed(), 0.0) and arena.battle.xp == xp, "no combat time or XP during preparation")
	var rhs := InputEventMouseButton.new()
	rhs.button_index = MOUSE_BUTTON_RIGHT
	rhs.pressed = true
	arena.barriers.mana[0] = 30.0
	arena._input(rhs)
	step()
	check(arena.player_shield.active and arena._entry_preparing(), "shield does not start combat")
	rhs.pressed = false
	arena._input(rhs)
	arena.weapons.selected = BattleWeapons.Weapon.LASER
	arena.fire_at = arena.barriers.clock - 0.1
	arena.barriers.mana[0] = 0.0
	arena._advance_battle_weapons(1.0/60.0, true, villager.position, null, 0.0, true)
	check(arena._entry_preparing(), "insufficient mana does not start combat")
	arena.barriers.mana[0] = 30.0
	arena.fire_at = arena.barriers.clock + 5.0
	arena._advance_battle_weapons(1.0/60.0, true, villager.position, null, 0.0, true)
	check(arena._entry_preparing(), "attack cooldown does not start combat")
	arena.fire_at = arena.barriers.clock - 0.1
	arena._advance_battle_weapons(1.0/60.0, true, villager.position, null, 0.0, true)
	check(arena._combat_active() and villager.hp < villager_hp, "actual laser starts combat and first hit applies")
	step()
	check(arena.village.alerted, "civilian reacts after combat begins")
	arena.bodies[0] = start
	step()
	check(not arena._entry_preparing(), "village safety remains permanently spent")

	enter_village()
	start = arena.bodies[0]
	arena.spells.ready[1] = arena.barriers.clock - 0.1
	arena.lightning_field_enabled = true
	arena._handle_lightning_input(true, start + Vector2(200, 0))
	check(arena._entry_preparing() and arena.lightning_aiming, "lightning aiming does not start combat")
	arena._handle_lightning_input(false, start + Vector2(200, 0))
	check(arena._combat_active(), "actual lightning field starts combat")

	enter_village()
	start = arena.bodies[0]
	arena.spells.ready[3] = arena.barriers.clock - 0.1
	check(arena._try_blink(start + Vector2(65, 0)) and arena._entry_preparing(), "blink inside safe zone stays protected")
	arena.spells.ready[3] = arena.barriers.clock - 0.1
	check(arena._try_blink(start + Vector2(250, 0)) and arena._combat_active(), "blink outside starts combat")

	enter_village()
	start = arena.bodies[0]
	arena.weapons.selected = BattleWeapons.Weapon.VOLLEY
	arena.weapons.volley.rank = 0
	arena.weapons.volley.beam_rank = 0
	arena.weapons.volley.shell_rank = 0
	arena.fire_at = arena.barriers.clock - 0.1
	arena._advance_battle_weapons(1.0/60.0, true, start + Vector2(200, 0), null, 0.0, true)
	check(arena._combat_active() and arena.bullets.count > 0, "actual arcane projectile starts combat")

	arena._reset(false, true, false, false, BattleStage.Stage.MAP_B)
	check(arena._entry_preparing(), "regular stage starts protected")
	initial_counts = arena.battle.counts
	xp = arena.battle.xp
	for i in 900:
		step(0.1)
	check(arena._entry_preparing() and arena.battle.counts == initial_counts and arena.bullets.count == 0, "90 seconds safe without reinforcement or attack")
	check(arena.field_boss == null and arena.battle.xp == xp and arena.battle.combat_elapsed() < 0.001, "boss timer and XP paused until combat")
	arena.bodies[0] += Vector2(140, 0)
	step()
	check(arena._combat_active() and arena.field_boss == null and arena.battle.combat_elapsed() < 1.0, "battle timer begins at exit")
	var map: BattleStage = arena._entry_map()
	var previous_zone: Rect2 = map.entry_safe_zone
	arena._activate_area(map, previous_zone.get_center(), Vector2.RIGHT)
	check(not arena._entry_preparing() and map.entry_safe_zone == previous_zone, "revisit keeps combat state and original zone")
	print("ENTRY PREPARATION TEST FAILURES: ", failures)
	quit(1 if failures else 0)
