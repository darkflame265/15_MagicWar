extends Node2D
# Native civilian presentation only. All items remain at the original z=0
# depth order, behind the arena's live spell/feedback canvas and native z=1.
var arena
const ContactShadow := preload("res://ui/combat/contact_shadow.gd")
const OCCLUSION=preload("res://battlefield/scenery_occlusion.gd")
var reuse_presentation_state:=true
# Diagnostic modes: 0 original, 1 no rings, 2 rings only, 3 body atlas,
# 4 ordered body+ring texture batching, measured in actual combat.
var resident_render_mode:=4:
	set(value):
		if resident_render_mode==value:return
		resident_render_mode=value
		invalidate_native_actor_packet()
		keys.clear()
		for node in actors.values():node.queue_redraw()
var resident_atlas=preload("res://ui/combat/resident_render_atlas.gd").new()
var resident_atlas_ready:=false
var resident_atlas_attempted:=false
var reuse_actor_prepare:=true
# Retained native actor preparation: snapshot simulation-owned pose inputs once per physics epoch.
# Keep the existing ordered canvas nodes and GDScript draw callbacks.
var use_native_actor_packet:=true:
	set(value):
		if use_native_actor_packet==value:return
		use_native_actor_packet=value
		keys.clear()
		_native_actor_dirty=true
		_actor_layout_valid=false
		# Discard cached node state when switching back to reference.
		_native_actor_packet=null
var _native_actor_packet: VillageActorPacket
var _native_actor_dirty:=true
var _native_actor_clock:=-INF
var native_actor_snapshot_count:=0
var native_actor_frame_count:=0

func invalidate_native_actor_packet() -> void:
	_native_actor_dirty=true

var reuse_actor_layout:=false
var reuse_compact_pose_key:=false
var _actor_nodes: Array[Node2D]=[]
var _actor_slices:=PackedInt32Array()
var _actor_layout_valid:=false
var _actor_player_slice:=-1
var actor_layout_rebuilds:=0
var actor_layout_reuses:=0
var use_native_static_occlusion:=false
var _native_descriptors: Array=[]
var _actor_orders:=PackedInt32Array()
var _actor_occupied:=PackedByteArray()

# A run may cross an empty depth group, never a visible actor or outline.
# Static texture commands retain authored order and the original modulation.
var reuse_static_runs:=true
# Diagnostic candidates, enabled only after matched render acceptance.
var skip_settled_static_props:=false
var retain_empty_background:=false
var use_static_run_meshes:=false:
	set(value):
		if use_static_run_meshes==value:return
		use_static_run_meshes=value
		for i in props.size():
			if static_props[i] and props[i].visible:props[i].queue_redraw()
# One cache entry per run head: bounded by authored scenery count.
var _static_run_meshes: Dictionary={}
var static_mesh_draws:=0
var static_mesh_builds:=0
var _background_was_empty:=false
var retain_background_commands:=true
var _background_command_key: Array=[]
var background_command_draws:=0
var settled_static_skips:=0
var background_empty_skips:=0
var _runs_active:=false
var _runs_dirty:=true
var _run_end:=PackedInt32Array()
var _prop_shown:=PackedByteArray()
var _prop_slice:=PackedInt32Array()
var _slice_occupied:=PackedByteArray()
var village: VillageA
var background: Node2D
var ground_details: Node2D
var reuse_shield_packet:=true
var shield_packet: Node2D
var grave_packet: Node2D
var _grave_key: Array=[]
var _shield_retained:=false
var grave_draws:=0
var reuse_ground_details:=true
var _ground_detail_key: Array=[]
var _ground_detail_valid:=false
var reuse_player_packet:=true
var player_draws:=0
var ground_detail_draws:=0
var _ground_retained:=false
var groups: Array[Node2D]=[]
var props: Array[Node2D]=[]
var outlines: Array[Node2D]=[]
var depths: Array[float]=[]
var bounds: Array[Rect2]=[]
var static_props: Array[bool]=[]
var reuse_prop_descriptors:=true
var prop_atlas=preload("res://ui/combat/scenery_sprite_atlas.gd").new()
var prop_atlas_owner_id:=0
var prop_atlas_regions: Array[Rect2i]=[]
var reuse_prop_atlas:=true:
	set(value):
		if reuse_prop_atlas==value:return
		reuse_prop_atlas=value
		for i in props.size():
			if static_props[i] and props[i].visible:props[i].queue_redraw()

func clear_prop_atlas() -> void:
	_static_run_meshes.clear()
	prop_atlas=preload("res://ui/combat/scenery_sprite_atlas.gd").new()
	prop_atlas_owner_id=0
	prop_atlas_regions.clear()

func prepare_prop_atlas(owner: VillageA) -> bool:
	if prop_atlas_owner_id==owner.get_instance_id():return prop_atlas.texture!=null
	clear_prop_atlas()
	prop_atlas_owner_id=owner.get_instance_id()
	var descriptors: Array=[]
	for item in owner.scenery:
		descriptors.append(owner.static_occlusion_descriptor(item))
	if not prop_atlas.build(descriptors):return false
	for d in descriptors:
		prop_atlas_regions.append(prop_atlas.region_for(d))
	return true
