extends VillageA
class_name LordGate

const APPROACH_FIELD := Rect2(0, 0, 1600, 960)
const APPROACH_START := Vector2(200, 480)
const INTERIOR_FIELD := Rect2(0, 0, 1280, 720)
const INTERIOR_START := Vector2(185, 360)
const GATE_EXIT := Vector2(1335, 480)
const WALL_X := 1376.0
const PASSAGE_TOP := 407.0
const PASSAGE_BOTTOM := 555.0
const OPEN_TIME := 0.65
const APPROACH_GROUND := preload("res://art/environment/lord_gate/approach_road.webp")
const GATEHOUSE := preload("res://art/environment/lord_gate/gatehouse.webp")
const PORTCULLIS := preload("res://art/environment/lord_gate/fitted_portcullis.webp")
const WORN_GROUND := preload("res://art/environment/lord_gate/guard_footpath.webp")
const COURTYARD := preload("res://art/environment/lord_gate/courtyard.webp")
const LOW_WALL := preload("res://art/environment/lord_gate/low_wall.webp")
const LOW_WALL_MASK := preload("res://art/environment/lord_gate/low_wall_collision.png")
const GUARD_POST_MASK := preload("res://art/environment/lord_gate/guard_post_collision.png")
const SCENERY_TEXTURES := [
	LOW_WALL,
	preload("res://art/environment/lord_gate/guard_post_heraldry.webp"),
	preload("res://art/environment/lord_gate/guard_supplies.webp"),
]
enum Prop { LOW_WALL, GUARD_POST, SUPPLIES, UPPER_WALL, LOWER_WALL }
const LOW_WALL_CELL := 768
const GUARD_POST_MASK_CELL := 256
const GATEHOUSE_RECT := Rect2(1045, -119, 554, 1102)
const GUARD_POST_POINT := Vector2(1172, 289)
const GUARD_SUPPLY_POINT := Vector2(1262, 326)
const COVER_POSTS := [Vector2(724, 324), Vector2(761, 661)]
const LANTERNS := [Vector2(1362, 320), Vector2(1362, 683)]
const GATE_LIGHT := Color("#ffc578")
# Opening traced on the gatehouse art. The gate slides behind this stone rim.
const ARCH_APERTURE := [
	Vector2(551, 821), Vector2(557, 735), Vector2(573, 710), Vector2(597, 686),
	Vector2(625, 666), Vector2(650, 661), Vector2(677, 670), Vector2(702, 691),
	Vector2(712, 713), Vector2(716, 807),
]
# Cut along the stonework / paving boundary in the existing gatehouse texture.
const UPPER_SEAM := [
	Vector2(0, 744), Vector2(340, 750), Vector2(385, 744), Vector2(429, 785),
	Vector2(475, 811), Vector2(503, 822), Vector2(546, 813), Vector2(563, 771),
	Vector2(605, 779), Vector2(665, 783), Vector2(719, 811), Vector2(763, 802),
	Vector2(791, 766), Vector2(993, 761),
]
const LOWER_SEAM := [
	Vector2(0, 1001), Vector2(391, 1001), Vector2(420, 972), Vector2(426, 850),
	Vector2(448, 830), Vector2(483, 845), Vector2(512, 847), Vector2(523, 828),
	Vector2(555, 821), Vector2(570, 837), Vector2(577, 850), Vector2(613, 852),
	Vector2(639, 840), Vector2(665, 858), Vector2(702, 844), Vector2(723, 866),
	Vector2(725, 894), Vector2(754, 909), Vector2(774, 947), Vector2(792, 982),
	Vector2(993, 1001),
]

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
var closed_gate: BarrierSystem.Wall
var opening_at := INF
var scenery_pixels: Array[Image] = []
var footprints: Array[PackedVector2Array] = []
var light_falloff: GradientTexture2D
var gate_pixels: Image
var gate_layers: Array[GateLayer] = []
var gate_paving: GateLayer
var door_opening: GateLayer

func _init(interior := false) -> void:
	inside = interior

