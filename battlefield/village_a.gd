class_name VillageA
extends RefCounted

const ContactShadow := preload("res://ui/combat/contact_shadow.gd")
const OCCLUSION := preload("res://battlefield/scenery_occlusion.gd")

const WIND:=preload("res://battlefield/meadow_wind.gd")
var wind:WIND
const FIELD := Rect2(0, 0, 1920, 1080)
const ENTRY := Vector2(170, 610)
const EXIT_GATE := Vector2(1810, 510)
const FOREST_GATE := Vector2(1130, 580)
const REACH := 105.0
const GROUND_PATH := "res://art/environment/village_a/village_ground_districts.webp"
var GROUND: Texture2D
const BUILDING_CELL := 1024
const BUILDINGS_PATH := "res://art/environment/village_a/village_buildings.webp"
var BUILDINGS: Texture2D
const EXTRA_BUILDINGS_PATH := "res://art/environment/village_a/village_buildings_extra.webp"
var EXTRA_BUILDINGS: Texture2D
const EXTRA_BUILDING_COLLISION_PATH := "res://art/environment/village_a/village_buildings_extra_collision.png"
const EXTRA_BUILDING_START := 3
const BENCH_FOOT := Vector2(770,882)
const YARD_DECOR := [
	[Vector2(720,870),0,Vector2(13,13)],
	[Vector2(810,911),1,Vector2(18,14)],
	[Vector2(1060,302),1,Vector2(20,16)],
	[Vector2(1760,307),2,Vector2(22,17)],
	[Vector2(1200,1020),1,Vector2(20,16)]
]
const PROPS_PATH := "res://art/environment/village_a/village_props.webp"
var PROPS: Texture2D
# Shared painted props: same art and ground masks as the entrance.
const VILLAGE_HAYBALE := 8
const VILLAGE_SHARED_PROPS := {
	1: ["res://art/environment/village_entrance/roadside_stall.webp", "res://art/environment/village_entrance/roadside_stall_collision.png", 768],
	6: ["res://art/environment/village_entrance/entrance_haystack.webp", "res://art/environment/village_entrance/entrance_haystack_collision.png", 384],
	VILLAGE_HAYBALE: ["res://art/environment/village_entrance/entrance_haybale.webp", "res://art/environment/village_entrance/entrance_haybale_collision.png", 384],
}
const VILLAGE_STRAW := preload("res://art/environment/village_entrance/straw_ground.webp")
static var _shared_prop_shapes := {}
var shared_prop_pixels := {}
var shared_prop_textures: Dictionary[int,Texture2D] = {}
const VILLAGE_STRAW_DECOR := [
	Rect2(1310,913,49,21), Rect2(1619,965,45,19), Rect2(176,1012,44,19)
]
const ATLAS := preload("res://art/units/civilians/travelers.webp")
const WORK := preload("res://art/units/civilians/forest_work.webp")
const CELL := Vector2(128, 128)
const WORK_CELL := Vector2(160, 160)

# Positions are foot anchors; widths and footprints are in world units.
const HOUSES := [
	# Houses share a yard and a lane on either side of the main road.
	[Vector2(302, 277), 0, Vector2(250, 225)],
	[Vector2(511, 295), 1, Vector2(255, 230)],
	[Vector2(671, 295), 3, Vector2(184, 171)],
	[Vector2(318, 867), 1, Vector2(250, 225)],
	[Vector2(533, 898), 0, Vector2(255, 230)],
	[Vector2(771, 826), 4, Vector2(188, 174)],
	# The smithy and the adjoining house face the same workyard.
	[Vector2(1340, 313), 2, Vector2(300, 245)],
	[Vector2(1565, 272), 0, Vector2(250, 225)],
	[Vector2(1080, 260), 4, Vector2(218, 195)],
	[Vector2(1758, 277), 5, Vector2(186, 158)],
	[Vector2(1225, 1000), 5, Vector2(212, 170)],
]
const DECOR := [
	# Keep the market furniture on the north lip of the shared square.
	[Vector2(962, 477), 0, Vector2(88, 92)],
	[Vector2(833, 472), 1, Vector2(130, 106)],
	[Vector2(1100, 494), 1, Vector2(125, 102)],
	# Workstations adjoin the smithy. Residential storage sits in small groups.
	[Vector2(1407, 367), 2, Vector2(68, 55)],
	[Vector2(1505, 369), 2, Vector2(68, 55)],
	[Vector2(1294, 357), 3, Vector2(75, 65)],
	[Vector2(1529, 327), 4, Vector2(88, 66)],
	[Vector2(351, 322), 4, Vector2(87, 65)],
	[Vector2(496, 334), 5, Vector2(82, 60)],
	[Vector2(281, 905), 5, Vector2(83, 61)],
	[Vector2(573, 936), 4, Vector2(85, 64)],
	[Vector2(1345, 902), 6, Vector2(120, 85)],
	[Vector2(1659, 954), VILLAGE_HAYBALE, Vector2(120, 85)],
	[Vector2(207, 1004), 6, Vector2(100, 75)],
]
# Collision masks share the source atlas layout, but contain only ground contact.
const BUILDING_COLLISION_PATH := "res://art/environment/village_a/village_buildings_collision.png"
const PROP_COLLISION_PATH := "res://art/environment/village_a/village_props_collision.png"
static var _building_shapes: Array[PackedVector2Array] = []
static var _prop_shapes: Array[PackedVector2Array] = []
static var _contact_shadow := _make_contact_shadow()
var prop_alpha := {}
var building_pixels: Image
var extra_building_pixels: Image
var prop_pixels: Image

static func prop_rect(item: Array) -> Rect2:
	var size: Vector2 = item[2]
	return Rect2(item[0] - Vector2(size.x * 0.5, size.y * 0.88), size)

static func mask_shapes(texture: Texture2D, cell: int, columns: int, count: int) -> Array[PackedVector2Array]:
	var image := texture.get_image()
	var shapes: Array[PackedVector2Array] = []
	for index in count:
		var region := Rect2i(Vector2i(index % columns, index / columns) * cell, Vector2i(cell, cell))
		var tile := image.get_region(region)
		var bitmap := BitMap.new()
		bitmap.create_from_image_alpha(tile, 0.5)
		var contours := bitmap.opaque_to_polygons(Rect2i(0, 0, cell, cell), 2.0)
		var vertices := PackedVector2Array()
		for contour in contours:
			vertices.append_array(contour)
		var hull := Geometry2D.convex_hull(vertices)
		if hull.size() > 1 and hull[0].is_equal_approx(hull[-1]):
			hull.remove_at(hull.size() - 1)
		# Keep a compact convex shape for fast movement and projectile tests.
		# Remove the least significant vertex until the boundary is simple.
		while hull.size() > 4:
			var best := INF
			var remove := -1
			for i in hull.size():
				var a := hull[posmod(i - 1, hull.size())]
				var b := hull[(i + 1) % hull.size()]
				var distance := hull[i].distance_to(Geometry2D.get_closest_point_to_segment(hull[i], a, b))
				if distance < best:
					best = distance
					remove = i
			if hull.size() <= 10 and best > cell * 0.004:
				break
			hull.remove_at(remove)
		for i in hull.size():
			hull[i] /= float(cell)
		if hull.size() < 3:
			push_error("Empty collision mask cell %d" % index)
		shapes.append(hull)
	return shapes

static func prop_footprint(item: Array) -> PackedVector2Array:
	if not item[3] and VILLAGE_SHARED_PROPS.has(item[1]):
		var index: int = item[1]
		if not _shared_prop_shapes.has(index):
			var asset: Array = VILLAGE_SHARED_PROPS[index]
			_shared_prop_shapes[index] = mask_shapes(load(asset[1]) as Texture2D, asset[2], 1, 1)[0]
		var rect := prop_rect(item)
		var points := PackedVector2Array()
		for uv in _shared_prop_shapes[index]:
			points.append(rect.position + uv * rect.size)
		return points
	if not item[3] and item[1] == FIREWOOD_INDEX:
		return item[4] as PackedVector2Array
	if not item[3] and item[1] == COOK_HEARTH_INDEX:
		if _cook_shape.is_empty():
			_cook_shape = mask_shapes(COOK_MASK,256,1,1)[0]
		var rect := prop_rect(item)
		var result := PackedVector2Array()
		for uv in _cook_shape:
			result.append(rect.position+uv*rect.size)
		return result
	if not item[3] and item[1] == BENCH_INDEX:
		var rect := prop_rect(item)
		# Only the backrest/support blocks movement. The seat is reserved
		# by the resting actor, so standing up cannot trap them.
		var a := rect.position + rect.size*Vector2(0.12,0.39)
		var b := rect.position + rect.size*Vector2(0.86,0.54)
		return PackedVector2Array([a,Vector2(b.x,a.y),b,Vector2(a.x,b.y)])
	if _building_shapes.is_empty():
		_building_shapes = mask_shapes(load(BUILDING_COLLISION_PATH) as Texture2D, BUILDING_CELL, 3, 3)
		_building_shapes.append_array(mask_shapes(load(EXTRA_BUILDING_COLLISION_PATH) as Texture2D,BUILDING_CELL,3,3))
		_prop_shapes = mask_shapes(load(PROP_COLLISION_PATH) as Texture2D, 256, 4, 8)
	var shape: PackedVector2Array = _building_shapes[item[1]] if item[3] else _prop_shapes[item[1]]
	var bounds := prop_rect(item)
	var points := PackedVector2Array()
	for uv in shape:
		points.append(bounds.position + uv * bounds.size)
	return points

func _prop_source(item: Array) -> Rect2i:
	var cell := BUILDING_CELL if item[3] else 256
	var columns := 3 if item[3] else 4
	var index: int = item[1] - EXTRA_BUILDING_START if item[3] and item[1] >= EXTRA_BUILDING_START else item[1]
	var tile := Vector2i(index % columns, floori(float(index) / columns)) * cell
	return Rect2i(tile, Vector2i(cell, cell))

func _building_image(item: Array) -> Image:
	return extra_building_pixels if item[1] >= EXTRA_BUILDING_START else building_pixels

func firewood_source(item: Array) -> Rect2i:
	var station: Workstation = firewood_sites.get(item[0])
	var col := station.firewood_surface if station != null and station.firewood_auto else (1 if station != null and station.log_split else 0)
	return Rect2i(col*FIREWOOD_CELL,0,FIREWOOD_CELL,FIREWOOD_CELL)

# Static sprite metadata is built once by retained presentation owners.
func static_occlusion_descriptor(item: Array) -> Variant:
	if not prop_is_static(item):return null
	var pixels: Image
	var source: Rect2i
	if not item[3] and VILLAGE_SHARED_PROPS.has(item[1]):
		pixels=_shared_prop_image(item[1])
		source=Rect2i(Vector2i.ZERO,pixels.get_size())
	elif not item[3] and item[1]==BENCH_INDEX:
		pixels=bench_pixels
		source=Rect2i(Vector2i.ZERO,pixels.get_size())
	else:
		pixels=_building_image(item) if item[3] else prop_pixels
		source=_prop_source(item)
	return OCCLUSION.SpriteDescriptor.new(item[0].y,prop_rect(item),pixels,source)

func prop_occludes(item: Array, point: Vector2) -> bool:
	if not item[3] and VILLAGE_SHARED_PROPS.has(item[1]):
		var pixels := _shared_prop_image(item[1])
		return OCCLUSION.occludes(point,item[0].y,prop_rect(item),pixels,Rect2i(Vector2i.ZERO,pixels.get_size()))
	if not item[3] and item[1] == FIREWOOD_INDEX:
		return OCCLUSION.occludes(point,item[0].y,prop_rect(item),firewood_pixels,firewood_source(item))
	if not item[3] and item[1] == COOK_HEARTH_INDEX:
		return OCCLUSION.occludes(point,item[0].y,prop_rect(item),cook_pixels,Rect2i(Vector2i.ZERO,cook_pixels.get_size()))
	if not item[3] and item[1] == BENCH_INDEX:
		return OCCLUSION.occludes(point,item[0].y,prop_rect(item),bench_pixels,Rect2i(Vector2i.ZERO,bench_pixels.get_size()))
	return OCCLUSION.occludes(point, item[0].y, prop_rect(item),
		_building_image(item) if item[3] else prop_pixels, _prop_source(item))

