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
	_test_moving_player_shield(field)
	_test_battle_hit_radii(field)
	_test_formation_cover(field)
	_test_local_volley_response(field)
	_test_rear_cover_and_roles(field)
	_test_individual_attack_range(field)
	_test_mobile_aim_taps(field)
	_test_firing_around_ruins(field)
	_test_cover(field)
	_test_curved_ward_break(field)
	_test_counter(field)
	_test_impact_points(field)
	_test_freeform_wall()
	var arena := preload("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.unlocks = BattleUnlocks.new()
	_test_forest_start(arena)
	_test_base_camp(arena)
	_test_army_formation(arena)
	_check(arena.player_hp == 20.0 and arena.player_target.max_hp == 20.0, "the campaign starts with twenty player health")
	_check(DamageNumbers._format(2.2, false) == "2.2" and DamageNumbers._format(2.4, false) == "2.4"
		and DamageNumbers._format(2.0, false) == "2" and DamageNumbers._format(0.08, false) == "<0.1", "damage labels keep meaningful decimals without showing zero for real damage")
	arena._reset(false)
	arena._begin_focus(Vector2(440, 560))
	_check(is_equal_approx(Engine.time_scale, 0.3), "focus slows game")
	arena._cancel_focus()
	_check(is_equal_approx(Engine.time_scale, 1.0) and is_equal_approx(arena.barriers.mana[0], 92.0), "cancel restores speed and charges mana")
	arena._cancel_focus()
	_check(is_equal_approx(arena.barriers.mana[0], 92.0), "focus cost charged only once")
	_test_player_shield_input(arena)
	_test_tactical_spells(arena)
	_test_lightning_field(arena)
	_test_blink(arena)
	_test_cleric_squad(arena)
	_test_cleric_reservations(arena)
	_test_cleric_approaches_independently(arena)
	_test_cleric_knight_threat(arena)
	_test_rear_close_pressure(arena, field)
	_test_mobile_counterfire_and_post(field)
	_test_cleric_follows_knight(arena)
	_test_knight_healing_channel(arena)
	_test_external_healing(arena)
	_test_golem_lifetime_and_aim()
	_test_golem_routes_around_wall()
	_test_battle_golem(arena)
	_test_golem_keeps_formation_intent(field)
	_test_support(arena, field)
	_test_battle_weapons(arena, field)
	_test_arcane_volley_fx(arena)
	_test_arcane_volley_ranks(arena)
	_test_arcane_beam(arena, field)
	_test_arcane_beam_finish_flash()
	_test_arcane_beam_cadence(arena, field)
	_test_arcane_tracking(arena, field)
	_test_arcane_ricochet(field)
	_test_arcane_shell(arena)
	_test_volley_reach(field)
	_test_battle_growth(arena, field)
	_test_battle_unlocks()
	_test_opening_skeletons(arena)
	_test_opening_march(arena)
	_test_skeleton_skirmish(arena)
	_test_giant_skeleton()
	_test_skeleton_shield(field)
	_test_skeleton_resurrection(arena)
	_test_lone_player_pursuit(arena)
	_test_battle(arena)
	_test_individual_targeting(field)
	_test_ranged_facing(field)
	_test_stage_route(arena)
	_test_compact_hud(arena)
	_test_pursuit_detachment(field)
	_test_pursuit_mobile_fire(field)
	_test_pursuit_extended_range(field)
	_test_pursuit_mobile_support(field)
	_test_pursuit_wards_against_player_fire(arena)
	_test_range_defense()
	_test_victory_regroup(arena)
	_test_victory_center_gathering(arena)
	_test_player_response(field)
	_test_boss_response_readability()
	_test_rear_sentries()
	_test_predictive_fire(field)
	_test_battle_knights(arena)
	_test_troop_health_hover(arena)
	_test_knight_short_route()
	_test_knight_keeps_approaching()
	_test_knight_boss_targeting()
	_test_knight_common_targets()
	_test_knight_weapon_contact()
	_test_knight_dodge(field)
	_test_flight_dash(arena)
	_test_responsive_flight(arena)
	_test_player_pose()
	_test_broken_fronts(field)
	_test_corner_retreat(field)
	_test_escort_and_boss(field)
	_test_boss_projectile_damage(field)
	_test_common_boss_charge()
	_test_individual_wards(field)
	_test_combined_troop_wards(field)
	_test_wards_protect_combatants(field)
	_test_wards_prioritize_both_outer_lanes(field)
	_test_ward_forecasts_remaining_wall_health(field)
	_test_ward_intercepts_inside_the_outer_arc()
	_test_unsupported_army(arena)
	await _test_upgrade_menu(arena)
	print("MagicWar: %d failed checks" % failures)
	quit(failures)

func _test_forest_start(arena: Node2D) -> void:
	arena._reset_forest()
	var battle: BattalionBattle = arena.battle
	_check(arena.forest_start and arena.camp == null and battle.field == ForestPath.FIELD
		and arena.bodies[0] == ForestPath.START and battle.counts == Vector2i(0, 5)
		and arena.maps[0] == null and arena.maps[1] == null,
		"forest starts the player alone with five travelers in a separate area")
	_check(arena.camera.position.is_equal_approx(battle.field.get_center()) and arena.camera.enabled
		and arena.get_node("ForestScenery").visible, "forest camera frames the static scenery")
	var forest := arena.forest as ForestPath
	_test_forest_obstacles(arena)
	var porter := forest.travelers[1]
	var guide := forest.travelers[3]
	var guide_start := guide.body.position
	for tick in 105:
		arena._physics_process(1.0 / 60.0)
	_check(porter.body.position == porter.station and is_finite(porter.work_hit_at)
		and guide.body.position == guide_start and forest.travel_conversation.active and is_finite(forest.tree_hit_at)
		and not forest.alerted and battle.xp == 0.0, "digging, woodcutting and conversation run before discovery")
	arena.bodies[0] = porter.body.position - Vector2(170, 0)
	arena._physics_process(1.0 / 60.0)
	_check(forest.alerted and porter.notice_at == battle.clock and forest.travelers[0].notice_at > battle.clock,
		"the closest witness notices first and the others react after a delay")
	var last_dig := porter.work_hit_at
	for tick in 30:
		arena._physics_process(1.0 / 60.0)
	_check(porter.work_hit_at == last_dig and forest.travelers.all(func(traveler: ForestPath.Traveler) -> bool:
		return traveler.notice_at <= battle.clock), "noticed travelers stop work and enter the encounter")
	arena.bodies[0] = ForestPath.GATEWAY
	_stage_key(arena, KEY_G)
	arena._switch_map(BattleStage.Stage.MAP_B)
	_check(arena.camp == null and arena.battle == battle and arena.maps[1] == null,
		"the forest exit stays closed until recruitment")
	_stage_key(arena, KEY_E)
	_check(battle.counts.x == 0 and not arena.forest.recruited, "the first ritual is unavailable during the encounter")
	for traveler in arena.forest.travelers:
		traveler.body.take_damage(traveler.body.hp, battle.clock)
	arena._physics_process(1.0 / 60.0)
	_check(battle.counts == Vector2i.ZERO and arena._resurrection_available() and arena.maps[0] == null,
		"the first ritual becomes available without recording a Map A clear")
	_stage_key(arena, KEY_G)
	_check(arena.camp == null, "defeating the travelers alone does not open the forest exit")
	_stage_key(arena, KEY_E)
	_stage_key(arena, KEY_E)
	_check(battle.counts == Vector2i(5, 0) and arena.forest.recruited and not arena._resurrection_available(),
		"the ritual creates exactly five recruits once")
	_stage_key(arena, KEY_G)
	_check(arena.camp != null and arena.camp.army == battle and arena.bodies[0] == BaseCamp.ENTRY
		and not arena.get_node("ForestScenery").visible, "the recruited skeletons move to the altar even during their rise animation")
	_stage_key(arena, KEY_G)
	_check(arena.upgrade_menu.army_live_by_role == PackedInt32Array([5, 0, 0, 0, 0])
		and arena.upgrade_menu.army_capacity_by_role == PackedInt32Array([5, 0, 0, 0, 0]),
		"the altar roster and its preview show the five earned skeletons")
	arena._close_upgrade_menu()
	arena.bodies[0] = BaseCamp.EXIT
	_stage_key(arena, KEY_G)
	_check(arena.camp == null and not arena.forest_start and arena.village is VillageEntrance
		and arena.battle.counts == Vector2i(5, 8) and battle.resurrection_sealed and battle.counts == Vector2i.ZERO,
		"camp departure transfers the five recruits once into the village entrance")
	_kill_enemy_army(arena.battle)
	arena.battle.counts.y = 0
	_stage_key(arena, KEY_E)
	arena.battle.clock += 1.0
	arena.battle._finish_resurrections()
	arena.bodies[0] = VillageEntrance.GATE
	_stage_key(arena, KEY_G)
	_check(arena.village is VillageA and not arena.village is VillageEntrance
		and arena.battle.counts == Vector2i(13,28), "entrance forwards thirteen recruits to Village A")
	_kill_enemy_army(arena.battle)
	arena.battle.counts.y = 0
	_stage_key(arena, KEY_E)
	arena.battle.clock += 1.0
	arena.battle._finish_resurrections()
	arena.bodies[0] = VillageA.EXIT_GATE
	_stage_key(arena, KEY_G)
	_check(arena.village is LordGate and arena.battle.counts == Vector2i(41, 9),
		"Village A forwards the expanded army to the lord's gate")
	var village_map: BattleStage = arena.village.area
	arena._village_active = false
	var legacy: BattleStage = arena._new_map(BattleStage.Stage.MAP_A, false, false)
	arena.maps[BattleStage.Stage.MAP_A] = legacy
	arena._move_village_army(village_map, legacy, BattleStage.MAP_A_ALLY_START)
	arena._activate_area(legacy, BattleStage.STARTS[BattleStage.Stage.MAP_A], Vector2.RIGHT)
	_test_treasure_gate(arena)
	_stage_key(arena, KEY_R)
	_check(arena.forest_start and arena.bodies[0] == ForestPath.START
		and arena.battle.counts == Vector2i(0, 5) and not arena.forest.recruited, "a new run resets prologue progress")
	forest = arena.forest
	var victim := forest.travelers[0].body
	_check(victim.position.distance_to(arena.bodies[0]) > ForestPath.NOTICE_RADIUS, "the ranged-hit fixture is outside notice distance")
	arena._begin_entry_combat()
	victim.take_damage(victim.hp, arena.battle.clock)
	arena._physics_process(1.0 / 60.0)
	_check(forest.alerted and forest.travelers.any(func(traveler: ForestPath.Traveler) -> bool:
		return traveler.body.hp > 0 and traveler.notice_at == arena.battle.clock),
		"a fatal long-range hit alerts a living witness")

func _test_treasure_gate(arena: Node2D) -> void:
	var original_profile: BattleUnlocks = arena.unlocks
	var profile := BattleUnlocks.new()
	profile.path = "user://treasure_gate_test_%d.cfg" % Time.get_ticks_usec()
	arena.unlocks = profile
	var exit := BattleStage.link_center(BattleStage.Stage.MAP_A, arena.battle.field)
	arena.bodies[0] = CampaignGates.choice_point(exit, CampaignGates.Kind.TREASURE)
	_stage_key(arena, KEY_G)
	_check(arena._route_choice == -1, "campaign gates wait until the field is clear")
	_kill_enemy_army(arena.battle)
	arena._physics_process(1.0 / 120.0)
	var army_count: int = arena.battle.counts.x
	_stage_key(arena, KEY_G)
	_check(arena._route_choice == CampaignGates.Kind.TREASURE and arena.battle.counts == Vector2i(army_count, 0),
		"the treasure gate transfers the legion into a safe room")
	arena.bodies[0] = BattleStage.link_center(BattleStage.Stage.MAP_A, arena.battle.field)
	_stage_key(arena, KEY_G)
	_check(arena.maps[1] == null, "the boss gate waits for the chest to be claimed")
	arena.bodies[0] = CampaignGates.CHEST
	_stage_key(arena, KEY_G)
	_stage_key(arena, KEY_G)
	_check(profile.gold == CampaignGates.TREASURE_GOLD, "the treasure chest only pays out once")
	arena.bodies[0] = BattleStage.link_center(BattleStage.Stage.MAP_A, arena.battle.field)
	_stage_key(arena, KEY_G)
	_check(arena.stage == BattleStage.Stage.MAP_B and arena.field_boss != null and arena.battle.counts == Vector2i(army_count, 0),
		"the boss gate transfers the surviving legion and starts the boss encounter")
	arena.unlocks = original_profile
	DirAccess.remove_absolute(profile.path)

func _test_forest_obstacles(arena: Node2D) -> void:
	var battle: BattalionBattle = arena.battle
	var start := Vector2(741, 360)
	var goal := Vector2(741, 262)
	_check(battle.cover.firing_obstacle(start, goal) >= 0 and battle.cover.firing_obstacle(Vector2(825, 275), Vector2(825, 205)) >= 0
		and battle.cover.firing_obstacle(Vector2(878, 275), Vector2(878, 205)) < 0, "only the cart body and trunk screen fire")
	var bodies := PackedVector2Array([Vector2(100, 100), Vector2(1000, 100)])
	for origin: Vector2 in [start, Vector2(825, 275)]:
		for team in 2:
			arena.bullets.spawn(origin, Vector2.UP * 850.0, team, 5, 2)
		arena.bullets.advance(0.10, arena.barriers, bodies, false)
		_check(arena.bullets.count == 0, "the cart and trunk intercept projectiles from both teams")
	var safe := BattleSpells.nearby_landing(Vector2(741, 308), PackedVector3Array(), battle.field, battle.cover, 14.0)
	_check(safe.is_finite() and safe.distance_to(Vector2(741, 308)) >= 17.0, "Blink and resurrection land outside the cart")
	arena.bodies[0] = start
	arena.dash.try_start(Vector2.UP, start, arena.barriers.clock)
	arena._move_player(Vector2.UP, 0.12, battle.field)
	_check(arena.bodies[0].y > 313.0 and arena.dash.remaining == 0.0, "dash stops at the cart rather than crossing it")
	arena.bodies[0] = ForestPath.START
	arena.player_target.position = ForestPath.START
	arena.player_velocity = Vector2.ZERO
	arena.dash.ready_at = 0.0
	var unit := BattalionBattle.Soldier.new()
	unit.position = start
	for i in 260:
		unit.previous = unit.position
		arena.forest._move(battle, unit, goal, 165.0, 1.0 / 120.0)
	_check(unit.position.distance_to(goal) < 20.0, "forest soldiers route around the cart")

func _test_base_camp(arena: Node2D) -> void:
	arena._reset(false, true, false, false, BattleStage.Stage.MAP_A, true)
	var camp_battle: BattalionBattle = arena.battle
	_check(arena.camp != null and arena.maps[0] == null and arena.maps[1] == null
		and camp_battle.field == BaseCamp.FIELD and camp_battle.counts == Vector2i(11, 0)
		and arena.bodies[0] == BaseCamp.ENTRY and arena.player_pose._sector == PlayerPose.sector_for(Vector2.DOWN),
		"normal startup opens a safe camp below the altar, facing the fixed eleven-unit legion")
	_stage_key(arena, KEY_G)
	_check(arena.upgrade_menu.visible and paused, "G opens upgrades immediately from the camp entry")
	arena._close_upgrade_menu()
	var far_from_altar := BaseCamp.ALTAR + Vector2.LEFT * (BaseCamp.REACH + 60.0)
	arena.bodies[0] = far_from_altar
	var units := camp_battle.squads[0].soldiers
	arena.player_hp = 12.0
	arena.barriers.mana[0] = 40.0
	units[0].hp = 3.0
	units[1].hp = 0.0
	units[1].active = false
	camp_battle.squads[0].count = ArmyFormation.SIZES[ArmyFormation.WEAK] - 1
	camp_battle.counts.x = 10
	_stage_key(arena, KEY_G)
	_stage_key(arena, KEY_TAB)
	arena._physics_process(1.0 / 120.0)
	_check(not arena.upgrade_menu.visible and not paused and not arena._combat_active()
		and arena.player_hp == 12.0 and arena.barriers.mana[0] == 40.0, "camp interaction and recovery require proximity and combat stays inactive")
	var altar_entry := BaseCamp.ALTAR + Vector2.LEFT * (BaseCamp.REACH - 1.0)
	arena.bodies[0] = altar_entry
	arena._physics_process(1.0 / 120.0)
	_check(arena.player_hp == arena.player_target.max_hp and arena.barriers.mana[0] == BarrierSystem.MAX_MANA
		and camp_battle.counts.x == 11 and units[0].hp == units[0].max_hp and units[1].active,
		"entering the altar restores health, mana, wounded soldiers and fallen roster slots")
	var recovered_at: float = arena.camp._recovered_at
	arena.bodies[0] = far_from_altar
	arena._physics_process(1.0 / 120.0)
	arena.bodies[0] = altar_entry
	arena._physics_process(1.0 / 120.0)
	_check(camp_battle.counts.x == 11 and camp_battle.squads.size() == ArmyFormation.SIZES.size() and arena.camp._recovered_at == recovered_at,
		"repeat altar visits do not duplicate units or replay the recovery effect at full resources")
	_stage_key(arena, KEY_G)
	_check(arena.upgrade_menu.visible and arena.upgrade_menu.return_to_camp and paused, "G opens the upgrade menu at the altar")
	var menu: UpgradeMenu = arena.upgrade_menu
	_check(menu.active_tab == UpgradeMenu.Tab.ARMY and menu.army_page == UpgradeMenu.ARMY_OVERVIEW
		and menu.army_live_by_role == PackedInt32Array(ArmyFormation.SIZES) and menu._preview_view.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"the altar opens on the read-only army tab and shows the fixed army by class")
	var tab_click := InputEventMouseButton.new()
	tab_click.button_index = MOUSE_BUTTON_LEFT
	tab_click.pressed = true
	tab_click.position = menu._tab_rect(menu._panel_rect(), UpgradeMenu.Tab.WEAPONS).get_center()
	root.push_input(tab_click, true)
	_check(menu.active_tab == UpgradeMenu.Tab.WEAPONS, "the weapon tab is still accessible from the army tab")
	arena._set_arcane_rank(1)
	var escape := InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	_check(not arena.upgrade_menu.visible and not paused and arena.bodies[0] == altar_entry,
		"Escape returns to the exact position beside the altar")
	_stage_key(arena, KEY_G)
	_check(menu.active_tab == UpgradeMenu.Tab.ARMY, "reopening the altar returns to the army tab")
	menu._select_at(menu._sidebar_rect(menu._panel_rect(), 4).get_center())
	_check(menu.army_page == 3 and menu._army_stats(3).has(["보호 방벽 내구도", "19.2"]), "the mage root is available on the first visit")
	root.push_input(escape, true)
	_stage_key(arena, KEY_G)
	_check(menu.army_page == UpgradeMenu.ARMY_OVERVIEW, "reopening after viewing a class returns to the roster overview")
	root.push_input(escape, true)
	arena.bodies[0] = BaseCamp.EXIT
	arena._physics_process(1.0 / 120.0)
	_check(arena.camp != null, "the camp exit waits for an interaction")
	_stage_key(arena, KEY_G)
	var opening: BattleStage = arena.maps[0]
	_stage_key(arena, KEY_G)
	_stage_key(arena, KEY_TAB)
	_check(arena.camp == null and arena.battle == opening.battle and camp_battle.counts.x == 0
		and arena.battle.counts == Vector2i(11, 7) and arena.battle.allied_deployed == 11 and arena.weapons.volley.rank == 1
		and not arena.upgrade_menu.visible, "the exit transfers the roster once and keeps the chosen upgrade without enabling Tab in battle")
	_check(arena.bodies[0] == BattleStage.STARTS[0] and opening.deployed_roster[0].entry == BattleStage.MAP_A_ALLY_START,
		"the first battle keeps its entry and allied starting positions")
	arena._restart_current_map()
	_check(arena.battle.counts == Vector2i(11, 7) and arena.battle.allied_deployed == 11, "retry uses the camp roster without spawning a second army")
	_test_camp_return(arena)

func _test_camp_return(arena: Node2D) -> void:
	arena._gate_campaign = true
	var map_a: BattleStage = arena.maps[0]
	var battalion := map_a.battle
	var enemy := battalion.living_targets(1)[0]
	enemy.hp *= 0.5
	var enemy_hp := enemy.hp
	arena.player_hp = 12.0
	arena.barriers.mana[0] = 45.0
	var altar_gate := CampaignGates.choice_point(BattleStage.link_center(BattleStage.Stage.MAP_A, battalion.field), CampaignGates.Kind.ALTAR)
	arena.bodies[0] = altar_gate
	_stage_key(arena, KEY_G)
	arena._return_to_camp()
	_check(arena.camp == null and arena.battle == battalion and enemy.hp == enemy_hp
		and arena.player_hp == 12.0 and arena.barriers.mana[0] == 45.0,
		"active Map A blocks camp interaction and direct return without healing or resetting")
	arena._begin_entry_combat()
	_kill_enemy_army(battalion)
	arena._physics_process(1.0 / 120.0)
	var reward := map_a.survival_gold
	arena.bodies[0] = BaseCamp.MAP_A_EXIT
	_stage_key(arena, KEY_G)
	_check(arena.camp == null, "the former western exit does not return to camp after victory")
	arena.bodies[0] = altar_gate
	_stage_key(arena, KEY_G)
	_check(arena.camp != null and arena.bodies[0] == BaseCamp.ENTRY and arena.camp.army == battalion
		and arena.player_pose._sector == PlayerPose.sector_for(Vector2.DOWN)
		and arena.player_hp == arena.player_target.max_hp and arena.barriers.mana[0] == BarrierSystem.MAX_MANA,
		"the unlocked altar gate permits recovery at camp")
	if arena.camp == null:
		return
	_stage_key(arena, KEY_G)
	_check(arena.upgrade_menu.visible and paused, "G opens upgrades after victory")
	arena._close_upgrade_menu()
	arena.bodies[0] = BaseCamp.EXIT
	_stage_key(arena, KEY_G)
	var map_b: BattleStage = arena.maps[1]
	_check(arena.camp == null and arena.stage == BattleStage.Stage.MAP_B and map_b != null
		and arena.bodies[0] == BattleStage.arrival(Vector2.RIGHT, arena.battle.field, 0.0)
		and arena.maps[0] == map_a and map_a.cleared and battalion.counts.y == 0
		and battalion.allied_deployed == 18 and map_a.survival_gold == reward,
		"camp departure goes straight to the boss and preserves the previous map and reward")
	if map_b == null:
		return
	_cross_map_edge(arena)
	arena._return_to_camp()
	_check(arena.camp == null and arena.battle == map_b.battle and battalion.counts.x == 0
		and map_b.battle.counts.x == 18, "Map B prevents returning to Map A or camp and keeps the transferred army")

func _test_army_formation(arena: Node2D) -> void:
	var old_profile := BattleUnlocks.new()
	old_profile.path = "user://formation_test_%d.cfg" % Time.get_ticks_usec()
	old_profile.army_xp[4] = 3
	old_profile.army_ranks[4] = 1
	old_profile.army_claims[0] = 1 << 4
	old_profile.save_profile()
	var profile := BattleUnlocks.new()
	profile.path = old_profile.path
	profile.load_profile()
	_check(profile.army_ranks[ArmyFormation.SHIELD] == 1 and profile.army_xp[ArmyFormation.SHIELD] == 3
		and profile.army_claims[0] == 1 << ArmyFormation.SHIELD, "the shield inherits the saved fifth slot exactly")
	arena.unlocks = profile
	arena._reset(false, true, false, false, BattleStage.Stage.MAP_A, true)
	arena._gate_campaign = true
	var menu: UpgradeMenu = arena.upgrade_menu
	arena.bodies[0] = BaseCamp.ALTAR
	_stage_key(arena, KEY_G)
	var panel := menu._panel_rect()
	_check(menu.army_live_by_role == PackedInt32Array([6, 1, 2, 1, 1]), "the first altar visit displays the fixed mixed legion")
	arena._close_upgrade_menu()
	arena.bodies[0] = BaseCamp.EXIT
	_stage_key(arena, KEY_G)
	var map_a: BattleStage = arena.maps[0]
	var roster := map_a.deployed_roster
	_check(map_a.battle.counts == Vector2i(11, 7) and roster.size() == 5, "Map A deploys all five classes on a fresh profile")
	if roster.size() == 5:
		for role in roster.size():
			_check(roster[role].health.size() == ArmyFormation.SIZES[role]
				and roster[role].entry == BattleStage.MAP_A_ALLY_START + ArmyFormation.OFFSETS[role],
				"the fixed roster has the expected role, size and entry")
	var shield := map_a.battle.squads[-1].soldiers[0]
	_check(shield.field_role == BattalionBattle.Role.SHIELD and shield.undead and is_equal_approx(shield.max_hp, 15.6),
		"the inherited rank uses shield health scaling during campaign deployment")
	var skeleton := map_a.battle.living_targets(0)[0] as BattalionBattle.Soldier
	var target := map_a.battle.living_targets(1)[0]
	BattleMelee.apply_contact(map_a.battle, skeleton, target, SkeletonInfantry.POWER, target.position, Vector2.RIGHT, false)
	var giant := map_a.battle.squads.filter(func(squad: BattalionBattle.Squad) -> bool:
		return squad.role == BattalionBattle.Role.GIANT_SKELETON)[0].soldiers[0] as BattalionBattle.Soldier
	giant.take_damage(giant.max_hp, map_a.battle.clock)
	map_a.battle.squads[giant.squad_index].count -= 1
	map_a.battle.counts.x -= 1
	arena._begin_entry_combat()
	_kill_enemy_army(map_a.battle)
	arena._physics_process(1.0 / 120.0)
	var weak_bit := 1 << ArmyFormation.WEAK
	_check(map_a.victory_revived == 1 and map_a.victory_recruits == 7 and map_a.battle.counts.x == 18 and giant.hp == giant.max_hp and not giant.active
		and map_a.survival_gold == 5, "victory restores a just-fallen giant before its grave matures and records pre-revival gold")
	_check(profile.army_xp[0] == 3 and map_a.army_rewards == weak_bit and profile.reward_army_clear(0, weak_bit) == 0,
		"Map A grants mastery once for the class that hit an enemy")
	arena._clear_current_map()
	_check(map_a.victory_revived == 1 and map_a.battle.counts.x == 18, "reprocessing a cleared map cannot duplicate units")
	var exit := BattleStage.link_center(BattleStage.Stage.MAP_A, map_a.battle.field)
	arena.bodies[0] = CampaignGates.choice_point(exit, CampaignGates.Kind.ALTAR)
	_stage_key(arena, KEY_G)
	arena.bodies[0] = BaseCamp.ALTAR
	_stage_key(arena, KEY_G)
	menu._select_at(menu._sidebar_rect(panel, 1).get_center())
	var upgrade_button := menu._action_rect(menu._detail_rect(panel)).get_center()
	menu._select_at(upgrade_button)
	menu._select_at(upgrade_button)
	_check(profile.army_ranks[ArmyFormation.WEAK] == 1 and menu.army_live_by_role == PackedInt32Array([6, 1, 4, 2, 3]),
		"unit upgrades still consume their own mastery and keep the roster size fixed")
	arena._close_upgrade_menu()
	arena.bodies[0] = BaseCamp.EXIT
	_stage_key(arena, KEY_G)
	var map_b: BattleStage = arena.maps[1]
	_check(map_b != null and arena.stage == BattleStage.Stage.MAP_B, "the altar sends the legion forward to the boss")
	if map_b == null:
		DirAccess.remove_absolute(profile.path)
		arena.unlocks = BattleUnlocks.new()
		return
	var deployed := map_b.battle.living_targets(0)[0] as BattalionBattle.Soldier
	_check(map_b.battle.counts.x == 18 and deployed.army_rank == 1,
		"Map B receives the full army and its latest upgrades even while a revived unit is rising")
	map_b.battle.army_participation = weak_bit
	arena._begin_entry_combat()
	var boss := FieldBoss.new(BattleStage.MAP_B_BOSS_ENTRY, 0.0)
	boss.hp = 0.0
	arena.field_boss = boss
	_kill_enemy_army(map_b.battle)
	arena._physics_process(1.0 / 120.0)
	_check(map_b.army_rewards == weak_bit and map_b.victory_revived == 0 and profile.army_xp[0] == 6,
		"the second victory pays mastery without reviving anyone if the army is intact")
	var reloaded := BattleUnlocks.new()
	reloaded.path = profile.path
	reloaded.load_profile()
	_check(reloaded.army_ranks[ArmyFormation.WEAK] == 1 and reloaded.reward_army_clear(0, weak_bit) == 0,
		"purchased upgrades and clear claims survive saving")
	DirAccess.remove_absolute(profile.path)
	arena.unlocks = BattleUnlocks.new()
	arena._reset(false, true, false, false, BattleStage.Stage.MAP_A, true)
	arena.bodies[0] = BaseCamp.EXIT
	_stage_key(arena, KEY_G)
	var defeat: BattleStage = arena.maps[0]
	var fallen := defeat.battle.living_targets(0)[0] as BattalionBattle.Soldier
	fallen.take_damage(fallen.max_hp, defeat.battle.clock)
	arena.player_hp = 0.0
	_kill_enemy_army(defeat.battle)
	arena._clear_current_map()
	_check(not defeat.cleared and defeat.victory_revived == 0 and fallen.hp == 0.0,
		"simultaneous defeat cannot trigger victory resurrection")
	arena._reset(false, true, false, false, BattleStage.Stage.MAP_A, true)

func _test_upgrade_menu(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
	var menu: UpgradeMenu = arena.upgrade_menu
	var rates := PackedStringArray()
	for rank in 5:
		rates.append(menu._arcane_rate_text(rank))
	_check(rates == PackedStringArray(["2.8", "5.6", "11.1", "13.3", "약 19"]), "arcane upgrade rates match the weapon settings")
	var battle: BattalionBattle = arena.battle
	var bullet: BulletField = arena.bullets
	var barriers: BarrierSystem = arena.barriers
	var player: Vector2 = arena.bodies[0]
	barriers.mana[0] = 71.0
	var cool: float = barriers.clock + 3.0
	arena.spells.ready[1] = cool
	bullet.spawn(player + Vector2(300, 200), Vector2.RIGHT * 400.0, 0, 1.0, 2.0)
	arena._physics_process(1.0 / 120.0)
	var mana := barriers.mana[0]
	var clock := battle.clock
	var count := bullet.count
	var unit := battle.squads[0].soldiers[0]
	var position := unit.position
	var weapon: int = arena.weapons.selected
	var key := InputEventKey.new()
	key.physical_keycode = KEY_TAB
	key.pressed = true
	root.push_input(key, true)
	_check(menu.visible and paused, "Tab opens the overlay and pauses the scene tree")
	var visual_clock := CombatEffects.ticks_usec()
	var panel := menu._panel_rect()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = menu._sidebar_rect(panel, BattleWeapons.Weapon.FLAME).get_center()
	root.push_input(click, true)
	_check(panel == root.get_visible_rect() and menu.selected[0] == &"flame_fan" and not menu._is_visible_node(UpgradeMenu.NODES[&"arcane_double"]), "the full-screen page displays only the selected weapon tree")
	click.position = menu._sidebar_rect(panel, BattleWeapons.Weapon.VOLLEY).get_center()
	root.push_input(click, true)
	var tracking_position := menu._node_rect(UpgradeMenu.NODES[&"arcane_tracking"], panel).get_center()
	click.position = tracking_position
	root.push_input(click, true)
	click.position = menu._action_rect(menu._detail_rect(panel)).get_center()
	root.push_input(click, true)
	_check(arena.weapons.volley.auto_tracking and arena.weapons.volley.rank == 0 and arena.weapons.volley.beam_rank == 0,
		"the tracking node unlocks before any formation or projectile upgrades")
	var undo_tracking := InputEventMouseButton.new()
	undo_tracking.button_index = MOUSE_BUTTON_RIGHT
	undo_tracking.pressed = true
	undo_tracking.position = tracking_position
	root.push_input(undo_tracking, true)
	_check(not arena.weapons.volley.auto_tracking, "right click cancels the independent upgrade")
	var chain_position := menu._node_rect(UpgradeMenu.NODES[&"arcane_ricochet"], panel).get_center()
	click.position = chain_position
	root.push_input(click, true)
	root.push_input(click, true)
	_check(arena.weapons.volley.ricochet and not arena.weapons.volley.auto_tracking and menu._preview._ricochet
		and arena.weapons.volley.rank == 0 and arena.weapons.volley.beam_rank == 0, "ricochet unlocks and previews independently at the base weapon")
	click.position = tracking_position
	root.push_input(click, true)
	root.push_input(click, true)
	_check(arena.weapons.volley.ricochet and arena.weapons.volley.auto_tracking, "ricochet and tracking can be combined")
	undo_tracking.position = chain_position
	root.push_input(undo_tracking, true)
	_check(not arena.weapons.volley.ricochet and arena.weapons.volley.auto_tracking, "refunding ricochet preserves tracking")
	undo_tracking.position = tracking_position
	root.push_input(undo_tracking, true)
	click.position = menu._sidebar_rect(panel, BattleWeapons.Weapon.VOLLEY).get_center()
	root.push_input(click, true)
	var rank_nodes: Array[StringName] = [&"arcane_double", &"arcane_quad", &"arcane_surround", &"arcane_constellation"]
	click.position = menu._node_rect(UpgradeMenu.NODES[rank_nodes[-1]], panel).get_center()
	_check(menu.selected[0] == &"arcane_volley" and menu._node_at(click.position, panel) == rank_nodes[-1], "a node can show a hover description independently of the selected item")
	var formation_changes: Array[int] = []
	var track_formation := func(rank: int) -> void: formation_changes.append(rank)
	menu.arcane_rank_changed.connect(track_formation)
	root.push_input(click, true)
	_check(arena.weapons.volley.rank == 0 and menu._unlock_steps(UpgradeMenu.NODES[rank_nodes[-1]]) == 4,
		"first click previews all four missing formation ranks")
	_check(menu._previews_unlock(UpgradeMenu.NODES[rank_nodes[0]]) and menu._previews_unlock(UpgradeMenu.NODES[rank_nodes[-1]])
		and not menu._previews_unlock(UpgradeMenu.NODES[&"arcane_flash_beam"])
		and not menu._previews_unlock(UpgradeMenu.NODES[&"arcane_tracking"]), "only the selected formation path is highlighted")
	root.push_input(click, true)
	_check(arena.weapons.volley.rank == ArcaneVolley.CONSTELLATION and formation_changes == [ArcaneVolley.CONSTELLATION],
		"second click applies all formation prerequisites and emits only the final rank")
	menu.arcane_rank_changed.disconnect(track_formation)
	var undo := InputEventMouseButton.new()
	undo.button_index = MOUSE_BUTTON_RIGHT
	undo.pressed = true
	undo.position = menu._node_rect(UpgradeMenu.NODES[&"arcane_quad"], panel).get_center()
	root.push_input(undo, true)
	_check(arena.weapons.volley.rank == 1 and not arena.player_shield.active, "right click rolls back the selected rank and its descendants without casting the shield")
	var preview_start := menu._preview._clock
	var preview_deadline := Time.get_ticks_usec() + 180000
	while Time.get_ticks_usec() < preview_deadline:
		await process_frame
	_check(menu._preview.rank == 2 and menu._preview._clock > preview_start and battle.clock == clock, "the separate spell preview runs while the combat clock stays frozen")
	click.position = menu._action_rect(menu._detail_rect(panel)).get_center()
	root.push_input(click, true)
	_check(arena.weapons.volley.rank == 2, "the selected available stage can be applied from the detail panel")
	var action_point := menu._action_rect(menu._detail_rect(panel)).get_center()
	click.position = menu._node_rect(UpgradeMenu.NODES[rank_nodes[-1]], panel).get_center()
	root.push_input(click, true)
	_check(menu._unlock_steps(UpgradeMenu.NODES[rank_nodes[-1]]) == 2
		and not menu._previews_unlock(UpgradeMenu.NODES[rank_nodes[1]]) and menu._previews_unlock(UpgradeMenu.NODES[rank_nodes[2]]),
		"the preview from an intermediate rank highlights only missing formation ranks")
	click.position = action_point
	root.push_input(click, true)
	_check(arena.weapons.volley.rank == ArcaneVolley.CONSTELLATION, "the detail button applies an intermediate jump to the final formation")
	undo.position = menu._node_rect(UpgradeMenu.NODES[rank_nodes[2]], panel).get_center()
	root.push_input(undo, true)
	_check(arena.weapons.volley.rank == 2, "undoing part of a bulk unlock retains lower prerequisites")
	var beam_nodes: Array[StringName] = [&"arcane_flash_beam", &"arcane_pulse_beam", &"arcane_sweep_beam", &"arcane_over_beam"]
	var beam_changes: Array[int] = []
	var track_beam := func(rank: int) -> void: beam_changes.append(rank)
	menu.arcane_beam_rank_changed.connect(track_beam)
	click.position = menu._node_rect(UpgradeMenu.NODES[beam_nodes[-1]], panel).get_center()
	root.push_input(click, true)
	click.position = action_point
	root.push_input(click, true)
	_check(arena.weapons.volley.beam_rank == ArcaneBeam.FINAL and arena.weapons.volley.rank == 2
		and beam_changes == [ArcaneBeam.FINAL], "the detail button applies all beam ranks at once and preserves the formation")
	menu.arcane_beam_rank_changed.disconnect(track_beam)
	_check(menu._preview.rank == 2 and menu._preview.beam_rank == ArcaneBeam.FINAL, "the preview combines the active formation and selected beam tier")
	var shell_node := UpgradeMenu.NODES[&"arcane_twin_shell"] as Dictionary
	click.position = menu._node_rect(shell_node, panel).get_center()
	root.push_input(click, true)
	_check(menu._preview.shell_rank == ArcaneShell.FINAL and arena.weapons.volley.beam_rank == ArcaneBeam.FINAL,
		"selecting a shell node previews it before changing the equipped type")
	menu._preview.advance(0.17)
	_check(menu._preview.rank == ArcaneVolley.SURROUNDING - 1 and menu._preview._bullets.count == 4,
		"the shell preview uses the four equipped launch portals")
	click.position = action_point
	root.push_input(click, true)
	_check(arena.weapons.volley.shell_rank == ArcaneShell.FINAL and arena.weapons.volley.beam_rank == 0
		and menu.arcane_beam_rank == ArcaneBeam.FINAL, "bulk shell unlock equips it and preserves the learned beam")
	click.position = menu._node_rect(UpgradeMenu.NODES[&"arcane_quad"], panel).get_center()
	root.push_input(click, true)
	menu._preview.advance(0.17)
	_check(menu._preview.rank == 2 and menu._preview.shell_rank == 0 and menu._preview.beam_rank == 0 and menu._preview._bullets.count == 4,
		"formation nodes preview their basic bolts independently of the equipped shell")
	click.position = menu._sidebar_rect(panel, BattleWeapons.Weapon.VOLLEY).get_center()
	root.push_input(click, true)
	click.position = action_point
	root.push_input(click, true)
	_check(arena.weapons.volley.projectile_type() == ArcaneVolley.Projectile.BOLT and menu.arcane_shell_rank == ArcaneShell.FINAL,
		"the root equips basic bolts while retaining the shell")
	click.position = menu._node_rect(UpgradeMenu.NODES[&"arcane_slow"], panel).get_center()
	root.push_input(click, true)
	root.push_input(click, true)
	_check(arena.weapons.volley.slow_sigil and arena.weapons.volley.rank == 2 and menu._preview._slow,
		"the slow sigil unlocks independently and can be previewed")
	var undo_slow := click.duplicate() as InputEventMouseButton
	undo_slow.button_index = MOUSE_BUTTON_RIGHT
	root.push_input(undo_slow, true)
	_check(not arena.weapons.volley.slow_sigil, "the slow sigil can be removed with right click")
	click.position = menu._node_rect(UpgradeMenu.NODES[beam_nodes[-1]], panel).get_center()
	root.push_input(click, true)
	click.position = action_point
	root.push_input(click, true)
	_check(arena.weapons.volley.beam_rank == ArcaneBeam.FINAL and arena.weapons.volley.shell_rank == 0,
		"the saved beam rank can be equipped again")
	undo.position = menu._node_rect(UpgradeMenu.NODES[beam_nodes[0]], panel).get_center()
	root.push_input(undo, true)
	_check(arena.weapons.volley.beam_rank == 0 and arena.weapons.volley.rank == 2, "undoing the beam branch restores projectiles and preserves the formation rank")
	click.position = menu._tab_rect(panel, 1).get_center()
	root.push_input(click, true)
	_check(menu.active_tab == UpgradeMenu.Tab.SPELLS and UpgradeMenu.ROOTS_BY_TAB[UpgradeMenu.Tab.SPELLS].size() == 4
		and UpgradeMenu.ROOTS_BY_TAB[UpgradeMenu.Tab.WEAPONS].size() == 3, "weapons and spells retain their existing roots")
	click.position = menu._sidebar_rect(panel, 3).get_center()
	root.push_input(click, true)
	var battle_key := InputEventKey.new()
	battle_key.physical_keycode = KEY_1
	battle_key.pressed = true
	root.push_input(battle_key, true)
	await create_timer(0.06, true, false, true).timeout
	_check(menu.selected[1] == &"blink" and arena.weapons.selected == weapon, "menu input changes selection without using the battlefield weapon hotkeys")
	click.position = menu._tab_rect(panel, UpgradeMenu.Tab.PLAYER).get_center()
	root.push_input(click, true)
	_check(menu.active_tab == UpgradeMenu.Tab.PLAYER and menu.selected[UpgradeMenu.Tab.PLAYER] == &"health",
		"the player tab starts on health")
	var player_roots: Array = UpgradeMenu.ROOTS_BY_TAB[UpgradeMenu.Tab.PLAYER]
	var expected_values := ["20", "100", "380 px/s"]
	_check(player_roots == [&"health", &"mana", &"utility"] and menu._preview_view.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"the player tab has three roots and uses a static preview")
	for row in player_roots.size():
		click.position = menu._sidebar_rect(panel, row).get_center()
		root.push_input(click, true)
		var node: Dictionary = UpgradeMenu.NODES[player_roots[row]]
		_check(menu.selected[UpgradeMenu.Tab.PLAYER] == player_roots[row] and menu._detail_values(node)[0][1] == expected_values[row],
			"each player root displays the gameplay base value")
		_check(not menu._can_apply(node) and not node.has("slot"), "player roots are informational and independent of combat slots")
	click.position = menu._tab_rect(panel, UpgradeMenu.Tab.SPELLS).get_center()
	root.push_input(click, true)
	_check(menu.selected[UpgradeMenu.Tab.SPELLS] == &"blink", "the spell tab remembers its last selection")

	click.position = menu._sidebar_rect(panel, 1).get_center()
	root.push_input(click, true)
	var field_node: Dictionary = UpgradeMenu.NODES[&"lightning_field"]
	var field_point := menu._node_rect(field_node, panel).get_center()
	_check(menu._is_visible_node(field_node) and not arena.lightning_field_enabled, "the evolution is available in the Lightning tree")
	click.position = field_point
	root.push_input(click, true)
	_check(not arena.lightning_field_enabled, "the first click previews the lightning evolution")
	click.position = menu._action_rect(menu._detail_rect(panel)).get_center()
	root.push_input(click, true)
	_check(arena.lightning_field_enabled and menu.lightning_field, "the evolution button changes Q mode")
	var revert_field := InputEventMouseButton.new()
	revert_field.button_index = MOUSE_BUTTON_RIGHT
	revert_field.pressed = true
	revert_field.position = field_point
	root.push_input(revert_field, true)
	_check(not arena.lightning_field_enabled and not menu.lightning_field, "right-click restores single-target lightning")
	click.position = menu._tab_rect(panel, UpgradeMenu.Tab.PLAYER).get_center()
	root.push_input(click, true)
	_check(menu.selected[UpgradeMenu.Tab.PLAYER] == &"utility", "the player tab remembers its last selection")

	var flight_node: Dictionary = UpgradeMenu.NODES[&"responsive_flight"]
	var flight_point := menu._node_rect(flight_node, panel).get_center()
	_check(menu._is_visible_node(flight_node) and menu._can_apply(flight_node) and not arena.responsive_flight,
		"responsive flight is available directly under utility")
	click.position = flight_point
	root.push_input(click, true)
	_check(not arena.responsive_flight and menu.selected[UpgradeMenu.Tab.PLAYER] == &"responsive_flight",
		"the first click selects responsive flight without unlocking it")
	click.position = menu._action_rect(menu._detail_rect(panel)).get_center()
	root.push_input(click, true)
	_check(arena.responsive_flight and menu.responsive_flight and not menu._can_apply(flight_node),
		"the unlock button activates responsive flight")
	var cancel := InputEventMouseButton.new()
	cancel.button_index = MOUSE_BUTTON_RIGHT
	cancel.pressed = true
	cancel.position = flight_point
	root.push_input(cancel, true)
	_check(not arena.responsive_flight and menu._can_apply(flight_node), "right-click cancels responsive flight")
	click.position = flight_point
	root.push_input(click, true)
	_check(arena.responsive_flight, "a second click on the selected node also unlocks responsive flight")
	click.position = menu._tab_rect(panel, UpgradeMenu.Tab.SPELLS).get_center()
	root.push_input(click, true)
	_check(battle.clock == clock and barriers.mana[0] == mana and arena.spells.ready[1] == cool and unit.position == position and bullet.count == count, "battle time, cooldowns, mana, units and bullets freeze while the menu is open")
	_check(CombatEffects.ticks_usec() == visual_clock, "combat visual time is frozen along with the simulation")
	root.push_input(key, true)
	_check(not menu.visible and not paused and arena._wait_for_attack_release, "Tab resumes the battle without a held left click leaking through")
	_check(menu._preview_view.render_target_update_mode == SubViewport.UPDATE_DISABLED, "closing the menu suspends the preview viewport")
	await create_timer(0.06, true, false, true).timeout
	_check(battle.clock > clock and barriers.mana[0] > mana, "the original battle and mana recovery resume after closing the overlay")
	root.push_input(key, true)
	key.physical_keycode = KEY_ESCAPE
	root.push_input(key, true)
	_check(not menu.visible and not paused, "Escape also closes the upgrade overlay")

func _test_moving_player_shield(field: BulletField) -> void:
	field.clear()
	var shield := PlayerShield.new()
	var barriers := BarrierSystem.new()
	var center := Vector2(500, 500)
	var bodies := PackedVector2Array([center, Vector2(525, 532), Vector2(625, 632), Vector2(650, 560)])
	var teams := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4(1, 0, 0, 0)])
	shield.press(barriers.mana[0])
	field.spawn(Vector2(665, 532), Vector2.LEFT * 1000.0, 1, 2.0, 1.0)
	field.spawn(Vector2(765, 632), Vector2.LEFT * 1000.0, 1, 2.0, 1.0)
	field.spawn(Vector2(475, 560), Vector2.RIGHT * 1000.0, 0, 2.0, 1.0)
	field.advance(0.2, barriers, bodies, false, teams, BattalionBattle.FIELD, Rect2(), PackedFloat32Array(), shield, center)
	_check(field.damage_by_body == PackedFloat32Array([0, 0, 2, 2]), "the moving shield protects allies inside, leaves allies outside exposed and passes friendly shots")
	_check(is_equal_approx(barriers.mana[0], 98.0), "only the blocked enemy shot spends mana")
	var on_ring := false
	for i in range(0, field.impacts.size(), 6):
		if int(field.impacts[i + 4]) == CombatEffects.PLAYER_SHIELD:
			var point := Vector2(field.impacts[i], field.impacts[i + 1])
			on_ring = is_equal_approx(point.distance_to(center), PlayerShield.RADIUS)
	_check(on_ring, "shield impact is placed on the circle at the contact angle")

	field.clear()
	field.spawn(center + Vector2.RIGHT * 50.0, Vector2.LEFT * 800.0, 1, 1.0, 1.0)
	var inside := field.advance(0.1, barriers, bodies, false, teams, BattalionBattle.FIELD, Rect2(), PackedFloat32Array(), shield, center)
	_check(inside.x == 1.0 and is_equal_approx(barriers.mana[0], 98.0), "a shot already inside is able to hit the player")
	field.clear()
	field.spawn(Vector2(600, 500), Vector2.ZERO, 1, 1.0, 1.0)
	bodies[0] = Vector2(520, 500)
	field.advance(0.1, barriers, bodies, false, teams, BattalionBattle.FIELD, Rect2(), PackedFloat32Array(), shield, Vector2(450, 500))
	_check(field.count == 0 and is_equal_approx(barriers.mana[0], 97.0), "the moving shield catches a shot swept across by the player")

	field.clear()
	barriers.mana[0] = 2.5
	bodies[0] = center
	field.spawn(Vector2(640, 500), Vector2.LEFT * 1000.0, 1, 2.4, 1.0)
	field.spawn(Vector2(660, 500), Vector2.LEFT * 1000.0, 1, 4.0, 1.0)
	var depleted := field.advance(0.2, barriers, bodies, false, teams, BattalionBattle.FIELD, Rect2(), PackedFloat32Array(), shield, center)
	_check(depleted.x == 4.0 and barriers.mana[0] == 0.0 and not shield.active, "shield pays for the first arrival, then collapses before blocking an unaffordable shot")
	field.clear()

