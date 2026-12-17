extends SceneTree
const LOC:=DevelopmentMapMenu.Location
var a
var checks:=0
var failures:=0
var cache_probe:=false
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=12: printerr("FAIL ",label)
func ticks(n: int) -> void:
	for i in n:
		a._physics_process(1.0/60.0)
func verify_depth(v: VillageA, f: float, player: Vector2, view: Rect2, points: PackedVector2Array) -> void:
	var d=a._village_depth
	var expected: Dictionary=v.prop_alpha.duplicate()
	for i in v.scenery.size():
		var item: Array=v.scenery[i]
		var key: Vector2=item[0]
		if not view.intersects(VillageA.prop_rect(item)):
			expected.erase(key)
		else:
			var target:=minf(v.desired_prop_alpha(item,points),v.prop_contact_alpha(item,player))
			expected[key]=v.OCCLUSION.fade(float(expected.get(key,1.0)),target,.037)
	if d.use_native_actor_packet:d.invalidate_native_actor_packet()
	d.prepare(f,player,view,.037,points)
	check(v.prop_alpha==expected,"exact fade state")
	for i in v.scenery.size():
		var item: Array=v.scenery[i]
		var shown:=view.intersects(VillageA.prop_rect(item))
		check(d.prop_is_presented(i)==shown,"prop culling")
		if shown:
			check(d.opacity[i]==float(expected[item[0]]),"prop opacity")
			check(d.force_outline[i]==v.prop_occludes(item,player),"exact forced outline")
	var slices:=v.people_draw_slices(f,d.depths)
	var player_slice: int=d.depths.bsearch(player.y+ForestPath.FOOT_OFFSET,false)
	for i in slices.size():
		var last:=-1
		for row in slices[i]:
			var node: Node2D=d.actors[row[0]]
			check(node.get_parent()==d.groups[i] and node.get_index()>last and node.position==row[1] and node.visible,"actor depth and interpolation")
			last=node.get_index()
		if i==player_slice:
			check(d.player_node.get_parent()==d.groups[i] and d.player_node.get_index()>last,"player follows actors in depth slice")
	for person in v.civilians:
		if person.body.hp<=0.0:
			check(not d.actors[person].visible,"dead actor hidden")
func verify_descriptors(v: VillageA) -> void:
	var all_points:=PackedVector2Array()
	for i in v.scenery.size():
		var item: Array=v.scenery[i]
		var d: Variant=a._village_depth._occlusion_descriptors[i]
		check((d!=null)==v.prop_is_static(item),"only static descriptors")
		var layer=a._village_depth
		var expected_material:ShaderMaterial
		if v is VillageEntrance:
			expected_material=v.fabric_material(item[1])
		elif not item[3] and item[1]==1:
			expected_material=v.wind.canopy(item[0].x)
		check(layer.props[i].material==expected_material,"cloth material stays on its owner")
		var furnace:bool=not v is VillageEntrance and not item[3] and item[1]==3
		if expected_material!=null or furnace:
			check(not layer.static_props[i] and d!=null,"animated prop retains occlusion without joining static draw")
		if d==null:continue
		var rect:=VillageA.prop_rect(item).grow(24.0)
		var points:=PackedVector2Array()
		for y in range(7):
			for x in range(7):
				var point:=rect.position+rect.size*Vector2(x/6.0,y/6.0)
				points.append(point)
				check(v.OCCLUSION.descriptor_occludes(d,point)==v.prop_occludes(item,point),"exact descriptor samples")
		all_points.append_array(points)
		check(v.OCCLUSION.descriptor_target_alpha(d,points)==v.desired_prop_alpha(item,points),"exact direct descriptor target")
	var boxes: Array[Rect2]=[]
	var depth_values:=PackedFloat64Array()
	var enabled:=PackedByteArray()
	for i in v.scenery.size():
		boxes.append(VillageA.prop_rect(v.scenery[i]).grow(24.0))
		depth_values.append(v.scenery[i][0].y)
		enabled.append(i%2)
	var batch:=BulletSimulation.scenery_candidate_batch(all_points,boxes,depth_values,enabled)
	check(batch.size()==boxes.size(),"batch shape")
	var index:=SceneryCandidateIndex.new()
	check(index.configure(boxes,depth_values),"indexed authored bounds")
	check(index.query(all_points,enabled)==batch,"indexed ordered candidates exact")
	var retained:=index.query(all_points,enabled)
	all_points.append(Vector2(-256,-256))
	check(index.query(all_points,enabled)==BulletSimulation.scenery_candidate_batch(all_points,boxes,depth_values,enabled),"indexed negative coordinates")
	check(retained==batch,"retained result immutable")
	for j in boxes.size():
		var r: Rect2=boxes[j]
		var edge:=PackedVector2Array([r.position,r.end,Vector2(r.position.x,depth_values[j]),r.get_center(),r.get_center()])
		check(index.query(edge,enabled)==BulletSimulation.scenery_candidate_batch(edge,boxes,depth_values,enabled),"exact bounds, strict depth, duplicates")
	all_points.resize(all_points.size()-1)

	for i in boxes.size():
		var expected:=BulletSimulation.scenery_candidates(all_points,boxes[i],depth_values[i]) if enabled[i]!=0 else PackedVector2Array()
		check(batch[i]==expected,"exact native batch slot")
	var indexed: Variant=v.OCCLUSION.frame_points(all_points)
	for i in v.scenery.size():
		var d: Variant=a._village_depth._occlusion_descriptors[i]
		if d==null:continue
		check(v.OCCLUSION.descriptor_target_alpha(d,indexed)==v.desired_prop_alpha(v.scenery[i],all_points),"exact indexed descriptor target")