func _shared_prop_image(index: int) -> Image:
	if not shared_prop_pixels.has(index):
		shared_prop_pixels[index] = shared_prop_textures[index].get_image()
	return shared_prop_pixels[index]

func desired_prop_alpha(item: Array, actors: Variant) -> float:
	if not item[3] and VILLAGE_SHARED_PROPS.has(item[1]):
		var pixels := _shared_prop_image(item[1])
		return OCCLUSION.target_alpha(actors,item[0].y,prop_rect(item),pixels,Rect2i(Vector2i.ZERO,pixels.get_size()))
	if not item[3] and item[1] == FIREWOOD_INDEX:
		return OCCLUSION.target_alpha(actors,item[0].y,prop_rect(item),firewood_pixels,firewood_source(item))
	if not item[3] and item[1] == COOK_HEARTH_INDEX:
		return OCCLUSION.target_alpha(actors,item[0].y,prop_rect(item),cook_pixels,Rect2i(Vector2i.ZERO,cook_pixels.get_size()))
	if not item[3] and item[1] == BENCH_INDEX:
		return OCCLUSION.target_alpha(actors,item[0].y,prop_rect(item),bench_pixels,Rect2i(Vector2i.ZERO,bench_pixels.get_size()))
	return OCCLUSION.target_alpha(actors, item[0].y, prop_rect(item),
		_building_image(item) if item[3] else prop_pixels, _prop_source(item))

# Independent props keep their existing actor-occlusion policy. Composite
# architecture may additionally supply a contact target through this hook.
func prop_contact_alpha(_item: Array, _player: Vector2) -> float:
	return 1.0

func update_prop_alpha(item: Array, actors: Variant, delta: float, player := Vector2.INF) -> float:
	var key: Vector2 = item[0]
	var target := minf(desired_prop_alpha(item, actors), prop_contact_alpha(item, player))
	var alpha := OCCLUSION.fade(float(prop_alpha.get(key, OCCLUSION.NORMAL_ALPHA)), target, delta)
	prop_alpha[key] = alpha
	return alpha

enum Job { FARMER, RESIDENT, SMITH, CARPENTER, MERCHANT, PORTER, CHIEF, STONEMASON, STABLEHAND, SHEPHERD, ELDER, ELDER_WOMAN, SHOPPER, WATER_CARRIER, FIELD_WORKER, COOK }
enum State { WORK, STARTLED, RETREAT, EVACUATE, SHELTER, RESIST, WARN, FLEE, CAUTIOUS }
const WARN_REVIEW := 0.5
const FLEE_DISTANCE := 220.0
const FLEE_SAFE := 350.0
const FLEE_RESUME := 300.0
const FLEE_DANGER := 90.0
const NOTICE_RANGE := 250.0
const ALERT_RANGE := 200.0
const SPACING := 45.0
const SAFE_FIELD := Rect2(100, 100, 1720, 880)
const SHELTERS := [Vector2(397, 389), Vector2(1530, 410), Vector2(665, 920)]
const INTERVAL := [1.6, 0.0, 2.0, 1.8, 2.0, 1.7, 1.8, 1.9, 0.0, 1.8, 0.0, 0.0, 0.0, 0.0, 1.8, 0.0]
const WINDUP := [0.32, 0.0, 0.42, 0.35, 0.30, 0.30, 0.33, 0.38, 0.0, 0.35, 0.0, 0.0, 0.0, 0.0, 0.42, 0.0]
const RECOVERY := [0.20, 0.0, 0.28, 0.24, 0.22, 0.20, 0.23, 0.26, 0.0, 0.22, 0.0, 0.0, 0.0, 0.0, 0.26, 0.0]
const HAND_REACH := [12.0, 0.0, 16.0, 14.0, 6.0, 12.0, 14.0, 14.0, 0.0, 19.0, 0.0, 0.0, 0.0, 0.0, 17.0, 0.0]
class Civilian:
	var body: BattalionBattle.Soldier
	var job: Job
	var appearance_variant := 0
	var work_target := Vector2.INF
	var last_relocation_count := 0
	var field_step := 0
	var station: Workstation
	var life: CivilianLife
	var home: Vector2
	var offset: float
	var notice_at := INF
	var melee := CivilianMelee.new()
	var state := State.WORK
	var goal := Vector2.INF
	var retreat_until := INF
	var shelter_slot := -1
	var shelter_candidates := PackedInt32Array()
	var shelter_cursor := 0
	var shelter_search: FormationCover.RouteQuery
	var retreat_candidates: Array[Vector3] = []
	var retreat_search: FormationCover.RouteQuery
	var warn_target: int = -1
	var escape_review := -INF
	var escape_origin := Vector2.INF
	var escape_candidates := PackedVector2Array()
	var escape_query: FormationCover.RouteQuery
	var escape_kind := -1
	var escape_target := -1
	var escape_started := -INF
	var warning_rejected: Dictionary[int,float] = {}

var area: BattleStage
var map_field := FIELD
var entry_point := ENTRY
var exit_point := EXIT_GATE
var safe_field := SAFE_FIELD
var shelter_centers: Array = SHELTERS.duplicate()
var map_title := "마을 A"
var exit_label := "영주성 성문 앞으로 이동"
var compact_camera := false
var civilians: Array[Civilian] = []
var bodies_to_raise: Array[BattalionBattle.Soldier] = []
var alerted := false
# Historical fixtures and the entrance's authored behavior retain the old
# shelter policy. Both ordinary campaign and Practice use the new Village A policy.
var legacy_shelter_fixture := false
var _warning_active := false
var _warning_rng := RandomNumberGenerator.new()
var _warning_seeded := false
var _unaware: Dictionary[int,bool] = {}
var _warn_reserved: Dictionary[int,int] = {}
var _threat_points := PackedVector2Array()
var warning_deliveries := 0
var warning_runner_deliveries := 0
var warning_plans := 0
var warning_flee_plans := 0
var _escape_cursor := 0

func _uses_warning_evacuation() -> bool:
	return not legacy_shelter_fixture and "--historical-director-fixture" not in OS.get_cmdline_user_args()
var raised := false
var cleared_at := -INF
var scenery: Array = []
var workstations: Array[Workstation] = []
var daily_life: Array[CivilianLife] = []
# Firewood art package: three 256px cells with identical ground anchor and
# a separately authored ground footprint. Never activate without both files.
const FIREWOOD_INDEX := 13
const FIREWOOD_ART_PATH := "res://art/environment/village_a/firewood_station.webp"
const FIREWOOD_MASK_PATH := "res://art/environment/village_a/firewood_station_collision.png"
const FIREWOOD_SIZE := Vector2(28,32)
const FIREWOOD_CONTACT_UV := Vector2(0.5,59.0/256.0)
const FIREWOOD_CELL := 256
const FIREWOOD_CARGO := preload("res://art/environment/village_a/firewood_cargo.webp")
const FIREWOOD_CARGO_SIZE := Vector2(14,16)

static func firewood_cargo_rect(grip: Vector2, cargo: int) -> Rect2:
	# Matching atlas placement: intact cell at (64,41), split at (46,40).
	var anchor := Vector2(4.0,3.75) if cargo == 2 else Vector2(6.0,5.4)
	return Rect2(grip-anchor,FIREWOOD_CARGO_SIZE)

static func draw_firewood_cargo(canvas: CanvasItem, grip: Vector2, cargo: int, tint := Color.WHITE) -> void:
	var src := Rect2(0 if cargo == 2 else 128,0,128,128)
	canvas.draw_texture_rect_region(FIREWOOD_CARGO,firewood_cargo_rect(grip,cargo),src,tint)

var firewood_art: Texture2D
var firewood_pixels: Image
var firewood_sites := {}
const COOK_HEARTH_INDEX := 12
const COOK_HEARTH := preload("res://art/environment/village_a/cooking_hearth.webp")
const COOK_REAR := preload("res://art/environment/village_a/cooking_hearth_rear.webp")
const COOK_FRONT := preload("res://art/environment/village_a/cooking_hearth_front.webp")
const COOK_MASK := preload("res://art/environment/village_a/cooking_hearth_collision.png")
const VEGETABLE_PLOT := preload("res://art/environment/village_a/vegetable_plot.webp")
const VEGETABLE_BASKET := preload("res://art/environment/village_a/vegetable_basket.webp")
const COOK_FIREWOOD := preload("res://art/environment/village_a/cooking_firewood.webp")
const FIELD_PLOT := Rect2(1420,735,225,112)
const CROP_RECT := Rect2(1545,744,98,58)
const FIELD_POSTS := [Vector2(1465,770),Vector2(1510,770)]
const HEARTH_FOOT := Vector2(460,705)
const HEARTH_SIZE := Vector2(36,32)
static var _cook_shape := PackedVector2Array()
var cook_pixels: Image
const BENCH_INDEX := 11
const BENCH := preload("res://art/environment/village_a/bench.webp")
const BASKET := preload("res://art/environment/village_a/basket.webp")
const WELL_REAR := preload("res://art/environment/village_a/well_rear.webp")
const WELL_FRONT := preload("res://art/environment/village_a/well_front.webp")
const ROPE_DARK := Color("#59462e")
const ROPE_LIGHT := Color("#ab8c5a")
const BUCKET_EMPTY := preload("res://art/environment/village_a/bucket_empty.webp")
const BUCKET_FULL := preload("res://art/environment/village_a/bucket_full.webp")
var bench_pixels: Image
const IRON_BLANK := preload("res://art/environment/village_entrance/iron_blank.webp")
const HAY_PILE := preload("res://art/environment/village_entrance/hay_work_pile.webp")
const HAY_BUNDLE := preload("res://art/environment/village_entrance/hay_work_bundle.webp")
var contact_shadows: Array[Rect2] = []
var _follow_goals := PackedVector2Array()
var _follow_anchor := Vector2.INF
var _follow_heading := Vector2.RIGHT
var _follow_narrow := false
var _follow_at := -INF
var _follow_grid := BattleBoundsGrid.new()
var _follow_goal_grid := BattleBoundsGrid.new()
var follow_goal_checks := 0
var follow_pair_checks := 0
const FOLLOW_GRID_MIN := 16
var shelter_owners: Array[int] = [-1, -1, -1, -1, -1, -1]

# Map-owned textures; no permanent script-class preload of large village
# backgrounds/atlases in unrelated stages. Geometry caches keep only polygons.
func prepare_village_art(full_village: bool) -> void:
	BUILDINGS=load(BUILDINGS_PATH) as Texture2D
	PROPS=load(PROPS_PATH) as Texture2D
	shared_prop_textures.clear()
	if full_village:
		for index in VILLAGE_SHARED_PROPS:
			shared_prop_textures[index]=load(VILLAGE_SHARED_PROPS[index][0]) as Texture2D
		GROUND=load(GROUND_PATH) as Texture2D
		EXTRA_BUILDINGS=load(EXTRA_BUILDINGS_PATH) as Texture2D
	else:
		GROUND=null
		EXTRA_BUILDINGS=null

const StageData=preload("res://battlefield/content/layout.gd")
var stage_layout:Dictionary={}

func install_layout(key:String):
	StageData.install(key,stage_layout,area.background_obstacles,area.battle.cover)

