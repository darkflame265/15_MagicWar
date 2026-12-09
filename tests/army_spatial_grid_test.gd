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
	ok = ok and _compare_shared_queries(true) and _compare_shared_queries(false)
	print("PASS army spatial grid and shared query parity" if ok else "FAIL army spatial grid")
	quit(0 if ok else 1)

func _compare_shared_queries(native: bool) -> bool:
	var grid := preload("res://battlefield/army/target_query_grid.gd").new()
	grid.use_native = native
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261208
	var teams: Array[Array] = [[],[]]
	for team in 2:
		for i in 100:
			var unit := CombatTarget.new()
			unit.team = team
			unit.position = Vector2(rng.randf_range(-400,400),rng.randf_range(-400,400))
			teams[team].append(unit)
	grid.rebuild(teams)
	for sweep in 12:
		var origin := Vector2(rng.randf_range(-400,400),rng.randf_range(-400,400))
		var corner := Vector2(grid.cell(origin))*grid.CELL
		for team in 2:
			for shift in [Vector2(0.01,0.01),Vector2(159.99,159.99),Vector2(15,120),Vector2(90,35)]:
				var point: Vector2 = corner+shift
				for radius in [35.0,160.0,240.0,380.0]:
					grid.share_cell_queries = false
					var expected := grid.within(team,point,radius)
					grid.share_cell_queries = true
					if grid.within(team,point,radius) != expected:
						return false
			var moved: CombatTarget = teams[team][sweep]
			moved.position = corner+Vector2(30,30)
			grid.moved(moved)
			grid.share_cell_queries = false
			var exact := grid.within(team,corner,240.0)
			grid.share_cell_queries = true
			if grid.within(team,corner,240.0) != exact:
				return false
	if grid.shared_query_hits == 0 or grid.shared_query_misses == 0:
		return false
	var approaching := CombatTarget.new()
	approaching.team = 0
	approaching.position = Vector2(150,150)
	var edge_teams: Array[Array] = [[approaching],[]]
	grid.rebuild(edge_teams)
	if not grid.within(0,Vector2.ZERO,10.0).is_empty():
		return false
	var hits_before := grid.shared_query_hits
	approaching.position = Vector2(4,4)
	grid.moved(approaching)
	return grid.within(0,Vector2.ZERO,10.0) == [approaching] and grid.shared_query_hits == hits_before+1
