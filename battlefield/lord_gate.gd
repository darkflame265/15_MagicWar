extends VillageA
class_name LordGate

const APPROACH_FIELD := Rect2(0, 0, 1600, 960)
const APPROACH_START := Vector2(200, 480)
# Sword infantry with two supporting archer groups.
const APPROACH_FORMATION := [
	[BattalionBattle.Role.WARRIOR, Vector2(1008, 480), 8],
	[BattalionBattle.Role.RANGED, Vector2(1140, 400), 3],
	[BattalionBattle.Role.RANGED, Vector2(1150, 560), 3],
]
const INTERIOR_FIELD := Rect2(0, 0, 1280, 720)
const INTERIOR_START := Vector2(185, 360)
const HALL_FIELD := Rect2(0, 0, 1600, 960)
const HALL_START := Vector2(200, 480)
const COURTYARD_EXIT := Vector2(1060, 530)
const HALL_BACKGROUND_PATH := "res://art/environment/lord_hall/hall_corridor.webp"
const HALL_EXIT := Vector2(1545, 562.5)
const BACKGROUND_SIDE_PAD_RATIO := 54.0 / 1619.0

static func wide_background_rect(bounds: Rect2) -> Rect2:
	var pad := bounds.size.x * BACKGROUND_SIDE_PAD_RATIO
	return Rect2(bounds.position-Vector2(pad,0),bounds.size+Vector2(pad*2.0,0))
# New corridor artwork: perimeter structures only; the old throne platform is gone.
# Coordinates are measured in the unchanged 1600 x 960 playable field.
const HALL_FOUNDATIONS := [
	[Vector2(0, 0), Vector2(1600, 0), Vector2(1600, 268), Vector2(180, 268), Vector2(110, 318), Vector2(0, 318)],
	[Vector2(0, 875), Vector2(1600, 875), Vector2(1600, 960), Vector2(0, 960)],
	[Vector2(0, 652), Vector2(60, 652), Vector2(150, 820), Vector2(150, 875), Vector2(0, 875)],
	[Vector2(775, 835), Vector2(875, 835), Vector2(900, 875), Vector2(750, 875)],
]
const HALL_FORMATION := [
	[BattalionBattle.Role.KNIGHT, Vector2(1200, 480), 1],
	[BattalionBattle.Role.WARRIOR, Vector2(1300, 480), 4],
	[BattalionBattle.Role.RANGED, Vector2(1380, 350), 3],
	[BattalionBattle.Role.RANGED, Vector2(1400, 625), 3],
	[BattalionBattle.Role.MAGE, Vector2(1430, 435), 2],
	[BattalionBattle.Role.CLERIC, Vector2(1470, 560), 2],
]
const HALL_PORTALS := [Vector2(225, 340), Vector2(225, 620)]
const COURTYARD_FORMATION := [
	[BattalionBattle.Role.WARRIOR, Vector2(864, 366), 3],
	[BattalionBattle.Role.RANGED, Vector2(955, 264), 3],
	[BattalionBattle.Role.RANGED, Vector2(955, 467), 3],
	[BattalionBattle.Role.MAGE, Vector2(1012, 356), 2],
	[BattalionBattle.Role.CLERIC, Vector2(1048, 418), 1],
]
const Castle = preload("res://battlefield/content/castle.gd")
var _gate_seconds := 0.65

# Original formations remain an emergency fallback for malformed local edits.
static func formation(stage:String)->Array:
	var data:=Castle.current()
	if data.is_empty():
		return {"approach":APPROACH_FORMATION, "courtyard":COURTYARD_FORMATION, "hall":HALL_FORMATION}[stage]
	var rows:=[]
	for group in data.formations[stage]:
		var unit:Dictionary=data.units[group.unit]
		var hp:=maxf(1.0,roundf(unit.hp*data.balance.hp_scale))
		rows.append([BattalionBattle.Role[unit.role], Vector2(group.x,group.y), int(group.count), hp])
	return rows

func _spawn_defenders(stage:String)->void:
	for group:Array in formation(stage):
		area.battle._add_squad(1, group[0], group[1], Vector2.ZERO, group[2])
		if group.size()>3:
			for member in area.battle.squads.back().soldiers:
				member.max_hp=group[3]
				member.hp=member.max_hp