func setup(map: BattleStage) -> void:
	map.native_combat_mode=BattleStage.NativeCombatMode.CIVILIAN
	prepare_village_art(true)
	stage_layout=StageData.fetch("village")
	area = map
	var battle := map.battle
	battle.setup_gate_room(map_field, map.barriers, map.spells)
	battle._prologue = true
	building_pixels = BUILDINGS.get_image()
	extra_building_pixels = EXTRA_BUILDINGS.get_image()
	prop_pixels = PROPS.get_image()
	for h in HOUSES:
		var item := [h[0], h[1], h[2], true]
		_add_scenery(item)
	for prop in DECOR:
		var item := [prop[0], prop[1], prop[2], false]
		_add_scenery(item)
	scenery.sort_custom(func(a, b): return a[0].y < b[0].y)
	for p in [Vector2(275, 980), Vector2(336, 975), Vector2(215, 364), Vector2(175, 435), Vector2(1405, 831), Vector2(1540, 873)]:
		_spawn(p, Job.FARMER)
	for p in [Vector2(277, 382), Vector2(508, 390), Vector2(701, 525), Vector2(1050, 553), Vector2(586, 933), Vector2(1540, 374)]:
		_spawn(p, Job.RESIDENT)
	# The former masons are now smiths, with individual anvil workstations.
	# Each contact point is the left horn's top in the shared anvil sprite.
	# The legacy axe-holding smith is now a third firewood worker by the shed.
	_spawn(Vector2(1730, 350), Job.CARPENTER)
	_spawn_worker(Vector2(1385,342), Job.SMITH, 1, CivilianPose.SMITH_CONTACTS[0])
	_spawn_worker(Vector2(1483,344), Job.SMITH, 2, CivilianPose.SMITH_CONTACTS[1])
	for p in [Vector2(401, 945), Vector2(615, 675)]:
		_spawn(p, Job.CARPENTER)
	for p in [Vector2(833, 516), Vector2(1100, 537)]:
		_spawn(p, Job.MERCHANT)
	for p in [Vector2(672, 693), Vector2(1600, 453), Vector2(919, 420)]:
		_spawn(p, Job.PORTER)
	# Residential seating and a customer beside the existing market stall.
	bench_pixels = BENCH.get_image()
	_add_scenery([BENCH_FOOT,BENCH_INDEX,Vector2(94,48),false])
	scenery.sort_custom(func(a,b): return a[0].y < b[0].y)
	_spawn(BENCH_FOOT+Vector2(0,7),Job.ELDER)
	var elder := civilians[-1]
	_spawn(BENCH_FOOT+Vector2(60,7),Job.ELDER_WOMAN)
	_assign_life(CivilianLife.Kind.REST,[elder,civilians[-1]],BENCH_FOOT)
	_spawn(Vector2(895,516),Job.SHOPPER)
	var shopper := civilians[-1]
	var merchants: Array[Civilian] = []
	for person in civilians:
		if person.job == Job.MERCHANT:
			merchants.append(person)
	_assign_life(CivilianLife.Kind.TRADE,[merchants[0],shopper],Vector2(833,472))
	_assign_life(CivilianLife.Kind.STOCK,[merchants[1]],Vector2(1100,482))
	_spawn(Vector2(919,459),Job.WATER_CARRIER)
	_assign_life(CivilianLife.Kind.WELL,[civilians[-1]],Vector2(962,477))
	for item in scenery:
		if not item[3] and item[1] == 0:
			daily_life[-1].configure_well(prop_rect(item))
			break
	# A separate nonblocking garden patch and a collidable outdoor kitchen.
	cook_pixels = COOK_HEARTH.get_image()
	var hearth := [HEARTH_FOOT,COOK_HEARTH_INDEX,HEARTH_SIZE,false]
	_add_scenery(hearth)
	scenery.sort_custom(func(a,b): return a[0].y < b[0].y)
	_spawn(FIELD_POSTS[0],Job.FIELD_WORKER)
	_assign_job_station(civilians[-1],Workstation.Kind.TILL_SOIL,FIELD_PLOT.get_center(),CivilianPose.soil_contact(civilians[-1].home))
	var pot_rect := prop_rect(hearth)
	var cook_contact := pot_rect.position + Vector2(0.5,0.25)*pot_rect.size
	_spawn(cook_contact-Vector2(30,-3.25),Job.COOK)
	_assign_job_station(civilians[-1],Workstation.Kind.COOK,HEARTH_FOOT,cook_contact)
	# Add a shelter pair for the additional noncombatant, with one spare slot.
	shelter_centers.append_array([Vector2(1190,630),Vector2(1090,760),Vector2(940,930)])
	shelter_owners.resize(shelter_centers.size()*2)
	shelter_owners.fill(-1)
	# Art absence is a supported state, not a reason to insert placeholder art.
	if ResourceLoader.exists(FIREWOOD_ART_PATH) and ResourceLoader.exists(FIREWOOD_MASK_PATH):
		install_firewood_sites(load(FIREWOOD_ART_PATH) as Texture2D,load(FIREWOOD_MASK_PATH) as Texture2D)

	install_layout("village")
	if area.background_obstacles.floor:GROUND=area.background_obstacles.floor

func _firewood_candidate(standing: Vector2, shape: PackedVector2Array) -> Array:
	var contact := CivilianPose.firewood_contact(standing)
	var foot := contact + FIREWOOD_SIZE*Vector2(0.0,0.88-FIREWOOD_CONTACT_UV.y)
	var item := [foot,FIREWOOD_INDEX,FIREWOOD_SIZE,false]
	var rect := prop_rect(item)
	var polygon := PackedVector2Array()
	for uv in shape:
		polygon.append(rect.position+uv*rect.size)
	item.append(polygon)
	return item

func _firewood_clear(person: Civilian, standing: Vector2, item: Array) -> bool:
	var cover := area.battle.cover
	var polygon: PackedVector2Array = item[4]
	if not safe_field.has_point(standing) or not map_field.encloses(prop_rect(item)):
		return false
	if not cover.clear_travel(standing,standing,person.body.movement_clearance):
		return false
	# A visible workyard must not be hidden behind a house roof.
	for prop in scenery:
		if prop[3] and prop_occludes(prop,standing):
			return false
	if FormationCover.footprint_distance(standing,polygon) < person.body.movement_clearance+0.5:
		return false
	for i in polygon.size():
		if not cover.clear_travel(polygon[i],polygon[(i+1)%polygon.size()],2.0):
			return false
	for other in civilians:
		if other == person:
			continue
		if other.home.distance_to(standing)<32.0 or FormationCover.footprint_distance(other.home,polygon)<other.body.movement_clearance+1.0:
			return false
		if other.station != null and prop_rect(item).grow(8.0).has_point(other.station.contact_point):
			return false
	for shelter in shelter_centers:
		if FormationCover.footprint_distance(shelter,polygon)<42.0:
			return false
	return true

func install_firewood_sites(art: Texture2D, mask: Texture2D) -> int:
	if area.combat_started or not firewood_sites.is_empty() or art == null or mask == null:
		return 0
	if art.get_size()!=Vector2(768,256) or mask.get_size()!=Vector2(256,256):
		return 0
	var pixels := art.get_image()
	if mask.get_image().get_used_rect().size.x<4:
		return 0
	var shapes := mask_shapes(mask,FIREWOOD_CELL,1,1)
	if shapes[0].size()<3:
		return 0
	# Both states must have visible content, with no change in the fixed base.
	var intact := pixels.get_region(Rect2i(0,0,256,256))
	var split := pixels.get_region(Rect2i(256,0,256,256))
	var empty := pixels.get_region(Rect2i(512,0,256,256))
	if intact.get_used_rect().size.x<32 or split.get_used_rect().size.x<32 or empty.get_used_rect().size.x<32:
		return 0
	firewood_art = art
	firewood_pixels = pixels
	var installed := 0
	for person in civilians:
		if person.job!=Job.CARPENTER or person.station!=null:
			continue
		var origin := person.home
		var found := false
		for dy in [0,-24,24,-48,48,-72,72]:
			for dx in [0,-24,24,-48,48,-72,72]:
				var standing := origin+Vector2(dx,dy)
				var item := _firewood_candidate(standing,shapes[0])
				if not _firewood_clear(person,standing,item):
					continue
				person.home = standing
				person.body.position = standing
				person.body.previous = standing
				person.body.velocity = Vector2.ZERO
				person.body.attack_direction = Vector2.RIGHT
				_assign_job_station(person,Workstation.Kind.CHOP_FIREWOOD,item[0],CivilianPose.firewood_contact(standing))
				person.station.enable_firewood_loop(area.battle.clock,float(installed)*1.8)
				firewood_sites[item[0]] = person.station
				_add_scenery(item)
				installed += 1
				found = true
				break
			if found:
				break
		if not found:
			push_warning("No safe firewood station for carpenter at %s" % str(origin))
	scenery.sort_custom(func(a,b): return a[0].y < b[0].y)
	return installed

func _assign_job_station(person: Civilian, kind: Workstation.Kind, object_point: Vector2, contact: Vector2) -> void:
	var station := Workstation.new()
	station.configure(kind,object_point,person.home,contact,person.body.get_instance_id(),person.offset)
	person.station = station
	person.work_target = contact
	workstations.append(station)

func _assign_life(kind: CivilianLife.Kind, people: Array, anchor: Vector2) -> void:
	var units: Array[BattalionBattle.Soldier] = []
	var routine := CivilianLife.new()
	for person in people:
		person.life = routine
		units.append(person.body)
	routine.begin(kind,units,anchor,area.battle.clock)
	daily_life.append(routine)

static func is_evacuating_job(job: Job) -> bool:
	return job in [Job.RESIDENT,Job.STABLEHAND,Job.ELDER,Job.ELDER_WOMAN,Job.SHOPPER,Job.WATER_CARRIER,Job.COOK]

func scenery_footprint(item: Array) -> PackedVector2Array:
	return prop_footprint(item)

# Scenery is authored at map setup. Key by the full item (including any
# custom firewood polygon), not only its position, to retain distinct layers.
var _render_footprints: Dictionary = {}
var _render_depths: Array[float]=[]
var _render_depth_count:=-1
func render_depths() -> Array[float]:
	if _render_depth_count!=scenery.size():
		_render_depth_count=scenery.size()
		_render_depths.clear()
		for item in scenery:
			var depth: float=item[0].y
			if _render_depths.is_empty() or depth>_render_depths.back():_render_depths.append(depth)
	return _render_depths

func render_footprint(item: Array) -> Array:
	if not _render_footprints.has(item):
		var polygon := scenery_footprint(item)
		var bounds := Rect2()
		if not polygon.is_empty():
			bounds = Rect2(polygon[0],Vector2.ZERO)
			for point in polygon:
				bounds = bounds.expand(point)
		_render_footprints[item] = [polygon,bounds]
	return _render_footprints[item]

func _add_scenery(item: Array) -> void:
	if not stage_layout.is_empty():
		var anchor:=str(item[0])+"_"+str(item[1])
		for part in stage_layout.get("parts",[]):
			if part.get("anchor")!=anchor or part.get("locked",false) or part.world==part.initial:continue
			var frame:=StageData.rect(part.world)
			item[0]=frame.position+frame.size*Vector2(0.5,0.88)
			item[2]=frame.size
			break
	var footprint := scenery_footprint(item)
	area.battle.cover.add_footprint(footprint)
	scenery.append(item)
	if footprint.is_empty():
		return
	var bounds := Rect2(footprint[0], Vector2.ZERO)
	for point in footprint:
		bounds = bounds.expand(point)
	var size := Vector2(maxf(bounds.size.x * 1.48, 35.0), maxf(bounds.size.y * 1.95, 25.0))
	contact_shadows.append(Rect2(bounds.get_center() - size * 0.5 + Vector2(2, 5), size))

func _spawn(point: Vector2, job: Job, appearance_variant := 0) -> void:
	var person := Civilian.new()
	point = area.battle.cover.outside_ruins(point, point, 18.0)
	person.body = area.battle.spawn_traveler(point)
	person.job = job
	person.appearance_variant = appearance_variant
	person.melee.configure(BattalionBattle.CIVILIAN_ATTACK, INTERVAL[job], WINDUP[job], RECOVERY[job], HAND_REACH[job])
	person.melee.attack_enabled = not is_evacuating_job(job)
	person.home = point
	person.offset = civilians.size() * 0.69
	person.body.attack_direction = Vector2.RIGHT
	civilians.append(person)
	bodies_to_raise.append(person.body)

# The work target is a visual point on an anvil or in the loose straw.
# It is not a navigation destination or an additional collision obstacle.
func _spawn_worker(contact: Vector2, job: Job, variant: int, offset: Vector2) -> void:
	_spawn(contact - offset, job, variant)
	var person := civilians[-1]
	person.work_target = contact
	var station := Workstation.new()
	var kind := Workstation.Kind.ANVIL if job == Job.SMITH else Workstation.Kind.HAY
	var object_point := contact
	if kind == Workstation.Kind.ANVIL:
		for item in scenery:
			if not item[3] and item[1] == 2 and prop_rect(item).has_point(contact):
				object_point = item[0]
				break
	station.configure(kind,object_point,person.home,contact,person.body.get_instance_id(),person.offset)
	person.station = station
	workstations.append(station)

func work_ready(person: Civilian, point: Vector2) -> bool:
	return person.station != null and not area.combat_started and person.state == State.WORK \
		and point.distance_squared_to(person.home) <= 4.0 \
		and person.body.active and person.body.hp > 0.0 \
		and area.battle.clock >= maxf(person.body.stun_until,person.body.blink_until) \
		and person.body.velocity.length_squared() <= 9.0

