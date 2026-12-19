class_name VillageEntrance
extends VillageA

const START := Vector2(170, 420)
const ControlHint = preload("res://ui/combat/world_control_hint.gd")
# West of the palisade, above the arrival road; independent of player position.
const SHIELD_HINT := START+Vector2(90,-132)
const DASH_HINT := START+Vector2(230,-132)

func control_hint_mask(view:Rect2)->int:
	var visible:=view.grow(96.0)
	return int(visible.has_point(SHIELD_HINT))| (int(visible.has_point(DASH_HINT))<<1)

func draw_control_hints(canvas:CanvasItem,font:Font,view:Rect2,clock:float)->void:
	var visible:=view.grow(96.0)
	if visible.has_point(SHIELD_HINT):ControlHint.shield(canvas,font,SHIELD_HINT,clock)
	if visible.has_point(DASH_HINT):ControlHint.dash(canvas,font,DASH_HINT,clock)

const GATE := Vector2(1180, 350)
const ENTRANCE_FIELD := Rect2(0, 0, 1280, 720)
const ENTRANCE_GROUND_PATH := "res://art/environment/village_entrance/ground.webp"
var ENTRANCE_GROUND: Texture2D
const STRAW_GROUND := preload("res://art/environment/village_entrance/straw_ground.webp")
const STRUCTURES_PATH := "res://art/environment/village_entrance/entrance_structures.webp"
var STRUCTURES: Texture2D
const STRUCTURE_MASK_PATH := "res://art/environment/village_entrance/entrance_structures_collision.png"
const ROADSIDE_STALL_PATH := "res://art/environment/village_entrance/roadside_stall.webp"
var ROADSIDE_STALL: Texture2D
const ROADSIDE_STALL_MASK_PATH := "res://art/environment/village_entrance/roadside_stall_collision.png"
const STABLE_ART_PATH := "res://art/environment/village_entrance/entrance_stable.webp"
var STABLE_ART: Texture2D
const STABLE_MASK_PATH := "res://art/environment/village_entrance/entrance_stable_collision.png"
const THATCHED_HOUSE_INDEX := 26
const HAYSTACK_INDEX := 27
const HAYBALE_INDEX := 28
const ENTRANCE_REPLACEMENTS := {
	THATCHED_HOUSE_INDEX: ["res://art/environment/village_entrance/entrance_thatched_house.webp", "res://art/environment/village_entrance/entrance_thatched_house_collision.png", 768],
	HAYSTACK_INDEX: ["res://art/environment/village_entrance/entrance_haystack.webp", "res://art/environment/village_entrance/entrance_haystack_collision.png", 384],
	HAYBALE_INDEX: ["res://art/environment/village_entrance/entrance_haybale.webp", "res://art/environment/village_entrance/entrance_haybale_collision.png", 384],
}
const STABLE_INDEX := 25
const STABLE_FOOT := Vector2(760, 555)
const STABLE_SIZE := Vector2(160, 140)
const STABLE_REGION := Rect2i(0, 0, 768, 768)
const ROADSIDE_STALL_CELL := 768
const ROADSIDE_STALL_REGION := Rect2i(0, 0, ROADSIDE_STALL_CELL, ROADSIDE_STALL_CELL)
const STRUCTURE_BASE := 20
const PALISADE_A := STRUCTURE_BASE
const END_POST := STRUCTURE_BASE + 1
const STABLE_RAIL := STRUCTURE_BASE + 2
const PALISADE_B := STRUCTURE_BASE + 3
const COTTAGE := STRUCTURE_BASE + 4
const STRUCTURE_CELL := 768
const STRUCTURE_COLUMNS := 3
const STRUCTURE_COUNT := 5
const ROADSIDE_STALL_INDEX := 11
const ROADSIDE_STALL_FOOT := Vector2(1030, 324)
const ROADSIDE_STALL_SIZE := Vector2(104, 94)
const ARCHER_POSTS := [Vector2(640,300),Vector2(700,300)]
func _init() -> void:
	wind=WIND.new()

func fabric_material(index:int) -> ShaderMaterial:
	if index==ROADSIDE_STALL_INDEX:return wind.materials[1]
	if index==END_POST:return wind.materials[2]
	return null

var archers: Array[BattalionBattle.Soldier] = []
var conversation := PreparationConversation.new()
var structure_pixels: Image
var structure_shapes: Array[PackedVector2Array]
var stall_pixels: Image
var stall_shape: PackedVector2Array
var stable_pixels: Image
var stable_shape: PackedVector2Array
var replacement_shapes := {}
var replacement_pixels := {}
var replacement_textures: Dictionary[int, Texture2D] = {}

