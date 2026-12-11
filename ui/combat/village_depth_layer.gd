extends Node2D
# Native civilian presentation only. All items remain at the original z=0
# depth order, behind the arena's live spell/feedback canvas and native z=1.
var arena
var village: VillageA
var background: Node2D
var groups: Array[Node2D]=[]
var props: Array[Node2D]=[]
var outlines: Array[Node2D]=[]
var depths: Array[float]=[]
var bounds: Array[Rect2]=[]
var static_props: Array[bool]=[]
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
var reuse_dynamic_props := true:
	set(value):
		reuse_dynamic_props=value
		dynamic_prop_keys.clear()

func clear_stage() -> void:
	hide()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	village=null
	background=null
	player_node=null
	groups.clear()
	props.clear()
	outlines.clear()
	depths.clear()
	bounds.clear()
	static_props.clear()
	actors.clear()
	entries.clear()
	keys.clear()
	opacity.clear()
	force_outline.clear()
	dynamic_prop_keys.clear()

func _node(parent: Node) -> Node2D:
	var item:=Node2D.new()
	item.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(item)
	return item

func setup(owner: VillageA) -> void:
	clear_stage()
	village=owner
	background=_node(self)
	background.draw.connect(_draw_background)
	var back: float=-INF
	for i in village.scenery.size():
		var item: Array=village.scenery[i]
		var depth: float=item[0].y
		if depth>back:
			depths.append(depth)
			groups.append(_node(self))
		back=depth
		var prop:=_node(self)
		props.append(prop)
		bounds.append(VillageA.prop_rect(item))
		static_props.append(village.prop_is_static(item))
		opacity.append(1.0)
		prop.draw.connect(_draw_prop.bind(i))
		var outline:=_node(self)
		outlines.append(outline)
		force_outline.append(false)
		outline.draw.connect(_draw_outline.bind(i))
	groups.append(_node(self))
	player_node=_node(groups[0])
	player_node.draw.connect(_draw_player)
	for person in village.civilians:
		var node:=_node(groups[0])
		node.hide()
		actors[person]=node
		node.draw.connect(_draw_actor.bind(person))
	show()

func prepare(f: float,player: Vector2,view: Rect2,delta: float,occluders: PackedVector2Array) -> void:
	fraction=f
	player_point=player
	var started: int=arena._combat_profile.stamp()
	background.queue_redraw()
	var slices:=village.people_draw_slices(f,depths)
	var player_slice:=depths.bsearch(player.y+ForestPath.FOOT_OFFSET,false)
	for person in actors:
		if person.body.hp<=0.0:
			actors[person].hide()
	for i in slices.size():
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
			node.position=point
			node.show()
			var u:=person.body
			var clock:=village.area.battle.clock
			var dynamic: bool=not village.area.combat_started or person.melee.pose(clock)>=0 or (person.state!=VillageA.State.WORK and clock-person.notice_at<0.55)
			# Every active-combat non-melee/non-notice pose uses only these
			# discrete animation choices, tint and the node's position.
			var moving:=u.velocity.length_squared()>144.0
			var key: Array=[person.job,person.appearance_variant,person.state,u.attack_direction,u.hit_radius,moving,
				moving and sin(clock*11.0+person.offset)<0.0,moving and sin(clock*10.0+person.offset)<0.0,
				CombatEffects.now()-u.hit_at<0.12]
			entries[person]=[person,Vector2.ZERO]
			# Active melee and notice draw in local coordinates as well;
			# preparation has world-space sockets and is excluded by owner.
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
			player_node.queue_redraw()
	arena._combat_profile.record("village_depth_actor_prepare",started)
	started=arena._combat_profile.stamp()
	for i in props.size():
		var item: Array=village.scenery[i]
		var prop:=props[i]
		var outline:=outlines[i]
		if not view.intersects(bounds[i]):
			prop.hide()
			outline.hide()
			village.prop_alpha.erase(item[0])
			continue
		# Same conservative head/body broad phase as SceneryOcclusion.
		var candidate_bounds:=bounds[i].grow(24.0)
		var candidates:=PackedVector2Array()
		for point in occluders:
			if point.y<item[0].y and candidate_bounds.has_point(point):
				candidates.append(point)
		var value:=village.update_prop_alpha(item,candidates,delta,player)
		opacity[i]=value
		prop.show()
		if static_props[i]:
			prop.self_modulate=Color(1,1,1,value)
		elif not reuse_dynamic_props:
			prop.queue_redraw()
		else:
			var key:=village.prop_dynamic_key(item,value)
			if not dynamic_prop_keys.has(i) or dynamic_prop_keys[i]!=key:
				prop.queue_redraw()
				dynamic_prop_keys[i]=key
		var geometry:=village.render_footprint(item)
		var force:=candidate_bounds.has_point(player) and village.prop_occludes(item,player)
		force_outline[i]=force
		var show_outline: bool=arena.show_battle_debug or force or (geometry[1] as Rect2).grow(91.0).has_point(player)
		outline.visible=show_outline
		if show_outline:
			outline.queue_redraw()
	arena._combat_profile.record("village_depth_prop_prepare",started)

func _draw_background() -> void:
	if village==null:
		return
	var started: int=arena._combat_profile.stamp()
	if arena._retained_ground_map==village and arena._retained_ground.visible:
		village.draw_ground_details(background)
	else:
		village.draw_ground(background)
	arena._draw_world_background(background,player_point,false)
	village.draw_graves(background)
	arena._combat_profile.record("village_depth_background",started)

func _draw_prop(i: int) -> void:
	if village==null:
		return
	var started: int=arena._combat_profile.stamp()
	village.draw_prop(props[i],village.scenery[i],1.0 if static_props[i] else opacity[i])
	var kind: String="static_prop" if static_props[i] else "dynamic_prop"
	draw_counts[kind]+=1
	arena._combat_profile.record("village_depth_prop_draw",started)

func _draw_outline(i: int) -> void:
	if village==null:
		return
	var started: int=arena._combat_profile.stamp()
	var geometry:=village.render_footprint(village.scenery[i])
	arena.battle.cover.draw_footprint(outlines[i],geometry[0],player_point,arena.show_battle_debug,force_outline[i])
	arena._combat_profile.record("village_depth_outline",started)

func _draw_actor(person: VillageA.Civilian) -> void:
	if village==null or not entries.has(person):
		return
	var started: int=arena._combat_profile.stamp()
	village.draw_people_entries(actors[person],[entries[person]])
	draw_counts.actor+=1
	arena._combat_profile.record("village_depth_actor_draw",started)

func _draw_player() -> void:
	if village!=null:
		var started: int=arena._combat_profile.stamp()
		arena._draw_player(player_point,player_node)
		arena._combat_profile.record("village_depth_player",started)
