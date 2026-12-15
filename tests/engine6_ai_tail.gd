extends "res://tests/engine6_tail_profile.gd"
func run()->void:
	var selected:="all"
	var seconds:=6
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):selected=arg.trim_prefix("--stage=")
		if arg.begins_with("--seconds="):seconds=int(arg.trim_prefix("--seconds="))
	if seconds<2 or seconds>12:quit(2);return
	case_specs=case_specs.slice(0,8).filter(func(spec):return selected=="all" or spec[0]==selected)
	if case_specs.is_empty():quit(2);return
	for spec in case_specs:spec[2]=float(seconds)
	await super.run()
