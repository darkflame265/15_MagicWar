extends "res://tests/engine6_fixed_trace_profile.gd"
# Select a subset of the original fixed trace; no modified combat schedule.
func setup_normal(location:int,phase:int)->bool:
	var ok:=super.setup_normal(location,phase)
	if ok:print("AI_RENDER_BUILD ",a._engine6.host.native_build_id())
	return ok

func run()->void:
	var selected:="all"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):selected=arg.trim_prefix("--stage=")
	case_specs=case_specs.filter(func(spec):return selected=="all" or spec[0]==selected)
	if case_specs.is_empty():quit(2);return
	# Fixture supplies explicit native interpolation fractions.
	set_physics_interpolation_enabled(false)
	await super.run()