func can_raise() -> bool:
	return not raised and area.battle.counts.y == 0 and area.deployment.pending() == 0

func ready_to_leave() -> bool:
	return raised and area.battle.clock >= cleared_at + SkeletonInfantry.RISE_TIME

var _combat_work_stopped := false
var _navigation_warm_initialized := false
var _navigation_warm_requests: Array[Array] = []

# Route node construction is static and keyed by clearance/field. Warm
# at most one graph per preparation tick, never delay the player's combat
# entry. The existing wall/footprint invalidation still owns correctness.
func warm_civilian_navigation() -> void:
	var cover := area.battle.cover
	if area.combat_started or civilians.is_empty() or not cover.use_shared_navigation:
		return
	if not _navigation_warm_initialized:
		_navigation_warm_initialized=true
		for person in civilians:
			var clearance: float=person.body.movement_clearance
			for field in [safe_field,area.battle.field.grow(-maxf(24.0,clearance))]:
				var key: Array=[clearance,field]
				if not _navigation_warm_requests.has(key):
					_navigation_warm_requests.append(key)
	if not _navigation_warm_requests.is_empty():
		var key: Array=_navigation_warm_requests.pop_front()
		cover._route_graph(key[0],key[1])

func advance_preparation(delta: float, player: Vector2) -> void:
	_combat_work_stopped = false
	warm_civilian_navigation()
	var battle := area.battle
	_follow_party(_living_allies(), player, delta)
	for person in civilians:
		var unit := person.body
		if unit.hp <= 0.0 or not unit.active or battle.clock < maxf(unit.stun_until,unit.blink_until):
			unit.velocity = Vector2.ZERO
			if person.station != null:
				person.station.stop(battle.clock)
			continue
		unit.previous = unit.position
		_advance_idle(person,delta)
		if person.station != null:
			person.station.advance(battle.clock,work_ready(person,unit.position))
	for routine in daily_life:
		routine.advance(battle.clock,not area.combat_started)

func end_preparation() -> void:
	_combat_work_stopped = true
	stop_workstations()
	for routine in daily_life:
		routine.stop(area.battle.clock)

func stop_workstations() -> void:
	for station in workstations:
		station.stop(area.battle.clock)

func _advance_idle(person: Civilian, delta: float) -> void:
	var unit := person.body
	var clock := area.battle.clock + person.offset
	if person.life != null:
		unit.velocity = Vector2.ZERO
		return
	if person.station != null:
		if area.combat_started:
			unit.velocity = Vector2.ZERO
			return
		if person.job == Job.FIELD_WORKER and person.station.impact_count >= person.last_relocation_count+4 and Workstation.phase_at(area.battle.clock,person.station.offset,person.station.period)>=0.88:
			var next: Vector2 = FIELD_POSTS[1-person.field_step]
			if area.battle.cover.clear_travel(unit.position,next,unit.movement_clearance):
				person.last_relocation_count = person.station.impact_count
				person.field_step = 1-person.field_step
				person.home = next
				person.work_target = CivilianPose.soil_contact(next)
				person.station.worker_position = next
				person.station.contact_point = person.work_target
				person.station.stop(area.battle.clock)
		if unit.position.distance_squared_to(person.home) > 1.0:
			_move(unit,person.home,48.0,delta)
		else:
			unit.velocity = Vector2.ZERO
			unit.attack_direction = Vector2.RIGHT
		return
	match person.job:
		Job.RESIDENT:
			_move(unit, person.home + Vector2(48,22) * sin(area.battle.clock*0.55+person.offset),55.0,delta)
		Job.CHIEF:
			unit.velocity = Vector2.ZERO
			unit.attack_direction = Vector2.LEFT
		Job.STABLEHAND:
			# Alternate a short walk across the yard with a stationary work cycle.
			var phase := fposmod(clock,6.0)
			if phase < 2.0:
				_move(unit,person.home+Vector2(26,10),42.0,delta)
			elif phase < 4.0:
				unit.velocity = Vector2.ZERO
			else:
				_move(unit,person.home,42.0,delta)
		_:
			unit.velocity = Vector2.ZERO

func _living_allies() -> Array[BattalionBattle.Soldier]:
	var allies: Array[BattalionBattle.Soldier] = []
	for squad in area.battle.squads:
		if squad.team != 0:
			continue
		for unit in squad.soldiers:
			if unit.active and unit.hp > 0.0:
				allies.append(unit)
	return allies

var _civilian_profile
func _civilian_stamp() -> int:
	return _civilian_profile.stamp() if _civilian_profile!=null else 0
func _civilian_record(label: String, started: int) -> void:
	if started!=0:_civilian_profile.record(label,started)

func advance(player: Vector2, delta: float) -> float:
	last_escape_work=0
	var battle := area.battle
	_civilian_profile=battle.cover.route_profile
	var phase_started:=_civilian_stamp()
	var allies := _living_allies()
	if area.combat_started and not _combat_work_stopped:
		end_preparation()
	if raised or not alerted:
		if not battle.native_civilian_hit.is_valid():
			_follow_party(allies, player, delta)
		if raised:
			_civilian_profile=null
			return 0.0
	_civilian_record("civilian_setup",phase_started)
	phase_started=_civilian_stamp()
	_warning_active=_uses_warning_evacuation()
	if _warning_active:
		# Same deterministic movement allowance for all villagers in this
		# encounter; avoid CPU contention changing normal/Practice outcomes.
		battle.cover.use_route_operation_budget=true
		battle.cover.use_fair_route_queue=true
		_update_warning_alerts(player,allies)
	else:
		_update_alerts(player, allies)
	_civilian_record("civilian_alerts",phase_started)
	var damage := 0.0
	var escape_budget_usec := 1400
	var escape_work: FormationCover.RouteWorkBudget=FormationCover.RouteWorkBudget.new(escape_operation_limit) if use_escape_operation_budget or _warning_active else null
	# Rotate the first planner each tick so long incremental searches cannot
	# permanently starve the residents later in the authored roster.
	for index in civilians.size():
		var person:=civilians[(index+_escape_cursor)%civilians.size()] if _warning_active else civilians[index]
		var unit := person.body
		if unit.hp <= 0.0 or not unit.active:
			person.melee.cancel()
			continue
		unit.previous = unit.position
		if battle.clock < maxf(unit.stun_until, unit.blink_until):
			unit.velocity = Vector2.ZERO
			person.melee.cancel()
			continue
		if person.state == State.WORK:
			phase_started=_civilian_stamp()
			_advance_idle(person,delta)
			_civilian_record("civilian_idle",phase_started)
			continue
		phase_started=_civilian_stamp()
		var threat := _nearest_threat(unit.position, player, allies)
		_civilian_record("civilian_nearest_threat",phase_started)
		if _warning_active and is_evacuating_job(person.job) and person.state in [State.STARTLED,State.WARN,State.FLEE,State.CAUTIOUS]:
			phase_started=_civilian_stamp()
			_advance_warning(person,threat,delta,escape_work)
			_civilian_record("civilian_escape_plan",phase_started)
			continue
		if person.state == State.STARTLED:
			unit.velocity = Vector2.ZERO
			unit.attack_direction = unit.position.direction_to(threat)
			if battle.clock < person.notice_at + 0.35 + fposmod(person.offset, 0.45):
				continue
			if is_evacuating_job(person.job) or person.job in [Job.MERCHANT, Job.PORTER]:
				if (escape_work!=null and escape_work.remaining==0) or (escape_work==null and escape_budget_usec<=0):
					continue
				var started := Time.get_ticks_usec() if escape_work==null or _civilian_profile!=null else 0
				var deadline := started+escape_budget_usec if escape_work==null else -1
				if is_evacuating_job(person.job):
					if _choose_shelter(person,threat,deadline,escape_work):
						person.state = State.EVACUATE
				elif _choose_retreat(person,threat,deadline,escape_work):
					person.retreat_until = battle.clock + 3.0
					person.state = State.RETREAT
				if escape_work==null:escape_budget_usec-=Time.get_ticks_usec()-started
				else:last_escape_work=escape_work.spent
				_civilian_record("civilian_escape_plan",started if _civilian_profile!=null else 0)
				if person.state == State.STARTLED:
					continue
			else:
				person.state = State.RESIST
		if person.state == State.RETREAT:
			if battle.clock >= person.retreat_until or unit.position.distance_to(person.goal) < 18.0 or unit.position.distance_to(threat) < 65.0:
				person.state = State.RESIST
				unit.velocity = Vector2.ZERO
			else:
				_move_person(person, person.goal, 103.0, delta)
				continue
		if person.state == State.EVACUATE:
			if unit.position.distance_to(person.goal) <= 12.0:
				person.state = State.SHELTER
				unit.velocity = Vector2.ZERO
			else:
				_move_person(person, person.goal, 72.0 if person.job in [Job.ELDER,Job.ELDER_WOMAN] else 108.0, delta)
			continue
		if person.state == State.SHELTER:
			unit.velocity = Vector2.ZERO
			unit.attack_direction = unit.position.direction_to(threat)
			if unit.position.distance_to(person.goal) > 16.0:
				_move_person(person, person.goal, 65.0, delta)
			continue
		phase_started=_civilian_stamp()
		damage += _resist(person, player, allies, delta)
		_civilian_record("civilian_resist",phase_started)
	if _warning_active:
		_escape_cursor=(_escape_cursor+1)%maxi(1,civilians.size())
		last_escape_work=escape_work.spent
	phase_started=_civilian_stamp()
	_separate_civilians(delta)
	_civilian_record("civilian_separate",phase_started)
	_civilian_profile=null
	return damage

func _follow_party(allies: Array[BattalionBattle.Soldier], player: Vector2, delta: float, spatial := true) -> void:
	var battle := area.battle
	var indexed := spatial and allies.size() >= FOLLOW_GRID_MIN
	follow_goal_checks = 0
	if _follow_goals.size() != allies.size() or (battle.clock >= _follow_at and _follow_anchor.distance_squared_to(player) >= 12.0 ** 2):
		if _follow_anchor.is_finite() and _follow_anchor.distance_squared_to(player) >= 28.0 ** 2:
			_follow_heading = _follow_anchor.direction_to(player)
		_follow_anchor = player
		_follow_at = battle.clock + 0.16
		_assign_follow_goals(allies, player, indexed)
	# Same ordered sequential steering, with only provably distant pairs
	# removed. Reinsert each moved body before the next follower queries.
	follow_pair_checks = 0
	if indexed:
		_follow_grid.clear()
		for i in allies.size():
			var p := allies[i].position
			_follow_grid.insert(i, p, p)
	var all_indices := range(allies.size()) if not indexed else []
	for i in allies.size():
		var unit := allies[i]
		unit.previous = unit.position
		var goal := _follow_goals[i]
		var next := battle.navigation_target(unit, goal)
		var forward := unit.position.direction_to(next)
		var speed := 175.0
		var separation := Vector2.ZERO
		# Both original interaction thresholds are strictly below 42px.
		# A 1px margin covers floating-point boundary rounding.
		var candidates = _follow_grid.overlapping(unit.position - Vector2.ONE * 43.0, unit.position + Vector2.ONE * 43.0) if indexed else all_indices
		follow_pair_checks += candidates.size() - 1
		for j: int in candidates:
			if i == j:
				continue
			var other := allies[j]
			var gap := other.position - unit.position
			var distance := gap.length()
			if distance < 31.0:
				var escape := -gap.normalized() if distance > 0.05 else Vector2.from_angle(i * 2.4)
				separation += escape * (31.0 - distance) * 4.0
			if distance <= 0.05 or distance >= 42.0 or gap.dot(forward) <= distance * 0.91:
				continue
			var ahead_speed := other.velocity.dot(forward)
			var passing := (_follow_narrow or not unit.travel.path.is_empty()) and other.position.distance_squared_to(_follow_goals[j]) > 30.0 ** 2
			# Only queue behind an ally still travelling in the same direction.
			if ahead_speed > 12.0 or (passing and other.position.direction_to(_follow_goals[j]).dot(forward) > 0.35):
				speed = minf(speed, maxf(0.0, ahead_speed) + maxf(0.0, distance - 28.0) * 4.0)
		if speed < 175.0 and forward != Vector2.ZERO:
			unit.travel.route_state = FormationCover.RouteState.QUEUE
			unit.travel.progress_at = -INF
		battle._steer_toward(unit, next, speed, delta, separation.limit_length(66.0))
		if indexed:
			_follow_grid.relocate_point(i, unit.previous, unit.position)
		if unit.position.distance_squared_to(unit.previous) > 0.03:
			unit.attack_direction = unit.previous.direction_to(unit.position)
			if unit.skeleton != null:
				unit.skeleton.facing = unit.attack_direction
				unit.skeleton.mark_native_dirty()