func setup(map: BattleStage) -> void:
	map.native_combat_mode=BattleStage.NativeCombatMode.CIVILIAN
	prepare_village_art(false)
	stage_layout=StageData.fetch("entrance")
	ENTRANCE_GROUND=load(ENTRANCE_GROUND_PATH) as Texture2D
	STRUCTURES=load(STRUCTURES_PATH) as Texture2D
	ROADSIDE_STALL=load(ROADSIDE_STALL_PATH) as Texture2D
	STABLE_ART=load(STABLE_ART_PATH) as Texture2D
	area = map
	map_field = ENTRANCE_FIELD
	entry_point = START
	exit_point = GATE
	map_title = "\ub9c8\uc744 \uc785\uad6c"
	exit_label = "\ub9c8\uc744 A\ub85c \uc774\ub3d9"
	compact_camera = true
	safe_field = Rect2(60, 60, 1160, 600)
	shelter_centers = [Vector2(1120, 230), Vector2(1160, 600), Vector2(805, 610)]
	var battle := map.battle
	battle.setup_gate_room(map_field, map.barriers, map.spells)
	battle._prologue = true
	building_pixels = BUILDINGS.get_image()
	prop_pixels = PROPS.get_image()
	structure_pixels = STRUCTURES.get_image()
	structure_shapes = mask_shapes(load(STRUCTURE_MASK_PATH) as Texture2D, STRUCTURE_CELL, STRUCTURE_COLUMNS, STRUCTURE_COUNT)
	stall_pixels = ROADSIDE_STALL.get_image()
	stall_shape = mask_shapes(load(ROADSIDE_STALL_MASK_PATH) as Texture2D, ROADSIDE_STALL_CELL, 1, 1)[0]
	stable_pixels = STABLE_ART.get_image()
	stable_shape = mask_shapes(load(STABLE_MASK_PATH) as Texture2D, 768, 1, 1)[0]
	for index in ENTRANCE_REPLACEMENTS:
		var asset: Array = ENTRANCE_REPLACEMENTS[index]
		var texture := load(asset[0]) as Texture2D
		replacement_textures[index] = texture
		replacement_pixels[index] = texture.get_image()
		replacement_shapes[index] = mask_shapes(load(asset[1]) as Texture2D, asset[2], 1, 1)[0]
	_add_scenery([STABLE_FOOT, STABLE_INDEX, STABLE_SIZE, true])
	# Let each doorstep open onto the existing road or yard.
	_add_scenery([Vector2(810, 268), COTTAGE, Vector2(190, 174), true])
	_add_scenery([Vector2(996, 575), THATCHED_HOUSE_INDEX, Vector2(230, 208), true])
	var palisade_rows := [55, 137, 219, 301, 544, 626, 708, 790]
	for i in palisade_rows.size():
		var part := PALISADE_A if i % 2 == 0 else PALISADE_B
		_add_scenery([Vector2(535, palisade_rows[i]), part, Vector2(102, 145), false])
	_add_scenery([Vector2(538, 305), END_POST, Vector2(79, 116), false])
	_add_scenery([Vector2(538, 458), END_POST, Vector2(79, 116), false])
	_add_scenery([Vector2(1070, 681), STABLE_RAIL, Vector2(225, 82), false])
	for item in [
		[Vector2(735,257),4,Vector2(74,55),false],
		[Vector2(887,270),5,Vector2(72,53),false],
		[Vector2(1125,567),HAYSTACK_INDEX,Vector2(92,65),false],
		[Vector2(936,635),HAYBALE_INDEX,Vector2(96,68),false],
		[ROADSIDE_STALL_FOOT, ROADSIDE_STALL_INDEX, ROADSIDE_STALL_SIZE, false]]:
		_add_scenery(item)
	scenery.sort_custom(func(a,b): return a[0].y < b[0].y)
	_spawn(Vector2(596,406), Job.CHIEF)
	civilians[-1].body.attack_direction = Vector2.LEFT
	# Pitchfork work is performed beside each hay pile, never while walking.
	_spawn_worker(Vector2(889,621), Job.STABLEHAND, 0, CivilianPose.STRAW_CONTACT)
	_spawn_worker(Vector2(1108,636), Job.STABLEHAND, 1, CivilianPose.STRAW_CONTACT)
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

	install_layout("entrance")
	if area.background_obstacles.floor:ENTRANCE_GROUND=area.background_obstacles.floor

func _structure_region(index: int) -> Rect2i:
	var cell := index - STRUCTURE_BASE
	return Rect2i(Vector2i(cell % STRUCTURE_COLUMNS, cell / STRUCTURE_COLUMNS) * STRUCTURE_CELL,
		Vector2i.ONE * STRUCTURE_CELL)

func scenery_footprint(item: Array) -> PackedVector2Array:
	var index: int = item[1]
	if index != ROADSIDE_STALL_INDEX and index < STRUCTURE_BASE:
		return super.scenery_footprint(item)
	var rect := prop_rect(item)
	var shape: PackedVector2Array
	if ENTRANCE_REPLACEMENTS.has(index):
		shape = replacement_shapes[index]
	elif index == STABLE_INDEX:
		shape = stable_shape
	elif index == ROADSIDE_STALL_INDEX:
		shape = stall_shape
	else:
		shape = structure_shapes[index - STRUCTURE_BASE]
	var points := PackedVector2Array()
	for uv in shape:
		points.append(rect.position + uv * rect.size)
	return points