var _occlusion_descriptors: Array=[]
var _candidate_bounds: Array[Rect2]=[]
var _outline_bounds: Array[Rect2]=[]
var _outline_polygons: Array[PackedVector2Array]=[]
var reuse_candidate_batch:=true
var use_indexed_prop_candidates:=true
var _prop_candidate_index: SceneryCandidateIndex
# Pending active matched FPS / pixel acceptance.
var _candidate_batch_cache:=OCCLUSION.CandidateBatchCache.new()
var reuse_exact_candidate_batch:=false:
	set(value):
		if reuse_exact_candidate_batch==value:return
		reuse_exact_candidate_batch=value
		_candidate_batch_cache.invalidate()
var reuse_empty_candidates:=true
var _cached_candidates: Array[PackedVector2Array]=[]
var _cached_targets:=PackedFloat64Array()
var _cached_target_valid:=PackedByteArray()
var reuse_outline_packet:=true
var _prop_depths:=PackedFloat64Array()
var _batch_visible:=PackedByteArray()
var _batch_view:=Rect2()
var _batch_view_valid:=false
var reuse_batch_visibility:=true
var _outline_points: Array[Vector2]=[]
var _outline_modes:=PackedInt32Array()
var actors: Dictionary={}
var entries: Dictionary={}
var keys: Dictionary={}
var player_node: Node2D
var player_point:=Vector2.ZERO
var draw_counts: Dictionary={"static_prop":0,"dynamic_prop":0,"actor":0}
var fraction:=0.0
var opacity: Array[float]=[]
var force_outline: Array[bool]=[]
var dynamic_prop_keys: Dictionary={}
var reuse_idle_impact:=true
var reuse_dynamic_props := true:
	set(value):
		reuse_dynamic_props=value
		dynamic_prop_keys.clear()

func clear_stage() -> void:
	_static_run_meshes.clear()
	_native_actor_packet=null
	_native_actor_dirty=true
	_native_actor_clock=-INF
	_background_was_empty=false
	_background_command_key.clear()
	hide()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	village=null
	background=null
	ground_details=null
	shield_packet=null
	grave_packet=null
	_grave_key.clear()
	_shield_retained=false
	_ground_detail_key.clear()
	_ground_detail_valid=false
	_ground_retained=false
	player_node=null
	groups.clear()
	props.clear()
	outlines.clear()
	depths.clear()
	bounds.clear()
	static_props.clear()
	_occlusion_descriptors.clear()
	_candidate_bounds.clear()
	_outline_bounds.clear()
	_outline_polygons.clear()
	_prop_depths.clear()
	_cached_candidates.clear()
	_cached_targets.clear()
	_cached_target_valid.clear()
	_batch_visible.clear()
	_batch_view_valid=false
	_candidate_batch_cache.configure([],PackedFloat64Array())
	_prop_candidate_index=null
	_outline_points.clear()
	_outline_modes.clear()
	actors.clear()
	entries.clear()
	keys.clear()
	opacity.clear()
	force_outline.clear()
	dynamic_prop_keys.clear()
	_run_end.clear()
	_prop_shown.clear()
	_prop_slice.clear()
	_slice_occupied.clear()
	_actor_nodes.clear()
	_actor_slices.clear()
	_actor_layout_valid=false
	_actor_player_slice=-1
	_native_descriptors.clear()
	_actor_orders.clear()
	_actor_occupied.clear()
	_runs_dirty=true

func _node(parent: Node) -> Node2D:
	var item:=Node2D.new()
	item.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(item)
	return item

