extends "res://tests/engine6_dynamic_retention_profile.gd"
# Select only requested authored stages; duration/coverage unchanged.
func run()->void:
	var selected:="all"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):selected=arg.trim_prefix("--stage=")
	specs=specs.filter(func(spec):return selected=="all" or spec[0]==selected)
	if specs.is_empty() or not "--live-only" in OS.get_cmdline_user_args():quit(2);return
	await super.run()
