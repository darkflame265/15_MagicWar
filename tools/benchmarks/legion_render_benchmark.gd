extends Node

const FRAME_BUDGET_MS := 1000.0 / 120.0
const ATLAS_SHADER := preload("res://tools/benchmarks/legion_sprite_atlas.gdshader")
const PITCH := 36.0
const BORDER := 18.0

class ArmyView extends Node2D:
	var positions := PackedVector2Array()
	var frames := PackedVector4Array()
	var axes := PackedVector4Array()
	var orientations: Array[Transform2D] = []
	var native := LegionSpriteBuffer.new()
	var mesh: MultiMesh
	var phase := 0
	var batched := false
	var preparation_ms := 0.0

	func configure(count: int, resolution: Vector2i) -> void:
		if axes.is_empty():
			for sector in 8:
				var mirror := -1.0 if sector >= 3 and sector <= 5 else 1.0
				var tilt := -0.19 if sector == 5 else (0.19 if sector == 7 else 0.0)
				var transform := Transform2D(tilt, Vector2(mirror, 1.0), 0.0, Vector2.ZERO)
				orientations.append(transform)
				axes.append(Vector4(transform.x.x, transform.x.y, transform.y.x, transform.y.y))
				for pose in [SkeletonPose.Pose.IDLE, SkeletonPose.Pose.STEP]:
					var source := Vector2(SkeletonPose.COLUMNS[sector], pose) * SkeletonPose.CELL
					frames.append(Vector4(source.x, source.y, SkeletonPose.CELL.x, SkeletonPose.CELL.y))
		var columns := mini(count, ceili(sqrt(count * float(resolution.x) / resolution.y)))
		var rows := ceili(float(count) / columns)
		var field := Vector2(columns, rows) * PITCH + Vector2.ONE * BORDER * 2.0
		var fit := Vector2(resolution) / field
		scale = Vector2.ONE * minf(fit.x, fit.y)
		position = (Vector2(resolution) - field * scale) * 0.5
		positions.resize(count)
		for index in count:
			@warning_ignore("integer_division")
			positions[index] = Vector2(index % columns, index / columns) * PITCH + Vector2.ONE * (PITCH * 0.5 + BORDER)
		if mesh == null:
			var quad := QuadMesh.new()
			quad.size = Vector2.ONE
			mesh = MultiMesh.new()
			mesh.transform_format = MultiMesh.TRANSFORM_2D
			mesh.use_custom_data = true
			mesh.mesh = quad
		mesh.instance_count = count

	func _draw() -> void:
		var started := Time.get_ticks_usec()
		if batched:
			mesh.buffer = native.build(positions, axes, frames, SkeletonPose.BODY, phase)
			draw_multimesh(mesh, SkeletonPose.ATLAS)
		else:
			for index in positions.size():
				var sector := index % 8
				var cell := frames[sector * 2 + int(((index + phase) & 3) >= 2)]
				var transform := orientations[sector]
				transform.origin = positions[index]
				draw_set_transform_matrix(transform)
				draw_texture_rect_region(SkeletonPose.ATLAS, SkeletonPose.BODY, Rect2(cell.x, cell.y, cell.z, cell.w))
			draw_set_transform_matrix(Transform2D.IDENTITY)
		preparation_ms = (Time.get_ticks_usec() - started) / 1000.0

var _viewport: SubViewport
var _army: ArmyView
var _atlas_material: ShaderMaterial
var _frame_count := 240
var _warmup := 50
var _resolution := Vector2i(2560, 1440)
var _counts := PackedInt32Array([1000, 5000, 10000])
var _mode := "both"
var _capture := ""

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The legion render benchmark requires a graphical display driver.")
		get_tree().quit(2)
		return
	if not _parse_args(OS.get_cmdline_user_args()):
		get_tree().quit(2)
		return
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.set_default_clear_color(Color("#171b23"))
	_viewport = SubViewport.new()
	_viewport.size = _resolution
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)
	RenderingServer.viewport_set_measure_render_time(_viewport.get_viewport_rid(), true)
	var preview := TextureRect.new()
	preview.texture = _viewport.get_texture()
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_army = ArmyView.new()
	_viewport.add_child(_army)
	_atlas_material = ShaderMaterial.new()
	_atlas_material.shader = ATLAS_SHADER
	_run.call_deferred()