func setup(owner: VillageA) -> void:
	clear_stage()
	village=owner
	background=_node(self)
	preload("res://ui/combat/world_layers.gd").apply(background,-50)
	background.draw.connect(_draw_background)
	ground_details=_node(background)
	ground_details.show_behind_parent=true
	ground_details.draw.connect(_draw_ground_details)
	ground_details.hide()
	shield_packet=preload("res://ui/combat/shield_render_packet.gd").new()
	background.add_child(shield_packet)
	preload("res://ui/combat/world_layers.gd").apply(shield_packet,-20)
	shield_packet.setup()
	grave_packet=_node(background)
	preload("res://ui/combat/world_layers.gd").apply(grave_packet,-40)
	grave_packet.draw.connect(_draw_graves)
	grave_packet.hide()
	var back: float=-INF
	for i in village.scenery.size():
		var item: Array=village.scenery[i]
		var depth: float=item[0].y
		if depth>back:
			depths.append(depth)
			groups.append(_node(self))
		back=depth
		var prop:=_node(self)
		if village is VillageEntrance:
			prop.material=village.fabric_material(item[1])
		elif village.wind!=null and not item[3] and item[1]==1:
			prop.material=village.wind.canopy(item[0].x)
		props.append(prop)
		_run_end.append(i+1)
		_prop_shown.append(0)
		_prop_slice.append(groups.size()-1)
		bounds.append(VillageA.prop_rect(item))
		# Cloth and fire keep their static occlusion masks, but need their own
		# draw commands so a shader or flicker never affects a neighbouring run.
		var forge:bool=not village is VillageEntrance and not item[3] and item[1]==3
		static_props.append(village.prop_is_static(item) and prop.material==null and not forge)
		var descriptor: Variant=village.static_occlusion_descriptor(item)
		_occlusion_descriptors.append(descriptor)
		_candidate_bounds.append(bounds[i].grow(24.0))
		_prop_depths.append(depth)
		_cached_candidates.append(PackedVector2Array())
		_cached_targets.append(1.0)
		_cached_target_valid.append(0)
		_batch_visible.append(1)
		_outline_points.append(Vector2.INF)
		_outline_modes.append(-1)
		var geometry:=village.render_footprint(item)
		_outline_bounds.append((geometry[1] as Rect2).grow(91.0))
		_outline_polygons.append(geometry[0])
		opacity.append(1.0)
		prop.draw.connect(_draw_prop.bind(i))
		var outline:=_node(self)
		outlines.append(outline)
		force_outline.append(false)
		outline.draw.connect(_draw_outline.bind(i))
	_candidate_batch_cache.configure(_candidate_bounds,_prop_depths)
	groups.append(_node(self))
	_slice_occupied.resize(groups.size())
	_slice_occupied.fill(0)
	_actor_orders.resize(groups.size())
	_actor_occupied.resize(groups.size())
	player_node=preload("res://ui/combat/player_render_packet.gd").new()
	groups[0].add_child(player_node)
	player_node.setup(arena,"village_depth_player")
	player_node.rendered.connect(func():player_draws+=1)
	for person in village.civilians:
		var node:=_node(groups[0])
		node.hide()
		actors[person]=node
		entries[person]=[[person,Vector2.ZERO]]
		node.draw.connect(_draw_actor.bind(person))
	show()

