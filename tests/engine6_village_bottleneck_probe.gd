extends "res://tests/engine6_tail_profile.gd"
# Render-only ablation: identical frozen world and retained commands, each
# visibility switch applied once outside the timed region. No gameplay edits.
var results: Array=[]
var original: Dictionary={}
func collect_nodes() -> void:
	original.clear()
	var candidates: Array=[a._engine6,a._retained_ground,a._village_depth.background]
	candidates.append_array(a._village_depth.groups)
	candidates.append_array(a._village_depth.actors.values())
	candidates.append(a._village_depth.player_node)
	candidates.append_array(a._village_depth.props)
	candidates.append_array(a._village_depth.outlines)
	for child in a.get_children():
		if child is CanvasLayer:
			candidates.append(child)
	for node in candidates:
		if is_instance_valid(node):original[node]=node.visible
func restore_nodes() -> void:
	for node in original:
		if is_instance_valid(node):node.visible=original[node]
func mask(kind: String) -> void:
	restore_nodes()
	var nodes: Array=[]
	match kind:
		"native":nodes=[a._engine6]
		"actors":nodes=a._village_depth.groups
		"residents":nodes=a._village_depth.actors.values()
		"player":nodes=[a._village_depth.player_node]
		"props":nodes=a._village_depth.props.duplicate();nodes.append_array(a._village_depth.outlines)
		"outlines":nodes=a._village_depth.outlines
		"details":nodes=[a._village_depth.background]
		"ground":nodes=[a._retained_ground]
		"hud":
			for child in a.get_children():
				if child is CanvasLayer:nodes.append(child)
		"all_depth":nodes=[a._village_depth]
	for node in nodes:
		if is_instance_valid(node):node.hide()
func stat(values: PackedFloat64Array) -> Dictionary:
	if values.is_empty():return {}
	values.sort()
	var total:=0.0
	for v in values:total+=v
	return {"mean":total/values.size(),"p99":values[mini(values.size()-1,int(values.size()*.99))],"max":values[-1],"n":values.size()}
func measure(label: String,kind: String,update: bool=false) -> void:
	mask(kind)
	var before: String=a._engine6.statistics().checksum
	for i in 12:await drawn()
	var warm:=Time.get_ticks_usec()
	while Time.get_ticks_usec()-warm<700000:
		await process_frame
		if update:a._process(0.0)
	var frame:=PackedFloat64Array()
	var cpu:=PackedFloat64Array()
	var gpu:=PackedFloat64Array()
	var calls:=PackedFloat64Array()
	var objects:=PackedFloat64Array()
	var last:=Time.get_ticks_usec()
	var start:=last
	while Time.get_ticks_usec()-start<2300000:
		await process_frame
		var now:=Time.get_ticks_usec()
		frame.append((now-last)/1000.0)
		last=now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		objects.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		if update:a._process(0.0)
	var row: Dictionary={"label":label,"hidden":kind,"update":update,"frame":stat(frame),"cpu":stat(cpu),"gpu":stat(gpu),"calls":stat(calls),"objects":stat(objects),"window":str(DisplayServer.window_get_size()),"checksum":before}
	check(before==a._engine6.statistics().checksum,"simulation fixed "+label)
	results.append(row)
	print("ABLATION ",JSON.stringify(row))
	restore_nodes()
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
	var focused: bool="--focused" in OS.get_cmdline_user_args()
	var pairs: Array=[["village",LOC.VILLAGE_A],["entrance",LOC.VILLAGE_ENTRANCE],["hall",LOC.LORD_HALL]]
	if focused:pairs=[["village",LOC.VILLAGE_A],["hall",LOC.LORD_HALL]]
	for pair in pairs:
		if not check(setup_normal(pair[1],0),"setup "+pair[0]):break
		a._perf_render_fraction_override=.5
		a._combat_profile.enabled=false
		for i in 30:
			a._process(1.0/60)
			await drawn()
		collect_nodes()
		if not focused:await measure(pair[0]+"_update","none",true)
		await measure(pair[0]+"_base_a","none")
		if focused:
			for kind in (["residents","player","hud","props"] if pair[0]=="village" else ["hud"]):
				await measure(pair[0]+"_"+kind,kind)
			await measure(pair[0]+"_base_b","none")
			for kind in (["props","hud","player","residents"] if pair[0]=="village" else ["hud"]):
				await measure(pair[0]+"_"+kind+"_repeat",kind)
		elif pair[0]=="village":
			for kind in ["actors","props","details","ground","native","hud","outlines"]:
				await measure(pair[0]+"_"+kind,kind)
			await measure(pair[0]+"_base_b","none")
			for kind in ["native","ground","details","props","actors"]:
				await measure(pair[0]+"_"+kind+"_repeat",kind)
			await measure(pair[0]+"_base_c","none")
		elif pair[0]=="entrance":
			for kind in ["actors","props","details","ground","native"]:
				await measure(pair[0]+"_"+kind,kind)
		else:
			await measure(pair[0]+"_native","native")
		await measure(pair[0]+"_base_end","none")
		restore_nodes()
		original.clear()
		a._stop_engine6()
		await drawn()
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_village_bottleneck_focused.json" if focused else "user://engine6_village_bottleneck_probe.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"results":results,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("ABLATION_DONE rows=",results.size()," checks=",checks," failed=",failed)
	quit(int(failed))
