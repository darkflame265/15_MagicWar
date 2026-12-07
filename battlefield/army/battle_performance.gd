extends RefCounted
## Opt-in CPU instrumentation. Wall-clock frame intervals include GPU waits;
## Canvas timings measure command preparation, not GPU execution.
var enabled := false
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

var variant := "optimized"
var candidate_checks := 0
var query_count := 0
var start_usec := 0
var last_frame_usec := 0
var samples: Dictionary[String, PackedFloat64Array] = {}
var peak_units := 0
var peak_bullets := 0
var initial_units := 0
var min_units := 2147483647
var duration := 20.0
const WARMUP := 2.0

func begin(seconds: float = 20.0) -> void:
	enabled = true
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
		"window":str(DisplayServer.window_get_size())
	}

	peak_units = 0
	peak_bullets = 0
	min_units = 2147483647

func stamp() -> int:
	return Time.get_ticks_usec() if enabled else 0

func record(label: String, started: int) -> void:
	if started == 0 or not enabled or started-start_usec < WARMUP*1000000.0:
		return
	var elapsed := (Time.get_ticks_usec()-started)/1000.0
	_add(label,elapsed)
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
		if last_frame_usec >= start_usec+WARMUP*1000000.0:
			var interval := (now-last_frame_usec)/1000.0
			_add("frame_interval",interval)
			frame_rows.append({"elapsed_s":(now-start_usec)/1000000.0,"simulation_s":sim_clock,"frame_ms":interval,"units":units,"allies":allies,"enemies":enemies,"bullets":bullets,"render_cpu_ms":last_cpu_ms,"render_gpu_ms":last_gpu_ms,"phases_ms":phase_totals.duplicate(),"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))})
			last_frame_phases = phase_totals.duplicate()

		peak_units = maxi(peak_units,units)
		min_units = mini(min_units,units)
		peak_bullets = maxi(peak_bullets,bullets)
	phase_totals.clear()
	last_frame_usec = now
	return now-start_usec >= (duration+WARMUP)*1000000.0

func render_sample(viewport: RID) -> void:
	if not enabled or Time.get_ticks_usec()-start_usec < WARMUP*1000000.0:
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
	var directory := ProjectSettings.globalize_path(REPORT_DIR)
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
	output["warmup_s"] = WARMUP
	output["frame_rows"] = frame_rows
	output["phase_note"] = "Nested phase timings overlap; role samples are per squad, not per tick. Frame rows contain accumulated CPU phases since previous process callback; render server timings may be delayed. Negative GPU/CPU values mean unavailable."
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
		output.metrics[label] = {"samples":n,"mean_ms":mean,"p95_ms":p95,"p99_ms":p99,"max_ms":values[-1],"total_ms":total,"over_8_33_ms":over}
		if label == "frame_interval":
			output.metrics[label]["avg_fps"] = 1000.0/maxf(0.001,mean)
			output.metrics[label]["p99_equivalent_fps"] = 1000.0/maxf(0.001,p99)
			output.metrics[label]["over_16_67_ms"] = 0
			for ms in values:
				if ms > 1000.0/60.0:
					output.metrics[label]["over_16_67_ms"] += 1
		print("%s n=%d mean=%.3f p95=%.3f p99=%.3f max=%.3f over8.33=%d" % [label,n,mean,p95,p99,values[-1],over])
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
	return saved