func prepare(f: float,player: Vector2,view: Rect2,delta: float,occluders: PackedVector2Array) -> void:
	fraction=f
	player_point=player
	var started: int=arena._combat_profile.stamp()
	_prepare_ground_details()
	_prepare_shield_and_graves()
	# Only omit a draw whose exact authored inputs produce no commands.
	# Clear the previously retained commands on transition to empty.
	var can_retain: bool=retain_background_commands and not retain_empty_background and _ground_retained and _shield_retained and arena._retained_ground_map==village and arena._retained_ground.visible and arena._village_active
	if can_retain:
		var key: Array=arena._world_background_render_key(player_point,false,true)
		if key!=_background_command_key:
			_background_command_key=key
			background.queue_redraw()
		_background_was_empty=false
	else:
		_background_command_key.clear()
		var empty_background:=retain_empty_background and _background_is_empty()
		if not empty_background or not _background_was_empty:
			background.queue_redraw()
		else:
			background_empty_skips+=1
		_background_was_empty=empty_background
	if reuse_actor_prepare:
		_prepare_actors(f,player)
	else:
		if _native_actor_packet!=null:
			_native_actor_packet=null
			keys.clear()
		_actor_layout_valid=false
		var slices:=village.people_draw_slices(f,depths)
		var player_slice:=depths.bsearch(player.y+ForestPath.FOOT_OFFSET,false)
		for person in actors:
			if person.body.hp<=0.0:
				actors[person].hide()
		for i in slices.size():
			var occupied:=int(not slices[i].is_empty() or i==player_slice)
			if _slice_occupied[i]!=occupied:
				_slice_occupied[i]=occupied
				_runs_dirty=true
			var group:=groups[i]
			var order:=0
			for entry in slices[i]:
				var person: VillageA.Civilian=entry[0]
				var point: Vector2=entry[1]
				var node: Node2D=actors[person]
				if node.get_parent()!=group:
					node.reparent(group,false)
				if node.get_index()!=order:
					group.move_child(node,order)
				order+=1
				if not reuse_presentation_state or node.position!=point:node.position=point
				if not reuse_presentation_state or not node.visible:node.show()
				var u:=person.body
				var clock:=village.area.battle.clock
				var dynamic: bool=not village.area.combat_started or person.melee.pose(clock)>=0 or (person.state!=VillageA.State.WORK and clock-person.notice_at<0.55)
				# Every active-combat non-melee/non-notice pose uses only these
				# discrete animation choices, tint and the node's position.
				var moving:=u.velocity.length_squared()>144.0
				var key: Array=[person.job,person.appearance_variant,person.state,u.attack_direction,u.hit_radius,moving,
					moving and sin(clock*11.0+person.offset)<0.0,moving and sin(clock*10.0+person.offset)<0.0,
					CombatEffects.now()-u.hit_at<0.12]
				if not reuse_presentation_state:entries[person]=[[person,Vector2.ZERO]]
				# Active melee and notice draw in local coordinates as well;
				# preparation has world-space sockets and is excluded by owner.
				if person.job == VillageA.Job.CHIEF and person.state == VillageA.State.WORK:
					key.append(CivilianPose.chief_frame(clock))
				if dynamic or not keys.has(person) or keys[person]!=key:
					node.queue_redraw()
				if dynamic:
					keys.erase(person)
				else:
					keys[person]=key
			if i==player_slice:
				if player_node.get_parent()!=group:
					player_node.reparent(group,false)
				if player_node.get_index()!=order:
					group.move_child(player_node,order)
	_prepare_player()
	arena._combat_profile.record("village_depth_actor_prepare",started)
	started=arena._combat_profile.stamp()
	# For ordinary village rosters, one exact native scan per owner.
	# Keep the existing spatial grid path for dense scenes.
	var batch: Array=[]
	if reuse_candidate_batch and arena._perf_shared_scenery_queries and occluders.size()<96:
		# The same immutable bounds drive display culling and native candidate
		# generation. Reuse the mask until the exact view changes.
		if reuse_batch_visibility:
			if not _batch_view_valid or _batch_view!=view:
				_batch_view=view
				_batch_view_valid=true
				for i in bounds.size():_batch_visible[i]=int(view.intersects(bounds[i]))
		else:
			_batch_view_valid=false
			_batch_visible.fill(1)
		if use_native_static_occlusion and reuse_prop_descriptors and not reuse_exact_candidate_batch:
			if _native_descriptors.size()!=_occlusion_descriptors.size():
				_native_descriptors.clear()
				for descriptor in _occlusion_descriptors:
					_native_descriptors.append([descriptor.bounds,descriptor.image,descriptor.source] if descriptor!=null else [])
			batch=BulletSimulation.scenery_resolve_batch(occluders,_candidate_bounds,_prop_depths,_batch_visible,_native_descriptors,player)
		elif reuse_exact_candidate_batch:
			batch=_candidate_batch_cache.query(occluders,_batch_visible)
		elif use_indexed_prop_candidates:
			if _prop_candidate_index==null:
				_prop_candidate_index=SceneryCandidateIndex.new()
				if not _prop_candidate_index.configure(_candidate_bounds,_prop_depths):
					_prop_candidate_index=null
			if _prop_candidate_index!=null:batch=_prop_candidate_index.query(occluders,_batch_visible)
			if batch.size()!=_candidate_bounds.size():
				batch=BulletSimulation.scenery_candidate_batch(occluders,_candidate_bounds,_prop_depths,_batch_visible)
		else:
			batch=BulletSimulation.scenery_candidate_batch(occluders,_candidate_bounds,_prop_depths,_batch_visible)
	elif reuse_exact_candidate_batch:
		_candidate_batch_cache.invalidate()
	var scenery_points: Variant=OCCLUSION.frame_points(occluders,arena._perf_shared_scenery_queries) if batch.is_empty() else null
	var debug: bool=arena.show_battle_debug
	for i in props.size():
		var item: Array=village.scenery[i]
		var prop:=props[i]
		var outline:=outlines[i]
		var shown:=int(_batch_visible[i]) if reuse_batch_visibility and not batch.is_empty() else int(view.intersects(bounds[i]))
		if _prop_shown[i]!=shown:
			_prop_shown[i]=shown
			_runs_dirty=true
		if shown==0:
			prop.hide()
			outline.hide()
			village.prop_alpha.erase(item[0])
			_outline_points[i]=Vector2.INF
			_outline_modes[i]=-1
			continue
		# Same conservative head/body broad phase as SceneryOcclusion.
		var candidate_bounds:=_candidate_bounds[i] if reuse_prop_descriptors else bounds[i].grow(24.0)
		var candidates: Variant=scenery_points
		if not batch.is_empty():
			candidates=batch[i]
		elif not (scenery_points is OCCLUSION.FramePoints):
			var local:=PackedVector2Array()
			for point in occluders:
				if point.y<item[0].y and candidate_bounds.has_point(point):
					local.append(point)
			candidates=local
		# The existing candidate batch already proves no actor can sample
		# this static sprite. Settled alpha/outline require no new commands.
		# Preserve the public fade dictionary, including offscreen re-entry.
		if skip_settled_static_props and reuse_prop_descriptors and reuse_empty_candidates and static_props[i] and candidates is PackedVector2Array and candidates.is_empty() and not debug and opacity[i]==OCCLUSION.NORMAL_ALPHA and not force_outline[i] and not outline.visible and not _outline_bounds[i].has_point(player) and not candidate_bounds.has_point(player) and village.prop_contact_alpha(item,player)==OCCLUSION.NORMAL_ALPHA:
			var key: Vector2=item[0]
			if village.prop_alpha.has(key) and float(village.prop_alpha[key])==OCCLUSION.NORMAL_ALPHA:
				# Do not pretend the cached outline was evaluated at a new
				# point unless the conservative candidate bounds exclude it.
				_outline_points[i]=player
				_outline_modes[i]=0
				settled_static_skips+=1
				continue
		var descriptor: Variant=_occlusion_descriptors[i] if reuse_prop_descriptors else null
		var value: float
		var direct: bool=reuse_empty_candidates and candidates is PackedVector2Array
		if candidates is Vector2i:
			var target:=minf(OCCLUSION.OCCLUDED_ALPHA if candidates.x!=0 else OCCLUSION.NORMAL_ALPHA,village.prop_contact_alpha(item,player))
			var key: Vector2=item[0]
			value=OCCLUSION.fade(float(village.prop_alpha.get(key,OCCLUSION.NORMAL_ALPHA)),target,delta)
			village.prop_alpha[key]=value
		elif descriptor!=null or (direct and candidates.is_empty()):
			var occlusion_target:=OCCLUSION.NORMAL_ALPHA
			if not direct:
				occlusion_target=OCCLUSION.descriptor_target_alpha(descriptor,candidates)
			elif not candidates.is_empty():
				# Static image source: identical ordered candidate points give
				# identical alpha tests. Dynamic image frames never reuse them.
				if _cached_target_valid[i]!=0 and _cached_candidates[i]==candidates:
					occlusion_target=_cached_targets[i]
				else:
					occlusion_target=OCCLUSION.descriptor_target_alpha(descriptor,candidates)
					_cached_candidates[i]=candidates
					_cached_targets[i]=occlusion_target
					_cached_target_valid[i]=1
			var target:=minf(occlusion_target,village.prop_contact_alpha(item,player))
			var key: Vector2=item[0]
			value=OCCLUSION.fade(float(village.prop_alpha.get(key,OCCLUSION.NORMAL_ALPHA)),target,delta)
			village.prop_alpha[key]=value
		else:
			value=village.update_prop_alpha(item,candidates,delta,player)
		if opacity[i]!=value:
			opacity[i]=value
			if static_props[i]:_runs_dirty=true
		if not static_props[i] and (not reuse_presentation_state or not prop.visible):prop.show()
		if static_props[i]:
			pass # static owner and modulation are set by _sync_static_runs
		elif not reuse_dynamic_props:
			prop.queue_redraw()
		else:
			var key:=village.prop_dynamic_key(item,value,reuse_idle_impact)
			if not dynamic_prop_keys.has(i) or dynamic_prop_keys[i]!=key:
				prop.queue_redraw()
				dynamic_prop_keys[i]=key
		# Static source and exact player position imply identical forced outline.
		var force: bool=candidates.y!=0 if candidates is Vector2i else force_outline[i] if reuse_outline_packet and descriptor!=null and _outline_points[i]==player else candidate_bounds.has_point(player) and (OCCLUSION.descriptor_occludes(descriptor,player) if descriptor!=null else village.prop_occludes(item,player))
		force_outline[i]=force
		var outline_bounds: Rect2=_outline_bounds[i] if reuse_prop_descriptors else (village.render_footprint(item)[1] as Rect2).grow(91.0)
		var show_outline: bool=debug or force or outline_bounds.has_point(player)
		if outline.visible!=show_outline:
			_runs_dirty=true
			outline.visible=show_outline
		var mode:=int(debug)*2+int(force)
		if show_outline and (not reuse_outline_packet or _outline_points[i]!=player or _outline_modes[i]!=mode):
			outline.queue_redraw()
		_outline_points[i]=player
		_outline_modes[i]=mode
	_sync_static_runs()
	arena._combat_profile.record("village_depth_prop_prepare",started)