func static_occlusion_descriptor(item: Array) -> Variant:
	var index: int=item[1]
	var pixels: Image
	var source: Rect2i
	if ENTRANCE_REPLACEMENTS.has(index):
		var cell: int=ENTRANCE_REPLACEMENTS[index][2]
		pixels=replacement_pixels[index]
		source=Rect2i(0,0,cell,cell)
	elif index==STABLE_INDEX:
		pixels=stable_pixels
		source=STABLE_REGION
	elif index==ROADSIDE_STALL_INDEX:
		pixels=stall_pixels
		source=ROADSIDE_STALL_REGION
	elif index>=STRUCTURE_BASE:
		pixels=structure_pixels
		source=_structure_region(index)
	else:
		return super.static_occlusion_descriptor(item)
	return OCCLUSION.SpriteDescriptor.new(item[0].y,prop_rect(item),pixels,source)

func prop_occludes(item: Array, point: Vector2) -> bool:
	var index: int = item[1]
	if ENTRANCE_REPLACEMENTS.has(index):
		var cell: int = ENTRANCE_REPLACEMENTS[index][2]
		return OCCLUSION.occludes(point, item[0].y, prop_rect(item), replacement_pixels[index], Rect2i(0,0,cell,cell))
	if index == STABLE_INDEX:
		return OCCLUSION.occludes(point, item[0].y, prop_rect(item), stable_pixels, STABLE_REGION)
	if index == ROADSIDE_STALL_INDEX:
		return OCCLUSION.occludes(point, item[0].y, prop_rect(item), stall_pixels, ROADSIDE_STALL_REGION)
	if index >= STRUCTURE_BASE:
		return OCCLUSION.occludes(point, item[0].y, prop_rect(item), structure_pixels, _structure_region(index))
	return super.prop_occludes(item, point)

func desired_prop_alpha(item: Array, actors: Variant) -> float:
	var index: int = item[1]
	if ENTRANCE_REPLACEMENTS.has(index):
		var cell: int = ENTRANCE_REPLACEMENTS[index][2]
		return OCCLUSION.target_alpha(actors, item[0].y, prop_rect(item), replacement_pixels[index], Rect2i(0,0,cell,cell))
	if index == STABLE_INDEX:
		return OCCLUSION.target_alpha(actors, item[0].y, prop_rect(item), stable_pixels, STABLE_REGION)
	if index == ROADSIDE_STALL_INDEX:
		return OCCLUSION.target_alpha(actors, item[0].y, prop_rect(item), stall_pixels, ROADSIDE_STALL_REGION)
	if index >= STRUCTURE_BASE:
		return OCCLUSION.target_alpha(actors, item[0].y, prop_rect(item), structure_pixels, _structure_region(index))
	return super.desired_prop_alpha(item, actors)

func prop_is_static(item: Array) -> bool:
	var index: int=item[1]
	return ENTRANCE_REPLACEMENTS.has(index) or index==STABLE_INDEX or index==ROADSIDE_STALL_INDEX or index>=STRUCTURE_BASE or super.prop_is_static(item)

func draw_prop(canvas: CanvasItem, item: Array, opacity := 1.0) -> void:
	var index: int = item[1]
	if ENTRANCE_REPLACEMENTS.has(index):
		canvas.draw_texture_rect(replacement_textures[index], prop_rect(item), false, Color(1,1,1,opacity))
	elif index == STABLE_INDEX:
		canvas.draw_texture_rect(STABLE_ART, prop_rect(item), false, Color(1, 1, 1, opacity))
	elif index == ROADSIDE_STALL_INDEX:
		canvas.draw_texture_rect(ROADSIDE_STALL, prop_rect(item), false, Color(1, 1, 1, opacity))
	elif index >= STRUCTURE_BASE:
		canvas.draw_texture_rect_region(STRUCTURES, prop_rect(item), Rect2(_structure_region(index)), Color(1, 1, 1, opacity))
	else:
		super.draw_prop(canvas, item, opacity)

func draw_ground_base(canvas: CanvasItem) -> void:
	canvas.draw_rect(map_field.grow(3000),Color("#252b27"))
	canvas.draw_texture_rect(ENTRANCE_GROUND,map_field,false)

func ground_detail_key() -> Array:
	var key: Array=[]
	for station in workstations:
		if station.kind!=Workstation.Kind.HAY:continue
		var age:=station.effect_age(area.battle.clock)
		key.append_array([station.position,station.carrying,station.deposited,station.dropped_at,age if age>=0.0 and age<0.20 else INF])
	return key

func draw_ground_details(canvas: CanvasItem) -> void:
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

func _uses_warning_evacuation() -> bool:
	return false

func advance(player: Vector2, delta: float) -> float:
	if area.combat_started and not raised and (conversation.active or area.battle._prologue):
		end_preparation()
	return super.advance(player,delta)

func draw_graves(canvas: CanvasItem) -> void:
	super.draw_graves(canvas)
	if not raised:
		for unit in archers:
			if unit.hp <= 0.0:
				SkeletonPose.draw_grave(canvas,unit.position,can_raise())
