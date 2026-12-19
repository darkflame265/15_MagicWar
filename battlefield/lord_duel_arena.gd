extends VillageA

# Exact 16:9 so the fixed camera fills the standard viewport.
const LordMage = preload("res://battlefield/encounters/lord_mage.gd")
const DUEL_FIELD := Rect2(0, 0, 2400, 1350)
const PLAYER_START := Vector2(1200, 950)
const BOSS_START := Vector2(1200, 420)
const BACKGROUND_PATH := "res://art/environment/lord_duel/duel_landscape.webp"
const FLOOR_PATH := "res://art/environment/lord_duel/floor.webp"
const UPPER_PATH := "res://art/environment/lord_duel/upper_structure.webp"
const LOWER_PATH := "res://art/environment/lord_duel/lower_structure.webp"
const PORTRAIT_PATH := "res://art/environment/lord_duel/duel_background.webp"
const PORTRAIT_FIELD := Rect2(0, 0, 1600, 2200)
const PORTRAIT_START := Vector2(800, 1780)
# Ground contact outlines measured on the 1651 x 928 landscape screenshot.
# Follow only the principal silhouettes, not individual decorative pixels.
const ART_REFERENCE := Vector2(1651, 928)
const TOP_EDGE := [
	Vector2(0, 306), Vector2(54, 279), Vector2(76, 266), Vector2(119, 266),
	Vector2(133, 238), Vector2(462, 238), Vector2(483, 243), Vector2(537, 243),
	Vector2(558, 238), Vector2(580, 238), Vector2(589, 240), Vector2(635, 240),
	Vector2(647, 238), Vector2(673, 245), Vector2(775, 245), Vector2(790, 251),
	Vector2(856, 251), Vector2(873, 245), Vector2(977, 245), Vector2(998, 238),
	Vector2(1014, 238), Vector2(1024, 241), Vector2(1064, 241), Vector2(1076, 238),
	Vector2(1108, 238), Vector2(1122, 243), Vector2(1161, 243), Vector2(1176, 238),
	Vector2(1517, 238), Vector2(1530, 266), Vector2(1573, 266), Vector2(1597, 280),
	Vector2(1651, 306)
]
const BOTTOM_EDGE := [
	Vector2(0, 774), Vector2(114, 774), Vector2(126, 757), Vector2(208, 757),
	Vector2(224, 780), Vector2(548, 780), Vector2(558, 755), Vector2(620, 755),
	Vector2(636, 782), Vector2(1010, 782), Vector2(1023, 755), Vector2(1090, 755),
	Vector2(1104, 780), Vector2(1399, 780), Vector2(1414, 757), Vector2(1505, 757),
	Vector2(1521, 774), Vector2(1651, 774)
]
var landscape := false
var background: Texture2D
var floor_texture: Texture2D
var upper_texture: Texture2D
var lower_texture: Texture2D
var layered := false
const AWAKEN_FLOOR := preload("res://art/environment/lord_duel/awakening_floor_fx.svg")

func setup(map: BattleStage) -> void:
	map.native_combat_mode=BattleStage.NativeCombatMode.DUEL
	area = map
	area.combat_mode = BattleStage.CombatMode.BULLET_HELL
	landscape = ResourceLoader.exists(BACKGROUND_PATH)
	map_field = DUEL_FIELD if landscape else PORTRAIT_FIELD
	entry_point = PLAYER_START if landscape else PORTRAIT_START
	exit_point = Vector2(map_field.end.x-130.0,map_field.get_center().y)
	exit_label = "제국 가도"
	map_title = "\uc601\uc8fc \uacb0\ud22c\uc7a5"
	compact_camera = true
	area.battle.setup_gate_room(map_field, area.barriers, area.spells)
	area.boss = LordMage.new(Vector2(1200,520) if landscape else Vector2(800,420),0.0)
	# Resolve all spell-specific atlases on map entry, not inside combat draw.
	area.boss.grimoire_visual.library.prepare_all()
	area.deployment.forward = Vector2.UP
	area.deployment_portals = PackedVector2Array([entry_point+Vector2(-230,40),entry_point+Vector2(230,40)])
	area.battle.boss_army_combat = true
	# Only upper and lower terrain. Side movement is constrained by the ordinary map bounds.
	area.background_obstacles.clear()
	layered = false
	floor_texture = null
	upper_texture = null
	lower_texture = null
	background = null
	if landscape:
		_add_outline(TOP_EDGE, 0.0)
		_add_outline(BOTTOM_EDGE, DUEL_FIELD.end.y)
		if ResourceLoader.exists(FLOOR_PATH) and ResourceLoader.exists(UPPER_PATH) and ResourceLoader.exists(LOWER_PATH):
			floor_texture = load(FLOOR_PATH) as Texture2D
			upper_texture = load(UPPER_PATH) as Texture2D
			lower_texture = load(LOWER_PATH) as Texture2D
			layered = floor_texture != null and upper_texture != null and lower_texture != null
			if layered:
				area.background_obstacles.floor = floor_texture
				area.background_obstacles.field = DUEL_FIELD
				area.background_obstacles.reveal.configure_layers(upper_texture, lower_texture, floor_texture.get_size(), DUEL_FIELD)
		if not layered:
			push_warning("Duel arena layered textures not imported; using intact original background.")
	var path := BACKGROUND_PATH if landscape else PORTRAIT_PATH
	if not layered:
		if ResourceLoader.exists(path):
			background = load(path) as Texture2D
		else:
			push_warning("Duel arena background has not been imported: " + path)

	const DuelLayout=preload("res://battlefield/content/layout.gd")
	DuelLayout.install("duel",DuelLayout.fetch("duel"),area.background_obstacles,area.battle.cover)