# Retain across adjacent civilian stages, not across unrelated stages or
# a new campaign. Clear after removing the old stage's draw nodes.
func release_resident_atlas() -> void:
	if not resident_atlas_attempted and not resident_atlas_ready:return
	resident_atlas=preload("res://ui/combat/resident_render_atlas.gd").new()
	resident_atlas_ready=false
	resident_atlas_attempted=false

func prepare_resident_atlas(owner: VillageA=null) -> bool:
	if resident_atlas_ready:return true
	if resident_atlas_attempted:return false
	if owner==null:owner=village
	if owner==null:return false
	resident_atlas_attempted=true
	var sources: Array[Texture2D]=[ContactShadow.texture,CivilianPose.CHIEF_IDLE,VillageA.ATLAS,VillageA.WORK,CivilianPose.ATLAS,CivilianPose.RESIDENTS,CivilianPose.FARMCOOK,CivilianPose.ENTRANCE_ATLAS,CivilianPose.ENTRANCE_PROFESSIONS,CivilianPose.STABLEHAND_B_TRAVEL]
	var radii: Array[float]=[BattalionBattle.INFANTRY_HIT_RADIUS,CombatTarget.DEFAULT_HIT_RADIUS]
	for person in owner.civilians:
		var radius: float=person.body.hit_radius
		if not radii.has(radius):radii.append(radius)
	resident_atlas_ready=resident_atlas.build(sources,radii)
	return resident_atlas_ready

