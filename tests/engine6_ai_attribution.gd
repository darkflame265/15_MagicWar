extends "res://tests/engine6_draw_attribution.gd"
# Current production settings, not the historical ungrouped HUD.
func bracket_groups()->bool:
	return true
func configure_attribution()->void:
	pass
func selected_specs()->Array:
	var selected:="gate-hall"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):selected=arg.trim_prefix("--stage=")
	return specs.filter(func(spec):return (spec[0] in ["gate","hall"] if selected=="gate-hall" else spec[0]==selected))
