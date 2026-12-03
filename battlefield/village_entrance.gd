class_name VillageEntrance
extends VillageA

const START := Vector2(170, 420)
const GATE := Vector2(1180, 350)
const ENTRANCE_FIELD := Rect2(0, 0, 1280, 720)
const ENTRANCE_GROUND := preload("res://art/environment/village_entrance/ground.webp")
const STRAW_GROUND := preload("res://art/environment/village_entrance/straw_ground.webp")
const PALISADE := preload("res://art/environment/village_entrance/palisade.webp")
const PALISADE_MASK := preload("res://art/environment/village_entrance/palisade_collision.png")
const ROADSIDE_STALL := preload("res://art/environment/village_entrance/roadside_stall.webp")
const ROADSIDE_STALL_MASK := preload("res://art/environment/village_entrance/roadside_stall_collision.png")
const ROADSIDE_STALL_CELL := 768
const ROADSIDE_STALL_REGION := Rect2i(0, 0, ROADSIDE_STALL_CELL, ROADSIDE_STALL_CELL)
const FENCE_INDEX := 8
const ROADSIDE_STALL_INDEX := 11
const ROADSIDE_STALL_FOOT := Vector2(1030, 324)
const ROADSIDE_STALL_SIZE := Vector2(104, 94)
const ARCHER_POSTS := [Vector2(640,300),Vector2(700,300)]
var archers: Array[BattalionBattle.Soldier] = []
var conversation := PreparationConversation.new()
var fence_pixels: Image
var fence_shapes: Array[PackedVector2Array]
var stall_pixels: Image
var stall_shape: PackedVector2Array

func setup(map: BattleStage) -> void:
	area = map
	map_field = ENTRANCE_FIELD
	entry_point = START
	exit_point = GATE
	map_title = "\ub9c8\uc744 \uc785\uad6c"
	exit_label = "[G] \ub9c8\uc744 A\ub85c \uc774\ub3d9"
	compact_camera = true
	safe_field = Rect2(60, 60, 1160, 600)
	shelter_centers = [Vector2(1120, 230), Vector2(1160, 600), Vector2(805, 610)]
	var battle := map.battle
	battle.setup_gate_room(map_field, map.barriers, map.spells)
	battle._prologue = true
	building_pixels = BUILDINGS.get_image()
	prop_pixels = PROPS.get_image()
	fence_pixels = PALISADE.get_image()
	fence_shapes = mask_shapes(PALISADE_MASK, 512, 3, 3)
	stall_pixels = ROADSIDE_STALL.get_image()
	stall_shape = mask_shapes(ROADSIDE_STALL_MASK, ROADSIDE_STALL_CELL, 1, 1)[0]
	# Let each doorstep open onto the existing road or yard.
	_add_scenery([Vector2(810, 268), 0, Vector2(210, 189), true])
	_add_scenery([Vector2(996, 575), 1, Vector2(230, 208), true])
	for y in [55,137,219,301,544,626,708,790]:
		_add_scenery([Vector2(535,y),FENCE_INDEX,Vector2(102,145),false])
	_add_scenery([Vector2(538,305),9,Vector2(79,116),false])
	_add_scenery([Vector2(538,458),9,Vector2(79,116),false])
	_add_scenery([Vector2(1070,681),10,Vector2(225,82),false])
	for item in [
		[Vector2(735,257),4,Vector2(74,55),false],
		[Vector2(887,270),5,Vector2(72,53),false],
		[Vector2(1125,567),6,Vector2(92,65),false],
		[Vector2(918,635),6,Vector2(96,68),false],
		[ROADSIDE_STALL_FOOT, ROADSIDE_STALL_INDEX, ROADSIDE_STALL_SIZE, false]]:
		_add_scenery(item)
	scenery.sort_custom(func(a,b): return a[0].y < b[0].y)
	_spawn(Vector2(589,352), Job.GATEKEEPER)
	# Pitchfork work is performed beside each hay pile, never while walking.
	_spawn_worker(Vector2(889,621), Job.STABLEHAND, 0, CivilianPose.STRAW_CONTACT)
	_spawn_worker(Vector2(1108,636), Job.STABLEHAND, 1, CivilianPose.STRAW_CONTACT)
	_spawn(Vector2(1135,448), Job.SHEPHERD)
	_spawn(Vector2(838,347), Job.PORTER)
	_spawn(ROADSIDE_STALL_FOOT + Vector2(-58, 9), Job.MERCHANT)
	_assign_life(CivilianLife.Kind.STOCK, [civilians[-1]], ROADSIDE_STALL_FOOT)
	for post in ARCHER_POSTS:
		battle._add_squad(1, BattalionBattle.Role.RANGED, post, Vector2.ZERO, 1)
		var unit := battle.squads[-1].soldiers[0]
		unit.position = battle.cover.outside_ruins(post,post,unit.movement_clearance)
		unit.previous = unit.position
		unit.personal_move_bounds = Rect2(585,100,585,520)
		archers.append(unit)
	conversation.begin(archers,battle.clock)