const GATHER_COLUMNS := 7
const DEPLOYMENT_PORTALS := [Vector2(134, 351), Vector2(134, 609)]
const COURTYARD_PORTALS := [Vector2(225, 256), Vector2(225, 464)]
const FIRST_WAVE_DELAY := 0.24
const WAVE_INTERVAL := 0.19
const LANES_PER_PORTAL := 5
const PORTAL_FADE_TIME := 0.28
const DEPLOYMENT_FX := preload("res://ui/combat/legion_arrival_fx.gd")
const APPROACH_GROUND_PATH := "res://art/environment/lord_gate/approach_road_wide.webp"
var APPROACH_GROUND: Texture2D
const GATEHOUSE_PATH := "res://art/environment/lord_gate/connected_gatehouse.webp"
var GATEHOUSE: Texture2D
const OAK_DOOR_PATH := "res://art/environment/lord_gate/oak_gate_leaf.webp"
var OAK_DOOR: Texture2D
const WORN_GROUND_PATH := "res://art/environment/lord_gate/guard_footpath.webp"
var WORN_GROUND: Texture2D
const COURTYARD_PATH := "res://art/environment/lord_gate/training_courtyard.webp"
var COURTYARD: Texture2D
const COURTYARD_COVER := [Vector2(529, 253), Vector2(684, 520)]
# Ground contact of the painted perimeter and fixed fixtures, in world coordinates.
const COURTYARD_FOUNDATIONS := [
	[Vector2(0, 0), Vector2(1280, 0), Vector2(1280, 115), Vector2(0, 115)],
	[Vector2(0, 660), Vector2(1280, 660), Vector2(1280, 720), Vector2(0, 720)],
	[Vector2(0, 80), Vector2(98, 102), Vector2(156, 212), Vector2(155, 385),
		Vector2(103, 387), Vector2(101, 358), Vector2(0, 358)],
	[Vector2(0, 421), Vector2(90, 403), Vector2(150, 411), Vector2(150, 546),
		Vector2(89, 593), Vector2(155, 720), Vector2(0, 720)],
	[Vector2(1098, 0), Vector2(1280, 0), Vector2(1280, 475), Vector2(1233, 455),
		Vector2(1233, 397), Vector2(1151, 326), Vector2(1098, 306)],
	[Vector2(269, 118), Vector2(398, 98), Vector2(440, 140), Vector2(316, 175), Vector2(274, 156)],
	[Vector2(711, 104), Vector2(925, 104), Vector2(925, 133), Vector2(711, 133)],
]
const LOW_WALL_PATH := "res://art/environment/lord_gate/low_wall.webp"
var LOW_WALL: Texture2D
const LOW_WALL_MASK_PATH := "res://art/environment/lord_gate/low_wall_collision.png"
const GUARD_POST_MASK_PATH := "res://art/environment/lord_gate/guard_post_collision.png"
const SCENERY_TEXTURE_PATHS := [
	LOW_WALL_PATH,
	"res://art/environment/lord_gate/guard_post_heraldry.webp",
	"res://art/environment/lord_gate/guard_supplies.webp",
]
var SCENERY_TEXTURES: Array[Texture2D] = []
enum Prop { LOW_WALL, GUARD_POST, SUPPLIES, UPPER_WALL, LOWER_WALL }
const LOW_WALL_CELL := 768
const GUARD_POST_MASK_CELL := 256
const GATEHOUSE_ORIGIN := Vector2(1137, -233)
const GATEHOUSE_SCALE := Vector2(0.68, 0.74)
const GATE_EXIT := GATEHOUSE_ORIGIN + Vector2(371, 713)
const GATE_FOOTPATH := GATEHOUSE_ORIGIN + Vector2(241, 1016)
const GUARD_POST_POINT := Vector2(1115, 286)
const GUARD_SUPPLY_POINT := Vector2(1216, 322)
const COVER_POSTS := [Vector2(724, 324), Vector2(761, 661)]
# Source coordinates on the new connected gatehouse painting.
const NORTH_HINGE := Vector2(338, 914)
const SOUTH_HINGE := Vector2(451, 1015)
const ARCH_APERTURE := [
	NORTH_HINGE, Vector2(338, 765), Vector2(349, 741), Vector2(365, 725),
	Vector2(384, 724), Vector2(405, 744), Vector2(424, 779), Vector2(440, 820),
	Vector2(450, 867), SOUTH_HINGE,
]
const UPPER_SEAM := [
	Vector2(0, 914), NORTH_HINGE, Vector2(392, 881), Vector2(442, 879),
	Vector2(451, 997), Vector2(469, 1004), Vector2(887, 1004),
]
const LOWER_SEAM := [
	Vector2(0, 1040), Vector2(335, 1040), Vector2(417, 1040), SOUTH_HINGE,
	Vector2(469, 1005), Vector2(887, 1005),
]
const UPPER_FOUNDATION := [
	Vector2(250, 225), Vector2(364, 225), Vector2(615, 640), Vector2(641, 710),
	Vector2(569, 806), Vector2(535, 914), NORTH_HINGE, Vector2(273, 855),
]
const LOWER_FOUNDATION := [
	SOUTH_HINGE, Vector2(641, 1015), Vector2(673, 1407), Vector2(654, 1660),
	Vector2(407, 1660), Vector2(265, 1434), Vector2(292, 1127), Vector2(404, 1030),
]

