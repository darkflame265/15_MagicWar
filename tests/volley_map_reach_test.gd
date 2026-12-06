extends SceneTree
var failures := 0
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1
func run() -> void:
	var arena: Node2D = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	var menu: DevelopmentMapMenu = arena._development_maps
	if menu == null:
		quit(1)
		return
	menu.preferences_path = "user://volley_reach_test_" + str(Time.get_ticks_usec()) + ".cfg"
	menu._select(DevelopmentMapMenu.Location.LORD_DUEL)
	var boss: FieldBoss = arena.field_boss
	arena.barriers.advance(0.02)
	arena._advance_battle(0.02)
	boss.stun_until = arena.barriers.clock + 100.0
	var origin := Vector2(220, 1050)
	boss.position = Vector2(2100, 480)
	boss.previous = boss.position
	arena.bodies[0] = origin
	arena.old_player = origin
	arena.player_target.position = origin
	arena.battle.collect_bodies(origin, boss, 3.0)
	check(origin.distance_to(boss.position) > BattleWeapons.VOLLEY_REACH, "test distance exceeds old range")
	check(arena._pick_arcane_lock(boss.attack_center()) == boss, "duel locks remote boss")
	check(arena.battle.collision_positions[arena.battle.boss_body] == boss.attack_center() and arena.battle.collision_radii[arena.battle.boss_body] == boss.attack_radius(), "native collision uses elevated body center and radius")
	check(boss.hit_radius == 29.0 and boss.attack_radius() == 57.0, "movement anchor radius retained")
	for guided in [false,true]:
		for kind in [ArcaneVolley.Projectile.BOLT, ArcaneVolley.Projectile.BEAM, ArcaneVolley.Projectile.SHELL]:
			arena.bullets.clear()
			arena.barriers.walls.clear()
			arena.weapons.clear_effect()
			arena.weapons.volley.auto_tracking = guided
			arena.weapons.volley.beam_rank = 1 if kind == ArcaneVolley.Projectile.BEAM else 0
			arena.weapons.volley.shell_rank = 1 if kind == ArcaneVolley.Projectile.SHELL else 0
			boss.hp = boss.max_hp
			boss.stun_until = arena.barriers.clock + 100.0
			arena._emit_arcane_portals(PackedVector2Array([origin]), boss.attack_center() + Vector2(0,-44))
			for tick in 210:
				arena.barriers.advance(1.0/60.0)
				arena._advance_battle(1.0/60.0)
				if boss.hp < boss.max_hp:
					break
			check(boss.hp < boss.max_hp, "actual remote boss hit type=%d guided=%s" % [kind, str(guided)])
	arena._start_development_map(DevelopmentMapMenu.Location.FOREST_PATH)
	var targets: Array[CombatTarget] = arena.battle.living_targets(1)
	if targets.size() >= 1:
		var target := targets[0]
		arena.bodies[0] = arena._view_bounds().get_center()
		target.position = arena.bodies[0] + Vector2(10,0)
		check(arena._arcane_lock_candidates().has(target), "visible nearby target eligible")
		target.position = arena.bodies[0] + Vector2(1100,0)
		check(not arena._arcane_lock_candidates().has(target), "far target excluded")
		arena.bodies[0] = arena._view_bounds().position
		target.position = arena.bodies[0] - Vector2(25,25)
		check(not arena._arcane_lock_candidates().has(target), "nearby offscreen target excluded")
		check(arena._retarget_arcane_bolts({1: Vector4(target.position.x,target.position.y,1280,3.0)}).get(1,[null])[0] != target, "offscreen reacquisition excluded")
	else:
		check(false, "forest target fixture available")
	DirAccess.remove_absolute(menu.preferences_path)
	arena.queue_free()
	await process_frame
	print("VOLLEY REACH FAILURES: ", failures)
	quit(int(failures > 0))
