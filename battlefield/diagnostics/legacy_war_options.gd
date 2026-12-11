extends RefCounted
## Legacy war-fixture configuration only. Never chooses a campaign owner.
## Keep scene ownership and attachment in Arena, and apply the two phases
## around renderer attachment in the original order.
class Plan:
	var all := false
	var proven := false
	var core_diagnostic := false
	var bridge_profile := false
	var engine4 := false
	var engine3 := false
	var engine2 := false
	var engine2_frame_only := false
	var engine2_no_troops := false
	var engine2_frozen := false
	var engine2_freeze_clock := 0.0
	var engine3_freeze_started := false
	var use_retained_troop_packets := false
	var use_retained_troop_mesh := false
	var use_ordered_troop_triangles := false
	var shared_atlas := false
	var use_batched_troop_bodies := false
	var renderer: Variant = null

static func before_renderer(battle: BattalionBattle, mode: String) -> Plan:
	var plan:=Plan.new()
	plan.all = mode == "optimized"
	var next_gen := mode == "next_gen"
	var native_army := next_gen or mode in ["army","parallel","army_only"]
	battle.individual.use_native_army = native_army
	battle.wards.native_workers = 4 if next_gen or mode in ["parallel","ward_batch_parallel"] else (2 if mode == "ward_batch_2" else (6 if mode == "ward_batch_6" else 1))
	battle.wards.use_batch_plan = mode in ["ward_batch","ward_batch_parallel","ward_batch_2","ward_batch_6","next_gen"]
	battle.individual.use_target_grid = plan.all or mode == "target"
	battle.individual.use_native_scores = plan.all or mode == "target"
	battle.rear_safety.use_native_pressure = plan.all or mode == "rear"
	battle.use_native_steering = plan.all or mode == "movement" or (native_army and mode != "army_only")
	battle.individual.use_role_index = plan.all or mode == "target"
	battle.wards.use_native_contacts = plan.all or mode in ["ward","recommended","army","parallel","next_gen"]
	battle.wards.stagger_safe_plans = false
	battle.wards.use_trajectory_cache = mode in ["ward","recommended","army","parallel","next_gen"]
	battle.wards.use_native_victims = mode in ["recommended","army","parallel","next_gen","ward_victims_only"]
	battle.wards.use_native_score = mode in ["recommended","army","parallel","next_gen","ward_score_only"]
	plan.core_diagnostic = mode in ["director_serial","director_thread","engine5_playable","engine5_core_serial","engine5_core_thread","engine5_core_no_troops"]
	plan.bridge_profile = mode == "engine5_bridge_profile"
	plan.engine4 = mode.begins_with("engine4_") or plan.bridge_profile
	plan.engine3 = mode.begins_with("engine3_") or plan.engine4
	plan.engine2 = mode.begins_with("engine2_") or plan.engine3
	plan.proven = plan.engine3 or mode in ["engine2_proven","engine2_proven_motion","engine2_open_nav","engine2_world","engine2_world_4","engine2_world_shadow","engine2_motion","engine2_motion_shadow","engine2_canvas","engine2_canvas_native","engine2_full","engine2_full_4","engine2_full_motion"]
	var grouped := plan.proven or mode in ["ward_grouped","ward_grouped_2","ward_grouped_4","ward_grouped_6","ward_combined","ward_combined_4","focused_all"]
	if grouped:
		battle.wards.use_native_victims = true
		battle.wards.use_grouped_victims = true
		battle.wards.native_workers = 2 if mode == "ward_grouped_2" else (6 if mode == "ward_grouped_6" else (4 if mode in ["ward_grouped_4","ward_combined_4"] else 1))
		battle.wards.use_batch_plan = plan.proven or mode in ["ward_combined","ward_combined_4"]
	# Keep the known-good ward mode serial at 200 units. Test independent
	# native world workers without changing ward worker count.
	battle.native_world.enabled = plan.engine4 or mode in ["engine2_world","engine2_world_4","engine2_world_shadow","engine2_full","engine2_full_4","engine2_full_motion","engine3_async_shadow","engine3_async","engine3_full","engine3_full_batch","engine3_full_async","engine3_no_troops"]
	battle.native_world.workers = 4 if mode in ["engine2_world_4","engine2_full_4"] else 1
	battle.native_world.shadow = mode in ["engine2_world_shadow","engine3_async_shadow"]
	battle.native_world.async_planning = mode in ["engine3_async_shadow","engine3_async","engine3_full_async"]
	battle.native_world.motion_enabled = mode in ["engine2_motion","engine2_motion_shadow","engine2_full_motion","engine3_motion_shadow","engine3_motion","engine3_full","engine3_full_batch","engine3_full_async","engine3_no_troops"]
	battle.native_world.persistent_motion = plan.engine3 and battle.native_world.motion_enabled
	battle.native_world.motion_shadow = mode in ["engine2_motion_shadow","engine3_motion_shadow"]
	battle.native_skeletons.enabled = plan.engine4
	battle.native_skeletons.shadow = mode in ["engine4_shadow","engine4_planned_shadow"]
	battle.native_skeletons.resident_brains = plan.engine4 and mode != "engine4_state"
	battle.native_skeletons.native_planned = plan.bridge_profile or mode in ["engine4_planned","engine4_planned_shadow","engine4_direct_shadow","engine4_full","engine4_thread","engine4_no_troops"]
	battle.native_skeletons.threaded = mode == "engine4_thread"
	battle.native_skeletons.measure_bridge = plan.bridge_profile
	battle.cover.use_empty_navigation = plan.engine3 or mode in ["engine2_open_nav","engine2_world","engine2_world_4","engine2_world_shadow","engine2_motion","engine2_motion_shadow","engine2_full","engine2_full_4","engine2_full_motion"]
	plan.engine2_frame_only = mode == "engine2_frame_only"
	plan.engine2_no_troops = plan.core_diagnostic or mode in ["engine2_no_troops","engine3_no_troops","engine4_no_troops"]
	plan.engine2_frozen = mode in ["engine2_frozen","engine3_frozen_legacy","engine3_frozen_native"]
	plan.engine2_freeze_clock = 10.0 if plan.engine3 and plan.engine2_frozen else 2.0
	plan.engine3_freeze_started = false
	if mode in ["engine2_canvas","engine2_canvas_native","engine2_full","engine2_full_4","engine2_full_motion"]:
		plan.renderer = {"kind":"retained"}
		plan.renderer.use_native_pose = mode != "engine2_canvas"
	elif plan.bridge_profile or mode in ["engine3_slots","engine3_snapshot","engine3_pose_shadow","engine3_batch","engine3_full","engine3_full_batch","engine3_full_async","engine3_frozen_native","engine4_direct_shadow","engine4_full","engine4_thread"]:
		plan.renderer = {"kind":"unified","use_native_pose":true}
		plan.renderer.snapshot_enabled = mode not in ["engine3_slots","engine3_pose_shadow"]
		plan.renderer.pose_shadow = mode in ["engine3_pose_shadow","engine4_direct_shadow"]
		plan.renderer.native_batch = mode in ["engine3_batch","engine3_full_batch"]
		plan.renderer.direct_skeleton_source = plan.engine4
	return plan

static func after_renderer(battle: BattalionBattle, mode: String, plan: Plan) -> void:
	battle.individual.use_squad_melee = mode in ["skeleton_batch","skeleton_combined","focused_all"]
	battle.individual.use_native_approach = mode in ["approach_batch","skeleton_combined","focused_all"]
	battle.individual.use_squad_motion = mode in ["skeleton_motion","skeleton_combined","focused_all","engine2_proven_motion"]
	battle.individual.use_local_query_reuse = plan.proven or mode in ["local_queries","focused_all"]
	battle.cover.use_native_screened = battle.individual.use_local_query_reuse
	plan.use_retained_troop_packets = mode in ["retained_pose","retained_mesh","focused_all"]
	plan.use_retained_troop_mesh = mode == "retained_mesh"
	battle.expanded_legion_movement = plan.all or mode == "movement"
	battle.distribute_plans = plan.all
	battle.cover.use_shot_cache = plan.all
	plan.use_ordered_troop_triangles = mode in ["ordered","ordered_atlas","next_gen"]
	plan.shared_atlas = mode == "ordered_atlas"
	plan.use_batched_troop_bodies = plan.all or mode in ["mesh","shader"] or plan.use_ordered_troop_triangles