class DoorLeaf:
	var hinge: Vector2
	var span: Vector2
	var profiles: Array[PackedVector2Array] = []
	var panel_uvs: Array[PackedVector2Array] = []
	var opening_angle: float

	func _init(pivot: Vector2, end: Vector2, opening: PackedVector2Array) -> void:
		hinge = pivot
		span = end - pivot
		opening_angle = span.angle_to(Vector2.LEFT)
		var height := 208.0
		var roof := Vector2.UP * height
		var overshoot := span.normalized() * 0.55
		var rectangle := PackedVector2Array([pivot, end + overshoot, end + overshoot + roof, pivot + roof])
		for part in Geometry2D.intersect_polygons(opening, rectangle):
			var profile := PackedVector2Array()
			var uvs := PackedVector2Array()
			for point in part:
				var across := (point.x - hinge.x) / span.x
				var rise := hinge.y + span.y * across - point.y
				profile.append(Vector2(across, rise))
				uvs.append(Vector2(clampf(across, 0.0, 1.0), clampf(1.0 - rise / height, 0.0, 1.0)))
			profiles.append(profile)
			panel_uvs.append(uvs)

	func draw(canvas: CanvasItem, open_amount: float, tint: Color, texture: Texture2D) -> void:
		var swung := span.rotated(opening_angle * open_amount)
		if absf(swung.x) < 0.2:
			return
		for index in profiles.size():
			var points := PackedVector2Array()
			for local in profiles[index]:
				points.append(hinge + swung * local.x + Vector2.UP * local.y)
			canvas.draw_polygon(points, PackedColorArray([tint]), panel_uvs[index], texture)

class GateLayer:
	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	var bounds: Rect2

	func _init(outline: PackedVector2Array, texture_size: Vector2, world: Rect2) -> void:
		for pixel in outline:
			var uv := pixel / texture_size
			uvs.append(uv)
			vertices.append(world.position + uv * world.size)
		bounds = Rect2(vertices[0], Vector2.ZERO)
		for point in vertices:
			bounds = bounds.expand(point)

	func draw(canvas: CanvasItem, opacity: float, texture: Texture2D) -> void:
		canvas.draw_polygon(vertices, PackedColorArray([Color(1, 1, 1, opacity)]), uvs, texture)

var inside := false
var hall := false
var hall_background: Texture2D
var closed_gate: BarrierSystem.Wall
var _door_reveal := 0.0
const BackgroundReveal = preload("res://ui/combat/background_collision_outline.gd")
var opening_at := INF
var scenery_pixels: Array[Image] = []
var footprints: Array[PackedVector2Array] = []
var gate_pixels: Image
var gate_layers: Array[GateLayer] = []
var gate_paving: GateLayer
var gatehouse_rect: Rect2
var door_hinges := PackedVector2Array()
var door_leaves: Array[DoorLeaf] = []

func _init(interior := false, audience_hall := false) -> void:
	hall = audience_hall
	inside = interior or hall