func scenery_footprint(item: Array) -> PackedVector2Array:
	if item[1] < FENCE_INDEX:
		return super.scenery_footprint(item)
	var rect := prop_rect(item)
	var shape := stall_shape if item[1] == ROADSIDE_STALL_INDEX else fence_shapes[item[1] - FENCE_INDEX]
	var points := PackedVector2Array()
	for uv in shape:
		points.append(rect.position + uv * rect.size)
	return points

func prop_occludes(item: Array, point: Vector2) -> bool:
	if item[1] < FENCE_INDEX:
		return super.prop_occludes(item, point)
	if item[1] == ROADSIDE_STALL_INDEX:
		return OCCLUSION.occludes(point, item[0].y, prop_rect(item), stall_pixels, ROADSIDE_STALL_REGION)
	return OCCLUSION.occludes(point, item[0].y, prop_rect(item), fence_pixels, Rect2i((item[1]-FENCE_INDEX)*512,0,512,512))

func desired_prop_alpha(item: Array, actors: PackedVector2Array) -> float:
	if item[1] < FENCE_INDEX:
		return super.desired_prop_alpha(item, actors)
	if item[1] == ROADSIDE_STALL_INDEX:
		return OCCLUSION.target_alpha(actors, item[0].y, prop_rect(item), stall_pixels, ROADSIDE_STALL_REGION)
	return OCCLUSION.target_alpha(actors, item[0].y, prop_rect(item), fence_pixels, Rect2i((item[1]-FENCE_INDEX)*512,0,512,512))

func draw_prop(canvas: CanvasItem, item: Array, opacity := 1.0) -> void:
	if item[1] == ROADSIDE_STALL_INDEX:
		canvas.draw_texture_rect(ROADSIDE_STALL, prop_rect(item), false, Color(1, 1, 1, opacity))
	elif item[1] >= FENCE_INDEX:
		canvas.draw_texture_rect_region(PALISADE, prop_rect(item), Rect2((item[1]-FENCE_INDEX)*512,0,512,512), Color(1,1,1,opacity))
	else:
		super.draw_prop(canvas,item,opacity)

func draw_ground(canvas: CanvasItem) -> void:
	canvas.draw_rect(map_field.grow(3000),Color("#252b27"))
	canvas.draw_texture_rect(ENTRANCE_GROUND,map_field,false)
	draw_work_ground(canvas)
	for shadow in contact_shadows:
		canvas.draw_texture_rect(_contact_shadow,shadow,false,Color("#242522",0.78))

func advance_preparation(delta: float, player: Vector2) -> void:
	super.advance_preparation(delta,player)
	conversation.advance(area.battle.clock,not area.combat_started)

func end_preparation() -> void:
	super.end_preparation()
	conversation.stop(area.battle.clock)
	if not raised:
		# Activate both normal ranged AI squads before the first combat tick.
		alerted = true
		area.battle._prologue = false

func advance(player: Vector2, delta: float) -> float:
	if area.combat_started and not raised and (conversation.active or area.battle._prologue):
		end_preparation()
	return super.advance(player,delta)

func raise_party(player: Vector2) -> Vector2:
	if not can_raise():
		return player
	var result := super.raise_party(player)
	var battle := area.battle
	var occupied := PackedVector3Array([Vector3(player.x,player.y,CombatTarget.DEFAULT_HIT_RADIUS)])
	for squad in battle.squads:
		if squad.team == 0:
			for unit in squad.soldiers:
				if unit.hp > 0.0:
					occupied.append(Vector3(unit.position.x,unit.position.y,unit.hit_radius))
	var landings := PackedVector2Array()
	for unit in archers:
		if unit.hp > 0.0:
			continue
		var landing := BattleSpells.nearby_landing(unit.position,occupied,map_field,battle.cover,unit.hit_radius)
		if not landing.is_finite():
			landing = battle.cover.outside_ruins(unit.position,unit.position,unit.movement_clearance)
		landings.append(landing)
		occupied.append(Vector3(landing.x,landing.y,unit.hit_radius))
	battle.raise_role_party(BattalionBattle.Role.RANGED,landings)
	return result

func draw_graves(canvas: CanvasItem) -> void:
	super.draw_graves(canvas)
	if not raised:
		for unit in archers:
			if unit.hp <= 0.0:
				SkeletonPose.draw_grave(canvas,unit.position,can_raise())
