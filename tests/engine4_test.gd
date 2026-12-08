extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
	else:
		print("PASS ",message)

func _run() -> void:
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(0,0,1000,1000),BarrierSystem.new(),null)
	battle.cover.use_empty_navigation = true
	battle._add_squad(0,BattalionBattle.Role.SKELETON,Vector2(100,100),Vector2.ZERO,4,true)
	battle._add_squad(1,BattalionBattle.Role.SHIELD,Vector2(800,100),Vector2.ZERO,2)
	var order := battle.squads[0]
	var enemy := battle.squads[1].soldiers[0]
	battle.clock = 1.0
	for i in order.soldiers.size():
		var unit := order.soldiers[i]
		unit.position = Vector2(100+i*15,100)
		unit.previous = unit.position
		unit.skeleton._target = weakref(enemy)
		unit.skeleton._next_plan = 2.0
		unit.skeleton._goal = Vector2(700,100)
		unit.skeleton.mark_native_dirty()
	battle.native_skeletons.enabled = true
	battle.native_skeletons.shadow = true
	battle.native_skeletons.resident_brains = true
	battle.native_skeletons.threaded = true
	for i in 3:
		battle.clock += 1.0/60.0
		battle.native_skeletons.begin_tick()
		_check(battle.native_skeletons.advance_squad(battle,order,1.0/60.0),"native state phase")
		battle.native_skeletons.end_tick()
	var stats: Dictionary = battle.native_skeletons.statistics()
	_check(stats["comparisons"]==12 and stats["mismatches"]==0,"resident movement shadow parity")
	_check(stats["brain_reuses"]>0 and stats["worker_runs"]>0,"resident state and dedicated worker exercised")
	# An external interrupt invalidates the native state and must upload it again.
	var unit := order.soldiers[0]
	unit.skeleton.interrupt_attack()
	unit.stun_until = battle.clock+1.0
	var uploads: int = stats["brain_uploads"]
	battle.clock += 1.0/60.0
	battle.native_skeletons.begin_tick()
	_check(battle.native_skeletons.advance_squad(battle,order,1.0/60.0),"native interrupt phase")
	battle.native_skeletons.end_tick()
	stats = battle.native_skeletons.statistics()
	_check(stats["mismatches"]==0 and stats["brain_uploads"]>uploads and unit.velocity==Vector2.ZERO,"external interrupt invalidation")
	# A real native commit must publish render pose data and not apply damage
	# twice. Target replanning is still the existing map-aware algorithm.
	battle.native_skeletons.shadow = false
	battle.native_skeletons.native_planned = true
	unit.stun_until = 0.0
	unit.skeleton._next_plan = battle.clock
	unit.skeleton.mark_native_dirty()
	battle.clock += 1.0/60.0
	battle.native_skeletons.begin_tick()
	_check(battle.native_skeletons.advance_squad(battle,order,1.0/60.0),"native continuation after planning")
	battle.native_skeletons.end_tick()
	stats = battle.native_skeletons.statistics()
	_check(stats["replans"]>0 and stats["snapshot_units"]>0,"planned phase and published pose snapshot")
	_check(unit.skeleton.native_pose_clock==battle.clock and unit.skeleton.native_pose_revision==unit.skeleton.native_revision,"published brain revision")
	print("ENGINE 4.0 FAILURES: ",failures)
	quit(failures)
