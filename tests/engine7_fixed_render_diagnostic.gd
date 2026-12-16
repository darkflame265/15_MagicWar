extends "res://tests/engine6_ai_fixed_render.gd"

# On a dedicated diagnostic visit, report the first rejecting layer after
# each failed presentation. Never enable for accepted timing evidence.
func drawn()->void:
	if is_instance_valid(a) and is_instance_valid(a._engine6):
		var owner=a._engine6
		if not owner._resident_error.is_empty():
			var h=owner.host
			print("ENGINE7_REJECTION ",JSON.stringify({"tick":h.statistics().snapshot_tick,"reason":owner._resident_error,"air":h.call("engine7_air_statistics").get("error"),"underlay":h.call("engine7_underlay_statistics").get("error"),"warnings":h.call("engine7_warning_statistics").get("error"),"projectile":h.call("engine7_projectile_statistics").get("error"),"info":h.call("engine7_info_statistics").get("error"),"rings":h.call("engine7_ring_statistics").get("error")}))
	await super.drawn()
