extends "res://tests/engine6_tail_profile.gd"
func _initialize() -> void:
	case_specs=[["village_control_a",LOC.VILLAGE_A,5.0,0],["village_cached_a",LOC.VILLAGE_A,5.0,0],["village_cached_b",LOC.VILLAGE_A,5.0,0],["village_control_b",LOC.VILLAGE_A,5.0,0],["entrance_control",LOC.VILLAGE_ENTRANCE,4.0,0],["entrance_cached",LOC.VILLAGE_ENTRANCE,4.0,0]]
	super._initialize()

func run_sample(spec: Array) -> void:
	a._village_depth.reuse_prop_descriptors="cached" in spec[0]
	await super.run_sample(spec)
	if not tail_rows.is_empty():
		var row: Dictionary=tail_rows.back()
		var m: Dictionary=row.metrics
		print("PROP_DESCRIPTOR ",row.label," fps=",1000.0/m.frame_interval.mean_ms," metrics=",JSON.stringify(m.get("village_depth_prop_prepare",{})))
