extends "res://tests/engine6_default_route_test.gd"

# Real campaign opt-in gate, deliberately not executable on the old DLL.
func run() -> void:
	var host:=IndependentBattleHost.new()
	if not host.has_method("campaign_portal_clearance") or not host.has_method("campaign_portal_release") or not host.has_method("campaign_portal_pending") or not "--live-portal-release" in OS.get_cmdline_user_args():
		printerr("FAIL new portal DLL and --live-portal-release required")
		quit(1)
		return
	super.run()

func clear_native(a,label: String) -> bool:
	if label=="hall":return clear_native_live_hall(a)
	return super.clear_native(a,label)