func _parse_args(args: PackedStringArray) -> bool:
	for arg in args:
		if arg.begins_with("--legion-size="):
			var dimensions := arg.get_slice("=", 1).split("x")
			if dimensions.size() != 2:
				push_error("Use --legion-size=2560x1440 or --legion-size=3840x2160.")
				return false
			_resolution = Vector2i(dimensions[0].to_int(), dimensions[1].to_int())
		elif arg.begins_with("--legion-counts="):
			_counts.clear()
			for count in arg.get_slice("=", 1).split(","):
				_counts.append(count.to_int())
		elif arg.begins_with("--legion-mode="):
			_mode = arg.get_slice("=", 1)
		elif arg.begins_with("--legion-frames="):
			_frame_count = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--legion-warmup="):
			_warmup = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--legion-capture="):
			_capture = arg.trim_prefix("--legion-capture=")
	if _resolution.x < 64 or _resolution.y < 64 or _frame_count < 20 or _warmup < 1 or _mode not in ["both", "legacy", "batch", "batch_first"]:
		push_error("Invalid legion benchmark arguments.")
		return false
	for count in _counts:
		if count < 1 or count > 100000:
			push_error("Legion benchmark counts must be between 1 and 100,000.")
			return false
	if not _capture.is_empty() and DirAccess.make_dir_recursive_absolute(_capture) != OK:
		push_error("Could not create the benchmark capture directory.")
		return false
	return true

func _run() -> void:
	var modes := ["legacy", "batch"]
	if _mode == "batch_first":
		modes.reverse()
	elif _mode != "both":
		modes = [_mode]
	print(JSON.stringify({"fixture": "legion_render_only", "width": _resolution.x, "height": _resolution.y,
		"gpu": RenderingServer.get_video_adapter_name(), "samples": _frame_count, "warmup": _warmup}))
	for count in _counts:
		_army.configure(count, _resolution)
		for mode: String in modes:
			_army.batched = mode == "batch"
			_army.material = _atlas_material if _army.batched else null
			await _measure(count, mode)
			if not _capture.is_empty():
				await _draw_phase(0)
				var path := _capture.path_join("%s_%d_%dx%d.png" % [mode, count, _resolution.x, _resolution.y])
				if _viewport.get_texture().get_image().save_png(path) != OK:
					push_error("Could not write benchmark capture to %s." % path)
					get_tree().quit(2)
					return
	get_tree().quit()

func _draw_phase(phase: int) -> void:
	_army.phase = phase
	_army.queue_redraw()
	await RenderingServer.frame_post_draw

func _measure(count: int, mode: String) -> void:
	for warmup_frame in _warmup:
		@warning_ignore("integer_division")
		await _draw_phase(warmup_frame / 12)
	var times := PackedFloat64Array()
	var prepare := PackedFloat64Array()
	var render_cpu := PackedFloat64Array()
	var render_gpu := PackedFloat64Array()
	var calls := PackedFloat64Array()
	var over := 0
	var consecutive := 0
	var longest := 0
	var viewport_rid := _viewport.get_viewport_rid()
	var previous := Time.get_ticks_usec()
	for frame in _frame_count:
		@warning_ignore("integer_division")
		await _draw_phase(frame / 12)
		var now := Time.get_ticks_usec()
		var elapsed := (now - previous) / 1000.0
		previous = now
		times.append(elapsed)
		prepare.append(_army.preparation_ms)
		render_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport_rid))
		render_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport_rid))
		calls.append(_viewport.get_render_info(Viewport.RENDER_INFO_TYPE_CANVAS, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		if elapsed > FRAME_BUDGET_MS:
			over += 1
			consecutive += 1
			longest = maxi(longest, consecutive)
		else:
			consecutive = 0
	times.sort()
	prepare.sort()
	render_cpu.sort()
	render_gpu.sort()
	calls.sort()
	print(JSON.stringify({"mode": mode, "count": count, "frame_p50_ms": _percentile(times, 0.5),
		"frame_p95_ms": _percentile(times, 0.95), "frame_p99_ms": _percentile(times, 0.99),
		"submit_p95_ms": _percentile(prepare, 0.95), "viewport_cpu_p95_ms": _percentile(render_cpu, 0.95),
		"viewport_gpu_p95_ms": _percentile(render_gpu, 0.95) if render_gpu[-1] > 0.0 else null,
		"draw_calls_p50": int(_percentile(calls, 0.5)), "over_8_33_count": over, "over_8_33_percent": 100.0 * over / _frame_count,
		"longest_over_8_33_run": longest}))

func _percentile(values: PackedFloat64Array, fraction: float) -> float:
	return values[ceili(values.size() * fraction) - 1]
