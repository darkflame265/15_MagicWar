extends RefCounted
## Developer benchmark catalog only. Never selects the normal campaign owner.

const ENGINE5_AUTO_MODES := ["baseline","engine2_world","engine3_full","engine4_full","engine5_bridge_profile","engine5_core_serial","engine5_core_thread","engine5_core_no_troops","baseline"]
const ENGINE4_AUTO_MODES := ["baseline","engine2_world","engine3_full","engine4_state","engine4_resident","engine4_shadow","engine4_planned","engine4_planned_shadow","engine4_direct_shadow","engine4_full","engine4_thread","engine4_no_troops","baseline"]
const ENGINE3_AUTO_MODES := ["baseline","engine2_full","engine2_world","engine3_slots","engine3_snapshot","engine3_pose_shadow","engine3_batch","engine3_motion_shadow","engine3_motion","engine3_async_shadow","engine3_async","engine3_full","engine3_full_batch","engine3_full_async","engine3_no_troops","engine3_frozen_legacy","engine3_frozen_native","baseline"]
const ENGINE2_AUTO_MODES := ["baseline","engine2_frame_only","engine2_proven","engine2_open_nav","engine2_world_shadow","engine2_world","engine2_world_4","engine2_motion_shadow","engine2_motion","engine2_canvas","engine2_canvas_native","engine2_full","engine2_full_motion","engine2_full_4","engine2_no_troops","engine2_frozen","baseline"]
const ENGINE5_STAGE_MODES := ["director_courtyard","engine5_stage","engine5_terrain","engine5_detour","engine5_cover","engine5_player","engine5_tactical"]
const WAR_MODES := ["director_serial","director_thread","director_courtyard","baseline","campaign_current","engine5_auto","engine5_scale","engine5_bridge_profile","engine5_core_serial","engine5_core_thread","engine5_core_no_troops","engine4_auto","engine4_scale","engine4_state","engine4_resident","engine4_shadow","engine4_planned","engine4_planned_shadow","engine4_direct_shadow","engine4_full","engine4_thread","engine4_no_troops","engine3_auto","engine3_scale","engine3_slots","engine3_snapshot","engine3_pose_shadow","engine3_batch","engine3_motion_shadow","engine3_motion","engine3_async_shadow","engine3_async","engine3_full","engine3_full_batch","engine3_full_async","engine3_no_troops","engine3_frozen_legacy","engine3_frozen_native","engine2_proven","engine2_open_nav","engine2_motion_shadow","engine2_motion","engine2_canvas_native","engine2_full_motion","engine2_proven_motion","engine2_world","engine2_world_4","engine2_world_shadow","engine2_canvas","engine2_full","engine2_full_4","engine2_frame_only","engine2_no_troops","engine2_frozen","engine2_auto","engine2_resume_auto","engine2_scale","target","movement","ward","rear","mesh","shader","optimized","recommended","army","parallel","ordered","next_gen","ward_batch","ward_batch_parallel","ward_batch_2","ward_batch_6","army_only","ward_score_only","ward_victims_only","health_only","ordered_atlas","ward_grouped","ward_grouped_2","ward_grouped_4","ward_grouped_6","ward_combined","ward_combined_4","skeleton_batch","approach_batch","skeleton_motion","skeleton_combined","local_queries","retained_pose","retained_mesh","focused_all","auto_legacy","scale_auto","auto"]

static func valid_single_mode(requested: String) -> bool:
	return (requested == "engine5_playable" or requested in WAR_MODES) and not requested.ends_with("auto") and not requested.ends_with("scale") and not requested.begins_with("auto_")

static func suite(mode: String) -> Dictionary:
	var modes: Array[String] = []
	var counts: Array[int] = []
	var offset := 0
	if mode == "engine5_auto":
		modes.assign(ENGINE5_AUTO_MODES)
	elif mode == "engine5_scale":
		for count in [200,500,1000]:
			for variant in ["baseline","engine2_world","engine3_full","engine5_core_serial","engine5_core_thread","engine5_core_no_troops","baseline"]:
				modes.append(variant)
				counts.append(count)
	elif mode == "engine4_auto":
		modes.assign(ENGINE4_AUTO_MODES)
	elif mode == "engine4_scale":
		for count in [200,500,1000]:
			for variant in ["baseline","engine2_world","engine3_full","engine4_planned","engine4_full","engine4_thread","baseline"]:
				modes.append(variant)
				counts.append(count)
	elif mode == "engine3_auto":
		modes.assign(ENGINE3_AUTO_MODES)
	elif mode == "engine3_scale":
		for count in [100,200,500,1000]:
			for variant in ["baseline","engine2_full","engine3_snapshot","engine3_full","engine3_full_batch","engine3_full_async","baseline"]:
				modes.append(variant)
				counts.append(count)
	elif mode == "engine2_auto":
		modes.assign(ENGINE2_AUTO_MODES)
	elif mode == "engine2_resume_auto":
		# Retain the earlier reports unchanged. The resumed portion gets its
		# own suite ID, with the original 10..17 step numbers in metadata/HUD.
		offset = 9
		modes.assign(ENGINE2_AUTO_MODES.slice(offset))
	elif mode == "engine2_scale":
		for count in [100,200,500,1000]:
			for variant in ["baseline","engine2_proven","engine2_full","engine2_full_4","engine2_full_motion","engine2_canvas_native","baseline"]:
				modes.append(variant)
				counts.append(count)
	elif mode == "auto":
		modes.assign(["baseline","ward_victims_only","ward_grouped","ward_grouped_2","ward_grouped_4","ward_grouped_6","ward_combined","ward_combined_4","skeleton_batch","approach_batch","skeleton_motion","skeleton_combined","local_queries","retained_pose","retained_mesh","focused_all","baseline"])
	elif mode == "auto_legacy":
		modes.assign(["baseline","ward_batch","ward_batch_2","ward_batch_parallel","ward_batch_6","ward_score_only","ward_victims_only","army_only","target","movement","rear","mesh","shader","ordered","ordered_atlas","health_only","baseline"])
	elif mode == "scale_auto":
		for count in [100,200,500,1000]:
			for variant in ["baseline","ward_victims_only","ward_grouped_4","skeleton_combined","retained_pose","focused_all","baseline"]:
				modes.append(variant)
				counts.append(count)
	return {"modes":modes,"counts":counts,"offset":offset}
