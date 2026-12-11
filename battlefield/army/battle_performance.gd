extends RefCounted
## Opt-in CPU instrumentation. Wall-clock frame intervals include GPU waits;
## Canvas timings measure command preparation, not GPU execution.
var enabled := false
var detailed := true
var output_path := ""
var saved := false
var frame_rows: Array[Dictionary] = []
var phase_totals := {}
var last_frame_phases := {}
var last_cpu_ms := -1.0
var last_gpu_ms := -1.0
var run_id := ""
var initial_metadata := {}
const REPORT_DIR := "res://performance_reports"
var report_directory := ""

var variant := "optimized"
var candidate_checks := 0
var query_count := 0
var start_usec := 0
var last_frame_usec := 0
var samples: Dictionary[String, PackedFloat64Array] = {}
var peak_units := 0
var peak_bullets := 0
var initial_units := 0
var campaign_detail := false
var deep_ai := false
# Scope is set by the authoritative squad loop, not by the renderer.
var ai_role := ""
var ai_role_unit_ticks: Dictionary = {}
var ai_measured_ticks := 0
var ai_tick_start := 0
var ai_tick_totals: Dictionary = {}
var ai_tick_samples: Dictionary[String, PackedFloat64Array] = {}

func begin_ai_tick(started: int) -> void:
	ai_tick_totals.clear()
	ai_role = "shared"
	ai_tick_start = started
	if started != 0 and started-start_usec >= WARMUP*1000000.0:
		ai_measured_ticks += 1

func set_ai_role(role: String, count: int) -> void:
	ai_role = role
	if ai_tick_start != 0 and ai_tick_start-start_usec >= WARMUP*1000000.0:
		ai_role_unit_ticks[role] = int(ai_role_unit_ticks.get(role,0))+count

func end_ai_tick() -> void:
	if ai_tick_start != 0 and ai_tick_start-start_usec >= WARMUP*1000000.0:
		for label in ai_tick_totals:
			if not ai_tick_samples.has(label):
				ai_tick_samples[label] = PackedFloat64Array()
			ai_tick_samples[label].append(float(ai_tick_totals[label]))
	ai_tick_totals.clear()
	ai_role = ""
	ai_tick_start = 0

func ai_stamp() -> int:
	return stamp() if deep_ai else 0

func ai_record(label: String, started: int) -> void:
	if started != 0:
		record("detail_"+label,started)
var completed_ticks := 0
var visible_units := -1
var visible_alive := -1
var visible_drawn := -1
var ordered_body_sprites := 0
var ordered_body_batches := 0
var visible_min := 2147483647
var visible_max := 0
var min_units := 2147483647
var duration := 20.0
const WARMUP := 2.0

func begin(seconds: float = 20.0) -> void:
	enabled = true
	detailed = true
	campaign_detail = false
	deep_ai = false
	ai_role_unit_ticks.clear()
	ai_tick_samples.clear()
	ai_measured_ticks = 0
	ai_tick_start = 0
	end_ai_tick()
	completed_ticks = 0
	visible_units = -1
	visible_alive = -1
	visible_drawn = -1
	ordered_body_sprites = 0
	ordered_body_batches = 0
	visible_min = 2147483647
	visible_max = 0
	duration = maxf(5.0,seconds)
	start_usec = Time.get_ticks_usec()
	last_frame_usec = 0
	samples.clear()
	frame_rows.clear()
	phase_totals.clear()
	last_frame_phases.clear()
	saved = false
	output_path = ""
	last_cpu_ms = -1.0
	last_gpu_ms = -1.0
	run_id = Time.get_datetime_string_from_system().replace(":","-")+"_"+str(Time.get_ticks_usec())
	initial_metadata = {
		"engine":Engine.get_version_info().get("string",""),
		"cpu":OS.get_processor_name(),
		"logical_processors":OS.get_processor_count(),
		"gpu":RenderingServer.get_video_adapter_name(),
		"renderer":RenderingServer.get_current_rendering_method(),
		"fps_cap":Engine.max_fps,
		"vsync":DisplayServer.window_get_vsync_mode(),
		"window":str(DisplayServer.window_get_size()),
		"debug_build":OS.is_debug_build(),
		"editor_feature":OS.has_feature("editor")
	}

	candidate_checks = 0
	query_count = 0
	peak_units = 0
	peak_bullets = 0
	min_units = 2147483647