func setup(map: BattleStage) -> void:
	stage_layout=StageData.fetch("hall" if hall else ("courtyard" if inside else "approach"))
	_gate_seconds=Castle.setting("gate_seconds",0.65)
	map.native_combat_mode=BattleStage.NativeCombatMode.STANDARD
	area = map
	map_field = INTERIOR_FIELD if inside else APPROACH_FIELD
	entry_point = INTERIOR_START if inside else APPROACH_START
	exit_point = GATE_EXIT
	map_title = "영주성 내부" if inside else "영주성 성문 앞"
	exit_label = "영주성 내부로 이동"
	compact_camera = true
	var battle := area.battle
	if hall:
		map_field = HALL_FIELD
		entry_point = HALL_START
		exit_point = HALL_EXIT
		exit_label = "영주실로 이동"
		map_title = "영주성 알현실"
		battle.setup_gate_room(map_field, area.barriers, area.spells)
		_setup_hall_scenery()
		install_layout("hall")
		if area.background_obstacles.floor:hall_background=area.background_obstacles.floor
		_spawn_defenders("hall")
		return
	battle.setup_gate_room(map_field, area.barriers, area.spells)
	if inside:
		exit_point = COURTYARD_EXIT
		exit_label = "영주성 알현실로 이동"
		_setup_courtyard()
		install_layout("courtyard")
		return
	# Approach-only art stays with this stage, not courtyard or hall.
	APPROACH_GROUND=load(APPROACH_GROUND_PATH) as Texture2D
	GATEHOUSE=load(GATEHOUSE_PATH) as Texture2D
	OAK_DOOR=load(OAK_DOOR_PATH) as Texture2D
	WORN_GROUND=load(WORN_GROUND_PATH) as Texture2D
	for path in SCENERY_TEXTURE_PATHS:
		var texture:=load(path) as Texture2D
		SCENERY_TEXTURES.append(texture)
		scenery_pixels.append(texture.get_image())
	_setup_gate_layers()
	footprints = [
		mask_shapes(load(LOW_WALL_MASK_PATH) as Texture2D, LOW_WALL_CELL, 1, 1)[0],
		mask_shapes(load(GUARD_POST_MASK_PATH) as Texture2D, GUARD_POST_MASK_CELL, 1, 1)[0],
		PackedVector2Array(),
		_gate_world_points(UPPER_FOUNDATION),
		_gate_world_points(LOWER_FOUNDATION),
	]
	for post: Vector2 in COVER_POSTS:
		_add_scenery([post, Prop.LOW_WALL, Vector2(174, 53), false])
	var post_size := Vector2(SCENERY_TEXTURES[Prop.GUARD_POST].get_size())
	_add_scenery([GUARD_POST_POINT, Prop.GUARD_POST, post_size * (132.0 / post_size.x), true])
	_add_scenery([GUARD_SUPPLY_POINT, Prop.SUPPLIES, Vector2(96, 83), false])
	# Towers need depth-sorted drawing and real collision polygons, without the small-prop shadow.
	for item in [[GATEHOUSE_ORIGIN + Vector2(311, 687), Prop.UPPER_WALL],
			[GATEHOUSE_ORIGIN + Vector2(311, 1057), Prop.LOWER_WALL]]:
		scenery.append(item)
		battle.cover.add_footprint(footprints[item[1]])
	scenery.sort_custom(func(a, b): return a[0].y < b[0].y)
	closed_gate = area.barriers.add_ruin(door_hinges[0], door_hinges[1])
	battle.cover.ruins.append(closed_gate)
	install_layout("approach")
	if area.background_obstacles.floor:APPROACH_GROUND=area.background_obstacles.floor
	_spawn_defenders("approach")

func _setup_hall_scenery() -> void:
	if not ResourceLoader.exists(HALL_BACKGROUND_PATH):
		return
	hall_background = load(HALL_BACKGROUND_PATH) as Texture2D
	if hall_background == null:
		return
	for outline: Array in StageData.foundations(stage_layout,HALL_FOUNDATIONS):
		var polygon := PackedVector2Array(outline)
		area.battle.cover.add_footprint(polygon, true)
		area.background_obstacles.register_footprint(polygon)
	# The corridor has no independent combat obstacles or contact shadows.