func _assign_follow_goals(allies: Array[BattalionBattle.Soldier], player: Vector2, indexed := false) -> void:
	var cover := area.battle.cover
	var side := _follow_heading.orthogonal()
	_follow_narrow = not cover.clear_travel(player - side * 63.0, player + side * 63.0, 18.0)
	_follow_goals.clear()
	if indexed:_follow_goal_grid.clear()
	for i in allies.size():
		var row := floori(i / 4.0)
		var lane := (i % 4 - 1.5) * 40.0
		var preferred := player - _follow_heading * (68.0 + row * 43.0) + side * lane
		if _follow_narrow and i < 5:
			preferred = player - _follow_heading * (53.0 + i * 40.0)
		var goal := _open_follow_goal(preferred, player, allies[i].movement_clearance,indexed)
		var assigned:=goal if goal.is_finite() else allies[i].position
		_follow_goals.append(assigned)
		if indexed:_follow_goal_grid.insert(i,assigned,assigned)

func _open_follow_goal(preferred: Vector2, player: Vector2, clearance: float, indexed := false) -> Vector2:
	var cover := area.battle.cover
	var bounds := map_field.grow(-maxf(clearance + 3.0, 24.0))
	var center := preferred.clamp(bounds.position + Vector2.ONE, bounds.end - Vector2.ONE)
	for ring in range(7):
		for sample in (1 if ring == 0 else 8):
			var point := center + Vector2.from_angle(sample * TAU / 8.0) * 32.0 * ring
			if not bounds.has_point(point) or point.distance_squared_to(player) < 38.0 ** 2 or not cover.outside_ruins(point, point, clearance + 3.0).is_equal_approx(point):
				continue
			var occupied := false
			# Preserve the exact reservation radius and first-valid sample.
			# Point cells are a conservative candidate filter only.
			var candidates = _follow_goal_grid.overlapping(point-Vector2.ONE*36.0,point+Vector2.ONE*36.0) if indexed else range(_follow_goals.size())
			for j: int in candidates:
				follow_goal_checks += 1
				if _follow_goals[j].distance_squared_to(point) < 35.0 ** 2:
					occupied = true
					break
			if not occupied:
				return point
	return Vector2.INF

func _update_alerts(player: Vector2, allies: Array[BattalionBattle.Soldier]) -> void:
	var battle := area.battle
	for person in civilians:
		if person.state != State.WORK:
			continue
		var unit := person.body
		# A fallen or hit villager can also alert nearby witnesses.
		var seen := unit.hp < unit.max_hp
		if unit.hp > 0.0:
			if unit.position.distance_squared_to(player) <= NOTICE_RANGE ** 2:
				seen = true
			for ally in allies:
				if ally.position.distance_squared_to(unit.position) <= NOTICE_RANGE ** 2:
					seen = true
					break
		if not seen:
			for other in civilians:
				if other.state == State.WORK or battle.clock < other.notice_at + 0.35:
					continue
				if other.body.position.distance_squared_to(unit.position) <= ALERT_RANGE ** 2:
					seen = true
					break
		if seen:
			person.notice_at = battle.clock
			person.state = State.STARTLED
			alerted = true
			battle._prologue = false

# Direct awareness is evaluated before deliveries, so a warning cannot
# cascade through an entire row of residents in a single tick.
func _mark_warning(index: int) -> void:
	var p:=civilians[index]
	if p.state!=State.WORK or p.body.hp<=0.0 or not p.body.active:return
	p.notice_at=area.battle.clock
	p.state=State.STARTLED
	_unaware.erase(index)
	alerted=true
	area.battle._prologue=false

func _update_warning_alerts(player: Vector2, allies: Array[BattalionBattle.Soldier]) -> void:
	if not _warning_seeded:
		_warning_rng.seed=hash([area.recruitment_seed,61731])
		_warning_seeded=true
	_threat_points=PackedVector2Array([player])
	for ally in allies:
		_threat_points.append(ally.position)
	_unaware.clear()
	for i in civilians.size():
		var p:=civilians[i]
		if p.body.hp<=0.0 or not p.body.active:
			_release_warning(p)
			continue
		if p.state!=State.WORK:continue
		if p.body.hp<p.body.max_hp or _danger_distance(p.body.position)<=NOTICE_RANGE:
			_mark_warning(i)
		else:
			_unaware[i]=true
	# Existing local alerts are retained only across a clear communication
	# path, and only once the witness has reacted; distant news needs runners.
	var delivered: Array[int]=[]
	for i in _unaware:
		var p:=civilians[i]
		for other in civilians:
			if other.state==State.WORK or area.battle.clock<other.notice_at+0.35:continue
			if other.body.hp<=0.0 or not other.body.active:continue
			if other.body.position.distance_squared_to(p.body.position)<=ALERT_RANGE**2 and area.battle.cover.clear_travel(other.body.position,p.body.position,1.0):
				delivered.append(i)
				if other.state==State.WARN and other.warn_target==i:
					warning_runner_deliveries+=1
				break
	for i in delivered:
		_mark_warning(i)
		warning_deliveries+=1

func _danger_distance(point: Vector2) -> float:
	var best:=INF
	for enemy in _threat_points:
		best=minf(best,point.distance_squared_to(enemy))
	return sqrt(best)

func _warning_path_safe(origin: Vector2,path: PackedVector2Array) -> bool:
	# If already in danger, permit an outward escape, never a route that
	# passes closer to a threat than the initial distance (up to 90 px).
	var previous:=origin
	var minimum:=minf(FLEE_DANGER,_danger_distance(origin))
	for point in path:
		for enemy in _threat_points:
			if Geometry2D.get_closest_point_to_segment(enemy,previous,point).distance_squared_to(enemy)<maxf(0.0,minimum-2.0)**2:
				return false
		previous=point
	return true

func _release_warning(person: Civilian) -> void:
	if person.warn_target>=0:
		_warn_reserved.erase(person.warn_target)
	person.warn_target=-1

func _clear_escape_plan(person: Civilian) -> void:
	person.escape_candidates.clear()
	person.escape_query=null
	person.escape_kind=-1
	person.escape_target=-1

func _reset_escape_travel(person: Civilian) -> void:
	var travel:=person.body.travel
	travel.search=null
	travel.path.clear()
	travel.path_goal=Vector2.INF
	travel.plan_at=-INF
	travel.progress_at=-INF

func _warning_goal(person: Civilian,target: Civilian) -> Vector2:
	var direction:=target.body.position.direction_to(person.body.position)
	if direction==Vector2.ZERO:direction=Vector2.RIGHT.rotated(person.offset)
	return (target.body.position+direction*minf(110.0,target.body.position.distance_to(person.body.position)*0.5)).clamp(safe_field.position+Vector2.ONE,safe_field.end-Vector2.ONE)

func _warning_target_valid(person: Civilian) -> bool:
	return person.warn_target>=0 and _unaware.has(person.warn_target) and _warn_reserved.has(person.warn_target)

func _pick_warning(person: Civilian,budget: FormationCover.RouteWorkBudget) -> bool:
	if not budget.take():return false
	var candidates: Array[int]=[]
	var origin:=person.body.position
	var danger:=_danger_distance(origin)
	for i in _unaware:
		if _warn_reserved.has(i) or area.battle.clock<person.warning_rejected.get(i,-INF):continue
		var target:=civilians[i]
		if _danger_distance(target.body.position)<maxf(FLEE_DANGER,danger-20.0):continue
		candidates.append(i)
	if candidates.is_empty():return false
	# Randomized once per attempt, not once per frame.
	var index:=candidates[_warning_rng.randi_range(0,candidates.size()-1)]
	person.warn_target=index
	_warn_reserved[index]=civilians.find(person)
	person.escape_target=index
	person.escape_kind=State.WARN
	person.escape_origin=origin
	person.escape_candidates=PackedVector2Array([_warning_goal(person,civilians[index])])
	person.escape_started=area.battle.clock
	warning_plans+=1
	return true

func _prepare_flee(person: Civilian,threat: Vector2,budget: FormationCover.RouteWorkBudget) -> bool:
	if not budget.take():return false
	var origin:=person.body.position
	var away:=threat.direction_to(origin)
	if away==Vector2.ZERO:away=Vector2.RIGHT.rotated(person.offset)
	var candidates: Array[Vector3]=[]
	var initial:=_danger_distance(origin)
	for i in 8:
		var point: Vector2=(origin+away.rotated(i*TAU/8.0)*FLEE_DISTANCE).clamp(safe_field.position+Vector2.ONE,safe_field.end-Vector2.ONE)
		if point.distance_squared_to(origin)<24.0**2:continue
		var distance:=_danger_distance(point)
		if distance<initial+4.0:continue
		var score:=distance-origin.distance_to(point)*0.15
		for other in civilians:
			if other!=person and other.body.hp>0.0 and other.goal.is_finite() and other.state in [State.WARN,State.FLEE,State.CAUTIOUS]:
				score-=maxf(0.0,95.0-point.distance_to(other.goal))*1.5
		candidates.append(Vector3(point.x,point.y,score))
	candidates.sort_custom(func(a: Vector3,b: Vector3)->bool:return a.z>b.z)
	for p in candidates:person.escape_candidates.append(Vector2(p.x,p.y))
	person.escape_kind=State.FLEE
	person.escape_origin=origin
	person.escape_started=area.battle.clock
	warning_flee_plans+=1
	return true

# 0: pending work, 1: accepted, -1: candidates exhausted.
func _advance_escape_plan(person: Civilian,budget: FormationCover.RouteWorkBudget) -> int:
	var cover:=area.battle.cover
	while not person.escape_candidates.is_empty():
		if budget.remaining==0:return 0
		if person.escape_query==null:
			if not budget.take():return 0
			person.escape_query=cover.begin_route(person.body.position,PackedVector2Array([person.escape_candidates[0]]),person.body.movement_clearance,safe_field)
		if not cover.advance_route(person.escape_query,-1,budget):return 0
		var path:=person.escape_query.result
		if not path.is_empty() and _warning_path_safe(person.body.position,path):
			_store_escape_route(person.body,path)
			person.goal=path[-1]
			_clear_escape_plan(person)
			return 1
		person.escape_query=null
		person.escape_candidates.remove_at(0)
	_clear_escape_plan(person)
	return -1