func _prepare_actors(f: float,player: Vector2) -> void:
	if use_native_actor_packet and not reuse_actor_layout and not reuse_compact_pose_key and village.area.combat_started and _prepare_native_actor_packet(f,player):
		return
	if _native_actor_packet!=null:
		_native_actor_packet=null
		keys.clear()
	if reuse_actor_layout:
		_prepare_actors_layout(f,player)
		return
	_actor_layout_valid=false
	_actor_orders.fill(0)
	_actor_occupied.fill(0)
	var player_slice:=depths.bsearch(player.y+ForestPath.FOOT_OFFSET,false)
	_actor_occupied[player_slice]=1
	var clock:=village.area.battle.clock
	var now:=CombatEffects.now()
	for person in village.civilians:
		var u:=person.body
		var node: Node2D=actors[person]
		if u.hp<=0.0:
			if node.visible:node.hide()
			continue
		var point:=u.previous.lerp(u.position,f)
		var index:=depths.bsearch(point.y+ForestPath.FOOT_OFFSET,false)
		var group:=groups[index]
		var order:=_actor_orders[index]
		_actor_orders[index]+=1
		_actor_occupied[index]=1
		if node.get_parent()!=group:node.reparent(group,false)
		if node.get_index()!=order:group.move_child(node,order)
		if node.position!=point:node.position=point
		if not node.visible:node.show()
		var moving:=u.velocity.length_squared()>144.0
		var pose:=person.melee.pose(clock)
		var dynamic:=not village.area.combat_started or pose>=0 or (person.state!=VillageA.State.WORK and clock-person.notice_at<0.55)
		# Body art uses direction thresholds, not the exact unit vector,
		# except attack lean which depends on the committed melee facing.
		var direction:=int(u.attack_direction.x<0.0)+2*int(u.attack_direction.y< -0.24)
		var key: Array
		if reuse_compact_pose_key and not dynamic:
			var flags:=direction+4*int(moving)+8*int(moving and sin(clock*11.0+person.offset)<0.0)+16*int(moving and sin(clock*10.0+person.offset)<0.0)+32*int(now-u.hit_at<0.12)
			key=[Vector4i(person.job,person.appearance_variant,person.state,flags),u.hit_radius]
		else:
			key=[person.job,person.appearance_variant,person.state,direction,u.hit_radius,moving,
				moving and sin(clock*11.0+person.offset)<0.0,moving and sin(clock*10.0+person.offset)<0.0,now-u.hit_at<0.12]
		if dynamic:
			key.append_array([clock,person.notice_at,person.melee.facing,pose,person.melee.started_at,person.melee.strike_at,person.melee.hit_at,person.melee.recover_until,person.melee.windup,person.melee.recovery])
		if person.job == VillageA.Job.CHIEF and person.state == VillageA.State.WORK:
			key.append(CivilianPose.chief_frame(clock))
		if not village.area.combat_started or not keys.has(person) or keys[person]!=key:
			node.queue_redraw()
			keys[person]=key
	for i in _actor_occupied.size():
		if _slice_occupied[i]!=_actor_occupied[i]:
			_slice_occupied[i]=_actor_occupied[i]
			_runs_dirty=true
	var player_group:=groups[player_slice]
	if player_node.get_parent()!=player_group:player_node.reparent(player_group,false)
	if player_node.get_index()!=_actor_orders[player_slice]:player_group.move_child(player_node,_actor_orders[player_slice])

# Pose snapshot owns no gameplay state. Hit tint is resolved at render time.
func _prepare_native_actor_packet(f: float,player: Vector2) -> bool:
	if _native_actor_packet==null:
		var nodes: Array=[]
		for person in village.civilians:nodes.append(actors[person])
		_native_actor_packet=VillageActorPacket.new()
		if not _native_actor_packet.configure(nodes,groups,PackedFloat64Array(depths),player_node):
			_native_actor_packet=null
			keys.clear()
			return false
		_native_actor_dirty=true
	var clock:=village.area.battle.clock
	if _native_actor_dirty or _native_actor_clock!=clock:
		var rows: Array=[]
		for person in village.civilians:
			var u:=person.body
			var key: Array=[]
			if u.hp>0.0:
				var moving:=u.velocity.length_squared()>144.0
				var pose:=person.melee.pose(clock)
				var direction:=int(u.attack_direction.x<0.0)+2*int(u.attack_direction.y< -0.24)
				key=[person.job,person.appearance_variant,person.state,direction,u.hit_radius,moving,
					moving and sin(clock*11.0+person.offset)<0.0,moving and sin(clock*10.0+person.offset)<0.0]
				if person.job == VillageA.Job.CHIEF and person.state == VillageA.State.WORK:
					key.append(CivilianPose.chief_frame(clock))
				if pose>=0 or (person.state!=VillageA.State.WORK and clock-person.notice_at<0.55):
					key.append_array([clock,person.notice_at,person.melee.facing,pose,person.melee.started_at,person.melee.strike_at,person.melee.hit_at,person.melee.recover_until,person.melee.windup,person.melee.recovery])
			rows.append([u.hp>0.0,u.previous,u.position,key,u.hit_at])
		if not _native_actor_packet.snapshot(rows):
			_native_actor_packet=null
			keys.clear()
			return false
		_native_actor_clock=clock
		_native_actor_dirty=false
		native_actor_snapshot_count+=1
	var occupied:=_native_actor_packet.prepare(f,player,ForestPath.FOOT_OFFSET,CombatEffects.now())
	if occupied.size()!=_slice_occupied.size():return false
	native_actor_frame_count+=1
	for i in occupied.size():
		if _slice_occupied[i]!=occupied[i]:
			_slice_occupied[i]=occupied[i]
			_runs_dirty=true
	return true