func _setup_courtyard() -> void:
	var battle := area.battle
	LOW_WALL=load(LOW_WALL_PATH) as Texture2D
	SCENERY_TEXTURES.append(LOW_WALL)
	scenery_pixels.append(LOW_WALL.get_image())
	footprints.append(mask_shapes(load(LOW_WALL_MASK_PATH) as Texture2D, LOW_WALL_CELL, 1, 1)[0])
	var shapes:=StageData.foundations(stage_layout,COURTYARD_FOUNDATIONS)
	for foundation: Array in shapes:
		var polygon := PackedVector2Array(foundation)
		battle.cover.add_footprint(polygon, true)
		area.background_obstacles.register_footprint(polygon)
	if not area.background_obstacles.load_atlas(
		"res://art/environment/lord_gate/courtyard_floor.webp",
		"res://art/environment/lord_gate/courtyard_obstacles.webp",
		"res://art/environment/lord_gate/courtyard_obstacles.json", map_field, shapes):
		COURTYARD=load(COURTYARD_PATH) as Texture2D
	for post: Vector2 in COURTYARD_COVER:
		_add_scenery([post, Prop.LOW_WALL, Vector2(142, 43), false])
	_spawn_defenders("courtyard")

func _setup_gate_layers() -> void:
	gate_pixels = GATEHOUSE.get_image()
	var size := Vector2(gate_pixels.get_size())
	gatehouse_rect = Rect2(GATEHOUSE_ORIGIN, size * GATEHOUSE_SCALE)
	var upper := PackedVector2Array(UPPER_SEAM)
	var lower := PackedVector2Array(LOWER_SEAM)
	var upper_outline := upper.duplicate()
	upper_outline.append_array(PackedVector2Array([Vector2(size.x, 0), Vector2.ZERO]))
	var lower_outline := lower.duplicate()
	lower_outline.append_array(PackedVector2Array([size, Vector2(0, size.y)]))
	lower.reverse()
	upper.append_array(lower)
	gate_layers = [GateLayer.new(upper_outline, size, gatehouse_rect),
		GateLayer.new(lower_outline, size, gatehouse_rect)]
	gate_paving = GateLayer.new(upper, size, gatehouse_rect)
	door_hinges = _gate_world_points([NORTH_HINGE, SOUTH_HINGE])
	var opening := _gate_world_points(ARCH_APERTURE)
	var center := door_hinges[0].lerp(door_hinges[1], 0.5)
	door_leaves = [DoorLeaf.new(door_hinges[0], center, opening),
		DoorLeaf.new(door_hinges[1], center, opening)]

static func _gate_world_points(source: Array) -> PackedVector2Array:
	var points := PackedVector2Array()
	for point: Vector2 in source:
		points.append(GATEHOUSE_ORIGIN + point * GATEHOUSE_SCALE)
	return points

func advance_preparation(_delta: float, _player: Vector2) -> void:
	pass

func end_preparation() -> void:
	alerted = true

func advance(_player: Vector2, _delta: float) -> float:
	if closed_gate != null and area.barriers.clock >= opening_at + _gate_seconds:
		# The gate is the last thin ruin. Removing it leaves terrain cover-slot indices intact.
		area.battle.cover.ruins.erase(closed_gate)
		area.barriers.walls.erase(closed_gate)
		closed_gate = null
	return 0.0

func stage_legion() -> void:
	area.deployment_portals = PackedVector2Array(HALL_PORTALS if hall else (COURTYARD_PORTALS if inside else DEPLOYMENT_PORTALS))

func pending_deployment() -> int:
	return area.deployment.pending()

func start_opening() -> void:
	opening_at = area.barriers.clock

func ready_to_leave() -> bool:
	return area.cleared and (hall or closed_gate == null) and area.battle.clock >= area.cleared_at + SkeletonInfantry.RISE_TIME

func can_raise() -> bool:
	return false

func allows_blink(landing: Vector2) -> bool:
	if not landing.is_finite():
		return false
	if inside or closed_gate == null:
		return true
	var from := Vector2(map_field.position.x, landing.y)
	var to := Vector2(map_field.end.x, landing.y)
	var border := _nearest_crossing(from, to, closed_gate.points)
	for index in [Prop.UPPER_WALL, Prop.LOWER_WALL]:
		border = minf(border, _nearest_crossing(from, to, footprints[index]))
	return landing.x < border - CombatTarget.DEFAULT_HIT_RADIUS