func setup(map: BattleStage) -> void:
	area = map
	map_field = INTERIOR_FIELD if inside else APPROACH_FIELD
	entry_point = INTERIOR_START if inside else APPROACH_START
	exit_point = GATE_EXIT
	map_title = "영주성 내부" if inside else "영주성 성문 앞"
	exit_label = "[G] 영주성 내부로 이동"
	compact_camera = true
	var battle := area.battle
	battle.setup_gate_room(map_field, area.barriers, area.spells)
	if inside:
		area.cleared = true
		return
	for texture: Texture2D in SCENERY_TEXTURES:
		scenery_pixels.append(texture.get_image())
	footprints = [
		mask_shapes(LOW_WALL_MASK, LOW_WALL_CELL, 1, 1)[0],
		mask_shapes(GUARD_POST_MASK, GUARD_POST_MASK_CELL, 1, 1)[0],
		PackedVector2Array(),
		_rectangle(Rect2(WALL_X, -32.0, 67.0, PASSAGE_TOP + 32.0)),
		_rectangle(Rect2(WALL_X, PASSAGE_BOTTOM, 67.0, map_field.end.y - PASSAGE_BOTTOM + 32.0)),
	]
	_setup_gate_layers()
	light_falloff = GradientTexture2D.new()
	light_falloff.gradient = Gradient.new()
	light_falloff.gradient.set_color(0, Color.WHITE)
	light_falloff.gradient.set_color(1, Color(1, 1, 1, 0))
	light_falloff.fill = GradientTexture2D.FILL_RADIAL
	light_falloff.fill_from = Vector2(0.5, 0.5)
	light_falloff.fill_to = Vector2(0.5, 0.0)

	for post: Vector2 in COVER_POSTS:
		_add_scenery([post, Prop.LOW_WALL, Vector2(174, 53), false])
	var post_size := Vector2(SCENERY_TEXTURES[Prop.GUARD_POST].get_size())
	_add_scenery([GUARD_POST_POINT, Prop.GUARD_POST, post_size * (132.0 / post_size.x), true])
	_add_scenery([GUARD_SUPPLY_POINT, Prop.SUPPLIES, Vector2(96, 83), false])
	# Towers need depth-sorted drawing and real collision polygons, without the small-prop shadow.
	for item in [[Vector2(WALL_X, 466), Prop.UPPER_WALL], [Vector2(WALL_X, 780), Prop.LOWER_WALL]]:
		scenery.append(item)
		battle.cover.add_footprint(footprints[item[1]])
	scenery.sort_custom(func(a, b): return a[0].y < b[0].y)
	closed_gate = area.barriers.add_ruin(Vector2(WALL_X, PASSAGE_TOP), Vector2(WALL_X, PASSAGE_BOTTOM))
	battle.cover.ruins.append(closed_gate)
	var role := BattalionBattle.Role
	battle._add_squad(1, role.SHIELD, Vector2(1008, 480), Vector2.ZERO, 2)
	battle._add_squad(1, role.RANGED, Vector2(1136, 480), Vector2.ZERO, 3)
	battle._add_squad(1, role.MAGE, Vector2(1218, 480), Vector2.ZERO, 1)

func _setup_gate_layers() -> void:
	gate_pixels = GATEHOUSE.get_image()
	var size := Vector2(gate_pixels.get_size())
	var upper := PackedVector2Array(UPPER_SEAM)
	var lower := PackedVector2Array(LOWER_SEAM)
	var upper_outline := upper.duplicate()
	upper_outline.append_array(PackedVector2Array([Vector2(size.x, 0), Vector2.ZERO]))
	var lower_outline := lower.duplicate()
	lower_outline.append_array(PackedVector2Array([size, Vector2(0, size.y)]))
	lower.reverse()
	upper.append_array(lower)
	gate_layers = [GateLayer.new(upper_outline, size, GATEHOUSE_RECT),
		GateLayer.new(lower_outline, size, GATEHOUSE_RECT)]
	gate_paving = GateLayer.new(upper, size, GATEHOUSE_RECT)
	door_opening = GateLayer.new(PackedVector2Array(ARCH_APERTURE), size, GATEHOUSE_RECT)

func _rectangle(bounds: Rect2) -> PackedVector2Array:
	return PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y),
		bounds.end, Vector2(bounds.position.x, bounds.end.y)])

func advance_preparation(delta: float, player: Vector2) -> void:
	_follow_party(_living_allies(), player, delta)

