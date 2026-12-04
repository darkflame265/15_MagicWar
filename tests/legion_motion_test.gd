extends SceneTree

const STEP := 1.0 / 60.0
const EPSILON := 0.001
const SAMPLES := 7

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var solver := LegionMovement.new()
	var positions := PackedVector2Array([
		Vector2(-12, 1), Vector2(0, 1), Vector2(17, 1), Vector2(65, 0),
		Vector2(71, 3), Vector2(71, 3), Vector2(400, 120),
	])
	var velocities := PackedVector2Array([
		Vector2(20, -5), Vector2(10, 0), Vector2(-18, 6), Vector2.ZERO,
		Vector2(200, 10), Vector2(-10, 160), Vector2.ZERO,
	])
	var requests := PackedVector4Array([
		Vector4(90, 15, 150, 34), Vector4(90, 15, 150, 34), Vector4.ZERO,
		Vector4(90, 15, 100, 75), Vector4(91, 4, 150, 34), Vector4(71, 3, 150, 34), Vector4(420, 140, 150, 34),
	])
	var native_result := solver.solve(positions, velocities, requests, STEP)
	var expected := _script_velocities(positions, velocities, requests)
	if native_result.size() != expected.size():
		_fail("native solver returned the wrong number of velocities")
		return
	for index in expected.size():
		if native_result[index].distance_to(expected[index]) > EPSILON:
			_fail("native steering disagrees with reference in slot %d" % index)
			return
	if not solver.solve(positions, PackedVector2Array(), requests, STEP).is_empty():
		_fail("mismatched inputs must be rejected")
		return
	print("PASS native steering matches the reference across grid edges, overlap, and occupancy-only units")
	if not _verify_terrain_step():
		return
	if "--benchmark-legion" in OS.get_cmdline_user_args():
		for count in [500, 1000]:
			_benchmark(solver, count)
	quit()

func _verify_terrain_step() -> bool:
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(0, 0, 1200, 800), BarrierSystem.new(), null)
	battle.cover.add_footprint(PackedVector2Array([
		Vector2(400, 285), Vector2(440, 285), Vector2(440, 340), Vector2(400, 340),
	]))
	battle._add_squad(0, BattalionBattle.Role.SKELETON, Vector2(300, 320), Vector2.ZERO, 12)
	var squad := battle.squads[0]
	var soldier := squad.soldiers[0]
	soldier.position = Vector2(375, 315)
	soldier.velocity = Vector2(150, 0)
	var batch := preload("res://battlefield/army/legion_motion_batch.gd").new()
	batch.begin(squad)
	batch.request(soldier, Vector2(800, 315), 150.0, battle.clock)
	batch.finish(battle, 0.18)
	if soldier.position.x >= 400.0 or Geometry2D.is_point_in_polygon(soldier.position, battle.cover.solid_footprints[0]):
		_fail("batched integration crossed blocking terrain")
		return false
	print("PASS batched movement still uses the existing swept terrain constraints")
	return true

func _script_velocities(positions: PackedVector2Array, velocities: PackedVector2Array, requests: PackedVector4Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	result.resize(positions.size())
	for index in positions.size():
		var request := requests[index]
		if request.w <= 0.0:
			result[index] = velocities[index]
			continue
		var point := positions[index]
		var separation := Vector2.ZERO
		for other in positions:
			var offset := point - other
			var gap := offset.length()
			if gap > 0.0 and gap < request.w:
				separation += offset / gap * ((request.w - gap) * 5.0)
		var desired := BattleSteering.seek(point, Vector2(request.x, request.y), request.z, 21.0) + separation.limit_length(62.0)
		result[index] = BattleSteering.accelerate(velocities[index], desired.limit_length(request.z + 25.0), 1150.0, STEP)
	return result

func _benchmark(solver: LegionMovement, count: int) -> void:
	var positions := PackedVector2Array()
	var velocities := PackedVector2Array()
	var requests := PackedVector4Array()
	for index in count:
		var point := Vector2(index % 40, floori(float(index) / 40.0)) * 21.0
		positions.append(point)
		velocities.append(Vector2(55, 5))
		requests.append(Vector4(point.x + 160.0, point.y + 30.0, 150.0, 34.0))
	var script_samples: Array[float] = []
	var native_samples: Array[float] = []
	for sample in SAMPLES + 1:
		var start := Time.get_ticks_usec()
		_script_velocities(positions, velocities, requests)
		if sample > 0:
			script_samples.append((Time.get_ticks_usec() - start) / 1000.0)
		start = Time.get_ticks_usec()
		solver.solve(positions, velocities, requests, STEP)
		if sample > 0:
			native_samples.append((Time.get_ticks_usec() - start) / 1000.0)
	script_samples.sort()
	native_samples.sort()
	var middle := SAMPLES >> 1
	print("LEGION ", count, " steering_ms legacy=", script_samples[middle], " batch=", native_samples[middle])

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