static func _nearest_crossing(from: Vector2, to: Vector2, outline: PackedVector2Array) -> float:
	var nearest := INF
	for i in outline.size():
		var contact: Variant = Geometry2D.segment_intersects_segment(from, to, outline[i], outline[(i + 1) % outline.size()])
		if contact is Vector2:
			nearest = minf(nearest, contact.x)
	return nearest

func can_enter_interior(player: Vector2) -> bool:
	return not inside and ready_to_leave() and player.y >= door_hinges[0].y and player.y <= door_hinges[1].y \
		and player.x > door_hinges[1].x + CombatTarget.DEFAULT_HIT_RADIUS

func notice() -> String:
	if area.victory_recruits > 0 and area.barriers.clock - area.cleared_at < 2.5:
		return "수비대 %d기 소생" % area.victory_recruits
	if hall:
		return "알현실 확보 완료 / 우측 이동 구역" if area.cleared else "알현실 수비대 격파  /  남은 병력 %d" % area.battle.counts.y
	if inside:
		return "알현실 이동 구역으로 이동" if ready_to_leave() else ("연무장 확보 완료" if area.cleared else "연무장 수비대 격파  /  남은 병력 %d" % area.battle.counts.y)
	if ready_to_leave():
		return "성문을 지나 이동 구역으로 이동"
	if area.cleared:
		return "성문 개방 중"
	return "성문 수비대를 격파하라  /  남은 병력 %d" % area.battle.counts.y

func draw_ground_base(canvas: CanvasItem) -> void:
	canvas.draw_rect(map_field.grow(3000), Color("#252b24"))
	if hall:
		# The new native 16:9 composition covers the fixed camera without stretching
		# the playable field or changing the original combat coordinates.
		var display_width := map_field.size.y * 16.0 / 9.0
		var display_rect := Rect2(map_field.get_center()-Vector2(display_width,map_field.size.y)*0.5,Vector2(display_width,map_field.size.y))
		if hall_background != null:
			canvas.draw_texture_rect(hall_background, display_rect, false)
		else:
			canvas.draw_rect(display_rect, Color("#343238"))
		_draw_contact_shadows(canvas)
		return
	if inside:
		if not area.background_obstacles.draw_floor(canvas):
			canvas.draw_texture_rect(COURTYARD, map_field, false)
		_draw_contact_shadows(canvas)
		return
	canvas.draw_texture_rect(APPROACH_GROUND, wide_background_rect(map_field), false)
	gate_paving.draw(canvas, 1.0, GATEHOUSE)
	canvas.draw_set_transform(GUARD_POST_POINT + Vector2(-43, 45), -0.84)
	canvas.draw_texture_rect(WORN_GROUND, Rect2(-79, -27, 158, 54), false, Color(0.76, 0.73, 0.66, 0.58))
	canvas.draw_set_transform(GATE_FOOTPATH, -0.31)
	canvas.draw_texture_rect(WORN_GROUND, Rect2(-68, -25, 136, 50), false, Color(0.91, 0.91, 0.91, 0.5))
	canvas.draw_set_transform(Vector2.ZERO)
	canvas.draw_texture_rect(_contact_shadow, Rect2(GUARD_SUPPLY_POINT - Vector2(47, 12), Vector2(94, 30)),
		false, Color("#242522", 0.63))
	_draw_contact_shadows(canvas)

func draw_ground_details(_canvas: CanvasItem) -> void:
	pass

func _draw_contact_shadows(canvas: CanvasItem) -> void:
	for shadow in contact_shadows:
		canvas.draw_texture_rect(_contact_shadow, shadow, false, Color("#242522", 0.78))