func end_preparation() -> void:
	alerted = true

func advance(player: Vector2, delta: float) -> float:
	if inside:
		_follow_party(_living_allies(), player, delta)
	elif closed_gate != null and area.barriers.clock >= opening_at + OPEN_TIME:
		# The gate is the last thin ruin. Removing it leaves terrain cover-slot indices intact.
		area.battle.cover.ruins.erase(closed_gate)
		area.barriers.walls.erase(closed_gate)
		closed_gate = null
	return 0.0

func start_opening() -> void:
	opening_at = area.barriers.clock

func ready_to_leave() -> bool:
	return not inside and area.cleared and closed_gate == null and area.battle.clock >= area.cleared_at + SkeletonInfantry.RISE_TIME

func can_raise() -> bool:
	return false

func allows_blink(landing: Vector2) -> bool:
	return inside or closed_gate == null or landing.x < WALL_X - CombatTarget.DEFAULT_HIT_RADIUS

func notice() -> String:
	if inside:
		return "영주성 입성"
	if ready_to_leave():
		return exit_label
	if area.cleared:
		return "성문 개방 중"
	return "성문 수비대를 격파하라  /  남은 병력 %d" % area.battle.counts.y

func draw_ground(canvas: CanvasItem) -> void:
	canvas.draw_rect(map_field.grow(3000), Color("#252b24"))
	if inside:
		canvas.draw_texture_rect(COURTYARD, map_field, false)
		return
	canvas.draw_texture_rect(APPROACH_GROUND, map_field, false)
	gate_paving.draw(canvas, 1.0, GATEHOUSE)
	canvas.draw_set_transform(GUARD_POST_POINT + Vector2(-43, 45), -0.84)
	canvas.draw_texture_rect(WORN_GROUND, Rect2(-79, -27, 158, 54), false, Color(0.76, 0.73, 0.66, 0.58))
	canvas.draw_set_transform(Vector2(1330, 783), -0.31)
	canvas.draw_texture_rect(WORN_GROUND, Rect2(-68, -25, 136, 50), false, Color(0.91, 0.91, 0.91, 0.5))
	canvas.draw_set_transform(Vector2.ZERO)
	canvas.draw_texture_rect(_contact_shadow, Rect2(GUARD_SUPPLY_POINT - Vector2(47, 12), Vector2(94, 30)),
		false, Color("#242522", 0.63))
	for shadow in contact_shadows:
		canvas.draw_texture_rect(_contact_shadow, shadow, false, Color("#242522", 0.78))

