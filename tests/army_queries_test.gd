extends SceneTree

func _initialize() -> void:
	if not ClassDB.class_exists("ArmyQueries"):
		quit(1)
		return
	var query: RefCounted = ClassDB.instantiate("ArmyQueries") as RefCounted
	var scores: PackedFloat64Array = query.target_scores(Vector2.ZERO,PackedVector2Array([Vector2(10,0),Vector2(20,0),Vector2(600,0),Vector2(20,0)]),PackedInt32Array([0,2,1,4]),true,100.0)
	var ok := scores.size() == 8 and is_equal_approx(scores[0],100.0) and is_equal_approx(scores[2],220.0) and scores[4] == -1.0 and scores[6] == -1.0
	var pressure: Vector3 = query.point_pressure(Vector2(5,3),PackedVector2Array([Vector2.ZERO,Vector2(5,0)]),PackedVector2Array([Vector2(10,0),Vector2(5,0)]),PackedVector2Array([Vector2(10,0),Vector2(5,1)]))
	ok = ok and pressure.is_equal_approx(Vector3(5,0,1))
	var origins := PackedVector2Array([Vector2.ZERO,Vector2(25,0),Vector2(100,0)])
	var points := PackedVector2Array([Vector2(10,0),Vector2(-10,0),Vector2(100,0)])
	var radii := PackedFloat64Array([5,5,20])
	var choices: PackedInt32Array = query.melee_targets_batch(origins,points,radii)
	ok = ok and choices == PackedInt32Array([0,0,2])
	var candidates := PackedVector2Array([Vector2(10,0),Vector2(30,0),Vector2(70,0)])
	var occupied := PackedVector2Array([Vector2(10,0),Vector2(20,0)])
	var approach: PackedFloat64Array = query.approach_scores(Vector2.ZERO,candidates,occupied,31.0)
	ok = ok and approach.size() == 3 and is_equal_approx(approach[0],166.0) and is_equal_approx(approach[1],126.0) and is_equal_approx(approach[2],70.0)
	var motion_points := PackedVector2Array([Vector2.ZERO,Vector2(10,0),Vector2(0,10),Vector2(-5,0)])
	ok = ok and query.begin_melee_motion(motion_points,PackedInt32Array([1,1,1,0]))
	var motion: Vector2 = query.melee_motion_velocity(0,Vector2.ZERO,Vector2(100,0),150.0,1.0/60.0,34.0)
	var push := Vector2(-120,-120).limit_length(62.0)
	var expected := BattleSteering.accelerate(Vector2.ZERO,(BattleSteering.seek(Vector2.ZERO,Vector2(100,0),150.0,21.0)+push).limit_length(175.0),1150.0,1.0/60.0)
	ok = ok and motion.is_equal_approx(expected)
	query.update_melee_member(1,Vector2(100,0),true)
	motion = query.melee_motion_velocity(0,Vector2.ZERO,Vector2(100,0),150.0,1.0/60.0,34.0)
	expected = BattleSteering.accelerate(Vector2.ZERO,(BattleSteering.seek(Vector2.ZERO,Vector2(100,0),150.0,21.0)+Vector2(0,-62)).limit_length(175.0),1150.0,1.0/60.0)
	ok = ok and motion.is_equal_approx(expected)
	print("PASS army queries" if ok else "FAIL army queries")
	quit(0 if ok else 1)