func _advance_warning(person: Civilian,threat: Vector2,delta: float,budget: FormationCover.RouteWorkBudget) -> void:
	var unit:=person.body
	var clock:=area.battle.clock
	var distance:=_danger_distance(unit.position)
	var speed:=72.0 if person.job in [Job.ELDER,Job.ELDER_WOMAN] else 108.0
	if person.state==State.STARTLED:
		unit.velocity=Vector2.ZERO
		unit.attack_direction=unit.position.direction_to(threat)
		if clock<person.notice_at+0.35+fposmod(person.offset,0.45):return
		person.state=State.FLEE
		person.escape_review=-INF
	# Revoke a dead/informed target without resetting every other resident.
	if person.warn_target>=0 and not _warning_target_valid(person):
		_release_warning(person)
		_clear_escape_plan(person)
		_reset_escape_travel(person)
		person.state=State.FLEE
		person.goal=Vector2.INF
		person.escape_review=-INF
	if person.warn_target>=0 and clock>=person.escape_review:
		var target:=civilians[person.warn_target]
		var gap:=unit.position.distance_squared_to(target.body.position)
		if gap<=ALERT_RANGE**2 and area.battle.cover.clear_travel(unit.position,target.body.position,1.0):
			_mark_warning(person.warn_target)
			warning_deliveries+=1
			warning_runner_deliveries+=1
			_release_warning(person)
			_clear_escape_plan(person)
			_reset_escape_travel(person)
			person.goal=Vector2.INF
			person.state=State.FLEE
			person.escape_review=-INF
		elif distance<FLEE_DANGER or _danger_distance(target.body.position)<FLEE_DANGER:
			_release_warning(person)
			_clear_escape_plan(person)
			_reset_escape_travel(person)
			person.state=State.FLEE
			person.goal=Vector2.INF
			person.escape_review=clock+WARN_REVIEW
		elif person.state==State.WARN:
			var next:=_warning_goal(person,target)
			var path:=unit.travel.path if not unit.travel.path.is_empty() else PackedVector2Array([person.goal])
			if not _warning_path_safe(unit.position,path):
				person.warning_rejected[person.warn_target]=clock+3.0
				_release_warning(person)
				_clear_escape_plan(person)
				_reset_escape_travel(person)
				person.state=State.FLEE
				person.goal=Vector2.INF
			elif next.distance_squared_to(person.goal)>44.0**2 or unit.travel.route_state==FormationCover.RouteState.NO_ROUTE:
				_clear_escape_plan(person)
				person.escape_kind=State.WARN
				person.escape_candidates=PackedVector2Array([next])
			person.escape_review=clock+WARN_REVIEW
	if person.escape_kind>=0:
		var kind:=person.escape_kind
		var result:=_advance_escape_plan(person,budget)
		if result==0:
			unit.velocity=Vector2.ZERO
			return
		if result>0:
			person.state=kind
			person.escape_review=clock+WARN_REVIEW
		else:
			if person.warn_target>=0:
				person.warning_rejected[person.warn_target]=clock+3.0
			_release_warning(person)
			person.state=State.FLEE
			person.goal=Vector2.INF
			person.escape_review=clock+WARN_REVIEW
			if kind==State.WARN and distance<FLEE_SAFE:
				_prepare_flee(person,threat,budget)
			unit.velocity=Vector2.ZERO
			return
	if person.state==State.WARN:
		_move_person(person,person.goal,speed,delta)
		return
	if clock>=person.escape_review:
		person.escape_review=clock+WARN_REVIEW
		# Danger takes precedence; an unreserved safe recipient can be
		# attempted again after another villager releases a reservation.
		if distance>=FLEE_DANGER and not _unaware.is_empty() and _pick_warning(person,budget):
			person.state=State.FLEE
			person.goal=Vector2.INF
			_reset_escape_travel(person)
			unit.velocity=Vector2.ZERO
			return
		if distance>=FLEE_SAFE or (person.state==State.CAUTIOUS and distance>=FLEE_RESUME):
			person.state=State.CAUTIOUS
			person.goal=unit.position
			unit.velocity=Vector2.ZERO
			unit.attack_direction=unit.position.direction_to(threat)
			return
		var replan:=not person.goal.is_finite() or unit.position.distance_squared_to(person.goal)<=18.0**2 or unit.travel.route_state==FormationCover.RouteState.NO_ROUTE
		if not replan:
			var path:=unit.travel.path if not unit.travel.path.is_empty() else PackedVector2Array([person.goal])
			replan=_danger_distance(person.goal)<distance+5.0 or not _warning_path_safe(unit.position,path)
		if replan:
			person.state=State.FLEE
			person.goal=Vector2.INF
			_reset_escape_travel(person)
			_prepare_flee(person,threat,budget)
	if person.state==State.CAUTIOUS:
		unit.velocity=Vector2.ZERO
		return
	if person.goal.is_finite():
		_move_person(person,person.goal,speed,delta)
	else:
		unit.velocity=Vector2.ZERO

func _nearest_threat(point: Vector2, player: Vector2, allies: Array[BattalionBattle.Soldier]) -> Vector2:
	var nearest := player
	var best := point.distance_squared_to(player)
	for ally in allies:
		if ally.hp > 0.0 and ally.active:
			var gap := point.distance_squared_to(ally.position)
			if gap < best:
				best = gap
				nearest = ally.position
	return nearest

func _shelter_point(index: int) -> Vector2:
	var center: Vector2 = shelter_centers[floori(index / 2.0)]
	return center + Vector2(-28.0 if index % 2 == 0 else 28.0, 0)

# Diagnostic candidate; keep existing production deadline until active
# behavior and consolidated performance validation are accepted.
var use_escape_operation_budget:=false
var escape_operation_limit:=512
var last_escape_work:=0

func _choose_shelter(person: Civilian, threat: Vector2, deadline: int, budget: FormationCover.RouteWorkBudget=null) -> bool:
	if (budget!=null and budget.remaining==0) or (budget==null and Time.get_ticks_usec()>=deadline):
		return false
	var cover := area.battle.cover
	if person.shelter_candidates.is_empty():
		if budget!=null and not budget.take():return false
		var priorities: Array[Vector2] = []
		for slot in shelter_owners.size():
			if shelter_owners[slot] < 0:
				var point := _shelter_point(slot)
				var score := point.distance_to(threat) * 0.7 - point.distance_to(person.body.position)
				priorities.append(Vector2(slot, score))
		priorities.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y > b.y if a.y != b.y else a.x < b.x)
		for candidate in priorities:
			person.shelter_candidates.append(int(candidate.x))
	var chosen := -1
	while person.shelter_cursor < person.shelter_candidates.size():
		var slot := person.shelter_candidates[person.shelter_cursor]
		if shelter_owners[slot] < 0:
			if person.shelter_search == null:
				if budget!=null and not budget.take():return false
				person.shelter_search = cover.begin_route(person.body.position, PackedVector2Array([_shelter_point(slot)]),
					person.body.movement_clearance, safe_field)
			if not cover.advance_route(person.shelter_search,deadline,budget):
				return false
			if not person.shelter_search.result.is_empty():
				_store_escape_route(person.body, person.shelter_search.result)
				chosen = slot
				break
		# Skipping an occupied slot also consumes a scheduling token.
		if shelter_owners[slot]>=0 and budget!=null and not budget.take():return false
		person.shelter_search = null
		person.shelter_cursor += 1
		if (budget!=null and budget.remaining==0) or (budget==null and Time.get_ticks_usec()>=deadline):
			return false
	person.shelter_search = null
	person.shelter_candidates.clear()
	person.shelter_cursor = 0
	if chosen < 0:
		# All shelter slots are unique. Never assign a shared corner.
		chosen = shelter_owners.find(-1)
	if chosen < 0:
		person.goal = person.body.position.clamp(safe_field.position, safe_field.end)
	else:
		person.shelter_slot = chosen
		shelter_owners[chosen] = civilians.find(person)
		person.goal = _shelter_point(chosen)
	return true

func _choose_retreat(person: Civilian, threat: Vector2, deadline: int, budget: FormationCover.RouteWorkBudget=null) -> bool:
	var unit := person.body
	var cover := area.battle.cover
	if person.retreat_candidates.is_empty():
		if budget!=null and not budget.take():return false
		var away := threat.direction_to(unit.position)
		if away == Vector2.ZERO:
			away = Vector2.RIGHT.rotated(person.offset)
		for angle in [0.0, 0.6, -0.6, 1.2, -1.2]:
			var point := (unit.position + away.rotated(angle) * 220.0).clamp(safe_field.position, safe_field.end)
			var score := point.distance_to(threat) - unit.position.distance_to(point) * 0.15
			for other in civilians:
				if other != person and other.body.hp > 0.0 and other.goal.is_finite():
					score -= maxf(0.0, 95.0 - point.distance_to(other.goal)) * 2.0
			person.retreat_candidates.append(Vector3(point.x, point.y, score))
		person.retreat_candidates.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z > b.z)
	while not person.retreat_candidates.is_empty():
		if (budget!=null and budget.remaining==0) or (budget==null and Time.get_ticks_usec()>=deadline):
			return false
		var candidate := person.retreat_candidates[0]
		var point := Vector2(candidate.x, candidate.y)
		if person.retreat_search == null:
			if budget!=null and not budget.take():return false
			person.retreat_search = cover.begin_route(unit.position, PackedVector2Array([point]), unit.movement_clearance, safe_field)
		if not cover.advance_route(person.retreat_search,deadline,budget):
			return false
		if not person.retreat_search.result.is_empty():
			_store_escape_route(unit, person.retreat_search.result)
			person.goal = point
			person.retreat_search = null
			person.retreat_candidates.clear()
			return true
		person.retreat_search = null
		person.retreat_candidates.pop_front()
	person.goal = unit.position
	return true

func _store_escape_route(unit: BattalionBattle.Soldier, path: PackedVector2Array) -> void:
	unit.travel.search = null
	unit.travel.path = path
	unit.travel.path_goal = path[-1]
	unit.travel.progress_at = -INF

func _resist(person: Civilian, player: Vector2, allies: Array[BattalionBattle.Soldier], delta: float) -> float:
	var battle := area.battle
	var unit := person.body
	if person.melee.busy(battle.clock):
		return person.melee.advance(battle, unit, player)
	var target: CombatTarget = battle.player_target
	var point := player
	var target_player := true
	var best := unit.position.distance_squared_to(player)
	for ally in allies:
		if not ally.can_be_targeted_by(unit.team):
			continue
		var gap := unit.position.distance_squared_to(ally.position)
		if gap < best:
			best = gap
			point = ally.position
			target = ally
			target_player = false
	if person.melee.can_touch(battle, unit, point, target):
		unit.velocity = Vector2.ZERO
		unit.attack_direction = unit.position.direction_to(point)
		person.melee.begin(battle, unit, point, target, target_player)
	else:
		var side := point.direction_to(unit.position)
		if side == Vector2.ZERO:
			side = Vector2.RIGHT.rotated(person.offset)
		_move_person(person, point + side * maxf(20.0, person.melee.reach(unit, target) - 3.0), 115.0, delta)
	return 0.0

func _move_person(person: Civilian, goal: Vector2, speed: float, delta: float) -> void:
	var unit := person.body
	var battle := area.battle
	var started:=_civilian_stamp()
	var separation := Vector2.ZERO
	for other in civilians:
		if other == person or other.body.hp <= 0.0:
			continue
		var offset := unit.position - other.body.position
		var squared := offset.length_squared()
		if squared > (SPACING + 0.01) * (SPACING + 0.01):
			continue
		var gap := offset.length()
		if gap < SPACING and gap > 0.01:
			separation += offset / gap * (SPACING - gap) * 3.0
	_civilian_record("civilian_move_neighbors",started)
	started=_civilian_stamp()
	var walkable := battle.field.grow(-maxf(24.0, unit.movement_clearance))
	if person.state in [State.WARN,State.FLEE,State.CAUTIOUS]:
		walkable=walkable.intersection(safe_field)
	var waypoint := battle.cover.routed_step(unit.travel, unit.position, goal, battle.clock, unit.movement_clearance, walkable, true)
	_civilian_record("civilian_move_route",started)
	started=_civilian_stamp()
	battle._steer_toward(unit, waypoint, speed, delta, separation.limit_length(85.0))
	if person.state in [State.WARN,State.FLEE,State.CAUTIOUS] and safe_field.has_point(unit.previous) and not safe_field.has_point(unit.position):
		battle._constrain_soldier_step(unit,unit.position.clamp(safe_field.position+Vector2.ONE,safe_field.end-Vector2.ONE))
	_civilian_record("civilian_move_steer",started)
	if unit.position.distance_squared_to(unit.previous) > 0.03:
		unit.attack_direction = unit.previous.direction_to(unit.position)

func _separate_civilians(delta: float) -> void:
	var battle := area.battle
	for i in civilians.size():
		var a := civilians[i]
		if a.body.hp <= 0.0 or a.state == State.WORK:
			continue
		for j in range(i + 1, civilians.size()):
			var b := civilians[j]
			if b.body.hp <= 0.0 or b.state == State.WORK:
				continue
			var offset := a.body.position - b.body.position
			if offset.length_squared() > (SPACING + 0.01) * (SPACING + 0.01):
				continue
			var gap := offset.length()
			if gap >= SPACING:
				continue
			var axis := offset / gap if gap > 0.01 else Vector2.RIGHT.rotated(float(i + j))
			var push := axis * minf((SPACING - gap) * 0.5, 85.0 * delta)
			var a_locked := a.state in [State.SHELTER,State.CAUTIOUS] or a.melee.busy(battle.clock)
			var b_locked := b.state in [State.SHELTER,State.CAUTIOUS] or b.melee.busy(battle.clock)
			if a_locked and b_locked:
				continue
			if a_locked:
				_separate_step(b,b.body.position-push*2.0)
			elif b_locked:
				_separate_step(a,a.body.position+push*2.0)
			else:
				_separate_step(a,a.body.position+push)
				_separate_step(b,b.body.position-push)