func _prepare_actor_pose(person: VillageA.Civilian,node: Node2D,clock: float,now: float) -> void:
	var u:=person.body
	var moving:=u.velocity.length_squared()>144.0
	var pose:=person.melee.pose(clock)
	var dynamic:=not village.area.combat_started or pose>=0 or (person.state!=VillageA.State.WORK and clock-person.notice_at<0.55)
	# Body art uses direction thresholds, not the exact unit vector,
	# except attack lean which depends on the committed melee facing.
	var direction:=int(u.attack_direction.x<0.0)+2*int(u.attack_direction.y< -0.24)
	var key: Array=[person.job,person.appearance_variant,person.state,direction,u.hit_radius,moving,
		moving and sin(clock*11.0+person.offset)<0.0,moving and sin(clock*10.0+person.offset)<0.0,now-u.hit_at<0.12]
	if dynamic:
		key.append_array([clock,person.notice_at,person.melee.facing,pose,person.melee.started_at,person.melee.strike_at,person.melee.hit_at,person.melee.recover_until,person.melee.windup,person.melee.recovery])
	if person.job == VillageA.Job.CHIEF and person.state == VillageA.State.WORK:
		key.append(CivilianPose.chief_frame(clock))
	if not village.area.combat_started or not keys.has(person) or keys[person]!=key:
		node.queue_redraw()
		keys[person]=key

# Stable slice membership is enough to retain child ordering; position and
# visual pose still update independently each render frame.
func _prepare_actors_layout(f: float,player: Vector2) -> void:
	if _actor_nodes.is_empty():
		for person in village.civilians:
			_actor_nodes.append(actors[person])
			_actor_slices.append(-1)
		_actor_layout_valid=false
	var player_slice:=depths.bsearch(player.y+ForestPath.FOOT_OFFSET,false)
	var dirty:=not _actor_layout_valid or _actor_player_slice!=player_slice
	var clock:=village.area.battle.clock
	var now:=CombatEffects.now()
	for i in village.civilians.size():
		var person:=village.civilians[i]
		var u:=person.body
		var node:=_actor_nodes[i]
		var index: int=-1
		if u.hp>0.0:
			var point:=u.previous.lerp(u.position,f)
			index=depths.bsearch(point.y+ForestPath.FOOT_OFFSET,false)
			if node.position!=point:node.position=point
			if not node.visible:node.show()
			_prepare_actor_pose(person,node,clock,now)
		elif node.visible:node.hide()
		if _actor_slices[i]!=index:
			_actor_slices[i]=index
			dirty=true
	if not dirty:
		actor_layout_reuses+=1
		return
	actor_layout_rebuilds+=1
	_actor_layout_valid=true
	_actor_player_slice=player_slice
	_actor_orders.fill(0)
	_actor_occupied.fill(0)
	_actor_occupied[player_slice]=1
	for i in _actor_nodes.size():
		var index:=_actor_slices[i]
		if index<0:continue
		var node:=_actor_nodes[i]
		var group:=groups[index]
		var order:=_actor_orders[index]
		_actor_orders[index]+=1
		_actor_occupied[index]=1
		if node.get_parent()!=group:node.reparent(group,false)
		if node.get_index()!=order:group.move_child(node,order)
	for i in _actor_occupied.size():
		if _slice_occupied[i]!=_actor_occupied[i]:
			_slice_occupied[i]=_actor_occupied[i]
			_runs_dirty=true
	var group:=groups[player_slice]
	if player_node.get_parent()!=group:player_node.reparent(group,false)
	if player_node.get_index()!=_actor_orders[player_slice]:group.move_child(player_node,_actor_orders[player_slice])


func _prepare_ground_details() -> void:
	var retained: bool=reuse_ground_details and arena._retained_ground_map==village and arena._retained_ground.visible
	if retained!=_ground_retained:
		_ground_retained=retained
		ground_details.visible=retained
		_ground_detail_valid=false
	if not retained:return
	var key:=village.ground_detail_key()
	if not _ground_detail_valid or key!=_ground_detail_key:
		_ground_detail_valid=true
		_ground_detail_key=key
		ground_details.queue_redraw()

func _prepare_shield_and_graves() -> void:
	if not reuse_shield_packet:
		if _shield_retained:
			shield_packet.clear_packet()
			grave_packet.hide()
			_grave_key.clear()
		_shield_retained=false
		return
	_shield_retained=true
	shield_packet.prepare(arena.player_shield,player_point,CombatEffects.now())
	var key: Array=[village.can_raise()]
	if not village.raised:
		for unit in village.bodies_to_raise:
			if unit.hp<=0.0:key.append(unit.position)
	grave_packet.visible=key.size()>1
	if key!=_grave_key:
		_grave_key=key
		grave_packet.queue_redraw()

func _draw_graves() -> void:
	if village!=null and _shield_retained:
		village.draw_graves(grave_packet)
		grave_draws+=1

func _prepare_player() -> void:
	player_node.prepare(player_point,reuse_player_packet)