func draw_gate(canvas: CanvasItem, font: Font, nearby: bool, debug: bool) -> void:
	if inside:
		return
	var elapsed := area.barriers.clock - opening_at
	var visible := 1.0 - smoothstep(0.0, OPEN_TIME, elapsed)
	if elapsed > 0.0 and elapsed < OPEN_TIME + 0.7:
		var glow := (1.0 - visible) * (1.0 - smoothstep(OPEN_TIME, OPEN_TIME + 0.7, elapsed))
		canvas.draw_texture_rect(light_falloff, Rect2(1295, 407, 137, 68),
			false, Color(GATE_LIGHT, glow * 0.52))
	if visible > 0.001:
		_draw_portcullis(canvas, 1.0 - visible)
	if debug and closed_gate != null:
		FormationCover.draw_segment_debug(canvas, closed_gate.points)
	if nearby:
		var label := exit_label if ready_to_leave() else ("성문 개방 중" if area.cleared else "수비대가 성문을 지키고 있다")
		var anchor := GATE_EXIT - Vector2(40, 135)
		canvas.draw_string_outline(font, anchor - Vector2(220, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 440, 22, 5, Color("#171916"))
		canvas.draw_string(font, anchor - Vector2(220, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 440, 22, Color("#e7d4a6"))

func _draw_portcullis(canvas: CanvasItem, raised: float) -> void:
	var opening := door_opening.vertices
	var bounds := door_opening.bounds
	var left_sill := opening[0]
	var right_sill := opening[-1]
	var texture_height := bounds.size.y + 4.0
	var lift := raised * texture_height
	var contact := 1.0 - smoothstep(0.0, 0.35, raised)
	if contact > 0.0:
		canvas.draw_line(left_sill, right_sill, Color(0.11, 0.085, 0.07, 0.31 * contact), 4.0, true)
	var clipped: Array[PackedVector2Array] = [opening]
	if raised > 0.0:
		var roof_y := bounds.position.y - texture_height
		clipped = Geometry2D.intersect_polygons(opening, PackedVector2Array([
			Vector2(left_sill.x - 1.0, roof_y), Vector2(right_sill.x + 1.0, roof_y),
			right_sill + Vector2(1.0, -lift), left_sill + Vector2(-1.0, -lift),
		]))
	for section in clipped:
		var uvs := PackedVector2Array()
		for point in section:
			var across := (point.x - bounds.position.x) / bounds.size.x
			var sill_y := lerpf(left_sill.y, right_sill.y, across)
			uvs.append(Vector2(lerpf(0.045, 0.955, across),
				1.0 - (sill_y - point.y - lift) / texture_height))
		canvas.draw_polygon(section, PackedColorArray([Color("#d5c9b5")]), uvs, PORTCULLIS)

func scenery_footprint(item: Array) -> PackedVector2Array:
	if item[1] >= Prop.UPPER_WALL:
		return footprints[item[1]]
	var rect := prop_rect(item)
	var footprint := PackedVector2Array()
	for uv in footprints[item[1]]:
		footprint.append(rect.position + uv * rect.size)
	return footprint

func scenery_bounds(item: Array) -> Rect2:
	if item[1] >= Prop.UPPER_WALL:
		return gate_layers[item[1] - Prop.UPPER_WALL].bounds
	return prop_rect(item)

func prop_occludes(item: Array, point: Vector2) -> bool:
	if item[1] >= Prop.UPPER_WALL:
		var layer := gate_layers[item[1] - Prop.UPPER_WALL]
		return OCCLUSION.occludes(point, item[0].y, GATEHOUSE_RECT, gate_pixels,
			Rect2i(Vector2i.ZERO, gate_pixels.get_size()), Transform2D.IDENTITY, OCCLUSION.SAMPLE_OFFSETS, layer.vertices)
	var pixels := scenery_pixels[item[1]]
	var samples: Array = OCCLUSION.LOW_SAMPLE_OFFSETS if item[1] == Prop.LOW_WALL else OCCLUSION.SAMPLE_OFFSETS
	return OCCLUSION.occludes(point, item[0].y, prop_rect(item), pixels, Rect2i(Vector2i.ZERO, pixels.get_size()),
		Transform2D.IDENTITY, samples)

func desired_prop_alpha(item: Array, actors: PackedVector2Array) -> float:
	if item[1] >= Prop.UPPER_WALL:
		var layer := gate_layers[item[1] - Prop.UPPER_WALL]
		return OCCLUSION.target_alpha(actors, item[0].y, GATEHOUSE_RECT, gate_pixels,
			Rect2i(Vector2i.ZERO, gate_pixels.get_size()), Transform2D.IDENTITY, OCCLUSION.SAMPLE_OFFSETS, layer.vertices)
	var pixels := scenery_pixels[item[1]]
	var samples: Array = OCCLUSION.LOW_SAMPLE_OFFSETS if item[1] == Prop.LOW_WALL else OCCLUSION.SAMPLE_OFFSETS
	return OCCLUSION.target_alpha(actors, item[0].y, prop_rect(item), pixels, Rect2i(Vector2i.ZERO, pixels.get_size()),
		Transform2D.IDENTITY, samples)

func draw_prop(canvas: CanvasItem, item: Array, opacity := 1.0) -> void:
	if item[1] >= Prop.UPPER_WALL:
		var index: int = item[1] - Prop.UPPER_WALL
		gate_layers[index].draw(canvas, opacity, GATEHOUSE)
		var lantern: Vector2 = LANTERNS[index]
		canvas.draw_texture_rect(light_falloff, Rect2(lantern - Vector2(22, 24), Vector2(44, 48)),
			false, Color(GATE_LIGHT, 0.38 * opacity))
		return
	canvas.draw_texture_rect(SCENERY_TEXTURES[item[1]], prop_rect(item), false, Color(1, 1, 1, opacity))
