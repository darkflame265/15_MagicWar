extends RefCounted
## Opt-in CPU instrumentation. Wall-clock frame intervals include GPU waits;
## Canvas timings measure command preparation, not GPU execution.
var enabled := false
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
	peak_units = 0
	peak_bullets = 0
	min_units = 2147483647

func stamp() -> int:
	return Time.get_ticks_usec() if enabled else 0

func record(label: String, started: int) -> void:
	if started == 0 or not enabled or started-start_usec < WARMUP*1000000.0:
		return
	_add(label,(Time.get_ticks_usec()-started)/1000.0)

func _add(label: String, ms: float) -> void:
	if not samples.has(label):
		samples[label] = PackedFloat64Array()
	# Mutate the stored array rather than copying the accumulated history.
	samples[label].append(ms)

func frame(units: int, bullets: int) -> bool:
	if not enabled:
		return false
	var now := Time.get_ticks_usec()
	if now-start_usec >= WARMUP*1000000.0:
		if last_frame_usec >= start_usec+WARMUP*1000000.0:
			_add("frame_interval",(now-last_frame_usec)/1000.0)
		peak_units = maxi(peak_units,units)
		min_units = mini(min_units,units)
		peak_bullets = maxi(peak_bullets,bullets)
	last_frame_usec = now
	return now-start_usec >= (duration+WARMUP)*1000000.0

func report() -> void:
	print("MAGICWAR real-combat profile initial=%d min=%d peak=%d peak_bullets=%d physics_hz=%d viewport=%s" % [initial_units,min_units,peak_units,peak_bullets,Engine.physics_ticks_per_second,DisplayServer.window_get_size()])
	var file := FileAccess.open("user://battle_performance.json",FileAccess.WRITE)
	var output := {"initial_units":initial_units,"min_units":min_units,"peak_units":peak_units,"peak_bullets":peak_bullets,"physics_hz":Engine.physics_ticks_per_second,"metrics":{}}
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
		output.metrics[label] = {"samples":n,"mean_ms":mean,"p95_ms":p95,"p99_ms":p99,"max_ms":values[-1],"over_8_33_ms":over}
		if label == "frame_interval":
			output.metrics[label]["avg_fps"] = 1000.0/maxf(0.001,mean)
		print("%s n=%d mean=%.3f p95=%.3f p99=%.3f max=%.3f over8.33=%d" % [label,n,mean,p95,p99,values[-1],over])
	if file != null:
		file.store_string(JSON.stringify(output,"  "))
		print("Profile saved: ",ProjectSettings.globalize_path("user://battle_performance.json"))
	enabled = false