func _sync_static_runs() -> void:
	if not _runs_dirty and _runs_active==reuse_static_runs:
		return
	_runs_dirty=false
	_runs_active=reuse_static_runs
	var i:=0
	while i<props.size():
		if not static_props[i] or _prop_shown[i]==0:
			i+=1
			continue
		var end:=i+1
		if _runs_active:
			while end<props.size() and static_props[end] and _prop_shown[end]!=0 and opacity[end]==opacity[i] and not outlines[end-1].visible:
				if _prop_slice[end]!=_prop_slice[end-1] and _slice_occupied[_prop_slice[end]]!=0:
					break
				end+=1
		var node:=props[i]
		if _run_end[i]!=end:
			_run_end[i]=end
			node.queue_redraw()
		var tint:=Color(1,1,1,opacity[i])
		if node.self_modulate!=tint:node.self_modulate=tint
		if not node.visible:node.show()
		for j in range(i+1,end):
			_run_end[j]=-1
			props[j].hide()
		i=end

func prop_is_presented(i: int) -> bool:
	if _prop_shown[i]==0:return false
	if props[i].visible:return true
	if not static_props[i] or _run_end[i]!=-1:return false
	for j in range(i-1,-1,-1):
		if _run_end[j]>i and props[j].visible:return true
		if _run_end[j]!=-1:break
	return false

func _background_is_empty() -> bool:
	# This owner is used only by the native civilian maps. Other background
	# layers (ground detail, shield, graves) keep their original callbacks.
	if not _ground_retained or not _shield_retained or arena._retained_ground_map!=village or not arena._retained_ground.visible:
		return false
	if not arena._stage_exit_regions().is_empty():return false
	var map: BattleStage=arena._entry_map()
	if map!=null:
		if not map.cleared and arena._playing() and (arena._entry_preparing() or map.combat_started) and map.entry_opacity(player_point)>0.015:
			return false
		if not map.deployment.portals.is_empty() and map.deployment.visual_opacity(arena.battle.clock)>0.01:
			return false
	# _draw_world_background terrain walls are excluded in village mode.
	return arena._village_active

func _draw_background() -> void:
	if village==null:
		return
	background_command_draws+=1
	var started: int=arena._combat_profile.stamp()
	if arena._retained_ground_map==village and arena._retained_ground.visible:
		if not _ground_retained:village.draw_ground_details(background)
	else:
		village.draw_ground(background)
	arena._draw_world_background(background,player_point,false,not _shield_retained)
	if not _shield_retained:village.draw_graves(background)
	arena._combat_profile.record("village_depth_background",started)

func _draw_ground_details() -> void:
	if village!=null and _ground_retained:
		var started: int=arena._combat_profile.stamp()
		village.draw_ground_details(ground_details)
		ground_detail_draws+=1
		arena._combat_profile.record("village_ground_detail_draw",started)

func _draw_prop(i: int) -> void:
	if village==null:
		return
	var started: int=arena._combat_profile.stamp()
	if static_props[i]:
		if use_static_run_meshes and reuse_prop_atlas and prop_atlas_owner_id==village.get_instance_id() and _run_end[i]>i+1:
			var cached: Array=_static_run_meshes.get(i,[])
			if cached.is_empty() or cached[0]!=_run_end[i]:
				var mesh:=prop_atlas.ordered_run_mesh(bounds,prop_atlas_regions,i,_run_end[i])
				cached=[_run_end[i],mesh]
				_static_run_meshes[i]=cached
				if mesh!=null:static_mesh_builds+=1
			if cached[1]!=null:
				props[i].draw_mesh(cached[1],prop_atlas.texture)
				static_mesh_draws+=1
				draw_counts.static_prop+=1
				arena._combat_profile.record("village_depth_prop_draw",started)
				return
		for j in range(i,_run_end[i]):
			if reuse_prop_atlas and prop_atlas_owner_id==village.get_instance_id() and j<prop_atlas_regions.size() and prop_atlas_regions[j].has_area():
				props[i].draw_texture_rect_region(prop_atlas.texture,bounds[j],Rect2(prop_atlas_regions[j]))
			else:
				village.draw_prop(props[i],village.scenery[j],1.0)
	else:
		village.draw_prop(props[i],village.scenery[i],opacity[i])
	var kind: String="static_prop" if static_props[i] else "dynamic_prop"
	draw_counts[kind]+=1
	arena._combat_profile.record("village_depth_prop_draw",started)

func _draw_outline(i: int) -> void:
	if village==null:
		return
	var started: int=arena._combat_profile.stamp()
	var polygon: PackedVector2Array=_outline_polygons[i] if reuse_prop_descriptors else village.render_footprint(village.scenery[i])[0]
	arena.battle.cover.draw_footprint(outlines[i],polygon,player_point,arena.show_battle_debug,force_outline[i])
	arena._combat_profile.record("village_depth_outline",started)

func _draw_actor(person: VillageA.Civilian) -> void:
	if village==null or not entries.has(person):
		return
	var started: int=arena._combat_profile.stamp()
	village.draw_people_entries(actors[person],entries[person],resident_render_mode,resident_atlas if resident_atlas_ready else null)
	draw_counts.actor+=1
	arena._combat_profile.record("village_depth_actor_draw",started)
