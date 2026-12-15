extends "res://tests/engine6_isolated_native_profile.gd"
func configure_candidate(h:IndependentBattleHost,enabled:bool)->void:
	h.set_overwritten_pose_skip(enabled and not "--background-only" in OS.get_cmdline_user_args())
	h.set_info_background_reuse(enabled and not "--pose-only" in OS.get_cmdline_user_args())
func work_keys()->Array:
	return ["overwritten_basis_skips","info_background_hits","present_cycles","render_draw_commands","render_clears","render_property_sets","render_creates","render_transforms"]

func audit(label:String,batch:bool)->void:
	await super.audit(label,batch)
	var h:IndependentBattleHost=a._engine6.host
	configure_candidate(h,true)
	h.set_work_profiling(true)
	h.set_present_sections(true)
	h.set_unit_sections(true)
	var before:Dictionary=h.work_statistics()
	for i in 12:
		ticks(1)
		for f in 4:h.present(float(f)*.25,true,a._view_bounds(),batch)
	var after:Dictionary=h.work_statistics()
	var sections:Dictionary={}
	for key in ["present","present_units","unit_pose","unit_body","unit_info","unit_live_fx","present_underlay_rings_warnings","present_attacks"]:
		sections[key]={"cycles":int(after[key+"_cycles"])-int(before[key+"_cycles"]),"samples":int(after[key+"_samples"])-int(before[key+"_samples"])}
	print("SUBMIT_SECTIONS ",JSON.stringify({"label":label,"presents":48,"sections":sections}))
	h.set_unit_sections(false)
	h.set_present_sections(false)
	h.set_work_profiling(false)