func _separate_step(person: Civilian,point: Vector2) -> void:
	if person.state in [State.WARN,State.FLEE,State.CAUTIOUS] and safe_field.has_point(person.body.position):
		point=point.clamp(safe_field.position+Vector2.ONE,safe_field.end-Vector2.ONE)
	area.battle._constrain_soldier_step(person.body,point)
func _move(unit: BattalionBattle.Soldier, goal: Vector2, speed: float, delta: float) -> void:
	var battle := area.battle
	battle._steer_soldier(unit, goal, speed, delta)
	if unit.position.distance_squared_to(unit.previous) > 0.03:
		unit.attack_direction = unit.previous.direction_to(unit.position)

func raise_party(player: Vector2) -> Vector2:
	if not can_raise():
		return player
	var battle := area.battle
	var occupied := battle.blink_obstacles()
	occupied.append(Vector3(player.x, player.y, CombatTarget.DEFAULT_HIT_RADIUS))
	battle.revive_victory_losses(occupied)
	battle.heal_victory_survivors()
	area.cleared = true
	area.cleared_at = area.barriers.clock
	area.recruit_fallen_enemies(player)
	raised = true
	battle._prologue = true
	cleared_at = battle.clock
	return player

func draw_work_ground(canvas: CanvasItem) -> void:
	for station in workstations:
		if station.kind != Workstation.Kind.HAY:
			continue
		var size := Vector2(35,14)
		if station.carrying:
			size *= 0.90
		var age := station.effect_age(area.battle.clock)
		if age >= 0.0 and age < 0.20:
			var pressure := sin(PI*age/0.20)*0.12
			size *= Vector2(1.0+pressure,1.0-pressure)
		canvas.draw_texture_rect(HAY_PILE,Rect2(station.position+Vector2(-size.x*0.5,7-size.y),size),false)
		if station.deposited:
			canvas.draw_texture_rect(HAY_BUNDLE,Rect2(station.position+Vector2(4,-3),Vector2(13,7)),false)
		if station.dropped_at.is_finite():
			canvas.draw_texture_rect(HAY_BUNDLE,Rect2(station.dropped_at-Vector2(6,3),Vector2(12,7)),false)

# Only the immutable prefix is retained. Animated props, dropped objects,
# worked soil and contact shadows stay in their original draw order.
func has_static_ground_prefix() -> bool:
	return true

func draw_ground(canvas: CanvasItem) -> void:
	draw_ground_base(canvas)
	draw_ground_details(canvas)

func draw_ground_base(canvas: CanvasItem) -> void:
	canvas.draw_rect(map_field.grow(3000), Color("#252b27"))
	canvas.draw_texture_rect(GROUND, map_field, false)
	for rect in VILLAGE_STRAW_DECOR:
		canvas.draw_texture_rect(VILLAGE_STRAW,rect,false)
	if wind==null:canvas.draw_texture_rect(VEGETABLE_PLOT,CROP_RECT,false)
	for p in [Vector2(794,480),Vector2(801,478),Vector2(1148,500)]:
		canvas.draw_circle(p+Vector2(0,1.5),2.7,Color(0.16,0.08,0.04,0.40))
		canvas.draw_circle(p,2.3,Color("#ad4a2a"))
		canvas.draw_circle(p-Vector2(0.6,0.7),0.92,Color("#eaa85d"))
	# Small yard items are visual-only and do not clutter the navigation graph.
	var yard_textures := [BUCKET_EMPTY,BASKET,COOK_FIREWOOD]
	for item in YARD_DECOR:
		var point: Vector2 = item[0]
		var size: Vector2 = item[2]
		canvas.draw_texture_rect(yard_textures[item[1]],Rect2(point-size*0.5,size),false)

# Exact snapshot of inputs consumed by the ground detail draw.
func ground_detail_key() -> Array:
	var key: Array=[]
	for station in workstations:
		match station.kind:
			Workstation.Kind.TILL_SOIL:
				key.append(station.worked_ground.duplicate())
			Workstation.Kind.CHOP_FIREWOOD:
				key.append_array([station.position,station.worker_position,station.firewood_cargo,station.firewood_deposits>0,station.firewood_drop_at,station.firewood_drop_kind])
			Workstation.Kind.COOK:
				key.append(station.position)
	for routine in daily_life:
		key.append(routine.basket_dropped_at)
	return key

func draw_ground_details(canvas: CanvasItem) -> void:
	for station in workstations:
		if station.kind == Workstation.Kind.TILL_SOIL:
			for p in station.worked_ground:
				canvas.draw_line(p-Vector2(5,-1),p+Vector2(3,-2),Color(0.26,0.16,0.08,0.42),2.5,true)
		elif station.kind == Workstation.Kind.CHOP_FIREWOOD:
			# A nearby supply of logs and finished firewood. The moving pieces
			# are attached to painted hand sockets, not interpolated in space.
			var grip := CivilianPose.firewood_grip(station.worker_position,0)
			canvas.draw_texture_rect(COOK_FIREWOOD,Rect2(station.position+Vector2(12,0),Vector2(20,14)),false)
			if station.firewood_cargo != 2:
				draw_firewood_cargo(canvas,grip,2)
			if station.firewood_deposits>0:
				# The next bundle is deposited at the same hand pose.
				draw_firewood_cargo(canvas,CivilianPose.firewood_grip(station.worker_position,1),1)
			if station.firewood_drop_at.is_finite() and station.firewood_drop_kind!=0:
				draw_firewood_cargo(canvas,station.firewood_drop_at-Vector2(0,5),station.firewood_drop_kind)
		elif station.kind == Workstation.Kind.COOK:
			canvas.draw_texture_rect(VEGETABLE_BASKET,Rect2(station.position+Vector2(22,-7),Vector2(23,20)),false)
			canvas.draw_texture_rect(COOK_FIREWOOD,Rect2(station.position+Vector2(13,13),Vector2(24,17)),false)
	for routine in daily_life:
		if routine.basket_dropped_at.is_finite():
			canvas.draw_texture_rect(BASKET,Rect2(routine.basket_dropped_at-Vector2(7,6),Vector2(14,12)),false)
	for shadow in contact_shadows:
		canvas.draw_texture_rect(_contact_shadow, shadow, false, Color("#242522", 0.78))

static func _make_contact_shadow() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.42, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 0.63), Color(1, 1, 1, 0.27), Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture

# Only single immutable texture draws are eligible for canvas modulation.
# Smoke, well, firewood, hearth and anvil keep their live commands.
func prop_is_static(item: Array) -> bool:
	if item[3]:
		return item[1]!=2
	return item[1] not in [0,2,FIREWOOD_INDEX,COOK_HEARTH_INDEX]

func prop_dynamic_key(item: Array, opacity: float, retain_idle:=true) -> Array:
	var clock := area.battle.clock
	var index: int = item[1]
	var foot: Vector2 = item[0]
	var key: Array = [opacity]
	if item[3]:
		return [opacity,clock]
	if index==FIREWOOD_INDEX:
		var station: Workstation=firewood_sites.get(foot)
		key.append(firewood_source(item))
		if station!=null:
			key.append_array([station.visual_impact_age(clock) if retain_idle else station.effect_age(clock),station.contact_point])
	elif index==3:
		key.append(clock)
	elif index==COOK_HEARTH_INDEX:
		# Simmer/fire/steam use the exact simulation clock.
		key.append(clock)
		for person in civilians:
			if person.job==Job.COOK and person.station!=null and person.station.position==foot:
				var station:=person.station
				key.append_array([station.active,station.contact_point,person.home,station.frame(clock) if station.active and work_ready(person,person.body.position) else 0])
	elif index==0:
		for routine in daily_life:
			if routine.kind==CivilianLife.Kind.WELL and routine.well_rect==prop_rect(item):
				key.append_array([routine.pulley_point(),routine.bucket_rope_end(),routine.bucket_point(),routine.bucket_visible(),routine.bucket_full])
	elif index==2:
		for station in workstations:
			if station.kind==Workstation.Kind.ANVIL and station.position==foot:
				key.append_array([minf(0.76,station.effect_age(clock)),station.contact_point])
	return key

# In preparation the entire village is painted on a single canvas. Preserve
# the posts and counter while the centre seam of the awning catches the wind.
func _draw_canopy(canvas:CanvasItem, rect:Rect2, tex:Texture2D, opacity:float) -> void:
	var shift:=wind.at(rect.get_center().x)*sin(wind.weather.x*4.0+rect.position.x)*0.018
	var size:=Vector2(tex.get_size())
	var tint:=Color(1,1,1,opacity)
	for section in [Rect2(0,0,0.22,1),Rect2(0.68,0,0.32,1),Rect2(0.22,0.49,0.46,0.51),Rect2(0.22,0,0.46,0.29),Rect2(0.22,0.29,0.46,0.20)]:
		var target:=Rect2(rect.position+section.position*rect.size,section.size*rect.size)
		if is_equal_approx(section.size.y,0.29):target.size.y+=shift*rect.size.y
		elif is_equal_approx(section.position.y,0.29):
			target.position.y+=shift*rect.size.y
			target.size.y-=shift*rect.size.y
		canvas.draw_texture_rect_region(tex,target,Rect2(section.position*size,section.size*size),tint)

func draw_prop(canvas: CanvasItem, item: Array, opacity := 1.0) -> void:
	var foot: Vector2 = item[0]
	var size: Vector2 = item[2]
	var building: bool = item[3]
	var index: int = item[1]
	if not building and index == FIREWOOD_INDEX:
		canvas.draw_texture_rect_region(firewood_art,prop_rect(item),Rect2(firewood_source(item)),Color(1,1,1,opacity))
		var station: Workstation = firewood_sites.get(foot)
		if station != null:
			station.draw_impact(canvas,area.battle.clock,opacity)
		return
	if not building and index == COOK_HEARTH_INDEX:
		draw_cooking_hearth(canvas,item,opacity)
		return
	if not building and index == BENCH_INDEX:
		canvas.draw_texture_rect(BENCH,prop_rect(item),false,Color(1,1,1,opacity))
		return
	if not building and index == 0:
		for routine in daily_life:
			if routine.kind == CivilianLife.Kind.WELL and routine.well_rect == prop_rect(item):
				draw_well(canvas,routine,opacity)
				return
	if not building and VILLAGE_SHARED_PROPS.has(index):
		if index==1 and wind!=null and canvas.material==null:
			_draw_canopy(canvas,prop_rect(item),shared_prop_textures[index],opacity)
		else:
			canvas.draw_texture_rect(shared_prop_textures[index],prop_rect(item),false,Color(1,1,1,opacity))
		return
	var source := Rect2(_prop_source(item))
	var texture := (EXTRA_BUILDINGS if index >= EXTRA_BUILDING_START else BUILDINGS) if building else PROPS
	canvas.draw_texture_rect_region(texture, prop_rect(item), source, Color(1.0, 1.0, 1.0, opacity))
	if not building and index == 2:
		for station in workstations:
			if station.kind == Workstation.Kind.ANVIL and station.position == foot:
				var age := station.effect_age(area.battle.clock)
				var bounce := sin(age*60.0)*0.5*(1.0-age/0.16) if age >= 0.0 and age < 0.16 else 0.0
				var heat:=1.0-smoothstep(0.0,0.75,age) if age>=0 else 0.0
				canvas.draw_texture_rect(IRON_BLANK,Rect2(station.contact_point-Vector2(4,3)+Vector2(0,bounce),Vector2(9,4.5)),false,Color(1+heat,1-heat*0.34,1-heat*0.68,opacity))
				station.draw_impact(canvas,area.battle.clock,opacity)
	if (building and index==2) or (not building and index==3):
		var furnace:=prop_rect(item)
		var center:Vector2=furnace.position+furnace.size*(Vector2(0.65,0.70) if building else Vector2(0.56,0.53))
		var pulse:=0.8+0.12*sin(area.battle.clock*8)+0.08*sin(area.battle.clock*13)
		for j in 4:
			canvas.draw_circle(center,(4+j*4)*pulse,Color(1,0.46,0.09,opacity*0.085),true,-1,true)
	if building and index == 2 and wind==null:
		var t := area.battle.clock
		for i in 3:
			var age := fposmod(t * 0.7 + i * 0.33, 1.0)
			canvas.draw_circle(foot + Vector2(49 + age * 12.0, -size.y * 0.78 - age * 44.0), 5.0 + age * 9.0, Color(0.45, 0.45, 0.42, 0.18 * (1.0 - age) * opacity))