# Frozen diagnostics use the same in-combat simulation timestamp, then
# measure a fresh warmup + duration without including the active lead-in.
func restart_measurement() -> void:
	ai_role_unit_ticks.clear()
	ai_tick_samples.clear()
	ai_measured_ticks = 0
	ai_tick_start = 0
	end_ai_tick()
	start_usec = Time.get_ticks_usec()
	last_frame_usec = 0
	samples.clear()
	frame_rows.clear()
	phase_totals.clear()
	last_frame_phases.clear()
	last_cpu_ms = -1.0
	last_gpu_ms = -1.0
	peak_units = 0
	peak_bullets = 0
	min_units = 2147483647

func stamp() -> int:
	return Time.get_ticks_usec() if enabled and detailed else 0

func record(label: String, started: int) -> void:
	if started == 0 or not enabled or not detailed or started-start_usec < WARMUP*1000000.0:
		return
	var elapsed := (Time.get_ticks_usec()-started)/1000.0
	_add(label,elapsed)
	if deep_ai and not ai_role.is_empty() and ai_tick_start != 0 and ai_tick_start-start_usec >= WARMUP*1000000.0 and (label.begins_with("detail_") or label.begins_with("campaign_") or label.begins_with("ai_")):
		var scoped := "ai_detail/"+ai_role+"/"+label
		_add(scoped,elapsed)
		ai_tick_totals[scoped] = float(ai_tick_totals.get(scoped,0.0))+elapsed
	phase_totals[label] = float(phase_totals.get(label,0.0))+elapsed


func _add(label: String, ms: float) -> void:
	if not samples.has(label):
		samples[label] = PackedFloat64Array()
	# Mutate the stored array rather than copying the accumulated history.
	samples[label].append(ms)

