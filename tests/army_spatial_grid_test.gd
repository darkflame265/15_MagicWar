extends SceneTree

func _initialize() -> void:
	if not ClassDB.class_exists("ArmySpatialGrid"):
		push_error("ArmySpatialGrid unavailable")
		quit(1)
		return
	var grid: RefCounted = ClassDB.instantiate("ArmySpatialGrid") as RefCounted
	grid.rebuild(PackedVector2Array([Vector2(-170,0),Vector2(0,0),Vector2(160,0),Vector2(0,0)]),PackedInt32Array([0,0,0,1]))
	var ok: bool = grid.within(0,Vector2.ZERO,160.0) == PackedInt32Array([1,2])
	grid.move_index(0,Vector2(-10,0))
	ok = ok and grid.within(0,Vector2.ZERO,160.0) == PackedInt32Array([0,1,2])
	grid.move_index(2,Vector2(1000,0))
	ok = ok and grid.within(0,Vector2.ZERO,160.0) == PackedInt32Array([0,1])
	ok = ok and grid.within(1,Vector2.ZERO,1.0) == PackedInt32Array([3])
	grid.rebuild(PackedVector2Array(),PackedInt32Array())
	ok = ok and grid.within(0,Vector2.ZERO,160.0).is_empty()
	print("PASS army spatial grid" if ok else "FAIL army spatial grid")
	quit(0 if ok else 1)