func run() -> void:
	cache_probe="--exact-candidate-cache" in OS.get_cmdline_user_args()
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	if a._development_maps==null:
		a.free()
		quit(2)
		return
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	var rng:=RandomNumberGenerator.new()
	rng.seed=20261211
	for loc in [LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A]:
		a._start_development_map(loc)
		a.set_process(false)
		a.set_physics_process(false)
		a.player_hp=10000.0
		a.player_target.max_hp=10000.0
		var warm_v: VillageA=a.village
		var cover: FormationCover=a.battle.cover
		cover._route_graphs.clear()
		warm_v.warm_civilian_navigation()
		check(cover._route_graphs.size()==1,"one graph per preparation tick")
		warm_v.warm_civilian_navigation()
		check(cover._route_graphs.size()==2,"both civilian route fields prewarmed")
		var clearance: float=warm_v.civilians[0].body.movement_clearance
		var key: Array=[clearance,warm_v.safe_field]
		var graph: FormationCover.RouteGraph=cover._route_graphs[key]
		check(cover._route_graph(clearance,warm_v.safe_field)==graph,"prewarmed graph reused")
		var points_before:=graph.points.duplicate()
		cover._route_graphs.clear()
		check(cover._route_graph(clearance,warm_v.safe_field).points==points_before,"prewarm preserves exact graph nodes")
		a._begin_entry_combat()
		for i in 720:
			if is_instance_valid(a._engine6):
				break
			ticks(1)
		if not is_instance_valid(a._engine6):
			check(false,"native active")
			break
		a._process(0.0)
		var v: VillageA=a.village
		check(a._village_depth.village==v and a._village_depth.visible,"retained owner")
		verify_descriptors(v)
		a._pause_combat()
		check(paused and a._village_depth.village==null and not a._village_depth.visible,"pause restores exact inline rendering")
		a._resume_combat()
		a._process(0.0)
		check(not paused and a._village_depth.village==v and a._village_depth.visible,"resume restores retained owner")
		# Render-only fixture: mutate mirrors without stepping native combat.
		# Cover depth boundary equality, off-screen culling, movement, death,
		# and fade states with many different actor/player positions.
		a._village_depth.skip_settled_static_props="--settled-props" in OS.get_cmdline_user_args()
		a._village_depth.retain_empty_background="--empty-background" in OS.get_cmdline_user_args()
		a._village_depth.reuse_exact_candidate_batch=cache_probe
		a._village_depth.use_indexed_prop_candidates=not "--linear-props" in OS.get_cmdline_user_args()
		a._village_depth.use_native_actor_packet=not "--reference-actor" in OS.get_cmdline_user_args() and not "--actor-layout" in OS.get_cmdline_user_args() and not "--compact-pose" in OS.get_cmdline_user_args()
		a._village_depth.reuse_actor_layout="--actor-layout" in OS.get_cmdline_user_args()
		a._village_depth.use_native_static_occlusion="--native-static-occlusion" in OS.get_cmdline_user_args()
		a._village_depth.reuse_compact_pose_key="--compact-pose" in OS.get_cmdline_user_args()
		var field: Rect2=v.map_field
		for step in 40:
			var player:=field.position+Vector2(rng.randf(),rng.randf())*field.size
			var points:=PackedVector2Array([player])
			for i in v.civilians.size():
				var p: VillageA.Civilian=v.civilians[i]
				var pos:=field.position+Vector2(rng.randf(),rng.randf())*field.size
				if i==0 and not a._village_depth.depths.is_empty():
					pos.y=a._village_depth.depths[step%a._village_depth.depths.size()]-ForestPath.FOOT_OFFSET
				p.body.previous=pos
				p.body.position=pos if i==0 else pos+Vector2(2,3)
				p.body.velocity=Vector2(25,0) if step%2==0 else Vector2.ZERO
				p.body.attack_direction=Vector2.LEFT if step%2==0 else Vector2.RIGHT
				p.body.hp=0.0 if i==1 and step%3==0 else p.body.max_hp
				points.append(p.body.previous.lerp(p.body.position,.5))
			var view:=field.grow(200) if step%2==0 else Rect2(player-Vector2(300,250),Vector2(600,500))
			verify_depth(v,.5,player,view,points)
			if step%5==0:verify_depth(v,.5,player,view,points)
		if a._village_depth.use_native_actor_packet:
			check(a._village_depth.native_actor_snapshot_count>0 and a._village_depth.native_actor_frame_count>0,"native packet actually exercised")
		if a._village_depth.reuse_actor_layout:
			check(a._village_depth.actor_layout_reuses>0 and a._village_depth.actor_layout_rebuilds>0,"both layout paths exercised")
		if a._village_depth.use_indexed_prop_candidates:
			var index: SceneryCandidateIndex=a._village_depth._prop_candidate_index
			check(index!=null and index.statistics().queries>0,"indexed prop path exercised")
			if index!=null:print("SCENERY_INDEX_WORK ",JSON.stringify(index.statistics()))
		if cache_probe:
			check(a._village_depth._candidate_batch_cache.hits>0,"repeated exact input exercised cache")
		a._village_depth.reuse_exact_candidate_batch=false
		a._stop_engine6()
		a._process(0.0)
		check(a._village_depth.village==null and not a._village_depth.visible and a._village_depth.get_child_count()==0,"release on native handoff")
		await process_frame
	a._reset_forest()
	check(a._village_depth.village==null,"reset owner")
	a.free()
	await process_frame
	print("VILLAGE_DEPTH_STATE checks=",checks," failures=",failures)
	quit(int(failures>0))
