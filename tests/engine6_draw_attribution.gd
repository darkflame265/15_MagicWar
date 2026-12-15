extends "res://tests/engine6_dynamic_retention_profile.gd"
# Actual per-viewport draw calls, one group hidden at a time. A hidden
# parent can affect descendants and renderer batching; deltas are marginal.
func collect() -> Dictionary:
	var calls:=PackedFloat64Array()
	var cpu:=PackedFloat64Array()
	var gpu:=PackedFloat64Array()
	for j in 4:await drawn()
	for j in 24:
		await drawn()
		calls.append(RenderingServer.viewport_get_render_info(root.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	return {"calls":dist(calls),"cpu":dist(cpu),"gpu":dist(gpu)}

func bracket_groups()->bool:
	return false

func configure_attribution()->void:
	a._battle_skill_bar.group_disjoint_slots=false

func selected_specs()->Array:
	return specs.slice(5)

func pair(spec: Array) -> void:
	var label: String=spec[0]
	CombatEffects._profile_clock_usec=100000000
	if not check(setup_normal(spec[1],spec[2]),"setup "+label):return
	configure_attribution()
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._combat_profile.enabled=false
	a._perf_render_fraction_override=.5
	for i in (90 if spec[2]==1 else 150):ticks(1)
	for i in 5:await paint()
	var h: IndependentBattleHost=a._engine6.host
	var checksum: String=h.statistics().checksum
	var groups: Dictionary=h.diagnostic_visible_canvas_items()
	var nodes: Dictionary={"hud_all":[a.hud,a.skill_hud,a._hud_margins,a._hud_motion,a._hud_icon_base,a._resource_hud,a._hud_backdrop],"hud_skill":[a.skill_hud,a._hud_icon_base,a._hud_backdrop],"hud_resource":[a._resource_hud],"hud_info":[a.hud],"hud_motion":[a._hud_motion],"script_bullets":[a.bullets],"script_attacks":[a._world_attack_packet],"script_impacts":[a._world_impact_packet],"script_skills":[a._world_skill_packet],"world_background":[a._native_world_floor,a._native_world_background,a._native_world_portal,a._native_world_before_props,a._native_world_after_props],"player_shield":[a._native_world_shield],"damage":[a._damage_visual]}
	nodes["world_floor"]=[a._native_world_floor]
	nodes["world_markers"]=[a._native_world_background,a._native_world_portal]
	nodes["world_props"]=[a._native_world_before_props,a._native_world_after_props]
	if is_instance_valid(a._lord_visual):
		nodes["lord_all"]=[a._lord_visual]
		nodes["lord_shield"]=[a._lord_shield_base]
		nodes["lord_warnings"]=[a._convergence_warning,a._blade_warning]
		for j in a._lord_tick_layers.size():nodes["lord_tick_"+str(j)]=[a._lord_tick_layers[j]]
	var rows: Dictionary={}
	var brackets:Dictionary={}
	var baseline:=await collect()
	check(baseline.calls.mean_ms>0,"canvas draw counters available "+label)
	for key in groups:
		var local_before:Dictionary=await collect() if bracket_groups() else {}
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,false)
		rows[key]=await collect()
		for rid in groups[key]:RenderingServer.canvas_item_set_visible(rid,true)
		if bracket_groups():brackets[key]=[local_before,await collect()]
	for key in nodes:
		var local_before:Dictionary=await collect() if bracket_groups() else {}
		var changed: Array[CanvasItem]=[]
		for n in nodes[key]:
			if is_instance_valid(n) and n.visible:
				changed.append(n)
				n.hide()
		rows[key]=await collect()
		for n in changed:n.show()
		if bracket_groups():brackets[key]=[local_before,await collect()]
	var local_before:Dictionary=await collect() if bracket_groups() else {}
	var tint: Color=a.self_modulate
	a.self_modulate=Color(tint,0)
	rows["arena_root_only"]=await collect()
	a.self_modulate=tint
	if bracket_groups():brackets["arena_root_only"]=[local_before,await collect()]
	var restored:=await collect()
	check(checksum==h.statistics().checksum,"same native state "+label)
	check(baseline.calls.mean_ms==restored.calls.mean_ms,"restored calls "+label)
	var row: Dictionary={"label":label,"baseline":baseline,"restored":restored,"hidden":rows,"brackets":brackets,"units":a._engine6.records.size(),"bullets":a.bullets.count if spec[2]>0 else a._engine6.bullet_count}
	pairs.append(row)
	print("DRAW_ATTRIBUTION ",JSON.stringify(row))
	a._perf_render_fraction_override=-1
	a._stop_engine6()
	await drawn()

func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	if DisplayServer.get_name()=="headless" or a._development_maps==null:
		a.free()
		quit(2)
		return
	await drawn()
	a._close_development_maps()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(2560,1440))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	await drawn()
	await drawn()
	for spec in selected_specs():await pair(spec)
	CombatEffects._profile_clock_usec=-1
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_draw_attribution.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":pairs,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("DRAW_ATTRIBUTION_DONE checks=",checks," failed=",failed)
	quit(int(failed or pairs.size()!=selected_specs().size()))
