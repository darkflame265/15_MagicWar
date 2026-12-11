extends "res://tests/engine6_tail_profile.gd"
func run_sample(spec: Array) -> void:
	a._village_depth.reuse_candidate_batch=spec[4]
	a._village_depth.reuse_outline_packet=spec[4]
	a._village_depth.reuse_empty_candidates=spec[4]
	await super.run_sample(spec)
	if not tail_rows.is_empty():
		var r: Dictionary=tail_rows.back()
		print("CANDIDATE_BATCH ",r.label," prop_ms=",r.metrics.village_depth_prop_prepare.mean_ms)

func run() -> void:
	case_specs=[["village_control_a",LOC.VILLAGE_A,5.0,0,false],["village_batch_a",LOC.VILLAGE_A,5.0,0,true],["village_batch_b",LOC.VILLAGE_A,5.0,0,true],["village_control_b",LOC.VILLAGE_A,5.0,0,false],["entrance_control",LOC.VILLAGE_ENTRANCE,4.0,0,false],["entrance_batch",LOC.VILLAGE_ENTRANCE,4.0,0,true]]
	await super.run()
