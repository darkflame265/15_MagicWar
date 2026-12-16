extends "res://tests/engine6_ai_fixed_render.gd"
# Dedicated instrumented visit, never accepted as FPS evidence.
var emitted:=false
func setup_normal(location:int,phase:int)->bool:
	emitted=false
	return super.setup_normal(location,phase)

func drawn()->void:
	if is_instance_valid(a) and is_instance_valid(a._engine6):
		var owner=a._engine6
		var c=owner._resident
		if is_instance_valid(c):
			if not c.profile_enabled:
				c.profile_enabled=true
				owner.host.call("engine7_profile_sections",true)
			if owner._resident_accepts>=961 and not emitted:
				emitted=true
				var h=owner.host
				print("ENGINE7_SPARSE_PROFILE ",JSON.stringify({"script_usec":c.profile_usec,"native":h.call("engine7_profile_report"),"body_uploads":c._body.upload_count,"body_bytes":c._body.upload_bytes,"rings":h.call("engine7_ring_statistics"),"info":h.call("engine7_info_statistics"),"air":h.call("engine7_air_statistics"),"underlay":h.call("engine7_underlay_statistics"),"warnings":h.call("engine7_warning_statistics"),"projectiles":h.call("engine7_projectile_statistics")}))
	await super.drawn()