static func draw_rope(canvas: CanvasItem, a: Vector2, b: Vector2, opacity := 1.0) -> void:
	canvas.draw_line(a,b,Color(ROPE_DARK,opacity),1.8,true)
	canvas.draw_line(a,b,Color(ROPE_LIGHT,opacity),0.8,true)

func draw_well(canvas: CanvasItem, routine: CivilianLife, opacity: float) -> void:
	var rect := routine.well_rect
	var tint := Color(1,1,1,opacity)
	canvas.draw_texture_rect(WELL_REAR,rect,false,tint)
	draw_rope(canvas,routine.pulley_point(),routine.bucket_rope_end(),opacity)
	if routine.bucket_visible():
		var grip := routine.bucket_point()
		# The bucket art's handle starts at y=2 of its 96px source cell.
		canvas.draw_texture_rect(BUCKET_FULL if routine.bucket_full else BUCKET_EMPTY,
			Rect2(grip-Vector2(5.0,0.25),Vector2(10,12)),false,tint)
	# The original front stonework is in front of the suspended bucket.
	canvas.draw_texture_rect(WELL_FRONT,rect,false,tint)

func draw_cooking_hearth(canvas: CanvasItem, item: Array, opacity: float) -> void:
	var rect := prop_rect(item)
	var tint := Color(1,1,1,opacity)
	canvas.draw_texture_rect(COOK_REAR,rect,false,tint)
	# Keep the tiny simmer ripples inside the broth, below the front rim.
	var heat_time := area.battle.clock
	for i in 2:
		var age := fposmod(heat_time*0.9+i*0.5,1.0)
		var bubble := rect.position+rect.size*Vector2(0.44+i*0.12,0.25)
		canvas.draw_arc(bubble,0.6+age*1.3,0.0,TAU,8,Color(1.0,0.72,0.30,opacity*(1.0-age)*0.32),0.65,true)
	for person in civilians:
		if person.job != Job.COOK or person.station == null:
			continue
		var station := person.station
		if station.position != item[0]:
			continue
		# The worker is depth-sorted behind the pot. Redraw only the portion
		# of the held spoon crossing the rear lip, then cover it with the front.
		var frame := station.frame(area.battle.clock) if station.active and work_ready(person,person.body.position) else 0
		var start := CivilianPose.cook_socket(person.home,frame,false)
		var tip := CivilianPose.cook_socket(person.home,frame,true)
		if not station.active:
			start = station.contact_point+Vector2(-16,-10)
			tip = station.contact_point+Vector2(1,0)
		else:
			var ratio := clampf((rect.position.x-start.x)/maxf(0.01,tip.x-start.x),0.0,1.0)
			start = start.lerp(tip,ratio)
		canvas.draw_line(start,tip,Color(Color("#624126"),opacity),2.0,true)
		canvas.draw_line(start,tip,Color(Color("#b18146"),opacity),0.9,true)
	canvas.draw_texture_rect(COOK_FRONT,rect,false,tint)
	# Independent heat and steam remain after the cook leaves.
	var time := area.battle.clock
	var fire := rect.position+rect.size*Vector2(0.52,0.82)
	canvas.draw_circle(fire,3.0+sin(time*9.0)*0.8,Color(1.0,0.47,0.13,0.20*opacity))
	for i in 3:
		var age := fposmod(time*0.32+i*0.33,1.0)
		var p := rect.position+rect.size*Vector2(0.52,0.25)+Vector2(sin(age*4.0+i)*3.0,-age*18.0)
		canvas.draw_circle(p,2.0+age*3.0,Color(0.78,0.79,0.73,0.13*(1.0-age)*opacity))

static func legacy_work_pose(job: Job) -> bool:
	# Axe workers require a real workstation. Do not swing at empty air.
	return job in [Job.FARMER,Job.PORTER,Job.STONEMASON]

# Preserve roster order inside each half-open depth slice. Interpolate
# once per actor per rendered frame instead of rescanning all civilians
# between every pair of static scenery props.
func people_draw_slices(fraction: float, depths: Array[float]) -> Array[Array]:
	var slices: Array[Array] = []
	for i in depths.size()+1:
		slices.append([])
	for person in civilians:
		var unit := person.body
		if unit.hp <= 0.0:
			continue
		var point := unit.previous.lerp(unit.position, fraction)
		var index := depths.bsearch(point.y+ForestPath.FOOT_OFFSET,false)
		slices[index].append([person,point])
	return slices

func draw_people(canvas: CanvasItem, fraction: float, back: float, front: float) -> void:
	# Keep the independent slice API for diagnostics and direct callers.
	var entries: Array = []
	for person in civilians:
		var unit := person.body
		if unit.hp <= 0.0:
			continue
		var point := unit.previous.lerp(unit.position, fraction)
		if ForestPath.in_depth_slice(point,back,front):
			entries.append([person,point])
	draw_people_entries(canvas,entries)

func draw_people_entries(canvas: CanvasItem, entries: Array, mode:=0, render_atlas=null) -> void:
	var clock := area.battle.clock
	var atlas_map: Dictionary=render_atlas.bodies if render_atlas!=null and mode in [3,4] else {}
	for entry in entries:
		var person: Civilian = entry[0]
		var unit := person.body
		var point: Vector2 = entry[1]
		var noticed := person.state != State.WORK
		var moving := unit.velocity.length_squared() > 144.0
		var facing := unit.attack_direction
		var tint := Color.WHITE
		if person.job == Job.FARMER:
			tint = Color("#d3debb")
		elif person.job == Job.SMITH and person.appearance_variant == 0:
			tint = Color("#d5c2b2")
		if CombatEffects.now() - unit.hit_at < 0.12:
			tint *= 1.25
		if mode != 2:
			ContactShadow.civilian(canvas,point,atlas_map)
		if noticed and mode!=1:
			if mode!=4 or render_atlas==null or not render_atlas.draw_ring(canvas,point+Vector2(0,11),unit.hit_radius):
				TroopPose.draw_team_ring(canvas, point + Vector2(0, 11), unit.hit_radius, false)
		if mode==2:continue
		if person.job == Job.CHIEF and not noticed and not moving and person.melee.pose(clock)<0:
			CivilianPose.draw_chief(canvas,point,clock,tint,atlas_map)
			continue
		if person.job == Job.CARPENTER and person.station != null and person.station.kind == Workstation.Kind.CHOP_FIREWOOD and work_ready(person,point) and person.melee.pose(clock)<0:
			var reload := person.station.firewood_reload_frame() if person.station.firewood_auto else -1
			if reload >= 0:
				if person.station.firewood_cargo != 0:
					draw_firewood_cargo(canvas,CivilianPose.firewood_grip(point,reload),person.station.firewood_cargo,tint)
				CivilianPose.draw_firewood_reload(canvas,point,reload,tint)
			else:
				CivilianPose.draw_firewood_work(canvas,point,person.station.frame(clock),tint)
			continue
		if person.job in [Job.FIELD_WORKER,Job.COOK]:
			var frame := -1
			if work_ready(person,point) and person.melee.pose(clock)<0:
				frame = person.station.frame(clock)
			CivilianPose.draw_farmcook(canvas,person.job==Job.COOK,point,facing,clock,person.offset,moving,person.state in [State.SHELTER,State.CAUTIOUS],tint,frame,person.melee,atlas_map)
			if person.job == Job.FIELD_WORKER and frame >= 0:
				person.station.draw_impact(canvas,clock)
			if noticed and clock-person.notice_at<0.55:
				ForestPath._draw_notice(canvas,point,clock-person.notice_at)
			continue
		if person.job >= Job.ELDER:
			var life_pose := person.life.pose(unit) if person.life != null and not area.combat_started else -1
			var living := person.life != null and person.life.active and not area.combat_started
			if living and person.job == Job.WATER_CARRIER:
				var grips := person.life.well_hand_points(point)
				draw_rope(canvas,person.life.pulley_point(),grips[1])
				draw_rope(canvas,grips[1],grips[0])
				draw_rope(canvas,grips[0],grips[0]+Vector2(-2,6))
				CivilianPose.draw_well_worker(canvas,point,person.life.well_frame(),tint)
			elif living and person.job == Job.SHOPPER:
				CivilianPose.draw_shopper_basket(canvas,point,facing,tint)
			else:
				CivilianPose.draw_resident(canvas,int(person.job)-int(Job.ELDER),point,facing,clock,person.offset,moving,person.state in [State.SHELTER,State.CAUTIOUS],tint,life_pose,atlas_map)
			if noticed and clock-person.notice_at < 0.55:
				ForestPath._draw_notice(canvas,point,clock-person.notice_at)
			continue
		if person.job == Job.MERCHANT and person.life != null and person.life.active and not area.combat_started:
			CivilianPose.draw_merchant_gesture(canvas,point,facing,person.life.gesture_frame(),tint)
			continue
		var custom_smith := person.job == Job.SMITH and person.appearance_variant > 0
		if custom_smith or person.job >= Job.CHIEF:
			var style := 1 if custom_smith else int(person.job)-int(Job.CHIEF)
			var variant := person.appearance_variant-1 if custom_smith else person.appearance_variant
			if work_ready(person,point) and person.melee.pose(clock) < 0:
				CivilianPose.draw_profession_work(canvas,style,variant,point,clock,person.offset,tint,person.station.frame(clock))
				if person.station.carrying:
					var cargo := person.station.cargo_point(clock) + point - person.home
					canvas.draw_texture_rect(HAY_BUNDLE,Rect2(cargo-Vector2(6,5),Vector2(12,7)),false)
				if person.station.kind == Workstation.Kind.HAY:
					person.station.draw_impact(canvas,clock)
			else:
				CivilianPose.draw_entrance(canvas,person.melee,style,
					point,facing,clock,person.offset,moving,false,person.state in [State.SHELTER,State.CAUTIOUS],tint,variant,atlas_map)
			if noticed and clock-person.notice_at < 0.55:
				ForestPath._draw_notice(canvas,point,clock-person.notice_at)
			continue
		var attacking := noticed and CivilianPose.draw_attack(canvas, person.melee, CivilianPose.VILLAGE_STYLE[person.job], point, clock, tint,atlas_map)
		if not attacking:
			var row := 1 + int(sin(clock * 11.0 + person.offset) < 0.0) if moving else 0
			var kind := 0 if person.job in [Job.MERCHANT, Job.STABLEHAND] else (1 if person.job in [Job.FARMER, Job.PORTER, Job.CARPENTER, Job.STONEMASON] else 2)
			var column := kind * 2 + int(facing.y < -0.24)
			var atlas := ATLAS
			var cell := CELL
			if not area.combat_started and not noticed and legacy_work_pose(person.job):
				atlas = WORK
				cell = WORK_CELL
				row = 4 if person.job == Job.MERCHANT else (1 if person.job in [Job.SMITH, Job.CARPENTER, Job.STONEMASON] else 0)
				column = mini(2 if row == 4 else 3, int(fposmod(clock + person.offset, 2.0) * 2.0))
			if person.job in [Job.SMITH,Job.CARPENTER] or (noticed and person.job == Job.STONEMASON):
				atlas = WORK
				cell = WORK_CELL
				row = 2 + int(facing.y < -0.24)
				column = (1 + int(sin(clock * 11.0 + person.offset) < 0.0) if moving else 0)
			canvas.draw_set_transform(point, 0.0, Vector2(-1.0 if facing.x < 0.0 else 1.0, 0.83 if person.state in [State.SHELTER,State.CAUTIOUS] else 1.0))
			canvas.draw_texture_rect_region(atlas_map.get(atlas,atlas), Rect2(-24,-30,48,48), Rect2(Vector2(column,row)*cell,cell), tint)
			canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
		if noticed and clock - person.notice_at < 0.55:
			ForestPath._draw_notice(canvas, point, clock - person.notice_at)

func draw_graves(canvas: CanvasItem) -> void:
	if raised:
		return
	for unit in bodies_to_raise:
		if unit.hp <= 0.0:
			SkeletonPose.draw_grave(canvas, unit.position, can_raise())