func draw_gate(canvas: CanvasItem, font: Font, player: Vector2, debug: bool) -> void:
	if inside:
		return
	var progress := smoothstep(0.0, _gate_seconds, area.barriers.clock - opening_at)
	var target := 0.0
	if closed_gate != null:
		var near := Geometry2D.get_closest_point_to_segment(player, closed_gate.points[0], closed_gate.points[1])
		target = BackgroundReveal.contact_strength(player.distance_to(near))
	_door_reveal = BackgroundReveal.advance_reveal(_door_reveal, target, canvas.get_process_delta_time())
	var opacity := lerpf(1.0, BackgroundReveal.REVEALED_ALPHA, _door_reveal)
	door_leaves[0].draw(canvas, progress, Color(Color("#e5d4ba"), opacity), OAK_DOOR)
	door_leaves[1].draw(canvas, progress, Color(Color("#c8b299"), opacity), OAK_DOOR)
	if closed_gate != null and _door_reveal > 0.001 and not debug:
		canvas.draw_polyline(closed_gate.points, Color(0.16, 0.12, 0.16, _door_reveal * 0.48), 4.0, true)
		canvas.draw_polyline(closed_gate.points, Color(0.87, 0.79, 0.68, _door_reveal * 0.8), 1.5, true)
	if debug and closed_gate != null:
		FormationCover.draw_segment_debug(canvas, closed_gate.points)
	if player.distance_squared_to(GATE_EXIT) > REACH ** 2:
		return
	var label := notice()
	var anchor := GATE_EXIT - Vector2(35, 114)
	canvas.draw_string_outline(font, anchor - Vector2(220, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 440, 22, 5, Color("#171916"))
	canvas.draw_string(font, anchor - Vector2(220, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 440, 22, Color("#e7d4a6"))

func scenery_footprint(item: Array) -> PackedVector2Array:
	if not hall and item[1] >= Prop.UPPER_WALL:
		return footprints[item[1]]
	var rect := prop_rect(item)
	var footprint := PackedVector2Array()
	for uv in footprints[item[1]]:
		footprint.append(rect.position + uv * rect.size)
	return footprint

func scenery_bounds(item: Array) -> Rect2:
	if not hall and item[1] >= Prop.UPPER_WALL:
		return gate_layers[item[1] - Prop.UPPER_WALL].bounds
	return prop_rect(item)

func prop_occludes(item: Array, point: Vector2) -> bool:
	if not hall and item[1] >= Prop.UPPER_WALL:
		var layer := gate_layers[item[1] - Prop.UPPER_WALL]
		return OCCLUSION.occludes(point, item[0].y, gatehouse_rect, gate_pixels,
			Rect2i(Vector2i.ZERO, gate_pixels.get_size()), Transform2D.IDENTITY, OCCLUSION.SAMPLE_OFFSETS, layer.vertices)
	var pixels := scenery_pixels[item[1]]
	var samples: Array = OCCLUSION.LOW_SAMPLE_OFFSETS if item[1] == Prop.LOW_WALL else OCCLUSION.SAMPLE_OFFSETS
	return OCCLUSION.occludes(point, item[0].y, prop_rect(item), pixels, Rect2i(Vector2i.ZERO, pixels.get_size()),
		Transform2D.IDENTITY, samples)

func prop_contact_alpha(item: Array, player: Vector2) -> float:
	if inside or item[1] < Prop.UPPER_WALL or not player.is_finite():
		return 1.0
	var outline := footprints[item[1]]
	return lerpf(1.0, BackgroundReveal.REVEALED_ALPHA, BackgroundReveal.contact_strength(FormationCover.footprint_distance(player, outline)))

func desired_prop_alpha(item: Array, actors: Variant) -> float:
	if not hall and item[1] >= Prop.UPPER_WALL:
		var layer := gate_layers[item[1] - Prop.UPPER_WALL]
		return OCCLUSION.target_alpha(actors, item[0].y, gatehouse_rect, gate_pixels,
			Rect2i(Vector2i.ZERO, gate_pixels.get_size()), Transform2D.IDENTITY, OCCLUSION.SAMPLE_OFFSETS, layer.vertices)
	var pixels := scenery_pixels[item[1]]
	var samples: Array = OCCLUSION.LOW_SAMPLE_OFFSETS if item[1] == Prop.LOW_WALL else OCCLUSION.SAMPLE_OFFSETS
	return OCCLUSION.target_alpha(actors, item[0].y, prop_rect(item), pixels, Rect2i(Vector2i.ZERO, pixels.get_size()),
		Transform2D.IDENTITY, samples)

func draw_prop(canvas: CanvasItem, item: Array, opacity := 1.0) -> void:
	if hall:
		return # No independent hall props.
	if item[1] >= Prop.UPPER_WALL:
		var index: int = item[1] - Prop.UPPER_WALL
		gate_layers[index].draw(canvas, opacity, GATEHOUSE)
		return
	canvas.draw_texture_rect(SCENERY_TEXTURES[item[1]], prop_rect(item), false, Color(1, 1, 1, opacity))