func _test_player_shield_input(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	mouse.position = Vector2(-20, -20)
	mouse.pressed = true
	arena._input(mouse)
	_check(arena.player_shield.active and arena.stroke == null and Engine.time_scale == 1.0, "battle RMB immediately raises the shield without cursor placement or slow motion")
	arena._physics_process(0.1)
	_check(is_equal_approx(arena.barriers.mana[0], 98.8), "shield drains twelve mana per second without regenerating")
	mouse.pressed = false
	arena._input(mouse)
	_check(not arena.player_shield.active, "releasing RMB immediately removes the shield")
	arena._physics_process(0.05)
	_check(is_equal_approx(arena.barriers.mana[0], 99.5), "mana recovery resumes once the shield is released")
	mouse.pressed = true
	arena._input(mouse)
	arena._lose_focus()
	_check(not arena.player_shield.active, "losing window focus ends the shield")
	arena._clear_current_map()
	arena._input(mouse)
	_cross_map_edge(arena)
	_check(not arena.player_shield.active and arena.stage == BattleStage.Stage.MAP_B, "crossing into another map clears the held shield")
	_reset_royal_fixture(arena)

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
	for team in 2:
		barriers.cast_curved_ward(team, points)
	barriers.advance(2.99)
	_check(barriers.walls.size() == 2 and barriers.walls[0].hp == BarrierSystem.CURVED_WARD_HP
		and barriers.walls[1].hp == BarrierSystem.CURVED_WARD_HP, "both teams retain full ward durability just before three seconds")
	barriers.advance(0.01)
	_check(barriers.walls.is_empty() and barriers.breaks.size() <= 1, "normal expiration emits no break effect")
	field.clear()

func _test_mixed_teams(field: BulletField) -> void:
	field.clear()
	var positions := PackedVector2Array([Vector2(500, 500), Vector2(2900, 600), Vector2(3050, 600)])
	var units := PackedVector4Array([Vector4.ZERO, Vector4(0, 1, 0, 0.82), Vector4(1, -1, 0, 0)])
	var bounds := BattalionBattle.FIELD
	field.spawn(Vector2(3000, 600), Vector2(-1000, 0), 1, 10.0, 1.0)
	field.spawn(Vector2(2800, 600), Vector2(1500, 0), 0, 10.0, 1.0, 0, false, Vector3.ZERO, 1 << ArmyFormation.ARCHER)
	field.advance(0.20, BarrierSystem.new(), positions, false, units, bounds)
	_check(is_equal_approx(field.damage_by_body[1], 1.8), "shield reduces frontal enemy damage")
	_check(is_equal_approx(field.damage_by_body[2], 10.0), "friendly shot passes through shield beyond duel bounds")
	_check(field.army_participation == 1 << ArmyFormation.ARCHER, "royal shield mechanics cannot credit giant mastery")
	field.spawn(Vector2(2800, 600), Vector2(1000, 0), 1, 10.0, 1.0)
	field.advance(0.15, BarrierSystem.new(), positions, false, units, bounds)
	_check(is_equal_approx(field.damage_by_body[1], 10.0), "rear shot bypasses directional protection")
	_check(field.army_participation == 0, "a rear hit does not award shield credit or carry over prior hits")
	var wards := BarrierSystem.new()
	wards.cast_curved_ward(0, PackedVector2Array([Vector2(2980, 550), Vector2(2980, 650)]), Vector2.INF, null, true)
	field.spawn(Vector2(3010, 600), Vector2(-1000, 0), 1, 3.0, 1.0)
	field.spawn(Vector2(2940, 600), Vector2(500, -500), 0, 2.0, 1.0, 0, false, Vector3.ZERO, 1 << ArmyFormation.ARCHER)
	field.advance(0.14, wards, positions, false, units, bounds)
	_check(field.army_participation == 1 << ArmyFormation.MAGE and field.damage_by_body[1] == 0.0,
		"a wall block credits the mage while a missed arrow grants nothing")

func _test_battle_hit_radii(field: BulletField) -> void:
	var battle := BattalionBattle.new()
	var spells := BattleSpells.new()
	battle.setup(false, null, spells)
	battle.cover.barriers.walls.clear()
	for squad in battle.squads:
		for soldier in squad.soldiers:
			soldier.hp = 0.0
	var shield := battle.squads[0].soldiers[0]
	var archer := battle.squads[2].soldiers[0]
	var knight := battle.knights[0].soldiers[0]
	var boss := FieldBoss.new(Vector2(1500, 1460), 0.0)
	boss.active = true
	for soldier in [shield, archer, knight]:
		soldier.hp = soldier.max_hp
	shield.position = Vector2(1500, 560)
	archer.position = Vector2(1500, 780)
	knight.position = Vector2(1500, 1000)
	battle._add_squad(0, BattalionBattle.Role.GIANT_SKELETON, Vector2(1500, 1660), Vector2.ZERO, 1)
	spells.point = Vector2(1500, 1240)
	spells.hp = BattleSpells.GOLEM_HP
	var player := Vector2(1500, 350)
	battle.collect_bodies(player, boss)
	_check(battle.collision_radii == PackedFloat32Array([14.0, 17.0, 16.0, 20.0, 26.0, 25.0, 26.0]), "battle collision data keeps the radius for each body")
	for index in battle.collision_positions.size():
		var center := battle.collision_positions[index]
		var radius := battle.collision_radii[index]
		for edge in [2.5, 4.5]:
			field.clear()
			var start := center + Vector2(-90.0, radius + edge)
			var end := start + Vector2(180, 0)
			var can_hit: bool = edge < 3.5
			var prediction := BulletSimulation.body_contact(start, end, center, radius)
			_check((prediction < INF) == can_hit, "ward forecast matches the radius at the projectile edge")
			var attacker := 0 if index == battle.boss_body else 1
			field.spawn(start, Vector2.RIGHT * 900.0, attacker, 7.0, 1.0)
			field.advance(0.2, battle.cover.barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD, battle.collision_radii)
			_check((field.damage_by_body[index] > 0.0) == can_hit, "native shot agrees with the ward forecast at the projectile edge")
	field.clear()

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
	var center := guards.soldiers[2]
	center.position = edge.position + guards.side * 155.0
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

func _test_mobile_aim_taps(field: BulletField) -> void:
	var step := 1.0 / 60.0
	for mage in [false, true]:
		for pursuit in [false, true]:
			var battle := BattalionBattle.new()
			battle.setup(false, BarrierSystem.new(), BattleSpells.new(), false, true, true)
			var order := battle.squads[3 if mage else 2]
			var unit := order.soldiers[0]
			unit.pursuit_assigned = pursuit
			unit.personal_plan_at = INF
			unit.position = Vector2(850.0, 720.0)
			unit.previous = unit.position
			unit.personal_goal = unit.position
			var player := CombatTarget.new()
			var reach := battle.individual._reach(unit)
			player.position = unit.position + Vector2.RIGHT * (reach - (170.0 if mage else 90.0))
			player.hp = 100.0
			unit.personal_target = weakref(player)
			battle.player_target = player
			battle.individual.prepare(battle, player.position, player.hp)
			field.clear()
			var opening_warning: VolleyWarning
			for tick in (42 if mage else 27):
				battle.clock += step
				battle._player_velocity = Vector2.RIGHT * 380.0 if tick % 2 == 1 else Vector2.ZERO
				player.position += battle._player_velocity * step
				battle.individual.advance(battle, order, unit, step, field)
				if tick == 0:
					opening_warning = unit.mobile_warning
				elif tick == 1:
					_check(unit.mobile_warning == opening_warning and unit.lead_aim.is_equal_approx(player.position),
						"failed lead swaps to current position without resetting windup")
			_check(opening_warning != null and opening_warning.released and not opening_warning.cancelled
				and unit.shot_ready_at > battle.clock and player.position.distance_to(unit.position) <= reach,
				"tap retreat cannot reset a ready archer or mage shot while the player stays in range")

			unit.shot_ready_at = battle.clock
			battle._player_velocity = Vector2.DOWN * 110.0
			player.position = unit.position + Vector2.RIGHT * 210.0
			battle.advance_mobile_fire(order, unit, player.position, reach, field, true)
			_check(unit.mobile_warning != null and unit.lead_aim.y > player.position.y, "a reachable lead is still preferred")
			var interrupted := unit.mobile_warning
			player.position = unit.position + Vector2.RIGHT * (reach + 1.0)
			battle.advance_mobile_fire(order, unit, player.position, reach, field, true)
			_check(unit.mobile_warning == null and interrupted != null and interrupted.cancelled, "actual range exit cancels the warning")
			battle._player_velocity = Vector2.ZERO
			player.position = unit.position + Vector2.RIGHT * 210.0
			battle.advance_mobile_fire(order, unit, player.position, reach, field, true)
			interrupted = unit.mobile_warning
			var wall_x := unit.position.x + 100.0
			battle.cover.ruins.append(battle.cover.barriers.add_ruin(Vector2(wall_x, 690.0), Vector2(wall_x, 750.0)))
			battle.advance_mobile_fire(order, unit, player.position, reach, field, true)
			_check(unit.mobile_warning == null and interrupted != null and interrupted.cancelled,
				"the fallback still cancels when terrain blocks the shot")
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
		field.spawn(Vector2(600 + i * 2, 520), Vector2(-1000, 0), 1, 2.4, 1)
	field.advance(0.25, barriers, bodies, false, units)
	_check(is_equal_approx(field.damage_by_body[2], 2.4) and field.absorbed == 0, "mage ward breaks on the fourth arrow and gives no player support XP")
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
	_check(spells.summon(home, 0.0, TacticalTrial.FIELD, cover) and spells.hp == 104.0, "golem spawns with 104 HP")
	var chosen := home + Vector2(45, 0)
	var other := home + Vector2(0, 50)
	spells.advance(0.01, 0.3, cover, PackedVector2Array([chosen, other]), PackedInt64Array([11, 12]))
	var result := spells.advance(0.01, 0.6, cover, PackedVector2Array([home + Vector2(18, 0), chosen]), PackedInt64Array([12, 11]))
	_check(result == 1 and spells.facing == Vector2.RIGHT, "golem strikes its locked target when enemies reorder")
	spells.advance(0.01, 1.4, cover, PackedVector2Array([chosen]), PackedInt64Array([11]))
	result = spells.advance(0.01, 1.7, cover, PackedVector2Array([home + Vector2(80, 0), chosen]), PackedInt64Array([11, 12]))
	_check(result == -1 and spells.slam_at == 1.7, "golem misses when its target retreats and still shows a slam")
	spells.hp -= 13.6
	spells.point += Vector2(50, 0)
	spells.advance(0.6, 35.0, cover, PackedVector2Array(), PackedInt64Array())
	_check(is_equal_approx(spells.hp, 90.4) and spells.point == home, "golem keeps damage and returns home after its former expiration")
	var replacement := home + Vector2(120, 0)
	_check(spells.summon(replacement, 35.0, TacticalTrial.FIELD, cover) and spells.point == replacement and spells.hp == BattleSpells.GOLEM_HP, "recast replaces the active golem")
	spells.hp = 0
	_check(not spells.taunts(replacement), "destroyed golem stops drawing attacks")

func _test_golem_routes_around_wall() -> void:
	var cover := FormationCover.new(BarrierSystem.new(), false)
	var spells := BattleSpells.new()
	var start := Vector2(1375.458, 781.9247)
	var enemy := Vector2(1331.129, 860.8479)
	_check(cover.firing_obstacle(start, enemy) >= 0 and spells.summon(start, 0.0, BattalionBattle.FIELD, cover),
		"the fixture starts across the diagonal wall where the golem used to oscillate")
	var hit := false
	var stays_clear := true
	for frame in 480:
		var hit_index := spells.advance(1.0 / 60.0, frame / 60.0, cover, PackedVector2Array([enemy]), PackedInt64Array([7]))
		stays_clear = stays_clear and cover.outside_ruins(spells.point, spells.point, BattleSpells.GOLEM_HIT_RADIUS).is_equal_approx(spells.point)
		if hit_index == 0:
			hit = true
			break
	_check(hit and stays_clear, "golem rounds the wall with body clearance and reaches its target")

	cover.ruins[0].points = PackedVector2Array([Vector2(1340, -100), Vector2(1340, 2100)])
	spells = BattleSpells.new()
	var spawn := Vector2(1250, 480)
	_check(spells.summon(spawn, 0.0, BattalionBattle.FIELD, cover), "golem spawns on the reachable side of a sealed wall")
	var targets := PackedVector2Array([Vector2(1400, 480), Vector2(1030, 480)])
	spells.advance(1.0 / 60.0, 0.25, cover, targets, PackedInt64Array([7, 9]))
	_check(spells.target_id == 9, "golem skips the closer sealed target for a reachable opponent")

func _test_battle_golem(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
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
	first.hp = BattleSpells.GOLEM_DAMAGE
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
	battle._update_rear_lure()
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
	var golem_point := Vector2(1800, 1050)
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
		battle._update_rear_lure()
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

func _test_blink(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
	var source: Vector2 = arena.bodies[0]
	var walls: Array = arena.battle.cover.ruins
	var wall_point: Vector2 = walls[0].points[0].lerp(walls[0].points[1], 0.5)
	var bounds := BattalionBattle.FIELD
	var corrected := BattleSpells.blink_landing(wall_point, PackedVector3Array(), bounds, arena.battle.cover)
	_check(corrected.is_finite() and corrected.distance_to(wall_point) <= 64.0
		and arena.battle.cover.outside_ruins(corrected, corrected).is_equal_approx(corrected),
		"blink offsets a blocked cursor to a nearby clear landing")
	var ally: BattalionBattle.Soldier = arena.battle.squads[0].soldiers[0]
	var ally_start := ally.position
	var occupied := PackedVector3Array([Vector3(ally_start.x, ally_start.y, ally.hit_radius)])
	var beside_ally := BattleSpells.blink_landing(ally_start, occupied, bounds, arena.battle.cover)
	_check(beside_ally.is_finite() and beside_ally.distance_to(ally_start) >= ally.hit_radius + CombatTarget.DEFAULT_HIT_RADIUS,
		"blink respects the occupied unit's hit radius")
	occupied[0].z = 100.0
	_check(not BattleSpells.blink_landing(ally_start, occupied, bounds, arena.battle.cover).is_finite(),
		"blink rejects a destination with no free landing nearby")
	_check(not arena._try_blink(bounds.position - Vector2.ONE) and arena.spells.ready[3] <= arena.barriers.clock,
		"an invalid blink does not consume the cooldown")

	var destination := Vector2(2640, 1020)
	arena.camera.zoom = Vector2.ONE * arena.CAMERA_ZOOM_MAX
	arena.maps[arena.stage].cleared = true
	_check(source.distance_to(destination) > 680.0 and arena._try_blink(destination),
		"blink has no distance cap and is available after victory")
	_check(arena.bodies[0] == destination and arena.old_player == destination
		and arena.player_target.position == destination and arena.battle.collision_positions[0] == destination
		and ally.position == ally_start, "blink synchronizes the player's position and leaves allies in place")
	_check(arena.camera.position == destination and arena.camera.zoom.x == arena.CAMERA_ZOOM_MAX
		and arena._view_bounds().has_point(destination), "long blink snaps the camera with its zoom intact")
	_check(is_equal_approx(arena.spells.ready[3], arena.barriers.clock + 10.0)
		and not arena._try_blink(source), "successful blink starts the ten-second cooldown")

	arena.spells.ready[3] = arena.barriers.clock
	var near := destination + Vector2(80, 20)
	_check(arena._try_blink(near) and arena.camera.position == destination and arena._view_bounds().has_point(near),
		"short blink keeps its landing visible while the camera begins to pan")
	arena._process(arena.BLINK_CAMERA_TIME)
	_check(arena.camera.position.is_equal_approx(near), "the short camera pan settles at the landing")

func _test_lightning_field(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	var point: Vector2 = arena.bodies[0] + Vector2(330, 0)
	var archer := battle.squads[2].soldiers[0]
	var mage := battle.squads[3].soldiers[0]
	var outside := battle.squads[1].soldiers[0]
	var ally := battle.squads[0].soldiers[0]
	archer.position = point
	mage.position = point + Vector2(0, BattleSpells.FIELD_RADIUS)
	outside.position = point - Vector2(0, BattleSpells.FIELD_RADIUS + 1.0)
	ally.position = point
	var launch := 2.0
	archer.mobile_warning = VolleyWarning.new(1, point, launch, 1.0)
	var warning := archer.mobile_warning
	arena.bullets.spawn(point + Vector2(0, 40), Vector2.UP * 200.0, 1, 6, 1.0)
	var health := mage.hp
	arena._set_lightning_field(true)
	arena._handle_lightning_input(true, point)
	_check(arena.lightning_aiming and arena.spells.ready[1] == 0.0 and archer.stun_until == 0.0,
		"Q down previews the field without committing the cast")
	_stage_key(arena, KEY_ESCAPE)
	arena._handle_lightning_input(false, point)
	_check(not arena.lightning_aiming and arena.spells.ready[1] == 0.0 and not warning.cancelled,
		"Escape cancels the field without interrupting the enemy or spending cooldown")
	var far: Vector2 = arena.bodies[0] + Vector2(BattleSpells.FIELD_REACH + 1.0, 0)
	arena._handle_lightning_input(true, far)
	arena._handle_lightning_input(false, far)
	_check(not arena.lightning_aiming and arena.spells.ready[1] == 0.0, "releasing out of range consumes no cooldown")
	var boss := FieldBoss.new(point + Vector2.RIGHT * 90.0, 0.0)
	boss.active = true
	boss.dashing = true
	arena.field_boss = boss
	var wall: BarrierSystem.Wall = battle.cover.barriers.add_ruin(point + Vector2(-45, 120), point + Vector2(45, 120))
	battle.cover.ruins.append(wall)
	arena._handle_lightning_input(true, point)
	arena._handle_lightning_input(false, point)
	_check(archer.stun_until == BattleSpells.FIELD_STUN and mage.stun_until == BattleSpells.FIELD_STUN
		and warning.cancelled and archer.mobile_warning == null and mage.hp == health,
		"the field applies zero-damage stun and cancels windup for multiple targets including one behind terrain on the edge")
	_check(outside.stun_until == 0.0 and ally.stun_until == 0.0, "the field excludes targets outside the ring and allies inside it")
	_check(not boss.dashing and boss.stun_until == BattleSpells.FIELD_STUN and boss.hp == boss.max_hp,
		"an active boss is interrupted for the same field duration without taking damage")
	_check(arena.spells.ready[1] == BattleSpells.FIELD_COOLDOWN, "a committed field starts its nine second cooldown")
	arena.bullets.advance(0.01, arena.barriers, PackedVector2Array([arena.bodies[0]]), false, PackedVector4Array([Vector4.ZERO]), battle.field)
	_check(arena.bullets.count == 1, "the field leaves already launched enemy projectiles in flight")
	arena._set_lightning_field(false)
	arena._handle_lightning_input(true, point)
	_check(arena.spells.ready[1] == BattleSpells.FIELD_COOLDOWN, "turning the field off cannot bypass the cooldown")
	arena._set_lightning_field(true)
	arena._clear_current_map()
	arena._switch_map(BattleStage.Stage.MAP_B)
	_check(arena.lightning_field_enabled and is_equal_approx(arena.spells.ready[1] - arena.barriers.clock, BattleSpells.FIELD_COOLDOWN),
		"field evolution and cooldown both travel with the player")
	arena._reset(false, true)
	_check(not arena.lightning_field_enabled and not arena.lightning_aiming, "a new run restores single-target lightning")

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
	var ally_points := PackedVector2Array()
	for ally in trial.allies:
		ally_points.append(ally.point)
	_check(arena._try_blink(Vector2(435, 440)) and arena.bodies[0] == Vector2(435, 440), "tactical blink moves the player")
	for i in trial.allies.size():
		_check(trial.allies[i].point == ally_points[i], "blink leaves every tactical ally in place")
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
	_reset_royal_fixture(arena)
	var battle: BattalionBattle = arena.battle
	var squad := battle.squads[15]
	_check(battle.counts == Vector2i(31, 61) and squad.count == 3 and squad.escort >= 0, "three clerics deploy with a shield escort")
	var patient := battle.squads[7].soldiers[1]
	squad.center = patient.position + Vector2.RIGHT * 120.0
	for cleric in squad.soldiers:
		cleric.position = squad.center + battle._slot_offset(squad, cleric)
	patient.hp = patient.max_hp - 5.6
	var wound := patient.hp
	var guard_slot := patient.position
	battle.clerics.advance(battle, squad)
	var caster: BattalionBattle.Soldier = battle.clerics.reservations.get(patient)
	_check(caster != null and caster.heal_at > 0.0 and battle.clerics.reservations.size() == 1, "only one of three clerics casts on a lone patient")
	if caster == null:
		return
	_check(caster.heal_position == caster.position and caster.position.x > patient.position.x, "cleric starts from a safe current position")
	battle._move_soldier(battle.squads[7], patient, 1.0 / 60.0, null)
	_check(patient.position.distance_to(guard_slot) < 0.01, "the wounded shield keeps its own position")
	battle.collect_bodies(arena.bodies[0])
	battle.hit_lightning(battle._body_owners.find(caster) + 1, battle.clock)
	_check(caster.heal_patient == null and caster.heal_ready == 0.0 and patient.hp == wound, "lightning releases a pending treatment without cooldown")
	battle.clock += ClericAi.HEAL_PLAN_INTERVAL
	battle.clerics.advance(battle, squad)
	var replacement: BattalionBattle.Soldier = battle.clerics.reservations.get(patient)
	_check(replacement != null and replacement != caster and replacement.heal_at > 0.0, "a ready cleric takes over the released patient")
	if replacement == null:
		return
	battle.clock = replacement.heal_at
	battle.clerics.advance(battle, squad)
	_check(patient.hp == wound, "windup gives no health")
	battle.clock += 0.5
	battle.clerics.advance(battle, squad)
	_check(is_equal_approx(patient.hp, wound + 1.8), "ordinary soldier receives 3.6 HP per second")
	battle.clock += 2.0
	battle.clerics.advance(battle, squad)
	_check(patient.hp == patient.max_hp and replacement.heal_patient == null and is_equal_approx(replacement.heal_ready, battle.clock + 3.0), "only the caster starts a cooldown after reaching full HP")

func _test_cleric_reservations(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
	var battle: BattalionBattle = arena.battle
	var patient := battle.squads[0].soldiers[2]
	var first := battle.squads[14]
	first.center = patient.position - Vector2(78, 0)
	for cleric in first.soldiers:
		cleric.position = first.center + battle._slot_offset(first, cleric)
	battle._add_squad(0, BattalionBattle.Role.CLERIC, first.center, Vector2.ZERO, 3)
	var second := battle.squads[-1]
	patient.hp = patient.max_hp * 0.75
	battle.clerics.advance(battle, first)
	battle.clerics.advance(battle, second)
	var caster: BattalionBattle.Soldier = battle.clerics.reservations.get(patient)
	_check(caster != null and caster in first.soldiers and battle.clerics.reservations.size() == 1, "only one cleric reserves a patient across two squads")
	if caster == null:
		return
	arena.bodies[0] = patient.position
	arena._cast_support(SupportStatus.Skill.HEAL)
	battle.clock = caster.heal_at
	battle.clerics.advance(battle, first)
	_check(patient.hp == patient.max_hp and caster.heal_patient == null and caster.heal_ready == 0.0, "player heal cancels a pending redundant beam without cooldown")
	patient.hp -= 2.4
	battle.clerics.advance(battle, second)
	var new_caster: BattalionBattle.Soldier = battle.clerics.reservations.get(patient)
	_check(new_caster != null and new_caster in second.soldiers, "another squad can take a new wound on the released patient")
	patient.hp = 0.0
	battle.clerics.advance(battle, second)
	_check(not battle.clerics.reservations.has(patient), "a fallen patient no longer holds a reservation")

func _test_cleric_approaches_independently(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
	var battle: BattalionBattle = arena.battle
	var squad := battle.squads[14]
	var patient := battle.squads[0].soldiers[0]
	squad.center = Vector2(1400, 530)
	for cleric in squad.soldiers:
		cleric.position = squad.center + battle._slot_offset(squad, cleric)
	var healer := squad.soldiers[0]
	var origin := healer.position
	patient.position = origin + squad.facing * 520.0
	patient.hp -= 4.0
	battle.clerics.advance(battle, squad)
	_check(healer.heal_patient == patient and healer.heal_at < 0.0 and healer.heal_position != origin, "out-of-range patient gets an individual approach point")
	var anchor := squad.center
	for frame in 225:
		battle.clock += 1.0 / 60.0
		for cleric in squad.soldiers:
			battle._move_soldier(squad, cleric, 1.0 / 60.0, null)
		battle.clerics.advance(battle, squad)
		if healer.heal_at >= 0.0:
			break
	_check(healer.heal_at > 0.0 and healer.position.distance_to(patient.position) <= ClericAi.HEAL_RANGE, "the assigned cleric moves into range and starts casting")
	_check(squad.center == anchor and squad.soldiers[1].heal_patient == null and squad.soldiers[2].heal_patient == null, "treatment does not move the squad anchor or assign idle clerics the same patient")

func _test_cleric_follows_knight(arena: Node2D) -> void:
	for team in 2:
		_reset_royal_fixture(arena)
		var battle: BattalionBattle = arena.battle
		var order := battle.squads[14 + team]
		var healer := order.soldiers[0]
		var patient := battle.knights[team].soldiers[0]
		var hostile := battle.knights[1 - team].soldiers[0]
		var origin := Vector2(1500, 520)
		order.center = origin - battle._slot_offset(order, healer)
		healer.position = origin
		var direction := order.facing
		patient.position = origin + direction * 307.0
		patient.velocity = direction * BattleKnight.MOVE_SPEED
		patient.hp = patient.max_hp - 20.0
		hostile.position = origin + Vector2.UP * 400.0
		battle.clerics.advance_member(battle, order, healer)
		_check(ClericAi.HEAL_RANGE == 405.0 and healer.heal_patient == patient and healer.heal_at >= 0.0,
			"the cleric can start treating its knight from beyond the former 270 pixel range")
		battle.clock = healer.heal_at
		var hp_before := patient.hp
		for frame in 60:
			patient.position += patient.velocity / 60.0
			battle.clock += 1.0 / 60.0
			battle._move_soldier(order, healer, 1.0 / 60.0, null)
			battle.clerics.advance_member(battle, order, healer)
		_check(healer.position.distance_to(origin) > 90.0 and healer.heal_following
			and healer.position.distance_to(patient.position) < ClericAi.HEAL_RANGE
			and is_equal_approx(patient.hp, hp_before + ClericAi.HEAL_PER_SECOND),
			"the ordinary cleric follows its moving knight without interrupting the channel")

		patient.velocity = Vector2.ZERO
		patient.position = healer.position + direction * (ClericAi.HEAL_FOLLOW_STOP - 12.0)
		var station := origin
		var goal := battle.clerics.channel_goal(battle, order, healer, station, false)
		_check(goal == healer.position and not healer.heal_following, "the cleric stops following once the patient is close enough")
		patient.position = healer.position + direction * (ClericAi.HEAL_FOLLOW_START - 25.0)
		patient.velocity = direction * BattleKnight.MOVE_SPEED
		goal = battle.clerics.channel_goal(battle, order, healer, station, false)
		_check(goal != healer.position and healer.heal_following, "the cleric anticipates a knight leaving the follow threshold")

		patient.position = origin + direction * 920.0
		goal = battle.clerics.channel_goal(battle, order, healer, station, false)
		_check(goal.distance_to(station) <= ClericAi.HEAL_FOLLOW_LEASH + 0.01,
			"following cannot take the cleric past its formation tether")


func _test_rear_close_pressure(arena: Node2D, field: BulletField) -> void:
	for team in 2:
		_reset_royal_fixture(arena)
		var battle: BattalionBattle = arena.battle
		var archers := battle.squads[team * 7 + 2]
		var mages := battle.squads[team * 7 + 5]
		var archer := archers.soldiers[0]
		var mage := mages.soldiers[0]
		var safe := archers.soldiers[1]
		var knight := battle.knights[1 - team].soldiers[0]
		var origin := Vector2(1500, 460)
		knight.position = origin
		archer.position = origin + Vector2(-80, 35)
		mage.position = origin + Vector2(80, 35)
		safe.position = origin + Vector2.UP * 220.0
		archer.aim_lock_until = 10.0
		var points := PackedVector2Array([origin + Vector2(10, 20), origin + Vector2(25, 25)])
		mage.ward_points = points.duplicate()
		var attacker := battle.knights[1 - team].knight
		attacker.attack = BattleKnight.Attack.WHIRL
		attacker.attack_origin = origin
		attacker.attack_resolves = 0.22
		battle.cover.barriers.cast_curved_ward(team, points)
		var active_ward := battle.cover.barriers.walls[-1]
		var archer_gap := archer.position.distance_to(origin)
		var mage_gap := mage.position.distance_to(origin)
		battle.clock = 0.1
		battle._refresh_rear_pressure()
		battle._move_soldier(archers, archer, 0.05, null)
		battle._move_soldier(mages, mage, 0.05, null)
		_check(archer.position.distance_to(origin) > archer_gap and archer.aim_lock_until == -INF and not battle._ready_to_fire(archer),
			"close knight breaks an individual archer aim lock and triggers retreat on either team")
		_check(mage.position.distance_to(origin) > mage_gap and mage.ward_points.is_empty() and mage.ward_ready == 0.0 and active_ward in battle.cover.barriers.walls,
			"close knight interrupts a mage's pending ward without spending cooldown or deleting an active ward")
		_check(battle._ready_to_fire(safe), "an archer outside close pressure remains ready in the same squad")
		knight.position = origin + Vector2.DOWN * 470.0
		attacker.attack = BattleKnight.Attack.NONE
		battle.clock = 0.2
		battle._refresh_rear_pressure()
		_check(not battle._ready_to_fire(archer), "a brief safe interval precedes return to the firing line")
		battle.clock = 0.46
		battle._refresh_rear_pressure()
		_check(battle._ready_to_fire(archer), "archers can fire again after close pressure clears")

	var battle := BattalionBattle.new()
	battle.setup(false, BarrierSystem.new(), BattleSpells.new())
	var player := Vector2(1950, 1090)
	battle.player_target = CombatTarget.new()
	battle.player_target.position = player
	battle.player_target.hp = 100.0
	var origin := player + Vector2.RIGHT * 90.0
	_check(battle.rear_safety.threat(battle, 1, origin, origin) == Vector2.INF, "player presence alone does not create close pressure")
	battle.rear_safety.note_player_attack(player, origin, battle.clock)
	var side := origin + Vector2.DOWN * 80.0
	_check(battle.rear_safety.threat(battle, 1, origin, origin) != Vector2.INF and battle.rear_safety.threat(battle, 1, side, side) == Vector2.INF,
		"player fire creates pressure only on its nearby attack corridor")
	battle.clock = 0.25
	var golem := Vector2(1500, 450)
	battle.spells.summon(golem, battle.clock, BattalionBattle.FIELD, battle.cover)
	battle.spells.target_id = 1
	var near := golem + Vector2.RIGHT * 105.0
	var far := golem + Vector2.RIGHT * 135.0
	_check(battle.rear_safety.threat(battle, 1, near, near) != Vector2.INF and battle.rear_safety.threat(battle, 1, far, far) == Vector2.INF
		and battle.rear_safety.threat(battle, 0, near, near) == Vector2.INF, "a pursuing golem threatens enemies within strike reach plus a buffer")

	battle.clock = 0.4
	var sentry := battle.sentries[0]
	var guard := sentry.soldiers[0]
	guard.position = Vector2(2100, 450)
	var dash_target := guard.position + Vector2.LEFT * 130.0
	var off_lane := dash_target + Vector2.UP * 80.0
	sentry.sentry._dash_end = dash_target
	sentry.sentry.state = BattleSentry.State.PURSUE
	_check(battle.rear_safety.threat(battle, 0, dash_target, dash_target) == Vector2.INF, "ordinary sentry pursuit does not threaten bystanders")
	battle.clock = 0.5
	sentry.sentry.state = BattleSentry.State.AIM
	_check(battle.rear_safety.threat(battle, 0, dash_target, dash_target) != Vector2.INF
		and battle.rear_safety.threat(battle, 0, off_lane, off_lane) == Vector2.INF, "sentry telegraph endangers only positions along the dash corridor")

	battle.pursuit_enabled = true
	battle.pursuit.sync(battle, player)
	for member: PursuitDetachment.Member in battle.pursuit.members.values():
		if member.order.role != BattalionBattle.Role.MAGE:
			continue
		var mage := member.unit
		mage.position = golem + Vector2.LEFT * 95.0
		battle._refresh_rear_pressure()
		battle.pursuit.advance(battle, 0.05, player, null, field)
		_check(mage.position.distance_to(golem) > 95.0 and member.warning == null,
			"a pursuit mage breaks off and retreats from a close threat")
		field.clear()
		return
	_check(false, "the pursuit fixture assigns a mage")


func _test_mobile_counterfire_and_post(field: BulletField) -> void:
	var battle := BattalionBattle.new()
	battle.setup(false, BarrierSystem.new(), BattleSpells.new())
	var archers := battle.squads[2]
	var archer := archers.soldiers[0]
	var enemy := battle.knights[1].soldiers[0]
	enemy.position = Vector2(1460, 470)
	archer.position = enemy.position + Vector2.LEFT * 80.0
	var start := archer.position
	for tick in 28:
		battle.clock += 1.0 / 60.0
		battle._refresh_rear_pressure()
		battle._move_soldier(archers, archer, 1.0 / 60.0, null)
		battle.advance_mobile_fire(archers, archer, enemy.position, BattalionBattle.RANGED_ATTACK_REACH, field)
	_check(archer.position.distance_to(enemy.position) > start.distance_to(enemy.position) and archer.shot_ready_at > battle.clock
		and archer.close_escape_until > battle.clock, "archer releases a countershot while still retreating")

	var wall := battle.cover.ruins[0]
	wall.points = PackedVector2Array([Vector2(1200, 1450), Vector2(1200, 1550)])
	var player := Vector2(1460, 1500)
	battle.pursuit.sync(battle, player)
	var member: PursuitDetachment.Member
	for candidate: PursuitDetachment.Member in battle.pursuit.members.values():
		if candidate.order.role == BattalionBattle.Role.RANGED:
			member = candidate
			break
	_check(member != null, "a pursuit archer is available for the obstacle fixture")
	if member == null:
		field.clear()
		return
	var unit := member.unit
	unit.position = Vector2(1150, 1500)
	var station := unit.position
	_check(battle.cover.firing_obstacle(station, player) >= 0, "the pursuit formation station is behind a blocking wall")
	battle.pursuit._update_firing_post(battle, member, null, station, player)
	_check(member.firing_post != Vector2.INF and absf(member.firing_post.y - station.y) > 26.0, "pursuit finds a clear post beyond its old lateral limit")
	for tick in 65:
		battle.clock += 1.0 / 60.0
		battle.pursuit._move(battle, unit, member.firing_post if member.firing_post != Vector2.INF else station, player, 1.0 / 60.0)
		battle.pursuit._aim_at_player(battle, member, player, null, field)
	_check(unit.shot_ready_at > battle.clock and unit.position.distance_to(station) > 26.0, "the pursuit archer moves around the wall and fires at the player")
	var travel := FormationCover.Travel.new()
	travel.advance(station, player, 0.0, 12.0)
	_check(travel.advance(station, player, 0.41, 12.0) and travel.avoids(player, 0.42),
		"blocked movement temporarily avoids the failed waypoint")
	_check(not travel.advance(player, player, 0.9, 12.0), "holding an assigned position is not a movement stall")
	wall.points = PackedVector2Array([Vector2(1200, 1700), Vector2(1200, 1750)])
	for i in 10:
		var time := 0.45 + i * 0.1
		_check(battle.cover.travel_step(travel, station, player, time, 12.0) == station, "a blocked destination is briefly held")
	_check(battle.cover.travel_step(travel, station, player, 1.4, 12.0) == player, "waiting does not indefinitely extend a blocked waypoint's retry delay")
	field.clear()

func _test_cleric_knight_threat(arena: Node2D) -> void:
	for team in 2:
		_reset_royal_fixture(arena)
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
			patients[i].hp = patients[i].max_hp - 5.6
		_check(battle.rear_safety.threat(battle, team, knight.position + Vector2.LEFT * 200.0, knight.position + Vector2.RIGHT * 200.0) != Vector2.INF, "a path crossing the hostile knight is unsafe")
		battle.clerics.advance(battle, clerics)
		for i in patients.size():
			var cleric := clerics.soldiers[i]
			_check(cleric.heal_patient == patients[i] and cleric.heal_at > 0.0 and cleric.heal_position == cleric.position, "each of the three clerics starts a separate long-range beam")
		var caster := clerics.soldiers[0]
		battle.clock = ClericAi.HEAL_WINDUP + 0.25
		battle.clerics.advance(battle, clerics)
		var before := patients[0].hp
		for patient in patients:
			_check(is_equal_approx(patient.hp, patient.max_hp - 4.7), "all three beams heal at the same time")
		knight.position = caster.position + Vector2.UP * 165.0
		knight.velocity = Vector2.DOWN * BattleKnight.MOVE_SPEED
		var old_distance := caster.position.distance_to(knight.position)
		for frame in 9:
			battle.clock += 1.0 / 60.0
			battle._move_soldier(clerics, caster, 1.0 / 60.0, null)
			battle.clerics.advance(battle, clerics)
		_check(caster.position.distance_to(knight.position) > old_distance and patients[0].hp > before
			and caster.heal_patient == patients[0] and caster.heal_ready == 0.0,
			"the threatened cleric retreats and heals in the same interval without starting cooldown")
		for i in [1, 2]:
			_check(clerics.soldiers[i].heal_patient == patients[i] and patients[i].hp > before, "the other two clerics keep their own patients")

		knight.position = origin + Vector2.UP * 400.0
		knight.velocity = Vector2.ZERO
		var patient := patients[0]
		var original := patient.position
		var healed := patient.hp
		patient.position = caster.position + Vector2.RIGHT * (ClericAi.HEAL_RANGE + 20.0)
		battle.clock += 0.04
		battle.clerics.advance(battle, clerics)
		_check(patient.hp == healed and caster.heal_reconnect_until > battle.clock and caster.heal_patient == patient,
			"a regular cleric pauses healing outside its range without dropping the patient")
		patient.position = original
		battle.clock += 0.12
		battle.clerics.advance(battle, clerics)
		_check(patient.hp == healed and caster.heal_reconnect_until < 0.0, "returning within the window does not grant missed healing")
		battle.clock += 0.10
		battle.clerics.advance(battle, clerics)
		_check(is_equal_approx(patient.hp, healed + ClericAi.HEAL_PER_SECOND * 0.10), "regular healing resumes at the normal rate")
		battle.clock += 2.0
		battle.clerics.advance(battle, clerics)
		_check(patients.all(func(wounded: BattalionBattle.Soldier) -> bool: return wounded.hp == wounded.max_hp)
			and battle.clerics.reservations.is_empty(), "all three patients eventually reach full health")

		battle.clock = caster.heal_ready
		knight.position = caster.position + Vector2.UP * 120.0
		patient.position = caster.position + Vector2.DOWN * 100.0
		patient.hp -= 4.2
		battle.clerics.advance_member(battle, clerics, caster)
		_check(caster.heal_patient == patient and caster.heal_at == battle.clock + ClericAi.HEAL_WINDUP,
			"a ready cleric starts a new heal on the escape route while under threat")
		battle.clock = caster.heal_at + 0.10
		battle.clerics.advance_member(battle, clerics, caster)
		patient.position = caster.position + Vector2.DOWN * (ClericAi.HEAL_RANGE + 20.0)
		battle.clock += 0.02
		battle.clerics.advance_member(battle, clerics, caster)
		battle.clock = caster.heal_reconnect_until + 0.01
		battle.clerics.advance_member(battle, clerics, caster)
		_check(caster.heal_patient == null and not battle.clerics.reservations.has(patient)
			and is_equal_approx(caster.heal_ready, battle.clock + ClericAi.HEAL_COOLDOWN),
			"an expired link frees its patient and starts the personal cooldown after actual healing")


func _test_knight_healing_channel(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
	var battle: BattalionBattle = arena.battle
	var clerics := battle.squads[14]
	var knight_squad := battle.knights[0]
	var patient := knight_squad.soldiers[0]
	knight_squad.center = Vector2(1180, 1470)
	patient.position = knight_squad.center
	var wounded_hp := patient.max_hp * 0.5
	patient.hp = wounded_hp
	clerics.center = patient.position - Vector2(78, 0)
	for member in clerics.soldiers:
		member.position = clerics.center + battle._slot_offset(clerics, member)
	battle.clerics.advance(battle, clerics)
	var healer: BattalionBattle.Soldier = battle.clerics.reservations.get(patient)
	_check(healer != null and healer.heal_at > 0.0, "cleric can reserve the knight")
	if healer == null:
		return
	battle.clock = healer.heal_at + 1.0
	battle.clerics.advance(battle, clerics)
	_check(is_equal_approx(patient.hp, wounded_hp + 3.6) and healer.heal_patient == patient and healer.heal_ready == 0.0, "knight receives the same 3.6 HP per second without ending the beam")
	battle.clock = healer.heal_at + 7.0
	battle.clerics.advance(battle, clerics)
	_check(is_equal_approx(patient.hp, wounded_hp + 25.2) and healer.heal_patient == patient, "channel outlasts the normal approach time limit")
	var shift := Vector2(0, 290)
	battle.teleport([patient], PackedVector2Array([patient.position + shift]), shift)
	_check(healer.heal_patient == null and not battle.clerics.reservations.has(patient) and healer.heal_ready == battle.clock + 3.0, "blink releases only the interrupted treatment and starts the caster cooldown")

func _test_support(arena: Node2D, field: BulletField) -> void:
	_reset_royal_fixture(arena)
	var battle: BattalionBattle = arena.battle
	var nearby := battle.squads[0].soldiers[0]
	var outside := battle.squads[0].soldiers[1]
	var fallen := battle.squads[0].soldiers[2]
	var opponent := battle.squads[13].soldiers[0]
	var center: Vector2 = arena.bodies[0]
	nearby.position = center + Vector2(100, 0)
	outside.position = center + Vector2(231, 0)
	opponent.position = center + Vector2(25, 0)
	fallen.position = center
	fallen.hp = 0.0
	nearby.hp = 4.0
	arena.player_hp = 12.0
	for skill in [SupportStatus.Skill.SHIELD, SupportStatus.Skill.HEAL, SupportStatus.Skill.POWER]:
		arena._cast_support(skill)
	_check(arena.player_hp == 17.0 and nearby.hp == 4.0 + SupportStatus.HEAL_AMOUNT, "support heals player and nearby ally")
	_check(outside.support.shield == 0.0 and opponent.support.shield == 0.0 and fallen.hp == 0.0, "support leaves enemies, out-of-range and fallen units alone")
	arena._hurt_player(6.0)
	_check(is_equal_approx(arena.player_hp, 15.4) and arena.player_support.shield == 0.0, "shield absorbs before health and excess damage carries over")
	arena._cast_support(SupportStatus.Skill.SHIELD)
	_check(arena.player_support.shield == 0.0 and arena.barriers.mana[0] == 100.0, "cooldown blocks early reuse and support costs no wall mana")
	nearby.position = center + Vector2(400, 0)
	_check(nearby.support.shielded(1.0) and not nearby.support.shielded(2.5), "shield is attached to cast recipient and expires")
	field.clear()
	CounterEncounter.launch_counter(Vector2(600, 500), Vector2.RIGHT, field, arena.player_support.attack_multiplier(4.0))
	var hits := field.advance(0.2, BarrierSystem.new(), PackedVector2Array([Vector2(400, 500), Vector2(730, 500)]), false)
	_check(hits.y > 8.4 * 5.0 and arena.player_support.attack_multiplier(5.0) == 1.0, "boosted projectiles retain damage set at firing")
	arena._reset(false, false, true)
	arena.bodies[0] = CounterEncounter.ARTILLERY
	arena.encounter.artillery_health = 8.0
	arena._cast_support(SupportStatus.Skill.HEAL)
	_check(arena.encounter.artillery_health == 13.0, "F4 artillery receives nearby support")

func _test_battle_weapons(arena: Node2D, field: BulletField) -> void:
	_reset_royal_fixture(arena)
	var weapons: BattleWeapons = arena.weapons
	_check(weapons.selected == BattleWeapons.Weapon.VOLLEY, "army battle defaults to arcane volley")
	arena.fire_at = 0.6
	for key in [KEY_1, KEY_2, KEY_3]:
		var press := InputEventKey.new()
		press.physical_keycode = key
		press.pressed = true
		arena._input(press)
		_check(weapons.selected == key - KEY_1 and arena.fire_at == 0.6, "weapon selection preserves the next shot deadline")
	_check(arena.barriers.mana[0] == 100.0 and arena.player_support.shield == 0.0, "switching neither spends mana nor casts support")
	var battle: BattalionBattle = arena.battle
	var barriers := BarrierSystem.new()
	battle.collision_positions = PackedVector2Array([Vector2.ZERO, Vector2(50, 0), Vector2(80, 0), Vector2(110, 0), Vector2(140, 0), Vector2(170, 0), Vector2(85, 65)])
	battle.collision_radii = PackedFloat32Array([14, 16, 16, 16, 16, 16, 16])
	battle.collision_units = PackedVector4Array([Vector4.ZERO, Vector4(1, 0, 0, 0), Vector4(1, 0, 0, 0), Vector4(1, 0, 0, 0), Vector4(1, 0, 0, 0), Vector4(1, 0, 0, 0), Vector4.ZERO])
	field.clear()
	field.damage_by_body.resize(7)
	weapons.selected = BattleWeapons.Weapon.LASER
	weapons.strike(Vector2.ZERO, Vector2.RIGHT, battle, barriers, field, 1.0)
	_check(field.damage_by_body == PackedFloat32Array([0, 7.2, 6, 4.8, 3.6, 0, 0]), "laser hits four enemies in order with falling damage")
	field.damage_by_body.fill(0)
	battle.collision_units[1] = Vector4(1, -1, 0, BattalionBattle.SHIELD_REDUCTION)
	weapons.strike(Vector2.ZERO, Vector2.RIGHT, battle, barriers, field, 1.0)
	_check(is_equal_approx(field.damage_by_body[1], 7.2 * (1.0 - BattalionBattle.SHIELD_REDUCTION)) and field.damage_by_body[2] == 0.0, "frontal shield stops and reduces the laser")
	field.damage_by_body.fill(0)
	battle.collision_units[1] = Vector4(1, 1, 0, BattalionBattle.SHIELD_REDUCTION)
	barriers.cast_ward(1, Vector2(90, 0), Vector2.ZERO)
	weapons.selected = BattleWeapons.Weapon.FLAME
	weapons.strike(Vector2.ZERO, Vector2.RIGHT, battle, barriers, field, 1.0)
	_check(field.damage_by_body == PackedFloat32Array([0, 3.6, 3.6, 0, 0, 0, 0]), "flame hits exposed enemies once and skips allies and occluded targets")
	_check(is_equal_approx(barriers.walls[0].hp, 6.0), "flame damages a ward once even when multiple rays hit")

func _test_battle_growth(arena: Node2D, field: BulletField) -> void:
	_reset_royal_fixture(arena)
	var weapons: BattleWeapons = arena.weapons
	var growth := weapons.growth
	var random := RandomNumberGenerator.new()
	random.seed = 31
	growth.record_shot(BattleWeapons.Weapon.LASER)
	growth.offer(5.0, weapons.selected, random)
	_check(growth.offers.size() == 3 and growth.offers[0] < 2, "growth offers three choices and includes the recently used weapon")
	var clock: float = arena.barriers.clock
	arena.battle.xp = 20.0
	arena._physics_process(0.1)
	_check(arena.barriers.clock > clock and growth.level == 0, "battle advances without a popup even when upgrade XP is available")
	growth.choose(0)
	growth.offer(13.0, weapons.selected, random)
	growth.choose(0)
	_check(growth.offers == [BattleGrowth.Card.DEEP_PIERCE, BattleGrowth.Card.TWIN_BEAMS], "two upgrades unlock the weapon's two evolutions")
	growth.choose(1)
	_check(growth.evolution == BattleGrowth.Card.TWIN_BEAMS, "choosing the second evolution equips Twin Beams")
	var battle: BattalionBattle = arena.battle
	battle.collision_positions = PackedVector2Array([Vector2.ZERO, Vector2(100, 0), Vector2(150, -18), Vector2(150, 18)])
	battle.collision_radii = PackedFloat32Array([14, 16, 16, 16])
	battle.collision_units = PackedVector4Array([Vector4.ZERO, Vector4(1, 0, 0, 0), Vector4(1, 0, 0, 0), Vector4(1, 0, 0, 0)])
	var barriers := BarrierSystem.new()
	field.clear()
	field.damage_by_body.resize(4)
	weapons.selected = BattleWeapons.Weapon.LASER
	weapons.strike(Vector2.ZERO, Vector2.RIGHT, battle, barriers, field, 1.0)
	_check(is_equal_approx(field.damage_by_body[1], 7.2) and weapons._effect_points.size() == 4, "twin beams draw separately and do not duplicate damage on one body")
	growth.evolution = BattleGrowth.Card.DEEP_PIERCE
	battle.collision_positions = PackedVector2Array([Vector2.ZERO, Vector2(80, 0), Vector2(150, 0), Vector2(260, 0), Vector2(390, 0), Vector2(590, 0), Vector2(1020, 0)])
	battle.collision_radii = PackedFloat32Array([14, 16, 16, 16, 16, 16, 16])
	battle.collision_units.resize(7)
	for i in range(1, 7):
		battle.collision_units[i] = Vector4(1, 0, 0, 0)
	field.damage_by_body.resize(7)
	field.damage_by_body.fill(0)
	weapons.strike(Vector2.ZERO, Vector2.RIGHT, battle, barriers, field, 1.0)
	_check(field.damage_by_body == PackedFloat32Array([0, 7.2, 6, 4.8, 3.6, 3, 2.4]), "Deep Pierce hits six targets including one beyond the normal reach")
	weapons.selected = BattleWeapons.Weapon.FLAME
	battle.collision_positions = PackedVector2Array([Vector2.ZERO, Vector2(50, 110), Vector2(265, 0)])
	battle.collision_radii.resize(3)
	battle.collision_units.resize(3)
	field.damage_by_body.resize(3)
	field.damage_by_body.fill(0)
	growth.evolution = BattleGrowth.Card.SPREADING_FLAME
	weapons.strike(Vector2.ZERO, Vector2.RIGHT, battle, barriers, field, 1.0)
	_check(field.damage_by_body == PackedFloat32Array([0, 3.6, 0]), "Spreading Flame covers wider angles at shorter reach")
	field.damage_by_body.fill(0)
	growth.evolution = BattleGrowth.Card.FOCUSED_FLAME
	weapons.strike(Vector2.ZERO, Vector2.RIGHT, battle, barriers, field, 1.0)
	_check(field.damage_by_body == PackedFloat32Array([0, 0, 4.8]), "Focused Flame reaches farther with precision and higher damage")
	growth.evolution = BattleGrowth.Card.PRECISION_CIRCLES
	_check(weapons.volley_radius() == 65.0 and weapons.volley_speed() == 1650.0, "Precision Circles tightens spawn radius and speeds up bolts")
	var boss := FieldBoss.new(Vector2(500, 500), 0.0)
	battle.boss_body = 1
	battle.collision_positions = PackedVector2Array([Vector2(400, 500), boss.position])
	battle.collision_units = PackedVector4Array([Vector4.ZERO, Vector4(1, 0, 0, 0)])
	growth.evolution = BattleGrowth.Card.FOCUSED_BARRAGE
	for shot in 4:
		field.spawn(Vector2(450, 500), Vector2.RIGHT * 1280.0, 0, 11.0, 1.0, BattleWeapons.PLAYER_BOLT)
		field.advance(0.06, barriers, battle.collision_positions, false, battle.collision_units)
		weapons.apply_volley_focus(battle, boss, field, shot * 0.1)
		_check(field.damage_by_body[1] == 11.0 + shot, "successive focused projectiles reach up to fourteen damage")
	field.spawn(Vector2(450, 500), Vector2.RIGHT * 1280.0, 0, 11.0, 1.0, BattleWeapons.PLAYER_BOLT)
	field.advance(0.06, barriers, battle.collision_positions, false, battle.collision_units)
	weapons.apply_volley_focus(battle, boss, field, 1.0)
	_check(field.damage_by_body[1] == 11.0, "focused barrage expires after a gap")
	_reset_royal_fixture(arena)
	_check(arena.weapons.growth.evolution == -1 and arena.weapons.growth.level == 0, "a new run clears in-run upgrades")

func _test_battle_unlocks() -> void:
	var profile := BattleUnlocks.new()
	profile.path = "user://unlock_test_%d.cfg" % Time.get_ticks_usec()
	profile.gold = 30
	profile.select(0)
	profile.select(3)
	profile.select(3)
	var reloaded := BattleUnlocks.new()
	reloaded.path = profile.path
	reloaded.load_profile()
	_check(reloaded.gold == 5 and reloaded.aura == 0 and reloaded.starting_weapon == 2, "arsenal purchases and equipped items persist across reloads")
	DirAccess.remove_absolute(profile.path)

func _reset_royal_fixture(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle := BattalionBattle.new()
	arena.barriers = BarrierSystem.new()
	battle.setup(false, arena.barriers, arena.spells)
	battle.pursuit_enabled = true
	arena.bodies[0] = Vector2(1320, 1000)
	arena.old_player = arena.bodies[0]
	arena.player_target.position = arena.bodies[0]
	arena._set_camera_limits(battle.field)
	arena.camera.position = arena.bodies[0]
	arena.camera.force_update_scroll()
	battle.collect_bodies(arena.bodies[0])
	arena.battle = battle
	arena.maps[arena.stage] = arena._map_from_current()

func _test_opening_skeletons(arena: Node2D) -> void:
	arena._reset(false, true)
	var opening: BattalionBattle = arena.battle
	_check(opening.counts == Vector2i(10, 7) and opening.allied_deployed == 10, "Map A starts with ten skeletons and seven defenders")
	_check(opening.field == Rect2(0, 0, 2400, 1440) and arena.bodies[0] == Vector2(150, 585)
		and arena.camera.limit_right == 2400 and arena.camera.limit_bottom == 1440, "Map A uses the compact field and its own camera bounds")
	var homes: Array[Vector2] = []
	for squad in opening.squads:
		homes.append(squad.home)
	_check(arena._view_bounds().has_point(homes[0]), "the allied muster point is in the first camera view")
	_check(homes == [Vector2(320, 720), Vector2(1970, 720), Vector2(2090, 720), Vector2(2180, 650), Vector2(2180, 790), Vector2(1900, 950)]
		and opening.cover.ruins.size() == 2
		and opening.cover.firing_obstacle(homes[0], homes[1]) == -1, "opposing starting lines have an open central lane between the ruins")
	_check(not arena._try_blink(Vector2(2410, 720)) and opening._within_field(Vector2(3000, 2000)) == Vector2(2376, 1416),
		"blink and AI are both limited to the active field")
	var link := BattleStage.link_center(BattleStage.Stage.MAP_A, opening.field)
	_check(link == Vector2(2328, 720) and not BattleStage.crossed_link(Vector2.RIGHT, opening.field,
		link + Vector2(-3, -160), link + Vector2(3, -160)), "the compact map exit only triggers inside its marked opening")
	var north_link := Vector2(opening.field.get_center().x, opening.field.position.y + BattleStage.LINK_MARGIN)
	_check(BattleStage.crossed_link(Vector2.UP, opening.field, north_link + Vector2(39, 3), north_link + Vector2(41, -3))
		and not BattleStage.crossed_link(Vector2.UP, opening.field, north_link + Vector2(160, 3), north_link + Vector2(160, -3))
		and BattleStage.arrival(Vector2.UP, opening.field, 40.0) == Vector2(1240, 1240)
		and BattleStage.arrival(Vector2.LEFT, opening.field, 40.0) == Vector2(2200, 680),
		"north and west passages spawn on the opposite edge and preserve the crossing lane")
	var defenders: Array[int] = []
	for unit in opening.living_targets(1):
		defenders.append((unit as BattalionBattle.Soldier).field_role)
	defenders.sort()
	_check(defenders == [0, 0, 1, 1, 2, 3, 4], "only the requested royal troops spawn")
	var unit := opening.squads[0].soldiers[0]
	_check(unit.skeleton != null and is_equal_approx(unit.hp, 1.2), "basic skeleton starts with 1.2 HP")
	_test_skeleton_arrow()
	opening.clock = 90.0
	opening._update_reinforcements()
	_check(opening.counts == Vector2i(10, 7), "Map A has no reinforcements")

	var target := opening.squads[1].soldiers[0]
	target.guard_facing = Vector2.LEFT
	unit.position = target.position - Vector2.RIGHT * (unit.hit_radius + target.hit_radius + 4.0)
	var health := target.hp
	unit.skeleton.advance(opening, unit, 1.0 / 120.0)
	_check(unit.skeleton.swing_at > opening.clock and target.hp == health, "skeleton winds up without applying damage early")
	opening.clock = unit.skeleton.swing_at
	unit.skeleton.advance(opening, unit, 1.0 / 120.0)
	_check(is_equal_approx(health - target.hp, 2.0 * (1.0 - BattalionBattle.SHIELD_REDUCTION))
		and opening.melee_blocks == PackedByteArray([1]), "skeleton uses the shared frontal shield impact")
	opening.clock = unit.skeleton.ready_at + 0.01
	unit.position = target.position + Vector2.RIGHT * (unit.hit_radius + target.hit_radius + 4.0)
	var second_guard := opening.squads[1].soldiers[1]
	second_guard.hp = 0.0
	health = target.hp
	unit.skeleton.advance(opening, unit, 1.0 / 120.0)
	opening.clock = unit.skeleton.swing_at
	unit.skeleton.advance(opening, unit, 1.0 / 120.0)
	_check(is_equal_approx(health - target.hp, 2.0) and opening.melee_blocks == PackedByteArray([1, 0]),
		"the same strike from behind deals full damage")

	opening.clock = unit.skeleton.ready_at + 0.01
	unit.skeleton.advance(opening, unit, 1.0 / 120.0)
	_check(unit.skeleton.swing_at > opening.clock and unit.skeleton.swing_at < INF,
		"a skeleton readies its next punch when its cooldown ends")
	health = target.hp
	target.position += Vector2.LEFT * 80.0
	opening.clock = unit.skeleton.swing_at
	unit.skeleton.advance(opening, unit, 1.0 / 120.0)
	_check(target.hp == health and opening.melee_blocks.size() == 2, "a target that leaves reach before contact takes no damage")

	unit.hp = unit.max_hp * 0.35
	opening.squads[0].soldiers[1].hp = 0.0
	arena._begin_entry_combat()
	_kill_enemy_army(opening)
	arena._physics_process(1.0 / 120.0)
	_check(arena.maps[0].cleared and opening.counts.y == 0, "defeating the seven defenders clears the opening field")
	_cross_map_edge(arena, 48.0)
	var destination: BattalionBattle = arena.battle
	_check(arena.stage == BattleStage.Stage.MAP_B, "the eastern exit reaches Map B")
	if arena.stage != BattleStage.Stage.MAP_B:
		return
	var arrivals := destination.living_targets(0)
	var original_skeletons_arrived := destination.squads.any(func(squad):
		return squad.team == 0 and squad.role == BattalionBattle.Role.SKELETON and squad.home == Vector2(480, 1000))
	_check(destination.field.size == Vector2(3200, 2000) and arena.bodies[0] == Vector2(200, 1048)
		and arena.camera.limit_right == 3200 and arena.camera.limit_bottom == 2000
		and arena.player_pose._sector == PlayerPose.sector_for(Vector2.RIGHT)
		and original_skeletons_arrived, "entering Map B preserves lane offset and deploys survivors ahead")
	_check(arena._view_bounds().grow(-32.0).has_point(destination.squads[0].home), "Map B entry frames the royal shield line inside the right screen edge")
	_check(destination.counts == Vector2i(16, 61) and arrivals.size() == 16,
		"Map B keeps its royal army and receives nine skeletons plus seven recruits")
	_check(arrivals.all(func(survivor: CombatTarget) -> bool:
		return (survivor as BattalionBattle.Soldier).undead and is_equal_approx(survivor.hp, survivor.max_hp)),
		"the transferred legion keeps its undead faction and arrives with full health")
	_cross_map_edge(arena, -40.0)
	_check(arena.battle == destination and arena.camera.limit_right == 3200
		and destination.counts.x == 16 and opening.counts.x == 0, "returning is blocked and cannot clone the legion")

func _test_skeleton_arrow() -> void:
	var barriers := BarrierSystem.new()
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(0, 0, 800, 600), barriers, BattleSpells.new())
	battle._add_squad(0, BattalionBattle.Role.SKELETON, Vector2(400, 300), Vector2.ZERO, 1)
	battle._add_squad(1, BattalionBattle.Role.RANGED, Vector2(510, 300), Vector2.ZERO, 1)
	var skeleton := battle.squads[0].soldiers[0]
	var archer := battle.squads[1].soldiers[0]
	var player := Vector2(150, 150)
	battle.collect_bodies(player)
	var bullets := BulletField.new()
	root.add_child(bullets)
	var shot := SoldierFire.prepare(archer, skeleton.position, false, battle.cover)
	SoldierFire.launch(shot, false, battle.clock, bullets, null)
	bullets.advance(0.2, barriers, battle.collision_positions, false, battle.collision_units,
		battle.field, battle.field, battle.collision_radii)
	battle.apply_damage(bullets.damage_by_body, bullets.absorbed, player)
	_check(skeleton.hp == 0.0 and battle.counts.x == 0, "one unbuffed royal arrow kills a full-health basic skeleton")
	bullets.free()

func _test_opening_march(arena: Node2D) -> void:
	arena._reset(false, true, false, false, BattleStage.Stage.MAP_A, true)
	arena.bodies[0] = BaseCamp.EXIT
	_stage_key(arena, KEY_G)
	var battle: BattalionBattle = arena.battle
	var shield := battle.squads[0].soldiers[0]
	var giant: BattalionBattle.Soldier
	var homes: Array[Vector2] = []
	for squad in battle.squads:
		homes.append(squad.home)
		if squad.role == BattalionBattle.Role.GIANT_SKELETON:
			giant = squad.soldiers[0]
	if giant == null:
		_check(false, "the camp deploys its giant on Map A")
		return
	var shield_start := shield.position
	var giant_start := giant.position
	for tick in 12:
		arena._physics_process(1.0 / 60.0)
	_check(arena._entry_preparing() and shield.position == shield_start and arena.bullets.count == 0,
		"the defenders hold fire and position while the player stays in the entry zone")
	var safe_zone: Rect2 = arena.maps[0].entry_safe_zone
	arena.bodies[0] = Vector2(safe_zone.end.x + 4.0, arena.bodies[0].y)
	var first_shot := INF
	for tick in 420:
		arena._physics_process(1.0 / 60.0)
		if tick == 89:
			_check(shield.position.x < shield_start.x - 80.0 and giant.position.x > giant_start.x + 80.0,
				"both sides walk toward contact after the player leaves the entry zone")
		if arena.bullets.count > 0:
			first_shot = battle.clock
			break
	_check(first_shot >= 2.0 and is_finite(first_shot), "the first ranged volley follows a visible approach")
	arena._restart_current_map()
	var retry_homes: Array[Vector2] = []
	for squad in arena.battle.squads:
		retry_homes.append(squad.home)
	_check(arena.bodies[0] == Vector2(150, 585) and homes == retry_homes, "retry reproduces both original deployment lines")

func _test_skeleton_shield(field: BulletField) -> void:
	field.clear()
	var barriers := BarrierSystem.new()
	var battle := BattalionBattle.new()
	battle.setup(false, barriers, BattleSpells.new(), false, false, true)
	battle.squads.clear()
	battle.cover.ruins.clear()
	barriers.walls.clear()
	battle.counts = Vector2i.ZERO
	var point := Vector2(800, 720)
	var royal_point := point + Vector2(250, 0)
	battle._add_squad(0, BattalionBattle.Role.SHIELD, point, Vector2.ZERO, 1, true)
	battle._add_squad(1, BattalionBattle.Role.SHIELD, royal_point, Vector2.ZERO, 1)
	battle._add_squad(0, BattalionBattle.Role.RANGED, point - Vector2(95, 0), Vector2.ZERO, 1, true)
	battle._pair(battle.squads[2])
	var skeleton := battle.squads[0].soldiers[0]
	var royal := battle.squads[1].soldiers[0]
	var player := Vector2(500, 400)
	_check(skeleton.undead and not royal.undead and skeleton.hit_radius == royal.hit_radius
		and skeleton.movement_clearance == royal.movement_clearance and skeleton.max_hp == royal.max_hp
		and battle.squads[2].escort == 0, "undead shield uses the shared shield role and is assigned to cover its rear line")
	battle.collect_bodies(player)
	field.spawn(point + Vector2(80, 12), Vector2(-640, 0), 1, 10.0, 1.0)
	field.spawn(royal_point + Vector2(-80, 12), Vector2(640, 0), 0, 10.0, 1.0)
	field.advance(0.19, barriers, battle.collision_positions, false, battle.collision_units, battle.field, battle.field,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids, battle.collision_defensive_contributions)
	_check(is_equal_approx(field.damage_by_body[1], 1.8) and is_equal_approx(field.damage_by_body[2], 1.8)
		and field.damage_by_body[3] == 0.0 and field.army_participation == 1 << ArmyFormation.SHIELD,
		"both shields apply the same frontal damage reduction and only the skeleton earns mastery")
	field.spawn(point - Vector2(55, 0), Vector2(640, 0), 1, 10.0, 1.0)
	field.spawn(royal_point + Vector2(55, 0), Vector2(-640, 0), 0, 10.0, 1.0)
	field.advance(0.14, barriers, battle.collision_positions, false, battle.collision_units, battle.field, battle.field,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids, battle.collision_defensive_contributions)
	_check(is_equal_approx(field.damage_by_body[1], 10.0) and is_equal_approx(field.damage_by_body[2], 10.0)
		and field.army_participation == 0, "both sides take full rear damage")
	skeleton.take_damage(skeleton.max_hp, battle.clock)
	battle.squads[0].count = 0
	battle.counts.x -= 1
	battle.clock += SkeletonInfantry.FALL_TIME
	_check(battle.resurrect(skeleton, skeleton.position) and skeleton.field_role == BattalionBattle.Role.SHIELD
		and skeleton.undead and is_equal_approx(skeleton.hp, 14.4), "E preserves the shield role and undead skin")
	battle.clock += SkeletonInfantry.RISE_TIME
	battle._finish_resurrections()
	skeleton.take_damage(skeleton.max_hp, battle.clock)
	battle.squads[0].count = 0
	battle.counts.x -= 1
	_check(battle.revive_victory_losses(PackedVector3Array()) == 1 and skeleton.field_role == BattalionBattle.Role.SHIELD
		and is_equal_approx(skeleton.hp, 14.4), "victory resurrection restores the same shield unit again")
	field.clear()

func _test_giant_skeleton() -> void:
	var battle := BattalionBattle.new()
	battle.setup(false, BarrierSystem.new(), BattleSpells.new(), false, false, true)
	battle.squads.clear()
	battle.counts = Vector2i.ZERO
	battle.allied_deployed = 0
	var point := Vector2(1100, 720)
	battle._add_squad(0, BattalionBattle.Role.GIANT_SKELETON, point, Vector2.ZERO, 1)
	var giant := battle.squads[0].soldiers[0]
	_check(giant.skeleton is GiantSkeleton and giant.max_hp == 80.0 and giant.hit_radius == GiantSkeleton.HIT_RADIUS
		and giant.movement_clearance == 24.0, "the giant has independent movement, hit and health sizes")
	for offset: Vector2 in [Vector2(56, 0), Vector2(54, 27), Vector2(-55, 0), Vector2(65, 0)]:
		battle._add_squad(1, BattalionBattle.Role.RANGED, point + offset, Vector2.ZERO, 1)
	var primary := battle.squads[1].soldiers[0]
	var flank := battle.squads[2].soldiers[0]
	var behind := battle.squads[3].soldiers[0]
	var out_of_reach := battle.squads[4].soldiers[0]
	# Start the strike toward the front, then expose a second target and one behind.
	behind.active = false
	giant.skeleton.advance(battle, giant, 1.0 / 120.0)
	_check(is_finite(giant.skeleton.swing_at) and primary.hp == primary.max_hp, "giant announces its sweep before impact")
	behind.active = true
	battle.clock = giant.skeleton.swing_at
	giant.skeleton.advance(battle, giant, 1.0 / 120.0)
	_check(is_equal_approx(primary.max_hp - primary.hp, GiantSkeleton.SWEEP_DAMAGE)
		and is_equal_approx(flank.max_hp - flank.hp, GiantSkeleton.SWEEP_DAMAGE) and behind.hp == behind.max_hp
		and out_of_reach.hp == out_of_reach.max_hp,
		"the resized sweep hits front targets once and leaves back and out-of-reach targets safe")
	_check(battle.army_participation == 1 << ArmyFormation.GIANT and battle.melee_blocks == PackedByteArray([0, 0]),
		"giant mastery comes from its own sweep")
	giant.take_damage(giant.max_hp, battle.clock)
	battle.squads[0].count = 0
	battle.counts.x = 0
	battle.clock += SkeletonInfantry.FALL_TIME
	_check(battle.resurrect(giant, point) and giant.skeleton is GiantSkeleton and giant.hp == 80.0,
		"resurrection preserves giant size, brain and full health")

	var route_battle := BattalionBattle.new()
	var barriers := BarrierSystem.new()
	route_battle.setup(false, barriers, BattleSpells.new(), false, false, true)
	route_battle.squads.clear()
	route_battle.cover.ruins.clear()
	barriers.walls.clear()
	var start := Vector2(800, 720)
	var finish := start + Vector2(228, 0)
	var wall_top := start + Vector2(106, -60)
	var wall_bottom := start + Vector2(106, 60)
	route_battle.cover.ruins.append(barriers.add_ruin(wall_top, wall_bottom))
	route_battle._add_squad(0, BattalionBattle.Role.GIANT_SKELETON, start, Vector2.ZERO, 1)
	route_battle._add_squad(1, BattalionBattle.Role.RANGED, finish, Vector2.ZERO, 1)
	var pursuer := route_battle.squads[0].soldiers[0]
	var victim := route_battle.squads[1].soldiers[0]
	var closest_wall_gap := INF
	var distance_traveled := 0.0
	var poses := {}
	var giant_brain := pursuer.skeleton as GiantSkeleton
	for frame in 600:
		route_battle.clock += 1.0 / 120.0
		pursuer.skeleton.advance(route_battle, pursuer, 1.0 / 120.0)
		var step := pursuer.previous.distance_to(pursuer.position)
		distance_traveled += step
		var pose := GiantSkeletonPose.locomotion_pose(step, giant_brain.walk_distance)
		if pose != GiantSkeletonPose.Pose.IDLE:
			poses[pose] = true
		var nearest := Geometry2D.get_closest_point_to_segment(pursuer.position, wall_top, wall_bottom)
		closest_wall_gap = minf(closest_wall_gap, pursuer.position.distance_to(nearest))
		if victim.hp < victim.max_hp:
			break
	_check(victim.hp < victim.max_hp and closest_wall_gap >= GiantSkeleton.MOVEMENT_CLEARANCE - 0.01,
		"the giant takes a wide route around a ruin and arrives in melee range")
	_check(is_equal_approx(distance_traveled, giant_brain.walk_distance) and poses.size() == 4,
		"actual displacement advances all four walk poses during the obstacle detour")
	_check(GiantSkeletonPose.locomotion_pose(0.0, giant_brain.walk_distance) == GiantSkeletonPose.Pose.IDLE,
		"hard stops and blocked movement use the idle frame")

func _test_skeleton_skirmish(arena: Node2D) -> void:
	for role in [BattalionBattle.Role.RANGED, BattalionBattle.Role.MAGE]:
		for near_edge in [false, true]:
			arena._reset(false, true)
			var battle: BattalionBattle = arena.battle
			var target: BattalionBattle.Soldier
			var start := Vector2(1820.0, 1330.0) if near_edge else Vector2(590.0, 440.0)
			arena.bodies[0] = Vector2(250.0, 1170.0)
			for order in battle.squads:
				for unit in order.soldiers:
					if order == battle.squads[0] and unit.formation_index < 6:
						# Keep this pursuit fixture focused on retreat and flanking behavior.
						unit.hp = 16.0
						unit.max_hp = unit.hp
						var index := unit.formation_index
						unit.position = start + Vector2(-18.0 * floorf(index * 0.5), (index - 2.5) * 22.0)
					elif target == null and unit.field_role == role:
						target = unit
						unit.position = start + Vector2(155.0, 0.0)
					else:
						unit.hp = 0.0
					unit.previous = unit.position
			var shots := 0
			var last_shot := 0.0
			for tick in 1200:
				arena._physics_process(1.0 / 120.0)
				if target.shot_flash_until > last_shot:
					shots += 1
					last_shot = target.shot_flash_until
				if target.hp <= 0.0:
					break
			_check(target.hp <= 0.0 and shots > 0 and battle.counts.x >= 4,
				"six durable pursuers can catch an exposed, counterfiring rear soldier within ten seconds (role %d, edge %s)" % [role, near_edge])

func _test_skeleton_resurrection(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	var units := battle.squads[0].soldiers
	var first := units[0]
	var second := units[1]
	var distant := units[2]
	var blocker := battle.squads[1].soldiers[0]
	var center := Vector2(990, 720)
	arena.bodies[0] = center + Vector2.LEFT * 340.0
	arena.old_player = arena.bodies[0]
	first.position = center
	second.position = center + Vector2(0, BattleSpells.REVIVE_RADIUS)
	distant.position = center + Vector2(0, -BattleSpells.REVIVE_RADIUS - 1.0)
	blocker.position = center
	for soldier in [first, second, distant]:
		soldier.take_damage(soldier.hp, battle.clock)
	_check(not battle.has_grave(first), "the death animation precedes the grave")
	arena._handle_resurrection_input(true, center)
	arena._handle_resurrection_input(false, center)
	_check(arena.spells.ready[2] == 0.0, "no valid graves leaves E ready")
	battle.clock = SkeletonInfantry.FALL_TIME
	arena.barriers.clock = battle.clock
	battle.collect_bodies(arena.bodies[0])
	var hits := PackedFloat32Array()
	hits.resize(battle.collision_positions.size())
	battle.apply_damage(hits, 0.0, arena.bodies[0])
	_check(battle.counts.x == 7 and battle.has_grave(first) and battle.has_grave(distant),
		"all fallen skeletons leave distinct graves after collapsing")
	var plan: Dictionary[BattalionBattle.Soldier, Vector2] = arena._resurrection_plan(center)
	_check(plan.size() == 2 and plan.has(second) and plan.has(first) and not plan.has(distant),
		"the preview includes both eligible graves including the boundary")
	_check(plan.has(first) and plan[first].distance_to(center) > 0.0 and plan[first].distance_to(center) <= 64.0
		and plan.has(second) and plan[second] == second.position, "blocked graves use the nearest free landing, while clear graves stay put")
	arena._handle_resurrection_input(true, center)
	_check(arena.resurrection_aiming and first.hp == 0.0, "holding E previews without consuming graves")
	_stage_key(arena, KEY_ESCAPE)
	arena._handle_resurrection_input(false, center)
	_check(first.hp == 0.0 and arena.spells.ready[2] == 0.0 and not arena.resurrection_aiming, "Escape cancels the resurrection")
	arena._handle_resurrection_input(true, center)
	arena._handle_resurrection_input(false, center)
	_check(first.hp == first.max_hp and second.hp == second.max_hp and distant.hp == 0.0
		and not first.active and battle.counts.x == 9 and is_equal_approx(arena.spells.ready[2] - arena.barriers.clock, 12.0),
		"a single cast restores all eligible skeletons at full health and starts the cooldown")
	_check(not battle.has_grave(first) and not battle.resurrect(first, center), "a spent grave cannot resurrect its soldier again")
	battle.collect_bodies(arena.bodies[0])
	_check(not battle.collision_ids.has(first.get_instance_id()), "skeleton joins collision only after standing up")
	for i in 26:
		arena._physics_process(1.0 / 60.0)
	_check(first.active and second.active and battle.collision_ids.has(first.get_instance_id()),
		"the same skeletons finish rising and return to the battlefield")

	_kill_enemy_army(battle)
	arena._physics_process(1.0 / 60.0)
	var gold: int = arena.maps[0].survival_gold
	arena.spells.ready[2] = arena.barriers.clock
	_check(arena.maps[0].cleared and gold == 5 and arena.maps[0].victory_revived == 1
		and distant.hp == distant.max_hp and not distant.active and not arena._try_resurrection(distant.position),
		"victory raises distant allies automatically, with the survivor bonus recorded beforehand")
	arena._switch_map(BattleStage.Stage.MAP_B)
	var next: BattalionBattle = arena.battle
	_check(next.counts.x == 17 and battle.resurrection_sealed and battle.counts.x == 0,
		"survivor transfer includes a skeleton still rising and closes its source graves")
	arena._switch_map(BattleStage.Stage.MAP_A)
	_check(arena.battle == next and battle.resurrection_sealed and battle.counts.x == 0,
		"returning to the transferred map is blocked and its graves stay sealed")
	_check(next.counts.x == 17, "blocked return never clones the restored troops")

	arena._reset(false, true)
	battle = arena.battle
	units = battle.squads[0].soldiers
	arena._begin_entry_combat()
	for soldier in units:
		soldier.take_damage(soldier.hp, battle.clock)
	for i in 30:
		arena._physics_process(1.0 / 60.0)
	_check(battle.individual.pursue_lone_player and battle.counts.x == 0, "royal troops pursue while the player's army is dead")
	_check(arena._try_resurrection(units[0].position), "the player can recover an army from total loss")
	arena._physics_process(1.0 / 60.0)
	_check(battle.individual.pursue_lone_player, "emerging skeletons do not distract the enemy before standing up")
	for i in 25:
		arena._physics_process(1.0 / 60.0)
	_check(battle.counts.x == 10 and not battle.individual.pursue_lone_player,
		"the restored army ends the lone-player pursuit and restores army targeting")

func _test_lone_player_pursuit(arena: Node2D) -> void:
	arena._reset(false, true)
	var battle: BattalionBattle = arena.battle
	var guard := battle.squads[1].soldiers[0]
	var archer := battle.squads[2].soldiers[0]
	var mage := battle.squads[3].soldiers[0]
	var cleric := battle.squads[4].soldiers[0]
	var knight := battle.squads[5].knight
	var knight_unit := battle.squads[5].soldiers[0]
	var player := Vector2(900, 720)
	arena.bodies[0] = player
	arena.old_player = player
	battle.advance(1.0 / 60.0, arena.bullets, player, null, 100.0, Vector2.ZERO, arena.player_target)
	_check(not battle.individual.pursue_lone_player and archer.personal_target.get_ref() != arena.player_target
		and knight.target != arena.player_target, "distant player does not draw the royal army away from living allied soldiers")
	for unit in battle.squads[0].soldiers:
		unit.hp = 0.0
	battle.advance(1.0 / 60.0, arena.bullets, player, null, 100.0, Vector2.ZERO, arena.player_target)
	_check(battle.individual.pursue_lone_player and guard.personal_target.get_ref() == arena.player_target
		and archer.personal_target.get_ref() == arena.player_target and mage.personal_target.get_ref() == arena.player_target
		and knight.target == arena.player_target, "all combat roles acquire the lone player beyond the former notice limits")
	_check(cleric.personal_goal.distance_to(player) > cleric.personal_goal.distance_to(mage.position) and
		cleric.personal_goal.distance_to(player) > 690.0, "the priest follows a royal combatant instead of charging the player")
	_check(archer.mobile_warning == null, "acquiring the player at map-wide range does not grant unlimited fire range")
	var guard_start := guard.position
	var knight_start := knight_unit.position
	for i in 240:
		arena._physics_process(1.0 / 60.0)
	_check(guard.position.distance_to(player) < guard_start.distance_to(player) - 100.0
		and knight_unit.position.distance_to(player) < knight_start.distance_to(player) - 100.0
		and archer.shot_ready_at > 0.0 and mage.shot_ready_at > 0.0,
		"royal fighters close the gap, then archers and mages fire within range")

	player = Vector2(230, 1280)
	arena.bodies[0] = player
	arena.old_player = player
	var old_gap := guard.position.distance_to(player)
	for i in 120:
		arena._physics_process(1.0 / 60.0)
	_check(guard.position.distance_to(player) < old_gap - 100.0 and knight.target == arena.player_target,
		"the guard and knight keep following when the player leaves their former contact area")

	arena._reset(false, true)
	battle = arena.battle
	archer = battle.squads[2].soldiers[0]
	for order in battle.squads:
		for unit in order.soldiers:
			if unit != archer:
				unit.hp = 0.0
	archer.position = Vector2(850, 585)
	archer.previous = archer.position
	var start := archer.position
	player = Vector2(1470, 585)
	arena.bodies[0] = player
	arena.old_player = player
	_check(battle.cover.firing_obstacle(start, player) >= 0, "the pursuit test begins with a ruin blocking the archer")
	for i in 180:
		arena._physics_process(1.0 / 60.0)
	_check(archer.position.distance_to(start) > 24.0 and archer.shot_ready_at > 0.0,
		"the lone archer rounds the ruin and fires even after losing its shield line")

	var golem_point := archer.position + Vector2(0, 100)
	_check(arena.spells.summon(golem_point, battle.clock, battle.field, battle.cover), "golem is available for the local taunt check")
	battle.individual.prepare(battle, player, 100.0)
	_check(battle.individual._choose_target(battle, archer) == arena.spells.golem_target,
		"a royal soldier near the summoned golem reacts to its taunt")
	archer.position = Vector2(2350, 1300)
	_check(battle.individual._choose_target(battle, archer) == arena.player_target,
		"the golem does not draw royal soldiers across the map")
	for squad in battle.squads:
		if squad.team == 1:
			for soldier in squad.soldiers:
				soldier.recruitable_after_defeat = false
	_kill_enemy_army(battle)
	arena._clear_current_map()
	arena._switch_map(BattleStage.Stage.MAP_B)
	arena._begin_entry_combat()
	arena._physics_process(1.0 / 60.0)
	_check(arena.battle.individual.pursue_lone_player and arena.battle.counts.x == 0,
		"Map B uses the same pursuit when entered without allied soldiers")

func _test_battle(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
	var battle: BattalionBattle = arena.battle
	_check(battle.counts == Vector2i(31, 61) and arena.camera.enabled, "battle begins with two armies and tracking camera")
	var first_position := battle.squads[0].center
	var saw_aim := false
	for i in 540:
		arena._physics_process(1.0 / 60.0)
		for squad in battle.squads:
			for unit in squad.soldiers:
				saw_aim = saw_aim or unit.mobile_warning != null
	_check(battle.squads[0].center.distance_to(first_position) > 60.0 and saw_aim, "individual troops advance and aim without a formation volley")
	var allies := battle.counts.x
	var enemies := battle.counts.y
	battle.clock = 31.0
	battle._update_reinforcements()
	_check(battle.counts.x == allies + 5 and battle.counts.y == enemies + 10, "ally reinforcement is halved while enemy reinforcements retain ten troops")
	_test_field_boss(arena)

func _test_individual_targeting(field: BulletField) -> void:
	var battle := BattalionBattle.new()
	battle.setup(false, BarrierSystem.new(), BattleSpells.new())
	var roster := battle.squads[2]
	var first := roster.soldiers[0]
	var second := roster.soldiers[1]
	var enemy_a := battle.squads[9].soldiers[0]
	var enemy_b := battle.squads[9].soldiers[1]
	for order in battle.squads:
		for unit in order.soldiers:
			if unit != first and unit != second and unit != enemy_a and unit != enemy_b:
				unit.hp = 0.0
	first.position = Vector2(1010, 510)
	second.position = Vector2(1010, 1460)
	enemy_a.position = Vector2(1320, 510)
	enemy_b.position = Vector2(1320, 1460)
	for tick in 12:
		battle.advance(1.0 / 60.0, field, Vector2(600, 390), null, 0.0)
	_check(first.personal_target != null and second.personal_target != null
		and first.personal_target.get_ref() == enemy_a and second.personal_target.get_ref() == enemy_b,
		"archers from the same spawn roster choose separate nearby targets")
	var aim := second.mobile_warning
	enemy_a.hp = 0.0
	battle.advance(1.0 / 60.0, field, Vector2(600, 390), null, 0.0)
	_check(first.personal_target != null and first.personal_target.get_ref() == enemy_b
		and aim != null and second.mobile_warning == aim, "one archer retargets without resetting its former roster mate's shot")
	field.clear()

func _test_ranged_facing(field: BulletField) -> void:
	var battle := BattalionBattle.new()
	battle.setup(false, BarrierSystem.new(), BattleSpells.new())
	battle.clock = 3.0
	for role in [BattalionBattle.Role.RANGED, BattalionBattle.Role.MAGE]:
		var team := int(role == BattalionBattle.Role.MAGE)
		battle._add_squad(team, role, Vector2(1450, 1450), Vector2.ZERO, 1)
		var order := battle.squads[-1]
		var unit := order.soldiers[0]
		var target := CombatTarget.new()
		target.team = 1 - team
		target.hp = 10
		target.position = unit.position + Vector2.UP * 300.0
		unit.personal_target = weakref(target)
		unit.personal_plan_at = INF
		unit.shot_ready_at = INF
		unit.velocity = Vector2.LEFT * 80.0
		battle.individual.advance(battle, order, unit, 0.0, field)
		_check(unit.ranged_facing.is_equal_approx(Vector2.UP) and unit.pursuit_heading.is_equal_approx(Vector2.LEFT)
			and unit.mobile_warning == null, "a ranged unit on cooldown faces its own target while strafing")
		target.position = unit.position + Vector2.UP.rotated(PI / 8.0 + 0.03) * 300.0
		battle.individual.advance(battle, order, unit, 0.0, field)
		_check(unit.ranged_facing.is_equal_approx(Vector2.UP), "a small crossing at the sprite sector boundary holds the previous direction")
		target.position = unit.position + Vector2.UP.rotated(PI / 8.0 + 0.14) * 300.0
		battle.individual.advance(battle, order, unit, 0.0, field)
		_check(unit.ranged_facing.is_equal_approx(Vector2(1, -1).normalized()), "the sprite changes sector once the target clears the turn margin")
		unit.attack_direction = Vector2.DOWN
		unit.shot_flash_until = 4.0
		battle.individual.advance(battle, order, unit, 0.0, field)
		_check(unit.ranged_facing.is_equal_approx(Vector2.DOWN), "release uses the actual shot direction")
		if role == BattalionBattle.Role.MAGE:
			unit.ward_points = PackedVector2Array([unit.position + Vector2.RIGHT * 50.0])
			battle.individual.advance(battle, order, unit, 0.0, field)
			_check(unit.ranged_facing.is_equal_approx(Vector2.RIGHT), "a defensive cast faces the wall placement")
			unit.ward_points.clear()
		unit.shot_flash_until = 0.0
		target.hp = 0.0
		battle.individual.advance(battle, order, unit, 0.0, field)
		_check(unit.personal_target == null and unit.ranged_facing.is_equal_approx(Vector2.LEFT), "after losing a target a moving ranged unit looks along its movement")
		unit.velocity = Vector2.ZERO
		battle.individual.advance(battle, order, unit, 0.0, field)
		_check(unit.ranged_facing.is_equal_approx(Vector2.LEFT), "a stopped ranged unit keeps its last direction without a target")
	field.clear()

func _test_field_boss(arena: Node2D) -> void:
	arena._reset(false, true, false, false, BattleStage.Stage.MAP_B)
	arena._begin_entry_combat()
	var battle: BattalionBattle = arena.battle
	arena.player_hp = 8.6
	var player_position: Vector2 = arena.bodies[0]
	var live_soldier := battle.squads[0].soldiers[0]
	var reserve := battle.squads[13]
	battle.rally(battle.squads[0].center)
	var ordered := 0
	for squad in battle.squads:
		if squad.rally_rank >= 0:
			ordered += 1
	_check(ordered == 3, "rally orders only the three nearest allied squads")
	for soldier in reserve.soldiers:
		soldier.hp = 0.0
	arena._physics_process(1.0 / 60.0)
	_check(arena.field_boss == null and battle.counts.y > 0, "removing the old rear squad does not trigger the boss")
	_kill_enemy_army(battle)
	arena._physics_process(1.0 / 60.0)
	var boss: FieldBoss = arena.field_boss
	_check(boss != null and not boss.active and boss.position.is_equal_approx(BattleStage.MAP_B_BOSS_ENTRY), "defeating the army starts the boss warning at its entry point")
	if boss == null:
		return
	_check(arena.bodies[0] == player_position and arena.battle == battle and arena.camera.enabled, "boss warning preserves battlefield and player")
	_check(is_equal_approx(arena.player_hp, 8.6) and live_soldier.hp > 0, "boss warning keeps current health and survivors")
	arena.barriers.clock = boss.arrives_at
	arena._physics_process(1.0 / 60.0)
	_check(boss.active and battle.boss_body > 0, "boss joins battlefield collision after warning")
	arena.bullets.spawn(boss.position + Vector2(28, 0), Vector2(-1500, 0), 0, 11, 1)
	arena._physics_process(1.0 / 60.0)
	_check(boss.hp < FieldBoss.MAX_HP, "boss takes projectile damage through shared collision")
	arena._reset(false, true, false, false, BattleStage.Stage.MAP_B)
	arena._begin_entry_combat()
	arena.battle.clock = BattalionBattle.DURATION - FieldBoss.WARNING_TIME
	arena.barriers.clock = arena.battle.clock
	arena._physics_process(1.0 / 60.0)
	_check(arena.field_boss != null and is_equal_approx(arena.field_boss.arrives_at, BattalionBattle.DURATION), "boss is scheduled by 75 seconds with enemy soldiers still alive")
	arena._reset(false)
	_check(not arena.camera.enabled and arena.battle == null and arena.field_boss == null, "practice duel uses fixed camera")

func _test_compact_hud(arena: Node2D) -> void:
	arena._reset(false, true)
	var viewport := arena.get_viewport_rect()
	_check(not arena._over_battle_hud(Vector2(560, 60)) and arena._over_battle_hud(BattleSkillBar.screen_rect(viewport.size).get_center()),
		"the former header lets pointer inspection and zoom reach the battlefield while protecting the action bar")
	_check(arena._entry_preparing() and arena._campaign_notice().contains("전투 준비"), "the entry HUD explains how to start combat")
	arena._begin_entry_combat()
	_check(arena._campaign_notice().is_empty() and not arena.show_battle_debug, "routine combat has no permanent top center panel or debug text")
	_stage_key(arena, KEY_F9)
	_check(arena.show_battle_debug, "F9 toggles campaign debug metrics")
	_stage_key(arena, KEY_F9)
	_check(not arena.show_battle_debug, "F9 can hide metrics again")
	arena.battle.xp = 31.5
	arena._open_upgrade_menu()
	_check(arena.upgrade_menu.run_xp == 31, "the upgrade screen displays current run XP")
	arena._close_upgrade_menu()
	arena._open_pause_menu()
	_check(arena.pause_menu._controls.visible, "the campaign pause menu exposes controls")
	arena.pause_menu._controls.pressed.emit()
	_check(paused and arena.pause_menu._control_grid.visible and not arena.pause_menu._confirm.visible,
		"the controls page is readable while the battlefield remains paused")
	arena.pause_menu._back.pressed.emit()
	_check(arena.pause_menu._resume.visible and not arena.pause_menu._control_grid.visible, "returning restores the pause menu")
	arena._close_pause_menu()

	arena._clear_current_map()
	_check(arena._campaign_notice().contains("MAP CLEARED"), "victory briefly reports the survivor reward")
	arena.barriers.clock += arena.HUD_CLEAR_NOTICE_TIME + 0.1
	_check(arena._campaign_notice().is_empty(), "the clear notice expires")
	arena._switch_map(BattleStage.Stage.MAP_B)
	arena._begin_entry_combat()
	arena.field_boss = FieldBoss.new(BattleStage.MAP_B_BOSS_ENTRY, arena.barriers.clock + 4.0)
	_check(arena._campaign_notice() == "VANGUARD IN 4s", "the countdown appears only after the boss warning starts")
	arena.field_boss.active = true
	_check(arena._campaign_notice().is_empty(), "the active boss switches from the countdown to its health bar")

func _test_stage_route(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
	arena.unlocks = BattleUnlocks.new()
	arena.unlocks.path = "user://route_test_%d.cfg" % Time.get_ticks_usec()
	var first: BattalionBattle = arena.battle
	var first_bullets: BulletField = arena.bullets
	var soldier := first.squads[0].soldiers[0]
	soldier.hp = 9.0
	arena.player_hp = 12.4
	arena.weapons.selected = BattleWeapons.Weapon.FLAME
	arena.barriers.mana[0] = 36.0
	arena.spells.ready[1] = 4.0
	arena.fire_at = 0.35
	first.xp = 7.0
	first_bullets.spawn(Vector2(500, 450), Vector2.RIGHT, 0, 3, 2)
	_check(not BattleStage.crossed_link(Vector2.RIGHT, BattalionBattle.FIELD, Vector2(3100, 800), Vector2(3180, 800)), "only the marked part of the map edge links to the other map")
	_cross_map_edge(arena)
	arena._switch_map(BattleStage.Stage.MAP_B)
	_check(arena.stage == BattleStage.Stage.MAP_A and arena.battle == first and arena.maps[1] == null
		and not arena.maps[0].cleared and arena.battle.clock > 0.0, "active fight blocks both edge and direct forward transition without pausing combat")
	for unit in first.squads[13].soldiers:
		unit.hp = 0.0
	arena._physics_process(1.0 / 120.0)
	_check(not arena.maps[0].cleared and first.counts.y > 0, "defeating one rear squad leaves the rest of Map A alive")
	_kill_enemy_army(first)
	arena._physics_process(1.0 / 120.0)
	_check(arena.maps[0].cleared and first.counts.y == 0 and arena.bullets.count == 0, "Map A ends immediately on victory")
	var survivors := first.counts.x
	var survivor_health := soldier.hp
	var bonus_a: int = arena.maps[0].survival_gold
	var recruits: int = arena.maps[0].victory_recruits
	_check(bonus_a == floori(6.0 * (survivors - recruits) / (first.allied_deployed - recruits)),
		"Map A scores only the legion that fought before recruitment")
	# Simulate stale data from the former bidirectional system.
	var stale: BattleStage = arena._new_map(BattleStage.Stage.MAP_B)
	arena.maps[1] = stale
	stale.battle.living_targets(1)[0].hp = 4.2
	stale.battle.clock = 12.0
	stale.battle.xp = 99.0
	stale.bullets.spawn(Vector2(500, 450), Vector2.RIGHT, 0, 3, 2)
	var hp: float = arena.player_hp
	var mana: float = arena.barriers.mana[0]
	var cooldown: float = arena.spells.ready[1] - arena.barriers.clock
	_cross_map_edge(arena)
	var second: BattalionBattle = arena.battle
	_check(arena.stage == BattleStage.Stage.MAP_B and second != stale.battle and first.counts.x == 0
		and second.counts.x == survivors and second.allied_deployed == survivors, "clearing A opens B with a fresh battlefield and transfers survivors once")
	var enemy := second.living_targets(1)[0]
	_check(second.clock == 0.0 and second.xp == 0.0 and arena.bullets.count == 0 and enemy.hp == enemy.max_hp
		and stale.bullets.is_queued_for_deletion(), "stale unfinished enemy health, clock, XP and bullets are discarded")
	_check(arena.player_hp == hp and arena.weapons.selected == BattleWeapons.Weapon.FLAME
		and is_equal_approx(arena.barriers.mana[0], mana + 14.0 / 120.0)
		and is_equal_approx(arena.spells.ready[1] - arena.barriers.clock, cooldown - 1.0 / 120.0)
		and second.living_targets(0).any(func(target: CombatTarget) -> bool: return is_equal_approx(target.hp, survivor_health)),
		"forward transition preserves player resources, cooldown and surviving troop health")
	_cross_map_edge(arena)
	arena._switch_map(BattleStage.Stage.MAP_A)
	_check(arena.battle == second and first.counts.x == 0 and second.counts.x == survivors, "backtracking cannot duplicate troops")
	arena.field_boss = FieldBoss.new(Vector2(1800, 1000), 0)
	arena.field_boss.hp = 0
	arena._physics_process(1.0 / 120.0)
	_check(not arena.maps[1].cleared and arena.battle.counts.y > 0, "defeating the boss does not remove other enemy troops")
	_kill_enemy_army(second)
	arena._physics_process(1.0 / 120.0)
	var gold: int = arena.unlocks.gold
	var expected := floori(arena._run_xp() / 4.0) + 20 + bonus_a + int(arena.maps[1].survival_gold)
	_check(arena._run_won() and arena._playing() and gold == expected, "finishing both maps pays each recorded survival bonus once")
	_cross_map_edge(arena)
	arena._restart_current_map()
	arena._clear_current_map()
	_check(arena.battle == second and arena.maps[1].cleared and arena.unlocks.gold == gold
		and not arena._can_restart_current_map(), "cleared final map cannot be revisited, restarted or rewarded again")
	_stage_key(arena, KEY_F8)
	_check(arena.battle == second, "F8 is reserved for Godot editor stop")
	_stage_key(arena, KEY_R)
	_check(arena.camp != null and arena.player_hp == 20.0 and arena.maps[0] == null and arena.maps[1] == null and not arena._practice, "R starts a fresh run at camp")
	arena.bodies[0] = BaseCamp.EXIT
	_stage_key(arena, KEY_G)
	var old_map: BattleStage = arena.maps[0]
	_stage_key(arena, KEY_ESCAPE)
	_check(arena.pause_menu.visible and paused, "Escape opens the pause menu and pauses the scene tree")
	arena.pause_menu._restart.pressed.emit()
	_check(arena.battle == old_map.battle and paused, "requesting a retry waits for confirmation")
	arena.pause_menu._confirm.pressed.emit()
	_check(not arena.pause_menu.visible and not paused and arena.maps[0] != old_map
		and not arena.maps[0].cleared and arena._practice, "confirming retry restarts the active map in practice mode")
	DirAccess.remove_absolute(arena.unlocks.path)
	arena.unlocks = BattleUnlocks.new()

func _test_pursuit_detachment(field: BulletField) -> void:
	field.clear()
	var battle := BattalionBattle.new()
	battle.setup(false, BarrierSystem.new(), BattleSpells.new())
	battle.pursuit_enabled = true
	var player := Vector2(2440, 1080)
	var pursuit := battle.pursuit
	pursuit.sync_individual(battle)
	var roles := PackedInt32Array([0, 0, 0, 0])
	var casualty: BattalionBattle.Soldier
	for unit in pursuit.members:
		roles[unit.field_role] += 1
		if unit.field_role == BattalionBattle.Role.RANGED:
			casualty = unit
	_check(battle.counts.y == 61 and roles == PackedInt32Array([9, 18, 2, 1]), "individual pursuit retains its role quotas and leaves two clerics on the main front")
	if casualty == null:
		return
	var before := pursuit.members.keys()
	casualty.hp = 0.0
	battle.counts.y -= 1
	battle.squads[casualty.squad_index].count -= 1
	pursuit.sync_individual(battle)
	var replacements := 0
	for unit in pursuit.members:
		if not before.has(unit) and unit.field_role == BattalionBattle.Role.RANGED:
			replacements += 1
	_check(pursuit.members.size() == 30 and replacements == 1 and not casualty.pursuit_assigned, "one lost pursuit archer is replaced by a live archer")

	var dt := 1.0 / 120.0
	var fired := false
	var fastest := 0.0
	for tick in 720:
		battle.advance(dt, field, player)
		for unit in pursuit.members:
			fastest = maxf(fastest, unit.velocity.length())
			fired = fired or unit.shot_flash_until > battle.clock
	var gap := _closest_pursuit_shield(battle, player)
	_check(fired and gap >= 174.0 and gap <= 226.0, "pursuit shields keep their gap and individual ranged units attack")
	var start_gap := gap
	for tick in 120:
		player.x += 380.0 * dt
		battle.advance(dt, field, player, null, 100.0, Vector2(380, 0))
		for unit in pursuit.members:
			fastest = maxf(fastest, unit.velocity.length())
	_check(fastest <= 320.01 and _closest_pursuit_shield(battle, player) > start_gap + 55.0,
		"straight full-speed flight gains distance without exceeding the pursuit speed cap")
	player = Vector2(3080, 1490)
	for tick in 600:
		battle.advance(dt, field, player)
	gap = _closest_pursuit_shield(battle, player)
	_check(gap >= 174.0 and gap <= 226.0, "pursuit resumes the shield gap after a lateral move across the map")
	battle.finish_battle()
	_check(pursuit.members.is_empty(), "victory clears pursuit orders")
	field.clear()

func _closest_pursuit_shield(battle: BattalionBattle, player: Vector2) -> float:
	var nearest := INF
	for unit in battle.pursuit.members:
		if unit.field_role == BattalionBattle.Role.SHIELD:
			nearest = minf(nearest, unit.position.distance_to(player))
	return nearest


func _test_pursuit_mobile_fire(field: BulletField) -> void:
	var battle := BattalionBattle.new()
	battle.setup(false, BarrierSystem.new(), BattleSpells.new())
	battle.pursuit_enabled = true
	var player := Vector2(1990, 1080)
	var flight := Vector2(380, 0)
	var dt := 1.0 / 120.0
	var drawing_while_moving := false
	var released := false
	var mage_casting_while_moving := false
	var mage_released := false
	for tick in 360:
		player += flight * dt
		battle.advance(dt, field, player, null, 100.0, flight)
		for member: PursuitDetachment.Member in battle.pursuit.members.values():
			if member.order.role == BattalionBattle.Role.MAGE:
				mage_casting_while_moving = mage_casting_while_moving or (member.unit.mobile_warning != null and member.unit.velocity.length() > 190.0)
				mage_released = mage_released or member.unit.shot_flash_until > battle.clock
			if member.order.role != BattalionBattle.Role.RANGED:
				continue
			if member.unit.mobile_warning != null and member.unit.velocity.length() > 190.0:
				drawing_while_moving = true
			if member.unit.shot_flash_until > battle.clock:
				released = true
	_check(drawing_while_moving and released, "pursuit archers draw on the move and fire while the player flies continuously at full speed for three seconds")
	_check(mage_casting_while_moving and mage_released, "pursuit mages maintain chase speed while casting and fire during the same continuous retreat")
	field.clear()

func _test_pursuit_extended_range(field: BulletField) -> void:
	var dt := 1.0 / 120.0
	var retreat := Vector2.RIGHT * 380.0
	var clear_lane := BarrierSystem.new()
	for mage in [false, true]:
		field.clear()
		var battle := BattalionBattle.new()
		battle.setup(false, BarrierSystem.new(), BattleSpells.new())
		var pursuit := battle.pursuit
		var player := Vector2(1430, 550) if mage else Vector2(1490, 550)
		pursuit.sync(battle, player)
		for member: PursuitDetachment.Member in pursuit.members.values():
			var role := BattalionBattle.Role.MAGE if mage else BattalionBattle.Role.RANGED
			if member.order.role != role:
				continue
			member.unit.position = Vector2(650, 550)
			var guard := pursuit._rear_guard(member)
			guard.unit.position = Vector2(710, 550)
			_check(pursuit._ready_to_aim(member, guard, player), "pursuit unit can start aiming at its new exact range")
			_check(not pursuit._ready_to_aim(member, guard, player + Vector2.RIGHT), "pursuit unit cannot start aiming past the new range")
			var shot := SoldierFire.predict(member.unit, player, retreat, 0.12, mage, null)
			var reach := 1940.0 if mage else 1780.0
			var speed := 700.0 if mage else 780.0
			_check(shot != null and shot.aim.distance_to(member.unit.position) > 690.0, "pursuit unit can hit a straight retreat beyond the regular prediction cap")
			if shot == null:
				break
			_check(is_equal_approx(Vector2(shot.ray.z, shot.ray.w).length(), speed), "pursuit shot uses its role's actual speed")
			_check(is_equal_approx(Vector2(shot.ray.x, shot.ray.y).distance_to(member.unit.position) + speed * SoldierFire.lifetime(mage, true), reach), "projectile lifetime corresponds to the extended distance")
			SoldierFire.launch(shot, mage, 0.12, field, null)
			var target_at_release := player + retreat * 0.12
			var damage := 0.0
			for frame in 360:
				var target := target_at_release + retreat * ((frame + 1) * dt)
				damage += field.advance(dt, clear_lane, PackedVector2Array([target, Vector2(500, 1500)]), false, PackedVector4Array(), BattalionBattle.FIELD).x
				if damage > 0.0:
					break
			_check(is_equal_approx(damage, 2.0 if mage else 1.2), "pursuit shot reaches the retreating player and preserves its damage")
			member.unit.pursuit_assigned = false
			_check(SoldierFire.predict(member.unit, player, retreat, 0.12, mage, null) == null, "regular soldiers keep the original prediction limit")
			break
	field.clear()

func _test_pursuit_mobile_support(field: BulletField) -> void:
	var battle := BattalionBattle.new()
	battle.setup(false, BarrierSystem.new(), BattleSpells.new())
	var player := Vector2(2400, 1090)
	var target := CombatTarget.new()
	target.position = player
	battle.player_target = target
	battle.pursuit.sync(battle, player)
	var mage: BattalionBattle.Soldier
	var healer: BattalionBattle.Soldier
	var escort: PursuitDetachment.Member
	for member: PursuitDetachment.Member in battle.pursuit.members.values():
		match member.order.role:
			BattalionBattle.Role.MAGE:
				mage = member.unit
			BattalionBattle.Role.CLERIC:
				healer = member.unit
				member.joining = false
	if mage == null or healer == null:
		_check(false, "the detachment has both mobile support roles")
		return
	escort = battle.pursuit._rear_guard(battle.pursuit.members[healer])
	var wound := escort.unit
	for squad in battle.squads:
		for soldier in squad.soldiers:
			if soldier != mage and soldier != healer and soldier != wound:
				soldier.hp = 0.0
	wound.position = Vector2(2230, 1090)
	wound.hp -= 8.0
	healer.position = wound.position - Vector2.RIGHT * 130.0
	mage.position = Vector2(2010, 1190)
	var cleric_order := battle.squads[healer.squad_index]
	battle.pursuit.anchor = Vector2(800, 1090)
	battle.clerics.advance_member(battle, cleric_order, healer)
	_check(healer.heal_patient == wound and healer.heal_at >= 0.0, "pursuit healer selects the nearby wounded escort far from the main front")
	battle.clock = healer.heal_at + 0.1
	var hp_before := wound.hp
	var healer_before := healer.position
	battle.pursuit.advance(battle, 1.0 / 60.0, player, null, field)
	_check(wound.hp > hp_before and healer.position != healer_before, "the healer moves and heals in the same tick")
	var hostile_knight := battle.knights[0].soldiers[0]
	hostile_knight.hp = hostile_knight.max_hp
	hostile_knight.position = healer.position + Vector2.UP * 110.0
	var old_gap := healer.position.distance_to(hostile_knight.position)
	hp_before = wound.hp
	healer.velocity = Vector2.ZERO
	battle.clock += 1.0 / 60.0
	battle.pursuit.advance(battle, 1.0 / 60.0, player, null, field)
	_check(wound.hp > hp_before and healer.heal_patient == wound and healer.position.distance_to(hostile_knight.position) > old_gap,
		"the pursuit cleric keeps healing while its route moves it away from the hostile knight")
	hostile_knight.hp = 0.0
	var gap_start := wound.position
	wound.position = healer.position + Vector2.RIGHT * (ClericAi.HEAL_RANGE + 20.0)
	hp_before = wound.hp
	battle.clock += 0.1
	battle.clerics.advance_member(battle, cleric_order, healer)
	_check(wound.hp == hp_before and healer.heal_reconnect_until > battle.clock and healer.heal_patient == wound, "an out of range beam pauses healing and reserves its patient briefly")
	wound.position = gap_start
	battle.clock += 0.1
	battle.clerics.advance_member(battle, cleric_order, healer)
	_check(wound.hp == hp_before and healer.heal_reconnect_until < 0.0, "the beam remakes its connection without healing the missed interval")
	battle.clock += 0.1
	battle.clerics.advance_member(battle, cleric_order, healer)
	_check(is_equal_approx(wound.hp - hp_before, ClericAi.HEAL_PER_SECOND * 0.1), "healing resumes at the normal rate after the connection returns")

	wound.position = Vector2(2400, 880)
	wound.velocity = Vector2.DOWN * 235.0
	healer.position = Vector2(2280, 760)
	mage.position = Vector2(2200, 1120)
	var origin := Vector2(1970, 1000)
	var warning := VolleyWarning.new(0, origin, battle.clock, 1.0)
	warning.add_ray(origin, Vector2.RIGHT * 730.0, 2.4)
	warning.released = true
	var defenders: Array[CombatTarget] = [wound]
	var forecast := battle.wards._crossings(battle, warning, defenders)
	_check(forecast.size() == 1 and forecast[0].victim == wound, "pursuit ward forecasts the moving guard crossing an incoming projectile")
	battle.wards.watch(warning)
	battle.wards.advance(battle)
	var mage_before := mage.position
	_check(not mage.ward_points.is_empty(), "the pursuit mage reserves a curved ward for the moving guard")
	if not mage.ward_points.is_empty():
		battle.pursuit.advance(battle, 1.0 / 60.0, player, null, field)
		_check(mage.position != mage_before and not mage.ward_points.is_empty() and not mage.responding, "the mage keeps moving while ward windup takes priority over attacking")
		wound.position = Vector2(2400, 880) + Vector2.DOWN * 235.0 * WardPlanner.WINDUP
		wound.velocity = Vector2.DOWN * 235.0
		battle.clock = mage.ward_deploy_at
		battle.cover.barriers.clock = battle.clock
		battle.wards.advance(battle)
		_check(battle.cover.barriers.walls.any(func(wall: BarrierSystem.Wall) -> bool: return wall.squad_ward and wall.cast_origin == mage.position), "the moving mage deploys a fixed ward from the current caster position")
	field.clear()

func _test_pursuit_wards_against_player_fire(arena: Node2D) -> void:
	var dt := 1.0 / 120.0
	var without_ward := 0.0
	for use_ward in [false, true]:
		_reset_royal_fixture(arena)
		var battle: BattalionBattle = arena.battle
		var bullets: BulletField = arena.bullets
		battle.cover.barriers.walls.clear()
		battle.cover.ruins.clear()
		arena.bodies[0] = Vector2(850, 1300)
		battle.pursuit.sync(battle, arena.bodies[0])
		var mages: Array[BattalionBattle.Soldier] = []
		var victim: BattalionBattle.Soldier
		for member: PursuitDetachment.Member in battle.pursuit.members.values():
			if member.order.role == BattalionBattle.Role.MAGE:
				mages.append(member.unit)
			elif member.order.role == BattalionBattle.Role.RANGED:
				victim = member.unit
		arena._fire_player(Vector2(1570, 1300))
		_check(battle.wards.warnings.size() == 1 and battle.wards.warnings[0].released, "the normal weapon entry registers its live arcane bolt for both sides' ward logic")
		if battle.wards.warnings.is_empty() or mages.size() != 2 or victim == null:
			_check(false, "the ward interception fixture has a valid bolt and pair of pursuit mages")
			return
		var warning := battle.wards.warnings[0]
		var ray := warning.rays[0]
		var axis := Vector2(ray.z, ray.w).normalized()
		victim.position = Vector2(ray.x, ray.y) + axis * 420.0
		victim.velocity = axis * 100.0
		for i in mages.size():
			mages[i].position = victim.position + axis.orthogonal() * (120.0 if i == 0 else -120.0)
		for squad in battle.squads:
			for unit in squad.soldiers:
				if unit != victim and (not use_ward or unit not in mages):
					unit.hp = 0.0
		var damage := 0.0
		var caught := false
		var followed := false
		for tick in 90:
			battle.clock += dt
			battle.cover.barriers.clock = battle.clock
			arena.bodies[0] += Vector2.LEFT * 380.0 * dt
			victim.position += victim.velocity * dt
			battle.wards.advance(battle, arena.bodies[0], 100.0)
			battle.collect_bodies(arena.bodies[0])
			bullets.advance(dt, battle.cover.barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD, battle.collision_radii)
			battle.wards.observe_impacts(bullets.impacts, battle.collision_units, battle.clock, dt)
			battle.cover.barriers.record_ward_impacts(bullets.impacts)
			damage += bullets.damage_by_body[battle._body_owners.find(victim) + 1]
			for wall in battle.cover.barriers.walls:
				if wall.ward_anchor == null or wall.ward_anchor.get_ref() != victim:
					continue
				followed = followed or wall.points[4].is_equal_approx(victim.position + wall.ward_offsets[4])
				caught = caught or not wall.ward_hits.is_empty()
		if not use_ward:
			without_ward = damage
		else:
			var casts := mages.filter(func(mage: BattalionBattle.Soldier) -> bool: return mage.ward_ready > 0.0)
			_check(without_ward > 0.0 and damage == 0.0 and caught, "one live player bolt damages the unprotected pursuer and is intercepted by the moving ward")
			_check(casts.size() == 1 and followed, "a single mage covers the shot and its ward follows the threatened moving ally")
			var ward: BarrierSystem.Wall
			for wall in battle.cover.barriers.walls:
				if wall.ward_anchor != null and wall.ward_anchor.get_ref() == victim:
					ward = wall
			if ward != null:
				for weapon in [BattleWeapons.Weapon.LASER, BattleWeapons.Weapon.FLAME]:
					var hp_before := ward.hp
					arena.weapons.selected = weapon
					arena.weapons.strike(victim.position - axis * 156.0, axis, battle, battle.cover.barriers, bullets, 1.0)
					_check(ward.hp < hp_before and bullets.damage_by_body[battle._body_owners.find(victim) + 1] == 0.0, "the moving ward intercepts the live laser and flame combat paths")
				bullets.spawn(victim.position + axis * 100.0, -axis * 850.0, 0, 11.0, 1.0)
				bullets.advance(0.15, battle.cover.barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD, battle.collision_radii)
				_check(bullets.damage_by_body[battle._body_owners.find(victim) + 1] == 11.0, "a shot from the unprotected side bypasses the directional shield")

func _test_arcane_volley_fx(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
	arena.weapons.volley.rank = ArcaneVolley.SURROUNDING
	var fx: ArcaneVolleyFx = arena.arcane_fx
	var volley: ArcaneVolley = arena.weapons.volley
	var aim: Vector2 = arena.bodies[0] + Vector2.RIGHT * 600.0
	arena._fire_player(aim)
	_check(arena.battle.wards.warnings.size() == 1 and volley.regular_at == INF, "the first arcane bolt launches immediately")
	arena.fire_at = arena.barriers.clock + BattleWeapons.INTERVALS[BattleWeapons.Weapon.VOLLEY]
	var saved_state: int = arena.rng.state
	arena._advance_arcane_attack(true, aim)
	var expected: Vector2 = arena.bodies[0] + volley.regular_offsets[0]
	_check(volley.regular_at == arena.fire_at and arena.rng.state == saved_state, "the next circle previews the existing fire tick without consuming combat randomness")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	arena._input(release)
	_check(volley.regular_at == INF and arena.battle.wards.warnings.size() == 1, "releasing the trigger hides the preview without firing an extra projectile")
	arena._advance_arcane_attack(true, aim)
	arena.barriers.clock = arena.fire_at
	arena._fire_player(aim)
	var ray: Vector4 = arena.battle.wards.warnings[-1].rays[0]
	_check(Vector2(ray.x, ray.y).is_equal_approx(expected), "the bolt launches from its preview circle at the original fire tick")
	for i in 12:
		fx.fire(expected, Vector2.RIGHT, float(i))
	_check(fx._muzzles.size() == ArcaneVolleyFx.CAPACITY, "muzzle events reuse a fixed-size pool")

func _test_arcane_volley_ranks(arena: Node2D) -> void:
	for rank in 4:
		_reset_royal_fixture(arena)
		arena.weapons.selected = BattleWeapons.Weapon.VOLLEY
		arena.weapons.volley.rank = rank
		var player: Vector2 = arena.bodies[0]
		var target := player + Vector2.UP * 300.0
		var before: int = arena.rng.state
		arena._fire_player(target)
		var warnings: Array[VolleyWarning] = arena.battle.wards.warnings
		_check(warnings.size() == [1, 2, 4, 1][rank], "each arcane tier emits the expected number of simultaneous bolts")
		for warning in warnings:
			var ray := warning.rays[0]
			var origin := Vector2(ray.x, ray.y)
			_check((target - origin).normalized().dot(Vector2(ray.z, ray.w).normalized()) > 0.999, "each circle aims its bolt toward the cursor")
			if rank < ArcaneVolley.SURROUNDING:
				_check(origin.y < player.y and warning.launch_at == arena.barriers.clock, "front circles sit ahead and launch together")
		var interval := 0.075 if rank == ArcaneVolley.SURROUNDING else 0.36
		_check(is_equal_approx(arena.weapons.attack_interval(), interval), "the surrounding tier retains the original cadence")
		if rank == ArcaneVolley.SURROUNDING:
			_check(arena.rng.state != before, "surrounding circles retain randomized positions")
	_reset_royal_fixture(arena)
	var volley: ArcaneVolley = arena.weapons.volley
	volley.rank = ArcaneVolley.CONSTELLATION
	var player: Vector2 = arena.bodies[0]
	var due_times := {}
	for frame in 1200:
		arena.barriers.clock = frame / 120.0
		arena._advance_constellation(player + Vector2.RIGHT * 350.0)
		_check(volley.pending.size() + ArcaneVolleyFx.CAPACITY <= 24, "combined portal visuals stay within the cap")
	var shots: Array[VolleyWarning] = arena.battle.wards.warnings
	for shot in shots:
		due_times[shot.launch_at] = true
		_check(shot.source.x < player.x, "constellation openings sit behind the player relative to aiming")
	_check(shots.size() >= 180 and shots.size() <= 200 and due_times.size() > 175, "constellation sustains eighteen to twenty randomly staggered shots per second")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	arena._input(release)
	_check(volley.pending.is_empty(), "releasing the trigger cancels unfired constellation portals")
	_reset_royal_fixture(arena)
	_check(arena.weapons.volley.rank == 0, "a new run starts with one front portal")

func _test_arcane_beam(arena: Node2D, field: BulletField) -> void:
	_reset_royal_fixture(arena)
	var weapons: BattleWeapons = arena.weapons
	var battle: BattalionBattle = arena.battle
	var barriers := BarrierSystem.new()
	var beam := ArcaneBeam.new()
	var target := Vector2(600, 0)
	var muzzle := Vector2(64, 0)
	var origins := PackedVector2Array([muzzle, muzzle])
	var reach := BattleWeapons.VOLLEY_REACH
	battle.collision_positions = PackedVector2Array([Vector2.ZERO, Vector2(200, 0), Vector2(400, 0), Vector2(1060, 0)])
	battle.collision_radii = PackedFloat32Array([14, 16, 16, 16])
	battle.collision_units = PackedVector4Array([Vector4.ZERO, Vector4(1, 0, 0, 0), Vector4(1, 0, 0, 0), Vector4(1, 0, 0, 0)])
	field.clear()
	field.damage_by_body.resize(4)
	for rank in [1, 2, 4]:
		field.damage_by_body.fill(0.0)
		beam.start(rank, Vector2.ZERO, target, origins, 0.0, reach)
		beam.advance(0.005, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
		_check(field.damage_by_body[1] == 0.0 and beam._lengths[0] > 0.0 and beam._contacts[0] == 0, "the beam front extends before reaching the target")
		beam.advance(0.010, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
		_check(beam.impact_fx.size() == 1 and beam._contacts[0] == 1 and beam._contacts[1] == 1, "both beams terminate at contact while only one emits an impact")
		beam.advance(0.089, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
		_check(is_equal_approx(field.damage_by_body[1], ArcaneBeam.DAMAGE_PER_TICK[rank]), "overlapping rays inflict one hit per tick and wait for the next damage window")
		for tick in range(1, ArcaneBeam.TICK_COUNTS[rank]):
			beam.advance(0.010 + tick * ArcaneBeam.TICK_GAP, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
			if rank == ArcaneBeam.PULSE or (rank == ArcaneBeam.FINAL and tick == 4):
				var expected := ArcaneBeam.ImpactStyle.PULSE if rank == ArcaneBeam.PULSE else ArcaneBeam.ImpactStyle.FINISHER
				_check(beam.impact_fx.size() == 1 and int(beam.impact_fx.values()[0].z) == expected,
					"the stronger pulse and finishing effect are emitted on their actual damage ticks")
		var finished_at: float = 0.010 + (ArcaneBeam.TICK_COUNTS[rank] - 1) * ArcaneBeam.TICK_GAP
		var fade_time := ArcaneBeam.TICK_GAP
		if rank == ArcaneBeam.FINAL:
			fade_time = ArcaneBeam.FINAL_RETRACTION_TIME
			var ray_length := beam._lengths[0]
			var halfway := beam._retracted_distance(0, fade_time * 0.5, true)
			_check(is_equal_approx(halfway, ray_length * 0.5) and beam._retracted_distance(0, 0.0, true) == 0.0,
				"the final beam retracts its visible origin while keeping the impact end fixed")
			beam.advance(finished_at + 0.09, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
			_check(not beam.origins.is_empty() and beam.impact_fx.is_empty(), "retraction persists without applying extra damage")
		beam.advance(finished_at + fade_time + 0.001, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
		_check(is_equal_approx(field.damage_by_body[1], ArcaneBeam.DAMAGE_PER_TICK[rank] * ArcaneBeam.TICK_COUNTS[rank])
			and field.damage_by_body[2] == 0.0 and beam.origins.is_empty(), "each beam rank stops at the first target and expires after its allotted damage ticks")

	field.damage_by_body.fill(0.0)
	barriers.cast_ward(1, Vector2(145, 0), Vector2.ZERO)
	var wall := barriers.walls[0]
	wall.hp = 2.8
	var staggered := PackedVector2Array([muzzle, Vector2(-150, 0)])
	beam.start(2, Vector2.ZERO, target, staggered, 0.0, reach)
	beam.advance(0.010, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
	_check(is_zero_approx(wall.hp) and field.damage_by_body[1] == 0.0 and beam._contacts[0] == 1, "the first incoming ray breaks the ward and ends at its surface")
	barriers.advance(0.025)
	beam.advance(0.025, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
	_check(barriers.walls.is_empty() and beam._ticks[1] == 1 and field.damage_by_body[1] == 0.0,
		"a slower ray in the same pulse stops at the recently broken ward")
	beam.advance(0.090, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
	_check(is_equal_approx(field.damage_by_body[1], 2.8), "the next tick can reach the target after the ward has broken")

	field.damage_by_body.fill(0.0)
	battle.collision_units[1] = Vector4(1, -1, 0, BattalionBattle.SHIELD_REDUCTION)
	beam.start(1, Vector2.ZERO, target, origins, 0.0, reach)
	beam.advance(0.015, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
	_check(is_equal_approx(field.damage_by_body[1], 2.2 * (1.0 - BattalionBattle.SHIELD_REDUCTION))
		and field.damage_by_body[2] == 0.0, "the directional shield reduces beam damage and protects the unit behind it")

	field.damage_by_body.fill(0.0)
	battle.collision_positions[1] = Vector2(360, 0)
	battle.collision_positions[2] = Vector2(255, 62)
	battle.collision_units[1] = Vector4(1, 0, 0, 0)
	beam.start(ArcaneBeam.HELIX, Vector2.ZERO, target, PackedVector2Array([muzzle]), 0.0, reach)
	_check(beam.origins.size() == 1 and beam.origins[0] == muzzle
		and beam._axes[0] == Vector2.RIGHT, "a single helix portal emits one straight ray from its center")
	for time in [0.024, 0.104, 0.184]:
		beam.advance(time, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
	_check(is_equal_approx(field.damage_by_body[1], 10.2) and field.damage_by_body[2] == 0.0 and field.damage_by_body[3] == 0.0, "the helix keeps a straight hit path and a shared three-tick cap")

	var left := Vector2(64, -25)
	var right := Vector2(64, 25)
	beam.start(ArcaneBeam.HELIX, Vector2.ZERO, target, PackedVector2Array([left, right]), 0.0, reach)
	_check(beam.origins == PackedVector2Array([left, right]) and beam._axes[0] != beam._axes[1],
		"double helix uses two distinct portals, with each straight ray aimed at the target")
	_check(ArcaneBeam.HALF_WIDTHS.slice(2) == [11.0, 15.0, 23.0], "higher beam tiers match their wider collision sizes")
	battle.collision_units[1] = Vector4.ZERO
	battle.collision_units[2] = Vector4.ZERO
	beam.start(ArcaneBeam.FINAL, Vector2.ZERO, target, PackedVector2Array([muzzle]), 0.0, reach)
	beam.advance(ArcaneBeam.EXTENSION, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
	_check(field.damage_by_body[3] == 0.0 and beam._contacts[0] == 0 and is_equal_approx(beam._lengths[0], reach - muzzle.x), "without contact the beam ends at the caster-relative range")
	_check(beam._retracted_distance(0, 0.05, true) == 0.0, "a missed final beam fades in place")

func _test_arcane_beam_finish_flash() -> void:
	var effects := CombatEffects.new()
	var point := Vector2(400, 400)
	effects.emit_final_beam_finish(1, point, Vector2.RIGHT, false, 0.0)
	effects.emit_final_beam_finish(1, point, Vector2.DOWN, true, 0.05)
	effects.emit_final_beam_finish(2, point, Vector2.DOWN, true, 0.05)
	_check(effects._beam_flash_head == 2 and effects._beam_flashes[1].core == ArcaneBeam.RELAY_FLASH_CORE,
		"overlapping finishes share one flash per target and a separate relay can use its own color")
	effects.reset(point)
	effects.emit_final_beam_finish(1, point, Vector2.RIGHT, false, 0.06)
	_check(effects._beam_flash_head == 1 and effects._beam_flashes[0].time == 0.06, "reset clears the previous finish flash timing")

func _test_arcane_beam_cadence(arena: Node2D, field: BulletField) -> void:
	for formation in 5:
		_reset_royal_fixture(arena)
		var weapons: BattleWeapons = arena.weapons
		weapons.volley.rank = formation
		weapons.volley.beam_rank = ArcaneBeam.FINAL
		var caster: Vector2 = arena.bodies[0]
		var aim := caster + Vector2.RIGHT * 700.0
		var barriers: BarrierSystem = arena.barriers
		var battle: BattalionBattle = arena.battle
		var volley := weapons.volley
		var beams := weapons.beam
		field.clear()
		battle.collision_positions = PackedVector2Array([caster])
		var launches := PackedFloat64Array()
		var last_release := -INF
		var max_active := 0
		for frame in 360:
			var clock := frame / 120.0
			barriers.clock = clock
			arena._advance_arcane_attack(true, aim)
			if not beams._active.is_empty():
				var newest := beams._active[-1]
				if newest._started_at > last_release:
					last_release = newest._started_at
					launches.append(last_release)
					var expected := ArcaneVolley.front_bolt_count(formation) if formation < ArcaneVolley.SURROUNDING else 1
					_check(newest.origins.size() == expected, "each beam release has the same portal count as its bolt formation")
					if formation == ArcaneVolley.CONSTELLATION:
						_check(newest.origins[0].x < caster.x, "constellation emits each beam from a separate rear portal")
			beams.advance(clock, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
			max_active = maxi(max_active, beams._active.size())
		if formation == ArcaneVolley.CONSTELLATION:
			_check(launches.size() >= 49 and launches.size() <= 67 and max_active > 8, "constellation retains fast staggered fire and older beams can stay active")
			for i in range(1, launches.size()):
				var gap := launches[i] - launches[i - 1]
				_check(gap >= ArcaneVolley.CONSTELLATION_MIN_GAP - 1.0 / 120.0
					and gap <= ArcaneVolley.CONSTELLATION_MAX_GAP + 1.0 / 120.0, "constellation retains the original randomized delay")
		else:
			var expected_interval := ArcaneVolley.regular_interval(formation)
			_check(absf((launches[-1] - launches[0]) / (launches.size() - 1) - expected_interval) < 0.002,
				"ordinary beam fire follows the formation interval")
			if formation == ArcaneVolley.SURROUNDING:
				_check(max_active > 1, "surrounding can open new portals while previous beams continue")
		_check(arena.bullets.count == 0, "scheduled beams do not allocate flying projectiles")
		arena._advance_arcane_attack(false, aim)
		_check(volley.pending.is_empty(), "releasing fire cancels only the unlaunched rear portals")

	_reset_royal_fixture(arena)
	var weapons: BattleWeapons = arena.weapons
	var battle: BattalionBattle = arena.battle
	var barriers: BarrierSystem = arena.barriers
	var beams := weapons.beam
	var muzzle := PackedVector2Array([Vector2.ZERO])
	battle.collision_positions = PackedVector2Array([Vector2.ZERO, Vector2(200, 0), Vector2(0, 200)])
	battle.collision_radii = PackedFloat32Array([14, 16, 16])
	battle.collision_units = PackedVector4Array([Vector4.ZERO, Vector4(1, 0, 0, 0), Vector4(1, 0, 0, 0)])
	field.clear()
	field.damage_by_body.resize(3)
	beams.fire(4, Vector2.ZERO, Vector2.RIGHT * 300.0, muzzle, 0.0, 760.0)
	beams.advance(0.016, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
	beams.fire(4, Vector2.ZERO, Vector2.RIGHT * 300.0, muzzle, 0.03, 760.0)
	beams.fire(4, Vector2.ZERO, Vector2.DOWN * 300.0, muzzle, 0.03, 760.0)
	beams.advance(0.046, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
	_check(field.damage_by_body == PackedFloat32Array([0, 4, 4]) and beams.impact_fx.size() == 1,
		"separate overlapping shots respect a shared target cooldown without blocking damage on other targets")
	beams.advance(0.096, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
	_check(field.damage_by_body == PackedFloat32Array([0, 8, 4]), "the target is eligible again after the shared tick delay")


func _test_arcane_ricochet(field: BulletField) -> void:
	field.clear()
	var battle := BattalionBattle.new()
	var barriers := BarrierSystem.new()
	battle.setup(false, barriers)
	_kill_enemy_army(battle)
	var archers := battle.squads[9].soldiers
	var source := archers[0]
	var blocked := archers[1]
	var receiver := archers[2]
	var distant := archers[3]
	var alternate := archers[4]
	var covered := archers[5]
	var out_of_range := archers[6]
	source.position = Vector2(1000, 500)
	blocked.position = Vector2(1010, 700)
	receiver.position = Vector2(1120, 500)
	distant.position = Vector2(1320, 360)
	alternate.position = Vector2(720, 370)
	covered.position = Vector2(1350, 500)
	out_of_range.position = Vector2(1820, 330)
	for unit in [source, blocked, receiver, distant, alternate, covered, out_of_range]:
		unit.hp = 100.0
	barriers.add_ruin(Vector2(963, 531), Vector2(1065, 531))
	battle._rebuild_grid()
	var player := Vector2(880, 500)
	battle.collect_bodies(player)
	var weapons := BattleWeapons.new()
	var source_index := battle.collision_ids.find(source.get_instance_id())
	var receiver_index := battle.collision_ids.find(receiver.get_instance_id())
	var blocked_index := battle.collision_ids.find(blocked.get_instance_id())
	weapons.seed_chain(43120)
	var picks := {}
	var choices := battle.living_targets(1)
	var behind_soldier: Array[CombatTarget] = [covered]
	_check(weapons._chain_target(source_index, source.position, battle, barriers, behind_soldier, ArcaneBeam.HALF_WIDTHS[ArcaneBeam.FINAL]) == null,
		"the ricochet beam uses its own width to exclude a target behind another soldier")
	for attempt in 1200:
		var pick := weapons._chain_target(source_index, source.position, battle, barriers, choices)
		picks[pick] = picks.get(pick, 0) + 1
	var close_picks: int = picks.get(receiver, 0)
	var distant_picks: int = picks.get(distant, 0)
	var alternate_picks: int = picks.get(alternate, 0)
	_check(picks.size() == 3 and close_picks in range(330, 471) and distant_picks in range(330, 471)
		and alternate_picks in range(330, 471), "ricochet samples clear targets uniformly and skips bodies behind units, walls, or its range")
	covered.hp = 0.0
	out_of_range.hp = 0.0
	distant.hp = 0.0
	alternate.hp = 0.0
	battle.collect_bodies(player)
	for attempt in 12:
		_check(weapons._chain_target(source_index, source.position, battle, barriers, battle.living_targets(1)) == receiver,
			"ricochet selects its only reachable target at close range")
	field.spawn(player, Vector2.RIGHT * 1200.0, 0, 20.0, 0.4, BattleWeapons.CHAIN_SOURCE_BOLT)
	field.advance(0.10, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	_check(field.chain_hits.size() == 1 and field.damage_by_body[source_index] == 20.0, "a real bolt hit records one ricochet and the original shot power")
	weapons.follow_chain(field.chain_hits, false, battle, barriers, field)
	barriers.clock += 0.025
	field.advance(0.025, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	var trail := field.chain_trails[0] if not field.chain_trails.is_empty() else Vector4.ZERO
	_check(is_equal_approx(Vector2(trail.x, trail.y).distance_to(Vector2(trail.z, trail.w)), 30.0)
		and field.chain_arrivals.is_empty(), "the follow-up keeps the fired bolt's speed and records its actual route")
	barriers.clock += 0.095
	field.advance(0.095, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	_check(field.damage_by_body[source_index] == 0.0 and field.damage_by_body[blocked_index] == 0.0
		and is_equal_approx(field.damage_by_body[receiver_index], 13.0)
		and field.chain_hits.is_empty() and field.chain_arrivals.size() == 1,
		"the hop ignores the source, skips the blocked target, and reports only its actual arrival")

	source.hp = 1.0
	field.spawn(player, Vector2.RIGHT * 1200.0, 0, 20.0, 0.4, BattleWeapons.CHAIN_SOURCE_BOLT)
	field.advance(0.10, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	weapons.follow_chain(field.chain_hits, false, battle, barriers, field)
	source.hp = 0.0
	battle.collect_bodies(player)
	barriers.clock += 0.12
	field.advance(0.12, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	receiver_index = battle.collision_ids.find(receiver.get_instance_id())
	_check(is_equal_approx(field.damage_by_body[receiver_index], 13.0), "a lethal first impact still launches a valid hop across collision index changes")

	source.hp = 100.0
	battle.collect_bodies(player)
	battle._rebuild_grid()
	receiver_index = battle.collision_ids.find(receiver.get_instance_id())
	source_index = battle.collision_ids.find(source.get_instance_id())
	var clock := barriers.clock
	field.damage_by_body.fill(0.0)
	weapons.beam.fire(ArcaneBeam.FINAL, player, source.position, PackedVector2Array([player]), clock, 600.0, PackedVector2Array(), true)
	weapons.chain_fx.clear()
	var beam_total := 0
	var relay_ticks := 0
	var arrivals := 0
	for tick in ArcaneBeam.TICK_COUNTS[ArcaneBeam.FINAL] + 2:
		barriers.clock = clock + ArcaneBeam.EXTENSION + tick * ArcaneBeam.TICK_GAP
		field.impacts.clear()
		var previous := field.damage_by_body[receiver_index]
		weapons.beam.advance(barriers.clock, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
		if field.damage_by_body[receiver_index] > previous:
			relay_ticks += 1
			_check(is_equal_approx(field.damage_by_body[receiver_index] - previous, 0.52), "each final relay tick shares the damage budget")
		beam_total += weapons.beam.chain_hits.size()
		arrivals += weapons.beam.relay_arrivals.size()
		for point in weapons.beam.relay_arrivals:
			weapons.chain_fx.arrive(point, barriers.clock, true)
		weapons.follow_chain(weapons.beam.chain_hits, true, battle, barriers, field)
	_check(beam_total == 1 and relay_ticks == 5 and arrivals == 1 and is_equal_approx(field.damage_by_body[source_index], 20.0)
		and is_equal_approx(field.damage_by_body[receiver_index], 2.6), "one final relay inherits five ticks and deals 2.6 total damage")
	_check(weapons.chain_fx._beam_departures.items.size() == 1 and weapons.chain_fx._departures.items.is_empty()
		and weapons.chain_fx._arrivals.items.size() == 1 and weapons.chain_fx._arrivals.items[0].z == 1.0,
		"a multi-tick beam triggers its distinct ricochet flash once per contact")

	weapons.beam.clear()
	field.damage_by_body.fill(0.0)
	clock = barriers.clock
	beam_total = 0
	arrivals = 0
	var step := 1.0 / 120.0
	for frame in 96:
		barriers.clock = clock + frame * step
		if frame < 32 and frame % 4 == 0:
			weapons.beam.fire(ArcaneBeam.FINAL, player, source.position, PackedVector2Array([player]),
				barriers.clock, 600.0, PackedVector2Array(), true)
		field.impacts.clear()
		weapons.beam.advance(barriers.clock, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
		beam_total += weapons.beam.chain_hits.size()
		arrivals += weapons.beam.relay_arrivals.size()
		weapons.follow_chain(weapons.beam.chain_hits, true, battle, barriers, field)
	_check(beam_total == 8 and arrivals == 8 and is_equal_approx(field.damage_by_body[receiver_index], 8.0 * 2.6),
		"eight rapidly fired beams each relay once despite the shared source damage cooldown")
	_check(field.damage_by_body[source_index] < 8.0 * 20.0, "rapid relays preserve the original beam damage cooldown")
	field.clear()
	for i in 8:
		field.spawn(player, Vector2.RIGHT * 1200.0, 0, 20.0, 0.4, BattleWeapons.CHAIN_SOURCE_BOLT)
	field.advance(0.12, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	var bolt_contact_count := field.chain_hits.size()
	weapons.follow_chain(field.chain_hits, false, battle, barriers, field)
	field.advance(0.12, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	_check(bolt_contact_count == 8 and field.chain_arrivals.size() == 8, "eight same-frame bolt hits each relay once")

	weapons.beam.clear()
	clock = barriers.clock
	field.damage_by_body.fill(0.0)
	weapons.beam.fire_relay(ArcaneBeam.HELIX, source.position, receiver.position, clock, 13.0, source.get_instance_id())
	var late_wall := barriers.add_ruin(Vector2(1040, 450), Vector2(1040, 525))
	for tick in 6:
		barriers.clock = clock + ArcaneBeam.EXTENSION + tick * ArcaneBeam.TICK_GAP
		field.impacts.clear()
		weapons.beam.advance(barriers.clock, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
		_check(weapons.beam.relay_arrivals.is_empty(), "a wall contact cannot trigger the receiver flash")
	_check(field.damage_by_body[receiver_index] == 0.0 and weapons.beam._active.is_empty(), "a wall stops the helix relay")
	barriers.walls.erase(late_wall)
	blocked.hp = 0.0
	receiver.hp = 0.0
	distant.hp = 100.0
	var first_contact := source.position - Vector2(battle.collision_radii[source_index], 0.0)
	distant.position = first_contact + Vector2(BattleWeapons.ARCANE_CHAIN_REACH + 1.0, 0)
	battle.collect_bodies(player)
	_check(weapons._chain_target(source_index, first_contact, battle, barriers, battle.living_targets(1)) == null,
		"ricochet excludes a target just beyond the impact-centered range")
	distant.position.x -= 1.0
	battle.collect_bodies(player)
	_check(weapons._chain_target(source_index, first_contact, battle, barriers, battle.living_targets(1)) == distant,
		"ricochet includes a target at 760 pixels from the impact")
	var distant_index := battle.collision_ids.find(distant.get_instance_id())
	field.spawn(player, Vector2.RIGHT * 1200.0, 0, 20.0, 0.4, BattleWeapons.CHAIN_SOURCE_BOLT)
	field.advance(0.10, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	weapons.follow_chain(field.chain_hits, false, battle, barriers, field)
	barriers.clock += 0.60
	field.advance(0.60, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	_check(field.count == 1 and field.chain_arrivals.is_empty(), "a long ricochet still flies after the old lifetime")
	barriers.clock += 0.10
	field.advance(0.10, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	_check(field.chain_arrivals.size() == 1 and is_equal_approx(field.damage_by_body[distant_index], 13.0),
		"the ricochet bolt reaches the edge of the weapon's range at its original speed")

	distant.position.x -= ArcaneBeam.HALF_WIDTHS[ArcaneBeam.FINAL]
	battle.collect_bodies(player)
	clock = barriers.clock
	field.damage_by_body.fill(0.0)
	weapons.beam.fire(ArcaneBeam.FINAL, player, source.position, PackedVector2Array([player]), clock, 600.0, PackedVector2Array(), true)
	for tick in ArcaneBeam.TICK_COUNTS[ArcaneBeam.FINAL] + 2:
		barriers.clock = clock + ArcaneBeam.EXTENSION + tick * ArcaneBeam.TICK_GAP
		field.impacts.clear()
		weapons.beam.advance(barriers.clock, battle, barriers, field, 1.0, weapons.trace_arcane_beam)
		weapons.follow_chain(weapons.beam.chain_hits, true, battle, barriers, field)
	_check(is_equal_approx(field.damage_by_body[distant_index], 2.6), "a ricochet beam reaches the edge of the weapon's range with its original tick budget")

	field.spawn(player, Vector2.RIGHT * 1200.0, 0, 20.0, 0.4, BattleWeapons.CHAIN_SOURCE_BOLT)
	field.advance(0.10, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	weapons.follow_chain(field.chain_hits, false, battle, barriers, field)
	barriers.add_ruin(Vector2(1450, 450), Vector2(1450, 550))
	barriers.clock += 0.70
	field.advance(0.70, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	_check(field.count == 0 and field.chain_arrivals.is_empty() and field.damage_by_body[distant_index] == 0.0,
		"a new wall stops a distant ricochet bolt before target damage or arrival FX")
	_check(weapons._chain_target(source_index, source.position, battle, barriers, battle.living_targets(1)) == null,
		"ricochet ends when every other live target is blocked")
	field.clear()

func _test_arcane_shell(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
	var battle: BattalionBattle = arena.battle
	var barriers: BarrierSystem = arena.barriers
	var field: BulletField = arena.bullets
	var weapons: BattleWeapons = arena.weapons
	_kill_enemy_army(battle)
	barriers.walls.clear()
	var squad := battle.squads[9]
	var source := squad.soldiers[0]
	var neighbor := squad.soldiers[1]
	var covered := squad.soldiers[2]
	var newcomer := squad.soldiers[3]
	var player := Vector2(860.0, 500.0)
	arena.bodies[0] = player
	var units := [source, neighbor, covered, newcomer]
	var positions := [Vector2(1000, 500), Vector2(1000, 535), Vector2(1020, 462), Vector2(1140, 560)]
	for i in units.size():
		units[i].hp = 6.0
		units[i].position = positions[i]
	barriers.add_ruin(Vector2(930, 480), Vector2(1030, 480))
	battle.collect_bodies(player)
	var source_id := battle.collision_ids.find(source.get_instance_id())
	var neighbor_id := battle.collision_ids.find(neighbor.get_instance_id())
	var covered_id := battle.collision_ids.find(covered.get_instance_id())
	var newcomer_id := battle.collision_ids.find(newcomer.get_instance_id())
	arena.weapons.volley.shell_rank = ArcaneShell.FINAL
	arena._launch_arcane_shell(player, source.position, source)
	field.advance(0.24, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	weapons.advance_shells(battle, barriers, field)
	_check(field.shell_hits.size() == 1 and field.damage_by_body[source_id] == 2.0 and field.damage_by_body[neighbor_id] == 1.0
		and field.damage_by_body[covered_id] == 0.0 and field.damage_by_body[newcomer_id] == 0.0,
		"guidance and first shell blast apply direct and nearby damage while a wall shields the covered target")
	battle.apply_arcane_sigil(field.arcane_direct_damage, null)
	_check(source.movement_factor(battle.clock) == 0.85 and neighbor.movement_factor(battle.clock) == 1.0,
		"slow sigil affects the direct hit and excludes shell splash")
	source.apply_arcane_slow(battle.clock + 0.1)
	_check(source.movement_factor(battle.clock + 0.36) == 0.85 and source.movement_factor(battle.clock + 0.46) == 1.0,
		"slow sigil refreshes without stacking and then expires")
	newcomer.position = Vector2(998, 555)
	barriers.clock = ArcaneShell.ECHO_DELAY + 0.01
	battle.collect_bodies(player)
	field.advance(0.01, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
		battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
	weapons.advance_shells(battle, barriers, field)
	_check(is_equal_approx(field.damage_by_body[newcomer_id], 0.4) and field.damage_by_body[source_id] == 0.0
		and is_equal_approx(field.damage_by_body[neighbor_id], 0.4) and field.damage_by_body[covered_id] == 0.0 and weapons.shell.echoes.is_empty(),
		"the second shell blast can rehit a neighbor, reach a newcomer, and still respects cover and the direct target exclusion")
	neighbor.position = Vector2(1150, 500)
	covered.hp = 0.0
	newcomer.hp = 0.0
	battle.collect_bodies(player)
	battle._rebuild_grid()
	weapons.volley.ricochet = true
	arena._launch_arcane_shell(player, source.position, null)
	for i in 2:
		field.advance(0.25, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD,
			battle.collision_radii, null, Vector2.ZERO, Callable(), battle.collision_ids)
		weapons.advance_shells(battle, barriers, field)
	_check(field.shell_hits.size() == 1 and int(field.shell_profiles[0].z) == ArcaneShell.RELAY_KIND + ArcaneShell.FINAL - 1
		and is_equal_approx(field.damage_by_body[neighbor_id], 1.3) and is_zero_approx(field.arcane_direct_damage[neighbor_id]),
		"the ricochet shell keeps its tier and damage factor and cannot apply direct-only sigil")
	field.clear()
	field.advance(0.01, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD)
	weapons.volley.slow_sigil = true
	weapons.trace_arcane_beam(player, Vector2.RIGHT, 360.0, 6.0, 11.0, battle, barriers, field, {}, {})
	source.slowed_until = -INF
	source.support.shield = 12.0
	source.support.shield_until = battle.clock + 1.0
	battle.apply_arcane_sigil(field.arcane_direct_damage, null)
	_check(source.movement_factor(battle.clock) == 1.0, "a completely absorbed original beam does not apply the slow sigil")
	source.support.shield = 0.0
	battle.apply_arcane_sigil(field.arcane_direct_damage, null)
	_check(source.movement_factor(battle.clock) == 0.85, "original beam contact contributes to the same slow sigil")

func _test_arcane_tracking(arena: Node2D, field: BulletField) -> void:
	_reset_royal_fixture(arena)
	var caster := Vector2(80, 100)
	var muzzle := Vector2(130, 100)
	var cursor := Vector2(560, 112)
	var front := CombatTarget.new()
	front.team = 1
	front.hp = 30.0
	front.position = Vector2(365, 110)
	var rear := CombatTarget.new()
	rear.team = 1
	rear.hp = 30.0
	rear.position = Vector2(560, 112)
	var ally := CombatTarget.new()
	ally.hp = 30.0
	ally.position = cursor
	var targets: Array[CombatTarget] = [ally, front, rear]
	var portals := PackedVector2Array([muzzle])
	var barriers := BarrierSystem.new()
	var adjacent := rear.position + Vector2(36, -28)
	_check(ArcaneTargeting.pick(cursor, targets) == rear,
		"the unit under the cursor wins over a front-line enemy and allies are ignored")
	_check(ArcaneTargeting.pick(adjacent, targets) == rear and adjacent.distance_to(rear.position) > rear.hit_radius,
		"aiming at empty ground next to the rear unit selects it over the front line")
	var blank := Vector2(-500, 100)
	_check(ArcaneTargeting.pick(blank, targets) == front,
		"aiming in the opposite direction still selects a target by cursor distance")
	_check(ArcaneTargeting.pick(Vector2(510, 110), targets) == rear,
		"an in-flight bolt can reuse the nearest-target rule with its own position")
	var wide := CombatTarget.new()
	wide.team = 1
	wide.hp = 30.0
	wide.hit_radius = 40.0
	wide.position = Vector2(635, 112)
	var sizes: Array[CombatTarget] = [rear, wide]
	_check(ArcaneTargeting.pick(Vector2(590, 112), sizes) == wide, "the closest hitbox edge beats a nearer center")
	wide.position = Vector2(580, 112)
	_check(ArcaneTargeting.pick(Vector2(564, 112), sizes) == rear, "overlapping hitboxes break ties by center distance")

	barriers.cast_ward(1, Vector2(445, 112), Vector2(150, 112))
	_check(ArcaneTargeting.pick(adjacent, targets) == rear, "cover does not steal the cursor's chosen target")
	var ward := barriers.walls[0]
	var initial_hp := ward.hp
	var wall_bounds := Rect2(0, 0, 1000, 1000)
	field.clear()
	field.spawn_guided(muzzle, muzzle.direction_to(rear.position) * 1280.0, 0, 11.0, 0.8, BattleWeapons.PLAYER_BOLT, rear, 0.0)
	var protected_damage := 0.0
	for frame in 34:
		barriers.clock = frame / 60.0
		var hits := field.advance(1.0 / 60.0, barriers, PackedVector2Array([caster, rear.position]), false,
			PackedVector4Array([Vector4.ZERO, Vector4(1, 0, 0, 0)]), wall_bounds, wall_bounds)
		protected_damage += hits.y
	_check(protected_damage == 0.0 and ward.hp < initial_hp, "the locked shot still strikes the intervening ward")

	rear.position = Vector2(1500, 112)
	_check(ArcaneTargeting.pick(rear.position, targets, caster, BattleWeapons.VOLLEY_REACH, true) == front,
		"all arcane types prefer the closest eligible target within their shared range")
	front.hp = 0.0
	_check(ArcaneTargeting.pick(rear.position, targets, caster, BattleWeapons.VOLLEY_REACH, true) == null,
		"a target beyond the shared range is not acquired")
	var long_life := ArcaneTargeting.guided_lifetime(muzzle, rear.position, 1280.0, BattalionBattle.FIELD)
	_check(long_life * 1280.0 > muzzle.distance_to(rear.position),
		"the guided flight budget is long enough to reach far targets")

	var beam := ArcaneBeam.new()
	var initial_aim := rear.position
	beam.start(ArcaneBeam.FINAL, caster, cursor, portals, 0.0, BattleWeapons.VOLLEY_REACH, PackedVector2Array([initial_aim]))
	rear.position += Vector2(0, 60)
	_check(beam._axes[0].is_equal_approx(muzzle.direction_to(initial_aim))
		and not beam._axes[0].is_equal_approx(muzzle.direction_to(rear.position)),
		"beam auto tracking locks the launch angle and does not follow after firing")

	barriers = BarrierSystem.new()
	var launch := Vector2(100, 100)
	rear.position = Vector2(250, 142)
	var units := PackedVector4Array([Vector4.ZERO, Vector4(1, 0, 0, 0)])
	var health := PackedFloat32Array([14, 11])
	var bodies := PackedVector2Array([Vector2(-800, -800), rear.position])
	var damage := 0.0
	for guided in [false, true]:
		field.clear()
		if guided:
			field.spawn_guided(launch, Vector2.RIGHT * 580.0, 0, 11.0, 0.7, BattleWeapons.PLAYER_BOLT, rear, 0.0)
		else:
			field.spawn(launch, Vector2.RIGHT * 580.0, 0, 11.0, 0.7, BattleWeapons.PLAYER_BOLT)
		var total := 0.0
		for frame in 35:
			barriers.clock = frame / 60.0
			field.advance(1.0 / 60.0, barriers, bodies, false, units, Rect2(0, 0, 1000, 1000), Rect2(0, 0, 1000, 1000), health)
			total += field.damage_by_body[1]
		if guided:
			damage = total
		else:
			_check(total == 0.0, "the identical unguided shot misses the off-axis target")
	_check(damage == 11.0, "native flight steering lands the guided shot on the selected target")
	field.clear()
	barriers.clock = 0.0
	rear.position = Vector2(1500, 100)
	bodies[1] = rear.position
	var far_bounds := Rect2(0, 0, 2000, 1000)
	var far_lifetime := ArcaneTargeting.guided_lifetime(launch, rear.position, 1280.0, far_bounds)
	field.spawn_guided(launch, Vector2.RIGHT * 1280.0, 0, 11.0, far_lifetime, BattleWeapons.PLAYER_BOLT, rear, 0.0, true)
	var far_damage := 0.0
	for frame in 92:
		barriers.clock = frame / 60.0
		field.advance(1.0 / 60.0, barriers, bodies, false, units, far_bounds, far_bounds, health)
		far_damage += field.damage_by_body[1]
	_check(far_damage == 11.0, "a guided bolt actually reaches and hits a target 1400 pixels away")
	rear.position = Vector2(250, 142)
	bodies[1] = rear.position
	field.clear()
	barriers.clock = 0.0
	field.spawn_guided(launch, Vector2.RIGHT * 580.0, 0, 11.0, 0.7, BattleWeapons.PLAYER_BOLT, rear, 0.0)
	field.advance(1.0 / 60.0, barriers, bodies, false, units, Rect2(0, 0, 1000, 1000), Rect2(0, 0, 1000, 1000), health)
	rear.hp = 0.0
	var lost_damage := 0.0
	for frame in range(1, 35):
		barriers.clock = frame / 60.0
		field.advance(1.0 / 60.0, barriers, bodies, false, units, Rect2(0, 0, 1000, 1000), Rect2(0, 0, 1000, 1000), health)
		lost_damage += field.damage_by_body[1]
	_check(lost_damage == 0.0 and field._guided_targets.is_empty(), "a lost target stops guiding its existing shot")
	field.clear()
	rear.hp = 30.0
	var replacement := CombatTarget.new()
	replacement.team = 1
	replacement.hp = 30.0
	replacement.position = Vector2(280, 161)
	bodies[1] = replacement.position
	var requested: Array[int] = []
	var retarget := func(requests: Dictionary) -> Dictionary:
		requested.append(requests.size())
		var selected := {}
		for serial in requests:
			selected[serial] = [replacement, 0.7]
		return selected
	barriers.clock = 0.0
	field.spawn_guided(launch, Vector2.RIGHT * 580.0, 0, 11.0, 0.19, BattleWeapons.PLAYER_BOLT, rear, 0.0, true)
	field.advance(1.0 / 60.0, barriers, bodies, false, units, Rect2(0, 0, 1000, 1000), Rect2(0, 0, 1000, 1000), health)
	rear.hp = 0.0
	var redirected_damage := 0.0
	for frame in range(1, 40):
		barriers.clock = frame / 60.0
		field.advance(1.0 / 60.0, barriers, bodies, false, units, Rect2(0, 0, 1000, 1000),
			Rect2(0, 0, 1000, 1000), health, null, Vector2.ZERO, retarget)
		redirected_damage += field.damage_by_body[1]
	_check(requested == [1] and redirected_damage == 11.0, "a live guided shot can transfer once to a new target and extend its range")

	field.clear()
	requested.clear()
	rear.hp = 30.0
	barriers.clock = 0.0
	field.spawn_guided(launch, Vector2.RIGHT * 580.0, 0, 11.0, 0.6, BattleWeapons.PLAYER_BOLT, rear, 0.0, true)
	rear.hp = 0.0
	var bounds := Rect2(0, 0, 1000, 1000)
	field.advance(0.016, barriers, bodies, false, units, bounds, bounds, health, null, Vector2.ZERO, retarget)
	replacement.hp = 0.0
	field.advance(0.016, barriers, bodies, false, units, bounds, bounds, health, null, Vector2.ZERO, retarget)
	_check(requested == [1], "the same shot cannot retarget a second time")


func _test_volley_reach(field: BulletField) -> void:
	var caster := Vector2(500, 500)
	var muzzle := caster - Vector2(255, 0)
	var direction := Vector2.RIGHT
	for speed in [1280.0, 1450.0, 1650.0]:
		var lifetime := BattleWeapons.volley_lifetime(caster, muzzle, direction, speed)
		var endpoint: Vector2 = muzzle + direction * speed * lifetime
		_check(is_equal_approx(endpoint.distance_to(caster), 1000.0), "faster bolts and rear circles retain the same player-centered range")
		for target_x in [1460.0, 1530.0]:
			field.clear()
			field.spawn(muzzle, direction * speed, 0, 11.0, lifetime, BattleWeapons.PLAYER_BOLT)
			var hits := field.advance(1.1, BarrierSystem.new(), PackedVector2Array([caster, Vector2(target_x, 500)]), false)
			_check((hits.y > 0.0) == (target_x < endpoint.x), "actual projectile stops at the range boundary")
	var side := Vector2.DOWN
	var side_end := muzzle + side * 1280.0 * BattleWeapons.volley_lifetime(caster, muzzle, side, 1280.0)
	_check(is_equal_approx(side_end.distance_to(caster), 1000.0), "sideways fire uses the same circular range")

	var circle := ArcaneVolley.range_circle(caster, BattleWeapons.VOLLEY_REACH)
	var target := CombatTarget.new()
	target.team = 1
	target.hp = 30.0
	var field_bounds := BattalionBattle.FIELD
	for kind in [BattleWeapons.PLAYER_BOLT, ArcaneShell.FIRST_KIND]:
		field.clear()
		target.position = caster + Vector2(990.0, 210.0)
		var near_edge := caster + Vector2(990.0, 0.0)
		field.spawn_guided(near_edge, Vector2.DOWN * 760.0, 0, 11.0, 2.0, kind, target, 0.0,
			false, 0, true, circle)
		var hits := field.advance(0.4, BarrierSystem.new(), PackedVector2Array([caster, target.position]), false,
			PackedVector4Array([Vector4.ZERO, Vector4(1, 0, 0, 0)]), field_bounds)
		_check(is_zero_approx(hits.y) and field.count == 0, "guided projectiles stop at the circular boundary")
		field.clear()
		target.position = caster + Vector2(950.0, 0.0)
		field.spawn_guided(muzzle, Vector2.RIGHT * 760.0, 0, 11.0, 2.0, kind, target, 0.0, false, 0, true, circle)
		hits = field.advance(1.62, BarrierSystem.new(), PackedVector2Array([caster, target.position]), false,
			PackedVector4Array([Vector4.ZERO, Vector4(1, 0, 0, 0)]), field_bounds)
		_check(hits.y == 11.0, "guided bolts and shells from a rear portal can hit a target at 950 pixels")
	field.clear()
	var replacement := CombatTarget.new()
	replacement.team = 1
	replacement.hp = 30.0
	replacement.position = caster + Vector2(500.0, 0.0)
	field.spawn_guided(caster, Vector2.RIGHT * 760.0, 0, 11.0, 0.2, BattleWeapons.PLAYER_BOLT, target, 0.0,
		true, 0, true, circle)
	target.hp = 0.0
	var requests_seen: Array[Vector3] = []
	var retarget := func(requests: Dictionary) -> Dictionary:
		var serial: int = requests.keys()[0]
		var payload: Array = requests[serial]
		requests_seen.append(payload[1])
		return {serial: [replacement, 2.0]}
	var redirected := field.advance(1.0, BarrierSystem.new(), PackedVector2Array([caster, replacement.position]), false,
		PackedVector4Array([Vector4.ZERO, Vector4(1, 0, 0, 0)]), field_bounds, field_bounds, PackedFloat32Array(),
		null, Vector2.ZERO, retarget)
	_check(requests_seen == [circle] and is_zero_approx(redirected.y) and field.count == 0,
		"retargeting keeps the fixed caster circle and does not restart the flight budget")

func _test_player_pose() -> void:
	var pose := PlayerPose.new()
	for i in 8:
		var heading := Vector2.from_angle(float(i) * PI / 4.0)
		pose.advance(1.0 / 120.0, heading * 380.0, Vector2.ZERO, false, i * 0.01)
		var idle := PlayerPose._region(i)
		_check(pose._sector == i and idle.position == Vector2(i % 4, floori(i / 4.0)) * PlayerPose.CELL,
			"each movement direction selects its own player atlas cell")
		_check(PlayerPose._region(i, true).position == idle.position + Vector2(0.0, PlayerPose.CELL * 2.0),
			"casting selects the matching facing in the casting rows")
	pose.settle()
	pose.advance(1.0 / 120.0, Vector2.LEFT * 380.0, Vector2.RIGHT * 200.0, false, 1.0)
	_check(pose._sector == 0 and pose._motion.x < 0.0, "backpedaling keeps the sprite aiming forward")
	pose.advance(1.0 / 120.0, Vector2.LEFT * FlightDash.SPEED, Vector2.RIGHT * 200.0, true, 1.01)
	pose.cast(Vector2.RIGHT * 200.0, 1.01)
	_check(pose._sector == 4 and pose._dash_blend > 0.0, "dash faces travel even if casting")
	pose.settle()
	pose.advance(1.0 / 120.0, Vector2.ZERO, Vector2.ZERO, false, 1.2)
	_check(pose._sector == 4, "idle retains the last stable direction after settling")
	pose.reset()
	_check(pose._sector == 2 and pose._dash_blend == 0.0, "a new run resets the pose")

func _test_range_defense() -> void:
	var battle := BattalionBattle.new()
	battle.cover = FormationCover.new(BarrierSystem.new(), false)
	battle._add_squad(1, BattalionBattle.Role.RANGED, Vector2(2100, 1000), Vector2.ZERO, 6)
	battle._add_squad(1, BattalionBattle.Role.RANGED, Vector2(2050, 1540), Vector2.ZERO, 6)
	var attacked := battle.squads[0]
	var far := battle.squads[1]
	var attacker := Vector2(2720, 1000)
	battle.range_defense.note_hit(battle, attacked.center, attacker)
	battle.range_defense.advance(battle)
	_check(battle.range_defense._posts.is_empty(), "one ranged hit does not change formation")
	battle.clock = 0.20
	battle.range_defense.note_hit(battle, attacked.center, attacker)
	battle.range_defense.advance(battle)
	var posts := battle.range_defense._posts
	_check(posts.size() == 6 and not posts.has(far.soldiers[0]), "repeated ranged hits only affect a nearby group")
	var left := false
	var right := false
	for soldier in attacked.soldiers:
		var offset: Vector2 = posts[soldier] - soldier.position
		left = left or offset.y < -25.0
		right = right or offset.y > 25.0
		_check(offset.length() <= 116.1, "long-range defense stays near formation")
	_check(left and right, "long-range defense opens lanes to both sides")
	var flank := attacked.soldiers[0]
	flank.position = posts[flank]
	_check(battle.range_defense.watches(flank, attacker), "a staged flank can react beyond the ordinary notice radius")
	battle.clock = 2.4
	battle.range_defense.advance(battle)
	_check(battle.range_defense._posts.is_empty() and not battle.range_defense.watches(flank, attacker), "formation recovers after fire stops")

func _test_external_healing(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
	var battle: BattalionBattle = arena.battle
	var squad := battle.squads[14]
	var player: CombatTarget = arena.player_target
	player.position = Vector2(550, 500)
	player.hp = 9.2
	battle.player_target = player
	var spells: BattleSpells = arena.spells
	_check(spells.summon(Vector2(550, 570), 0.0, BattalionBattle.FIELD, battle.cover), "golem summons in the cleric fixture")
	var old_golem := spells.golem_target
	spells.hp = 36.0
	for index in squad.soldiers.size():
		squad.soldiers[index].position = Vector2(435, 500 + index * 30)
	var injured := squad.soldiers[2]
	injured.hp = 1.6
	battle.clerics.advance(battle, squad)
	_check(battle.clerics.reservations.has(player) and battle.clerics.reservations.has(old_golem) and battle.clerics.reservations.has(injured), "three separate clerics can treat player, golem and an injured cleric")
	battle.clock = 0.9
	battle.clerics.advance(battle, squad)
	_check(arena.player_hp > 9.2 and spells.hp > 36.0 and injured.hp > 1.6, "healing reaches the authoritative HP for each target")
	battle.release_player()
	_check(not battle.clerics.reservations.has(player), "player departure detaches the heal reservation")
	battle.advance(0.0, arena.bullets, player.position, null, player.hp, Vector2.ZERO, player)
	spells.ready[2] = 0.0
	_check(spells.summon(Vector2(590, 585), battle.clock, BattalionBattle.FIELD, battle.cover), "replacement golem summons")
	battle.advance(0.0, arena.bullets, player.position, null, player.hp, Vector2.ZERO, player)
	_check(not old_golem.active and not battle.clerics.reservations.has(old_golem) and spells.hp == BattleSpells.GOLEM_HP, "summoning replaces the patient identity without stale healing")
	for soldier in squad.soldiers:
		battle.clerics.clear_treatment(battle, soldier)
		soldier.hp = soldier.max_hp
		soldier.heal_ready = 0.0
		soldier.heal_plan_at = 0.0
	player.hp = player.max_hp
	injured.hp = 1.6
	for soldier in squad.soldiers:
		if soldier != injured:
			soldier.heal_ready = INF
	battle.clerics.advance(battle, squad)
	_check(injured.heal_patient == injured, "a cleric can heal itself when its own beam is ready")
	var boss_battle := BattalionBattle.new()
	boss_battle.setup(false)
	var enemy_clerics := boss_battle.squads[15]
	var boss := FieldBoss.new(Vector2(2500, 1500), 0.0)
	boss.active = true
	boss.hp = 600.0
	boss_battle.boss_target = boss
	for index in enemy_clerics.soldiers.size():
		enemy_clerics.soldiers[index].position = Vector2(2420, 1500 + index * 20)
	boss_battle.clerics.advance(boss_battle, enemy_clerics)
	boss_battle.clock += 1.0
	boss_battle.clerics.advance(boss_battle, enemy_clerics)
	_check(boss.hp > 600.0 and not boss_battle.living_targets(0).has(boss), "only same-team clerics can heal an active field boss")

func _test_flight_dash(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
	var start: Vector2 = arena.bodies[0]
	_check(not arena.dash.try_start(Vector2.ZERO, start, 0.0), "dash requires a movement direction")
	_check(arena.dash.try_start(Vector2.RIGHT, start, 0.0), "moving player starts dash")
	arena.bullets.spawn(start + Vector2(52, 0), Vector2.LEFT * 300.0, 1, 9.0, 1.0)
	for tick in 18:
		arena._physics_process(0.01)
	_check(is_equal_approx(arena.bodies[0].distance_to(start), 180.0) and arena.player_hp < arena.player_target.max_hp, "dash reaches 180 px and can be hit when crossing a projectile")
	_check(not arena.dash.try_start(Vector2.RIGHT, arena.bodies[0], arena.barriers.clock), "dash cannot be repeated while cooling down")
	var remaining: float = arena.dash.ready_at - arena.barriers.clock
	arena._clear_current_map()
	_cross_map_edge(arena)
	_check(arena.stage == BattleStage.Stage.MAP_B and is_equal_approx(arena.dash.ready_at - arena.barriers.clock, remaining - 1.0 / 120.0), "map transition preserves dash cooldown")
	arena.barriers.clock = arena.dash.ready_at
	_check(arena.dash.try_start(Vector2.UP, arena.bodies[0], arena.barriers.clock), "dash becomes ready again at the cooldown limit")

func _test_responsive_flight(arena: Node2D) -> void:
	arena._reset(false, true)
	var field: Rect2 = arena.battle.field
	var delta := 1.0 / Engine.physics_ticks_per_second
	var timings: Vector3 = arena._base_flight_inertia()
	_check(Vector3(166.66667, 200.0, 34.83333).is_equal_approx(timings), "movement comparisons match the 60 Hz flight simulation")
	arena._move_player(Vector2.RIGHT, delta, field)
	_check(arena.player_velocity.x > 0.0 and arena.player_velocity.x < arena.FLIGHT_SPEED,
		"a fresh run still starts with gradual acceleration")

	arena._set_responsive_flight(true)
	arena.player_velocity = Vector2.ZERO
	var origin: Vector2 = arena.bodies[0]
	arena._move_player(Vector2.RIGHT, delta, field)
	_check(arena.player_velocity == Vector2.RIGHT * arena.FLIGHT_SPEED
		and arena.bodies[0].is_equal_approx(origin + Vector2.RIGHT * arena.FLIGHT_SPEED * delta),
		"responsive flight reaches full speed and moves at that speed on the first tick")
	arena._move_player(Vector2.LEFT, delta, field)
	_check(arena.player_velocity == Vector2.LEFT * arena.FLIGHT_SPEED, "responsive flight reverses instantly")
	var diagonal := Vector2(1, -1).normalized()
	arena._move_player(diagonal, delta, field)
	_check(is_equal_approx(arena.player_velocity.length(), arena.FLIGHT_SPEED), "diagonal speed has the same limit")
	var stopped_at: Vector2 = arena.bodies[0]
	arena._move_player(Vector2.ZERO, delta, field)
	_check(arena.bodies[0] == stopped_at and arena.player_velocity == Vector2.ZERO, "releasing movement leaves zero drift")

	_check(arena.dash.try_start(Vector2.RIGHT, stopped_at, 0.0), "responsive flight can start a standard dash")
	arena._move_player(Vector2.LEFT, FlightDash.DURATION, field)
	_check(arena.bodies[0].is_equal_approx(stopped_at + Vector2.RIGHT * FlightDash.SPEED * FlightDash.DURATION)
		and arena.player_velocity == Vector2.LEFT * arena.FLIGHT_SPEED, "dash distance is preserved and current input is applied on its exact end tick")
	arena.dash.ready_at = 0.0
	stopped_at = arena.bodies[0]
	arena.dash.try_start(Vector2.RIGHT, stopped_at, 0.0)
	arena._move_player(Vector2.ZERO, FlightDash.DURATION + delta, field)
	_check(arena.bodies[0].is_equal_approx(stopped_at + Vector2.RIGHT * FlightDash.SPEED * FlightDash.DURATION)
		and arena.player_velocity == Vector2.ZERO, "releasing during a dash stops at the end without drift")
	arena._clear_current_map()
	arena._switch_map(BattleStage.Stage.MAP_B)
	_check(arena.stage == BattleStage.Stage.MAP_B and arena.responsive_flight, "responsive flight remains active on Map B")
	arena._switch_map(BattleStage.Stage.MAP_A)
	_check(arena.stage == BattleStage.Stage.MAP_B and arena.responsive_flight, "blocked return preserves responsive flight")
	arena._reset(false, true)
	_check(not arena.responsive_flight and not arena.upgrade_menu.responsive_flight, "a fresh run clears the responsive flight upgrade")

func _test_victory_regroup(arena: Node2D) -> void:
	arena._reset(false, true, false, false, BattleStage.Stage.MAP_B)
	var battle: BattalionBattle = arena.battle
	var guard := battle.squads[0].soldiers[0]
	guard.position += Vector2(62, 0)
	guard.velocity = Vector2.RIGHT * 140.0
	var start := guard.position
	var mage := battle.squads[5].soldiers[0]
	mage.ward_points = PackedVector2Array([mage.position, mage.position + Vector2.DOWN * 20.0])
	_kill_enemy_army(battle)
	arena._clear_current_map()
	arena._physics_process(0.10)
	_check(guard.position.x > start.x and guard.velocity.x > 0.0 and guard.velocity.x < 140.0, "victory coasts and decelerates instead of instantly freezing")
	_check(mage.ward_points.is_empty() and arena.bullets.count == 0, "victory stops pending attacks and wall casts")
	var elapsed := battle._victory_elapsed
	_cross_map_edge(arena)
	arena._physics_process(0.20)
	_check(arena.battle == battle and battle._victory_elapsed > elapsed, "blocked return keeps victory regrouping active")
	for tick in 720:
		arena._physics_process(1.0 / 60.0)
	_check(battle.squads[0].state == BattalionBattle.State.WATCH and guard.velocity == Vector2.ZERO, "the guard settles into watch with no residual movement")
	_check(guard.position.distance_to(battle.field.get_center()) < 360.0 and guard.previous == guard.position,
		"the guard regroups at the battlefield center and the final pose renders without sliding")

func _test_victory_center_gathering(arena: Node2D) -> void:
	arena._reset(false, true, false, false, BattleStage.Stage.MAP_A, true)
	arena.bodies[0] = BaseCamp.EXIT
	_stage_key(arena, KEY_G)
	var battle: BattalionBattle = arena.battle
	var legion := battle.living_targets(0).filter(func(unit: CombatTarget) -> bool: return unit is BattalionBattle.Soldier)
	var wounded := legion[1] as BattalionBattle.Soldier
	var fallen := legion[0] as BattalionBattle.Soldier
	wounded.take_damage(wounded.max_hp * 0.25, battle.clock)
	fallen.take_damage(fallen.hp, battle.clock)
	battle.squads[fallen.squad_index].count -= 1
	battle.counts.x -= 1
	_kill_enemy_army(battle)
	arena._clear_current_map()
	_check(wounded.hp == wounded.max_hp and wounded.victory_healed_at == battle.clock
		and fallen.hp == fallen.max_hp and not fallen.active and arena.maps[0].survival_gold == 5,
		"victory heals existing wounded units, revives fallen units and retains the pre-revival score")
	var center := battle.field.get_center()
	for tick in 600:
		arena._physics_process(1.0 / 60.0)
	_check(legion.all(func(unit: CombatTarget) -> bool:
		return (unit.active and unit.position.distance_to(center) < 175.0
			and (unit as BattalionBattle.Soldier).velocity == Vector2.ZERO)),
		"the entire revived legion settles into a compact gathering at the map center")
	var giant := legion.filter(func(unit: CombatTarget) -> bool:
		return (unit as BattalionBattle.Soldier).field_role == BattalionBattle.Role.GIANT_SKELETON)[0] as BattalionBattle.Soldier
	var archer := legion.filter(func(unit: CombatTarget) -> bool:
		return (unit as BattalionBattle.Soldier).field_role == BattalionBattle.Role.RANGED)[0] as BattalionBattle.Soldier
	_check(giant.position.x > archer.position.x and giant.skeleton.facing == Vector2.RIGHT and battle._victory_routes.is_empty(),
		"the giant leads the assembled legion and faces the exit")
	var gathered := giant.position
	arena.bodies[0] = center + Vector2(360, 230)
	for tick in 60:
		arena._physics_process(1.0 / 60.0)
	_check(giant.position == gathered, "the gathered legion holds its position when the player leaves")

func _test_player_response(field: BulletField) -> void:
	var barriers := BarrierSystem.new()
	var battle := BattalionBattle.new()
	battle.spells = BattleSpells.new()
	battle.cover = FormationCover.new(barriers, false)
	battle._add_squad(1, BattalionBattle.Role.RANGED, Vector2(500, 500), Vector2.ZERO, 8)
	battle._add_squad(1, BattalionBattle.Role.MAGE, Vector2(500, 540), Vector2.ZERO, 4)
	var archers := battle.squads[0]
	var flank := Vector2(860, 500)
	var front := Vector2(130, 500)
	battle.rear_response.plan(battle, front)
	_check(battle.rear_response._pending.is_empty(), "distant frontal approach does not distract the front")
	battle.clock = 0.11
	battle.rear_response.plan(battle, flank)
	battle.clock = 0.27
	battle.rear_response.plan(battle, flank)
	_check(battle.rear_response._pending.is_empty(), "a short outer-range flyby does not trigger the rear")
	battle.clock = 0.44
	battle.rear_response.plan(battle, flank)
	_check(battle.rear_response._pending.size() > 6 and archers.facing == Vector2.LEFT, "every eligible ranged soldier reacts without turning the formation")
	var launch_times := {}
	for unit in battle.rear_response._pending:
		launch_times[unit.response_fire_at] = true
	_check(launch_times.size() > 6, "individual shot times are staggered")
	field.clear()
	battle.clock = 1.40
	battle.rear_response.release(battle, flank, field)
	battle.collect_bodies(flank)
	var hits := field.advance(0.75, barriers, battle.collision_positions, false, battle.collision_units, BattalionBattle.FIELD, BattalionBattle.FIELD, battle.collision_radii)
	_check(hits.x > 0 and battle.rear_response._pending.is_empty(), "individual responders launch live projectiles")
	var archer := archers.soldiers[0]
	var flash := archer.shot_flash_until
	battle._fire_volley(archers, flank, field)
	_check(archer.shot_flash_until == flash and archer.shot_ready_at > battle.clock, "switching back to squad fire retains attack recovery")
	battle.clock = 4.0
	battle.rear_response.cancel()
	battle.rear_response.note_attack(battle.clock, archers.center)
	battle.rear_response.plan(battle, flank)
	_check(not battle.rear_response._pending.is_empty(), "local player damage bypasses the outer detection delay")
	_check(battle.spells.summon(archers.center, battle.clock, BattalionBattle.FIELD, battle.cover), "golem can divert a nearby squad")
	battle.clock = 4.15
	battle._update_rear_lure()
	battle.rear_response.plan(battle, flank)
	_check(not archer.responding and not battle.rear_response._pending.is_empty(), "golem redirects its chosen squad while other shooters keep responding")
	battle.rear_response.cancel()
	battle.spells.hp = 0.0
	battle.clock = 5.0
	battle.rear_response.plan(battle, Vector2(670, 500))
	_check(battle.rear_response._pending.size() == 12, "all visible nearby shooters respond immediately")
	battle.clock = 5.15
	battle.rear_response.plan(battle, Vector2(1400, 1500))
	_check(battle.rear_response._pending.is_empty(), "uncommitted responders drop a target that leaves their reach")
	field.clear()

func _test_boss_response_readability() -> void:
	var battle := BattalionBattle.new()
	battle.setup(false, BarrierSystem.new(), BattleSpells.new(), true)
	var player := battle.squads[13].center + Vector2(165, 0)
	var boss := FieldBoss.new(player + Vector2(-300, 0), 0.0)
	boss.active = true
	boss.pattern = FieldBoss.Pattern.CHARGE
	boss.aiming = true
	boss.charge_start = player + Vector2(-300, 0)
	boss.charge_end = player + Vector2(220, 0)
	battle.rear_response.plan(battle, player, boss)
	_check(battle.rear_response._pending.is_empty(), "dangerous boss charge defers new rear aim")
	boss.aiming = false
	battle.clock = 0.12
	battle.rear_response.plan(battle, player, boss)
	_check(battle.rear_response._pending.size() > 6, "Map B uses full individual pressure outside the charge window")

func _test_rear_sentries() -> void:
	var battle := BattalionBattle.new()
	battle.setup(false, BarrierSystem.new(), BattleSpells.new())
	_check(battle.sentries.size() == 2 and battle.counts.y == 61, "two rear guards replace two archers without changing army size")
	var squad := battle.sentries[0]
	var guard := squad.sentry
	var unit := squad.soldiers[0]
	var player := guard.post + Vector2(128, 0)
	battle.clock = 0.1
	battle._advance_sentries(0.01, player, true)
	_check(guard.state == BattleSentry.State.AIM and not battle.sentries[1].sentry.engaged(), "one guard telegraphs a lunge while the other stays at its post")
	var fixed_tip := guard._dash_end
	for tick in 50:
		battle.clock += 0.02
		battle._advance_sentries(0.02, player + Vector2(0, -66), true)
		if guard.state == BattleSentry.State.RETURN:
			break
	_check(guard._dash_end == fixed_tip and battle.charge_damage == 0.0, "sidestepping a locked lunge avoids damage")
	for tick in 105:
		battle.clock += 0.02
		battle._advance_sentries(0.02, Vector2(3080, 300), true)
	_check(guard.state == BattleSentry.State.HOLD and unit.position.distance_to(guard.post) < 18.0, "rear guard breaks pursuit and returns to its post")
	for tick in 55:
		battle.clock += 0.02
		battle._advance_sentries(0.02, player, true)
		if battle.charge_damage > 0.0:
			break
	_check(battle.charge_damage == BattleSentry.DAMAGE, "a player holding position takes one hit from the lunge")

func _test_predictive_fire(field: BulletField) -> void:
	var barriers := BarrierSystem.new()
	var target := Vector2(610, 500)
	var motion := Vector2.DOWN * 380.0
	for mage in [false, true]:
		for turn in [false, true]:
			var battle := BattalionBattle.new()
			var soldier := BattalionBattle.Soldier.new()
			soldier.position = Vector2(400, 475)
			soldier.hp = 40.0
			soldier.team = 1
			var plan := SoldierFire.AimPlan.new()
			var warning := VolleyWarning.new(1, soldier.position, 0.4, SoldierFire.lifetime(mage))
			var candidates: Array[BattalionBattle.Soldier] = [soldier]
			battle._player_velocity = motion
			battle.clock = 0.11
			SoldierFire.update_plan(battle, plan, warning, candidates, target, mage, false)
			var preview := plan.shots[0].aim
			battle.clock = 0.22
			var player_at_lock := target + motion * 0.11
			SoldierFire.update_plan(battle, plan, warning, candidates, player_at_lock, mage, false)
			var locked := warning.rays.duplicate()
			var lead := plan.shots[0].aim
			_check(plan.committed and lead.y > player_at_lock.y + 100.0 and preview.is_equal_approx(lead), "constant motion produces a forward intercept accounting for wind-up and travel")
			var next_velocity := Vector2.UP * 380.0 if turn else motion
			var player_at_release := player_at_lock + next_velocity * 0.18
			battle.clock = 0.4
			battle._player_velocity = next_velocity
			SoldierFire.update_plan(battle, plan, warning, candidates, player_at_release, mage, false)
			field.clear()
			SoldierFire.launch_plan(battle, plan, warning, mage, field)
			_check(warning.rays == locked and plan.shots[0].aim == lead, "committed direction, warning rays and actual launch are identical after a turn")
			var damage := 0.0
			for tick in range(1, 120):
				var player := player_at_release + next_velocity * (tick / 120.0)
				var hits := field.advance(1.0 / 120.0, barriers, PackedVector2Array([player, Vector2(1800, 1000)]), false)
				damage += hits.x
			_check((damage == 0.0) == turn, "lead fire hits straight flight but misses a turn after lock")
	var siege_cover := FormationCover.new(barriers, false)
	siege_cover.ruins.append(barriers.add_ruin(Vector2(520, 420), Vector2(520, 940)))
	var shooter := BattalionBattle.Soldier.new()
	shooter.position = Vector2(400, 475)
	_check(SoldierFire.predict(shooter, target, motion, 0.2, false, siege_cover) == null, "predicted fire cancels when terrain blocks the trajectory")
	_check(AimPrediction.intercept(Vector2.ZERO, Vector2(300, 0), Vector2.RIGHT * 800.0, 710.0, 0.2, 1.15, 20.0) == Vector2.INF, "unreachable moving target does not produce an aim point")
	var bounded := AimPrediction.intercept(Vector2(400, 475), Vector2(720, 480), Vector2(380, 45), 710.0, 0.2, 1.15, 20.0, Rect2(0, 0, 800, 800))
	_check(bounded.x == 800.0 and bounded.y > 490.0, "a target that reaches the wall is led along its remaining movement")
	var ordinary := BattalionBattle.new()
	var regular := BattalionBattle.Squad.new()
	regular.team = 1
	regular.role = BattalionBattle.Role.RANGED
	regular.soldiers.append(shooter)
	regular.volley_at = 0.6
	shooter.hp = 43.0
	ordinary.squads.append(regular)
	ordinary._player_velocity = motion
	ordinary._advance_player_volley(regular, target, field)
	var previous := regular.player_aim.shots[0].aim
	ordinary.clock = 0.15
	ordinary._player_velocity = Vector2.UP * 380.0
	ordinary._advance_player_volley(regular, target, field)
	_check(regular.player_aim.shots[0].aim.y < previous.y, "ordinary targeting follows changed motion before the lock")
	var previous_warning := regular.volley_warning
	ordinary.invalidate_player_aim()
	_check(previous_warning.cancelled and regular.player_aim == null and shooter.lead_aim == Vector2.INF, "discontinuous movement invalidates old warning and aiming state")

func _test_knight_common_targets() -> void:
	var battle := BattalionBattle.new()
	var spells := BattleSpells.new()
	battle.setup(false, BarrierSystem.new(), spells)
	_kill_enemy_army(battle)
	var guard := battle.squads[7].soldiers[0]
	guard.hp = guard.max_hp
	guard.position = Vector2(2180, 950)
	guard.guard_facing = Vector2.LEFT
	var order := battle.knights[0]
	var unit := order.soldiers[0]
	unit.position = guard.position - Vector2(200, 0)
	for tick in 180:
		battle.clock += 1.0 / 60.0
		order.knight.advance(battle, order, 1.0 / 60.0, null)
		if guard.hp < guard.max_hp:
			break
	_check(is_equal_approx(guard.max_hp - guard.hp, BattleKnight.SLASH_POWER * (1.0 - BattalionBattle.SHIELD_REDUCTION)), "knight strikes an isolated frontal shield and respects its reduction")
	var hostile := battle.knights[1]
	var attacker := hostile.soldiers[0]
	attacker.hp = attacker.max_hp
	attacker.position = Vector2(2800, 1600)
	var player := CombatTarget.new()
	player.position = attacker.position + Vector2(45, 0)
	player.hp = 100.0
	battle.player_target = player
	hostile.knight.advance(battle, hostile, 0.01, null)
	battle.clock = hostile.knight.swing_end()
	hostile.knight.advance(battle, hostile, 0.01, null)
	_check(hostile.knight.target == player and battle.charge_damage == BattleKnight.SLASH_POWER, "hostile knight can strike a nearby player")
	battle.release_player()
	_check(spells.summon(attacker.position + Vector2(45, 0), battle.clock, BattalionBattle.FIELD, battle.cover), "golem summons by enemy knight")
	battle.clock += 2.0
	hostile.knight.advance(battle, hostile, 0.01, null)
	battle.clock = hostile.knight.swing_end()
	hostile.knight.advance(battle, hostile, 0.01, null)
	_check(spells.hp == BattleSpells.GOLEM_HP - BattleKnight.SLASH_POWER, "hostile knight can strike the golem")

func _test_knight_dodge(field: BulletField) -> void:
	for team in [0, 1]:
		field.clear()
		var battle := BattalionBattle.new()
		var barriers := BarrierSystem.new()
		battle.cover = FormationCover.new(barriers, false)
		var start := Vector2(800.0, 650.0)
		battle._add_squad(team, BattalionBattle.Role.KNIGHT, start, Vector2.ZERO, 1)
		var squad := battle.squads[0]
		var knight := squad.knight
		var unit := squad.soldiers[0]
		var away_player := Vector2(250, 230)
		battle.clock = 1.0
		knight._begin(BattleKnight.Attack.SLASH, start, Vector2.RIGHT, battle.clock)
		field.spawn(start - Vector2.RIGHT * 97.0, Vector2.RIGHT * 720.0, 1 - team, 4.8, 1.0)
		var dt := 1.0 / 60.0
		for i in 15:
			battle.clock += dt
			knight.advance(battle, squad, dt, null, field)
			battle.collect_bodies(away_player)
			field.advance(dt, barriers, battle.collision_positions, false, battle.collision_units, battle.field,
				battle.field, battle.collision_radii, null, away_player, Callable(), battle.collision_ids)
			battle.apply_damage(field.damage_by_body, 0.0, away_player)
		var landing := unit.position
		_check(is_equal_approx(knight.dodge.ready_at, knight.dodge.started_at + 2.0),
			"the dodge starts a two second cooldown on successful evasions")
		_check(knight.attack == BattleKnight.Attack.NONE and unit.hp == 96.0 and start.distance_to(landing) > 30.0
			and start.distance_to(landing) <= KnightDodge.REACH, "both factions dodge the live projectile within 150px and interrupt attack windup")

		field.clear()
		var ready := knight.dodge.ready_at
		field.spawn(landing - Vector2.RIGHT * 97.0, Vector2.RIGHT * 720.0, 1 - team, 4.8, 1.0)
		for i in 15:
			battle.clock += dt
			knight.advance(battle, squad, dt, null, field)
			battle.collect_bodies(away_player)
			field.advance(dt, barriers, battle.collision_positions, false, battle.collision_units, battle.field,
				battle.field, battle.collision_radii, null, away_player, Callable(), battle.collision_ids)
			battle.apply_damage(field.damage_by_body, 0.0, away_player)
		_check(is_equal_approx(unit.hp, 91.2) and knight.dodge.ready_at == ready, "a follow-up during cooldown can hit the knight")

		battle.clock = ready
		field.clear()
		var wall_point := landing - Vector2.RIGHT * 47.0
		barriers.add_ruin(wall_point - Vector2(0, 28), wall_point + Vector2(0, 28))
		field.spawn(landing - Vector2.RIGHT * 97.0, Vector2.RIGHT * 720.0, 1 - team, 24.0, 1.0)
		_check(not knight.dodge.try_start(battle, unit, field, null) and knight.dodge.ready_at == ready,
			"an intervening wall prevents needless evasions without spending cooldown")
		field.clear()
		field.spawn(landing - Vector2.RIGHT * 10.0, Vector2.RIGHT * 720.0, 1 - team, 24.0, 1.0)
		_check(not knight.dodge.try_start(battle, unit, field, null) and knight.dodge.ready_at == ready,
			"an already unavoidable contact cannot spend the dodge")

		field.clear()
		var corners := PackedVector2Array([landing + Vector2(-44, -44), landing + Vector2(44, -44),
			landing + Vector2(44, 44), landing + Vector2(-44, 44)])
		for i in corners.size():
			battle.cover.ruins.append(barriers.add_ruin(corners[i], corners[(i + 1) % corners.size()]))
		field.spawn(landing - Vector2.RIGHT * 37.0, Vector2.RIGHT * 720.0, 1 - team, 24.0, 1.0)
		_check(not knight.dodge.try_start(battle, unit, field, null) and knight.dodge.ready_at == ready,
			"trapped knights cannot dodge through terrain and retain the cooldown")
	field.clear()

func _test_knight_weapon_contact() -> void:
	var battle := BattalionBattle.new()
	battle.setup(false)
	var order := battle.knights[0]
	var attacker := order.soldiers[0]
	var knight := order.knight
	var victims := battle.squads[9].soldiers
	for roster in battle.squads:
		if roster.team == 1:
			for enemy in roster.soldiers:
				enemy.hp = 0.0
	var origin := Vector2(1510, 455)
	attacker.position = origin
	var escaped := victims[0]
	var touched := victims[1]
	escaped.hp = escaped.max_hp
	touched.hp = touched.max_hp
	escaped.position = origin + Vector2(36, 0)
	touched.position = origin + Vector2(62, 0)
	knight.target = escaped
	knight._begin(BattleKnight.Attack.SLASH, origin, Vector2.RIGHT, 0.0)
	battle.clock = knight.attack_resolves - 0.01
	knight.advance(battle, order, 0.0, null)
	_check(touched.hp == touched.max_hp, "the sword windup deals no damage")
	escaped.position = origin + Vector2(115, 0)
	battle.clock = knight.swing_end()
	knight.advance(battle, order, 0.0, null)
	_check(escaped.hp == escaped.max_hp and touched.hp == touched.max_hp - BattleKnight.SLASH_POWER,
		"a slash follows the blade and catches a different archer by the edge of its hit circle")
	_check(battle.melee_impacts.size() == 1 and battle.melee_blocks[0] == 0, "the actual sword contact emits a single hit effect")

	var guard := battle.squads[7].soldiers[0]
	guard.hp = guard.max_hp
	guard.position = origin + Vector2(35, 0)
	guard.guard_facing = Vector2.LEFT
	touched.hp = touched.max_hp
	touched.position = origin + Vector2(60, 0)
	knight._begin(BattleKnight.Attack.SLASH, origin, Vector2.RIGHT, 2.0)
	battle.clock = knight.swing_end()
	knight.advance(battle, order, 0.0, null)
	_check(touched.hp == touched.max_hp and is_equal_approx(guard.hp, guard.max_hp - BattleKnight.SLASH_POWER * (1.0 - BattalionBattle.SHIELD_REDUCTION))
		and battle.melee_blocks[-1] == 1, "the first contacted shield protects the archer and emits guard sparks")

	guard.hp = 0.0
	var wall := battle.cover.barriers.add_ruin(origin + Vector2(37, -65), origin + Vector2(37, 65))
	battle.cover.ruins.append(wall)
	knight._begin(BattleKnight.Attack.SLASH, origin, Vector2.RIGHT, 4.0)
	battle.clock = knight.swing_end()
	knight.advance(battle, order, 0.0, null)
	_check(touched.hp == touched.max_hp and battle.melee_impacts.size() == 2, "a wall clips the blade and prevents contact damage and sparks behind it")

	battle.cover.ruins.erase(wall)
	escaped.hp = escaped.max_hp
	escaped.position = origin + Vector2(0, -75)
	touched.position = origin + Vector2(-75, 0)
	knight._begin(BattleKnight.Attack.WHIRL, origin, Vector2.RIGHT, 6.0)
	for tick in 36:
		battle.clock = knight.attack_resolves + tick / 120.0
		knight.advance(battle, order, 1.0 / 120.0, null)
	_check(escaped.hp == escaped.max_hp - BattleKnight.WHIRL_POWER and touched.hp == touched.max_hp - BattleKnight.WHIRL_POWER,
		"the spinning blade visits both sides and hits each archer exactly once")

func _kill_enemy_army(battle: BattalionBattle) -> void:
	for squad in battle.squads:
		if squad.team == 1:
			for soldier in squad.soldiers:
				soldier.hp = 0.0

func _cross_map_edge(arena: Node2D, offset_y := 0.0) -> void:
	var direction := 1.0 if arena.stage == BattleStage.Stage.MAP_A else -1.0
	var link := BattleStage.link_center(arena.stage, arena.battle.field)
	arena.bodies[0] = link + Vector2(-direction, offset_y)
	arena.player_velocity = Vector2.RIGHT * direction * 380.0
	arena._physics_process(1.0 / 120.0)

func _stage_key(arena: Node2D, key: Key) -> void:
	var press := InputEventKey.new()
	press.physical_keycode = key
	press.pressed = true
	arena._input(press)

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
		battle.collect_bodies(Vector2(1600, 1400))
		var no_damage := PackedFloat32Array()
		no_damage.resize(battle.collision_positions.size())
		battle.apply_damage(no_damage, 0.0, Vector2(1600, 1400))
		var moving := survivors.soldiers[0]
		var retreat_start := moving.position
		var fired := false
		for tick in 420:
			battle.advance(1.0 / 60.0, field, Vector2(1600, 1400))
			fired = fired or moving.shot_flash_until > battle.clock
		_check(moving.personal_fallback == Vector2.INF and (moving.position - retreat_start).dot(direction) > 55.0
			and moving.position.distance_to(retreat_start) < 230.0, "on both teams an exposed archer retreats to a local post without running across the map")
		_check(fired, "a retreating individual archer can still fire")
		field.clear()

func _test_corner_retreat(field: BulletField) -> void:
	var battle := BattalionBattle.new()
	battle.setup(false)
	var order := battle.squads[2]
	var archer := order.soldiers[0]
	var guard := battle.squads[0].soldiers[0]
	var attacker := battle.squads[7].soldiers[0]
	var enemy_archer := battle.squads[9].soldiers[0]
	for squad in battle.squads:
		for unit in squad.soldiers:
			if unit != archer and unit != guard and unit != attacker:
				unit.hp = 0.0
	var corner := battle.field.end - Vector2(36, 36)
	guard.position = corner
	attacker.position = corner + Vector2.LEFT * 70.0
	archer.position = corner + Vector2.LEFT * 120.0
	battle.individual.prepare(battle, Vector2.ZERO, 0.0)
	var solo_goal := battle.individual._plan_position(battle, attacker, guard)
	_check(solo_goal == attacker.position, "an isolated shield holds within guard distance instead of backpedaling")
	attacker.position = corner + Vector2.LEFT * 135.0
	enemy_archer.hp = enemy_archer.max_hp
	enemy_archer.position = attacker.position + Vector2.LEFT * 110.0
	battle.individual.prepare(battle, Vector2.ZERO, 0.0)
	var covered_goal := battle.individual._guard_post(battle, attacker, Vector2.RIGHT, 70.0)
	_check(is_equal_approx(covered_goal.x, attacker.position.x - 40.0), "a shield can fall back as far as the rear soldier it is protecting allows")

	guard.hp = 0.0
	enemy_archer.hp = 0.0
	archer.position = corner
	attacker.position = corner + Vector2.LEFT * 70.0
	battle.individual.prepare(battle, Vector2.ZERO, 0.0)
	battle.rear_safety.register(func(safety: RearSafety, _clock: float) -> void:
		safety.add_pressure(attacker, attacker.position, attacker.position, 105.0)
	)
	var fired := false
	for tick in 150:
		var step := 1.0 / 60.0
		battle.clock += step
		attacker.position = battle._within_field(archer.position + Vector2.LEFT * 70.0)
		battle._refresh_rear_pressure()
		battle.individual.advance(battle, order, archer, step, field)
		fired = fired or archer.shot_flash_until > battle.clock
	_check(archer.position.y < corner.y - 160.0 and archer.position.x < battle.field.end.x - 30.0,
		"a pressured archer takes the inward flank and keeps escaping past 90 pixels and 1.5 seconds: %s -> %s" % [corner, archer.position])
	_check(fired, "a clear lane lets the archer fire while taking the inward flank")
	attacker.position = archer.position + Vector2.LEFT * 480.0
	var post := archer.position
	for tick in 90:
		var step := 1.0 / 60.0
		battle.clock += step
		battle._refresh_rear_pressure()
		battle.individual.advance(battle, order, archer, step, field)
	_check(archer.close_escape_until < battle.clock and post.distance_to(archer.position) < 40.0,
		"an archer ends the escape once its pursuer is out of close range")
	field.clear()


func _test_battle_knights(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
	var battle: BattalionBattle = arena.battle
	_check(battle.knights.size() == 2 and battle.knights[0].team != battle.knights[1].team, "one knight per army")
	# Rear troops retreat and counterfire before the knights close to melee range.
	for tick in 1200:
		arena.player_hp = 100.0
		arena._physics_process(1.0 / 60.0)
		if tick == 119:
			_check(battle.knights[0].soldiers[0].position.y < 1000 and battle.knights[1].soldiers[0].position.y > 1000, "knights approach by opposite flanks")
	for squad in battle.knights:
		_check(squad.soldiers[0].max_hp == 96.0 and squad.soldiers[0].hp > 0.0 and squad.knight.last_swing != BattleKnight.Attack.NONE, "each knight reaches the enemy rear and survives its first attacks")

	_reset_royal_fixture(arena)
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
	var first_sweep := knight.attack_resolves
	battle.clock = knight.swing_end()
	knight.advance(battle, enemy, 0.0, null)
	_check(is_equal_approx(exposed[0].hp, 1.8) and is_equal_approx(exposed[1].hp, 1.8) and exposed[2].hp == 8.6, "whirl hits each remaining enemy once and misses the escaping soldier")
	_check(is_equal_approx(knight.whirl_ready, first_sweep + 8.0), "successful whirl starts the eight-second cooldown")
	knight._begin(BattleKnight.Attack.WHIRL, unit.position, Vector2.RIGHT, battle.clock)
	battle.collect_bodies(arena.bodies[0])
	battle.hit_lightning(battle._body_owners.find(unit) + 1, battle.clock)
	battle.clock += 0.70
	knight.advance(battle, enemy, 0.0, null)
	_check(knight.attack == BattleKnight.Attack.NONE and is_equal_approx(exposed[0].hp, 1.8), "lightning cancels a knight's pending attack")
	battle.clock = unit.stun_until
	knight.advance(battle, enemy, 0.0, null)
	_check(knight.attack == BattleKnight.Attack.SLASH, "enemy knight resumes attacking when the 1.4 second stun ends")

func _test_troop_health_hover(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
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
	var outside_ally := Vector2(820.0 + ally.hit_radius + 4.0, 700.0)
	_check(arena._troop_at(outside_ally, 0.5) == null, "hover skips dead soldiers and points outside the hover radius")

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
		guards.soldiers[i].hp = 14.4
	var rear := battle.squads[9]
	var nearby := rear.soldiers[0]
	nearby.position = Vector2(1688, 1250)
	nearby.hp = 8.6
	rear.soldiers[1].position = Vector2(1810, 1250)
	rear.soldiers[1].hp = 8.6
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
		var reach := BattleKnight.SLASH_RANGE + enemy.hit_radius + BattleKnight.BLADE_RADIUS
		enemy.position = origin + squad.facing * (reach + 16.0)
		enemy.hp = enemy.max_hp
		for frame in 60:
			battle.clock += 1.0 / 60.0
			knight.advance(battle, squad, 1.0 / 60.0, null)
		_check(unit.position != origin and enemy.hp == enemy.max_hp - BattleKnight.SLASH_POWER, "both knights close a gap beyond weapon reach and land the first slash")
		var before := unit.position
		enemy.position += squad.facing * 40.0
		enemy.hp = enemy.max_hp
		for frame in 90:
			battle.clock += 1.0 / 60.0
			knight.advance(battle, squad, 1.0 / 60.0, null)
		_check(unit.position.distance_to(before) > 15.0 and enemy.hp < enemy.max_hp, "both knights close the new gap when their target moves away")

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
	_check(fighter.target == boss and unit.position.distance_to(origin) > 160.0 - BattleKnight.SLASH_RANGE - boss.hit_radius - BattleKnight.BLADE_RADIUS - 0.01 and is_equal_approx(after_first, FieldBoss.MAX_HP - expected_hit), "the allied knight approaches the boss and deals full melee damage")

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

	battle.clock = fighter.swing_end()
	fighter.advance(battle, ally, 0.0, boss)
	var health := boss.hp
	var guard_gap := Vector2.RIGHT * 48.0
	unit.position = boss.position - guard_gap
	unit.velocity = Vector2.ZERO
	battle.clock = fighter.attack_ready
	fighter.advance(battle, ally, 0.0, boss)
	_check(fighter.attack == BattleKnight.Attack.SLASH, "the knight starts a slash against a boss within range")
	var wall_center := unit.position.lerp(boss.position, 0.5)
	battle.cover.ruins.append(battle.cover.barriers.add_ruin(wall_center + Vector2.UP * 40.0, wall_center + Vector2.DOWN * 40.0))
	battle.clock = fighter.swing_end()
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
				_check(14.4 - damage > 0.0, "healthy shield survives the boss volley")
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
	_check(is_equal_approx(soldier.max_hp - soldier.hp, FieldBoss.CHARGE_DAMAGE) and is_equal_approx(BattleSpells.GOLEM_HP - spells.hp, FieldBoss.CHARGE_DAMAGE) and battle.charge_damage == FieldBoss.CHARGE_DAMAGE, "one charge damage applies to player, shield soldier and golem")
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
			battle.cover.barriers.walls[-1].hp = 40.0
		boss._release(field)
		battle.collect_bodies(Vector2(750, 1800))
		var damage := _advance_ward_fixture(field, battle, 0.1, 0.49)
		battle.clock = 0.49
		battle.cover.barriers.clock = battle.clock
		if case == "one_side" and not casters.is_empty():
			var caster: BattalionBattle.Soldier = casters[0]
			var before := caster.position
			var knight := battle.knights[1].soldiers[0]
			knight.position = before + Vector2.UP * 110.0
			knight.hp = knight.max_hp
			battle._refresh_rear_pressure()
			battle._move_soldier(mages, caster, 0.05, null)
			_check(caster.position != before and not caster.ward_points.is_empty() and caster.close_escape_until > battle.clock,
				"the retreating mage moves and keeps its impending ward cast")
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
		warning.add_ray(origin, velocity, 2.4)
		warning.released = true
		battle.wards.watch(warning)
		battle.wards.advance(battle, player, CombatTarget.PLAYER_STARTING_HP)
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
		field.spawn(origin, velocity, 1, 2.4, 1.0)
		for frame in 96:
			battle.clock += 1.0 / 120.0
			battle.cover.barriers.clock = battle.clock
			battle.wards.advance(battle, player, CombatTarget.PLAYER_STARTING_HP)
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

func _test_ward_intercepts_inside_the_outer_arc() -> void:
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
	var origin := patient.position - Vector2(58, 0)
	battle.wards.track_projectile(1, origin, Vector2.RIGHT * 100.0, 1.6, 1.0, 0.0)
	battle.wards.advance(battle)
	_check(not mage.ward_points.is_empty() and mage.ward_target.get_ref() == patient,
		"mage fits a close ward when the projectile has already entered the wider arc")
	battle.clock = WardPlanner.WINDUP
	battle.cover.barriers.clock = battle.clock
	battle.wards.advance(battle)
	var wall := battle.cover.barriers.walls[-1]
	_check(wall.ward_anchor != null and wall.ward_anchor.get_ref() == patient
		and wall.midpoint().x > origin.x + 100.0 * battle.clock
		and wall.midpoint().x < patient.position.x - patient.hit_radius,
		"close ward deploys between the live projectile and the patient's front edge")

func _test_ward_forecasts_remaining_wall_health(field: BulletField) -> void:
	for remaining_hp in [0.8, 19.2]:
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
		warning.add_ray(glancing_origin, Vector2.RIGHT * 1200.0, 1.6)
		warning.add_ray(aimed_origin, Vector2.RIGHT * 930.0, 1.6)
		warning.released = true
		battle.wards.watch(warning)
		battle.wards.advance(battle)
		var needs_reinforcement: bool = remaining_hp == 0.8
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
			_check(absf(mage.ward_ready - mage.ward_deploy_at - WardPlanner.COOLDOWN) <= 1.0 / 120.0, "only the mage who reinforces enters cooldown on the deployment tick")
		else:
			_check(mage.ward_ready == 0.0, "the original wall saves an unnecessary cast")
	field.clear()

func _test_unsupported_army(arena: Node2D) -> void:
	_reset_royal_fixture(arena)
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