func frame(units: int, bullets: int, allies: int = -1, enemies: int = -1, sim_clock: float = 0.0) -> bool:
	if not enabled:
		return false
	var now := Time.get_ticks_usec()
	if now-start_usec >= WARMUP*1000000.0:
		if campaign_detail:
			initial_metadata["campaign_ordered_body_sprites"] = int(initial_metadata.get("campaign_ordered_body_sprites",0)) + ordered_body_sprites
			initial_metadata["campaign_ordered_body_batches"] = int(initial_metadata.get("campaign_ordered_body_batches",0)) + ordered_body_batches
		if last_frame_usec >= start_usec+WARMUP*1000000.0:
			var interval := (now-last_frame_usec)/1000.0
			_add("frame_interval",interval)
			if detailed:
				frame_rows.append({"elapsed_s":(now-start_usec)/1000000.0,"simulation_s":sim_clock,"frame_ms":interval,"units":units,"allies":allies,"enemies":enemies,"bullets":bullets,"visible_units":visible_units,"visible_alive":visible_alive,"visible_drawn":visible_drawn,"completed_ticks":completed_ticks,"render_cpu_ms":last_cpu_ms,"render_gpu_ms":last_gpu_ms,"phases_ms":phase_totals.duplicate(),"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))})
				last_frame_phases = phase_totals.duplicate()

		if visible_units >= 0:
			visible_min = mini(visible_min,visible_units)
			visible_max = maxi(visible_max,visible_units)
		peak_units = maxi(peak_units,units)
		min_units = mini(min_units,units)
		peak_bullets = maxi(peak_bullets,bullets)
	phase_totals.clear()
	last_frame_usec = now
	return now-start_usec >= (duration+WARMUP)*1000000.0

func render_sample(viewport: RID) -> void:
	if not enabled or not detailed or Time.get_ticks_usec()-start_usec < WARMUP*1000000.0:
		return
	var cpu := RenderingServer.viewport_get_measured_render_time_cpu(viewport)
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(viewport)
	last_cpu_ms = cpu if cpu > 0.0 else -1.0
	last_gpu_ms = gpu if gpu > 0.0 else -1.0
	if cpu > 0.0:
		_add("render_server_cpu",cpu)
	if gpu > 0.0:
		_add("render_server_gpu",gpu)

func report() -> bool:
	print("MAGICWAR real-combat profile initial=%d min=%d peak=%d peak_bullets=%d physics_hz=%d viewport=%s" % [initial_units,min_units,peak_units,peak_bullets,Engine.physics_ticks_per_second,DisplayServer.window_get_size()])
	var directory := ProjectSettings.globalize_path(REPORT_DIR) if report_directory.is_empty() else report_directory
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		directory = ProjectSettings.globalize_path("user://performance_reports")
		DirAccess.make_dir_recursive_absolute(directory)
	var path := directory.path_join("battle_%d_%s_%s.json" % [initial_units,variant,run_id])
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)

	var output := {"variant":variant,"candidate_checks":candidate_checks,"query_count":query_count,"initial_units":initial_units,"min_units":min_units,"peak_units":peak_units,"peak_bullets":peak_bullets,"physics_hz":Engine.physics_ticks_per_second,"metrics":{}}
	output["schema_version"] = 2
	output["run_id"] = run_id
	output["metadata"] = initial_metadata
	output["duration_s"] = duration
	if campaign_detail:
		output["completed_ticks"] = completed_ticks
		output["min_visible"] = visible_min if visible_min != 2147483647 else -1
		output["peak_visible"] = visible_max
	output["warmup_s"] = WARMUP
	output["frame_rows"] = frame_rows
	output["phase_note"] = "Nested phase timings overlap; role samples are per squad, not per tick. For split rendering, world_draw_cpu is foreground only: add engine2_render_prepare, background, floor, base, fallback and overlay totals, then divide by frame samples. Frame-only diagnostics omit detailed metrics. Render server timings may be delayed."
	for label in samples:
		var values: PackedFloat64Array = samples[label]
		values.sort()
		var total := 0.0
		var over := 0
		for ms in values:
			total += ms
			if ms > 1000.0/120.0:
				over += 1
		var n := values.size()
		if n == 0:
			continue
		var mean := total/n
		var p95 := values[ceili(n*0.95)-1]
		var p99 := values[ceili(n*0.99)-1]
		output.metrics[label] = {"samples":n,"mean_ms":mean,"p50_ms":values[ceili(n*0.5)-1],"p95_ms":p95,"p99_ms":p99,"max_ms":values[-1],"total_ms":total,"over_8_33_ms":over}
		if label == "frame_interval":
			output.metrics[label]["avg_fps"] = 1000.0/maxf(0.001,mean)
			output.metrics[label]["p99_equivalent_fps"] = 1000.0/maxf(0.001,p99)
			output.metrics[label]["over_16_67_ms"] = 0
			for ms in values:
				if ms > 1000.0/60.0:
					output.metrics[label]["over_16_67_ms"] += 1
		print("%s n=%d mean=%.3f p95=%.3f p99=%.3f max=%.3f over8.33=%d" % [label,n,mean,p95,p99,values[-1],over])
	if deep_ai:
		output["ai_breakdown"] = {"measured_ticks":ai_measured_ticks,"role_unit_ticks":ai_role_unit_ticks.duplicate(),"timings":{},"note":"Inclusive nested function timings: do not sum overlapping scopes. Unit-ticks count the live roster by team and role. Call percentiles are per invocation; tick_p95_ms and tick_p99_ms include zero-work ticks."}
		output.ai_breakdown["average_live_units"] = {}
		for role in ai_role_unit_ticks:
			output.ai_breakdown.average_live_units[role] = float(ai_role_unit_ticks[role])/maxi(1,ai_measured_ticks)
		for label in output.metrics:
			if not label.begins_with("ai_detail/"):
				continue
			var role: String = label.get_slice("/",1)
			var metric: Dictionary = output.metrics[label].duplicate()
			metric["ms_per_tick"] = metric.total_ms/maxi(1,ai_measured_ticks)
			metric["calls_per_tick"] = float(metric.samples)/maxi(1,ai_measured_ticks)
			metric["us_per_live_unit_tick"] = metric.total_ms*1000.0/int(ai_role_unit_ticks[role]) if int(ai_role_unit_ticks.get(role,0))>0 else null
			var ticks: PackedFloat64Array = ai_tick_samples.get(label,PackedFloat64Array())
			ticks.sort()
			var zeros := maxi(0,ai_measured_ticks-ticks.size())
			for percentile in [95,99]:
				var index := ceili(ai_measured_ticks*float(percentile)/100.0)-1-zeros
				metric["tick_p%d_ms" % percentile] = ticks[index] if index>=0 and index<ticks.size() else 0.0
			output.ai_breakdown.timings[label] = metric
	if file != null:
		file.store_string(JSON.stringify(output,"  "))
		file.flush()
		var write_ok := file.get_error() == OK
		file.close()
		if write_ok and DirAccess.rename_absolute(path+".tmp",path) == OK:
			saved = true
			output_path = path
			print("Profile saved: ",path)
		else:
			push_error("Performance report write failed: "+path)
	else:
		push_error("Performance report open failed: "+path)
	enabled = false
	# Keep failed reports in memory so they can be retried. Once the complete
	# trace is atomically published, release its per-frame dictionaries and
	# timing arrays instead of retaining them during resumed gameplay.
	if saved:
		frame_rows.clear()
		samples.clear()
		ai_tick_samples.clear()
		ai_tick_totals.clear()
		phase_totals.clear()
		last_frame_phases.clear()
	return saved
