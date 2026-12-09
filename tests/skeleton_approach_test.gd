extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(-500, -500, 1500, 1000), BarrierSystem.new(), null)
	battle._add_squad(0, BattalionBattle.Role.SKELETON, Vector2.ZERO, Vector2.ZERO, 4)
	battle._add_squad(1, BattalionBattle.Role.SHIELD, Vector2(300, 0), Vector2.ZERO, 2)
	var unit := battle.squads[0].soldiers[0]
	var ally := battle.squads[0].soldiers[1]
	var far := battle.squads[0].soldiers[2]
	var pending := battle.squads[0].soldiers[3]
	unit.position = Vector2.ZERO
	ally.position = Vector2(500, 100)
	ally.skeleton._goal = Vector2(-3, 0)
	far.position = Vector2(400, 100)
	pending.position = Vector2(-4, 0)
	pending.deployment_pending = true
	var occupancy := battle.skeleton_approaches
	occupancy.prepare(battle, unit.squad_index)
	_check(is_equal_approx(occupancy.penalty(unit, Vector2.ZERO), 84.0), "nearby reservation scores across cell bounds, pending unit is excluded")
	occupancy.reserve(battle.clock, ally, Vector2(490, 100))
	_check(is_zero_approx(occupancy.penalty(unit, Vector2.ZERO)), "moving a reservation frees its old cell during the same tick")
	occupancy.reserve(battle.clock, ally, Vector2(6, 0))
	ally.hp = 0.0
	_check(is_zero_approx(occupancy.penalty(unit, Vector2.ZERO)), "dead units release occupancy even inside the same tick")

	ally.hp = ally.max_hp
	ally.position = Vector2(-40, 60)
	ally.skeleton._goal = Vector2.INF
	var enemy := battle.squads[1].soldiers[0]
	var replacement := battle.squads[1].soldiers[1]
	enemy.position = Vector2(275, 0)
	replacement.position = Vector2(450, 0)
	enemy.guard_facing = Vector2.RIGHT
	replacement.guard_facing = Vector2.RIGHT
	battle.clock = 1.0
	unit.skeleton.advance(battle, unit, 0.0)
	ally.skeleton.advance(battle, ally, 0.0)
	_check(unit.skeleton._planned_target_position == enemy.position and not ally.skeleton._planned_target_position.is_finite(),
		"first costly approach checks are staggered while both units acquire the target")
	_check(ally.skeleton._target.get_ref() == enemy and ally.skeleton._goal.is_finite(), "staggered unit can already move toward its target")
	var stored_goal := unit.skeleton._goal
	var original_target_position := enemy.position
	enemy.position -= Vector2(5, 0)
	battle.clock = unit.skeleton._next_plan + 0.001
	unit.skeleton.advance(battle, unit, 0.0)
	_check(unit.skeleton._goal == stored_goal and unit.skeleton._planned_target_position == original_target_position, "valid approaching position is reused")
	enemy.hp = 0.0
	unit.skeleton.advance(battle, unit, 0.0)
	_check(unit.skeleton._target.get_ref() == replacement and unit.skeleton._planned_target_position == replacement.position,
		"dead target triggers immediate replanning before the next scheduled check")
	var local_packet := SkeletonPose.retained_frame(unit,battle.clock)
	var point := Vector2(34,51)
	var live := SkeletonPose.live_frame(unit,point,battle.clock,0.0)
	var retained_transform: Transform2D = local_packet[0]
	retained_transform.origin += point
	var live_transform: Transform2D = live[0]
	_check(retained_transform.is_equal_approx(live_transform) and local_packet[1] == live[1],"retained pose preserves the original world transform and atlas cell")
	var previous_packet := unit.skeleton.render_packet
	_check(is_same(previous_packet,SkeletonPose.retained_frame(unit,battle.clock)),"same tick reuses retained pose")
	unit.skeleton.facing = -unit.skeleton.facing
	_check(not is_same(previous_packet,SkeletonPose.retained_frame(unit,battle.clock)),"facing change invalidates retained pose")
	print("SKELETON APPROACH FAILURES: ", failures)
	quit(failures)

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)