func _add_outline(edge: Array, outer_y: float) -> void:
	var polygon := PackedVector2Array()
	polygon.append(Vector2(0.0, outer_y))
	var visible_edge := PackedVector2Array()
	for point: Vector2 in edge:
		visible_edge.append(point / ART_REFERENCE * DUEL_FIELD.size)
	polygon.append_array(visible_edge)
	_register_parts(visible_edge, outer_y)
	polygon.append(Vector2(DUEL_FIELD.end.x, outer_y))
	# A consistent winding also gives correct normals at a point exactly on an edge.
	if outer_y == 0.0:
		polygon.reverse()
	area.battle.cover.add_footprint(polygon, true)
	area.background_obstacles.register_footprint(polygon)

# Split at architectural bay boundaries. The physics footprints stay unchanged.
func _register_parts(edge: PackedVector2Array, outer_y: float) -> void:
	var cuts := [0.0, 800.0, 1600.0, DUEL_FIELD.end.x]
	for i in range(cuts.size() - 1):
		var section := PackedVector2Array()
		for j in range(edge.size() - 1):
			var a := edge[j]
			var b := edge[j + 1]
			var left := maxf(a.x, cuts[i])
			var right := minf(b.x, cuts[i + 1])
			if right <= left:
				continue
			var from := a.lerp(b, (left - a.x) / (b.x - a.x))
			var to := a.lerp(b, (right - a.x) / (b.x - a.x))
			if section.is_empty() or not section[-1].is_equal_approx(from):
				section.append(from)
			section.append(to)
		area.background_obstacles.reveal.add_part(section, outer_y, DUEL_FIELD)

func movement_bounds() -> Rect2:
	return map_field


func can_raise() -> bool:
	return false

func ready_to_leave() -> bool:
	return area.cleared

func advance(_player: Vector2, _delta: float) -> float:
	return 0.0

# Tint and awakening floor depend on the live phase and camera.
func has_static_ground_prefix() -> bool:
	return false

# Exact rendered floor inputs. No fixed refresh rate; animated alpha follows the combat clock.
func ground_render_key(canvas: CanvasItem) -> Array:
	var strength:=0.0
	var mage:=area.boss as LordMage
	if mage!=null and mage.hp>0.0:
		strength=mage.AwakenFX.phase_strength(mage.phase,mage.awakening,area.barriers.clock-mage.awaken_at)
	return [canvas.get_global_transform_with_canvas().affine_inverse()*canvas.get_viewport_rect(),strength,strength*(0.32+0.08*sin(area.barriers.clock*1.8)) if strength>0.0 else 0.0]

func draw_ground(canvas: CanvasItem) -> void:
	canvas.draw_rect(canvas.get_global_transform_with_canvas().affine_inverse() * canvas.get_viewport_rect(), Color("#15141a"))
	var strength := 0.0
	var mage := area.boss as LordMage
	if mage!=null and mage.hp>0.0:
		strength = mage.AwakenFX.phase_strength(mage.phase,mage.awakening,area.barriers.clock-mage.awaken_at)
	var tint := Color.WHITE.lerp(Color("#c9a4ac"),strength*0.72)
	if area.background_obstacles.floor!=null:
		canvas.draw_texture_rect(area.background_obstacles.floor,area.background_obstacles.field,false,tint)
	elif background!=null:
		canvas.draw_texture_rect(background,map_field,false,tint)
	if strength>0.0:
		var alpha := strength*(0.32+0.08*sin(area.barriers.clock*1.8))
		canvas.draw_texture_rect(AWAKEN_FLOOR,map_field,false,Color(1,1,1,alpha))
