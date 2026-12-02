class_name BaseCamp
extends RefCounted

const FIELD := Rect2(0, 0, 1920, 1080)
const ALTAR := Vector2(960, 540)
const ENTRY := ALTAR + Vector2(0, 82)
const ARMY_POST := Vector2(980, 780)
# Camp display anchors indexed by ArmyFormation role.
const PARADE_ANCHORS := [Vector2(960, 816), Vector2(880, 738), Vector2(917, 876), Vector2(1038, 876), Vector2(1050, 738)]
const PARADE_SPACING := 51.0
const EXIT := Vector2(1720, 540)
const MAP_A_EXIT := Vector2(112, 720)
const MAP_A_ENTRY := MAP_A_EXIT + Vector2(170, 0)
const REACH := 120.0
const ARMY_SIZE := 10
const RECOVERY_TIME := 0.7
const ALTAR_INK := Color("#c8a5ff")

var _at_altar := false
var _recovered_at := -INF
var army: BattalionBattle
static var _altar_halo := _make_altar_halo()

func at_altar(point: Vector2) -> bool:
	return point.distance_squared_to(ALTAR) <= REACH ** 2

func at_exit(point: Vector2) -> bool:
	return point.distance_squared_to(EXIT) <= REACH ** 2

static func at_map_a_exit(point: Vector2) -> bool:
	return point.distance_squared_to(MAP_A_EXIT) <= REACH ** 2

func advance(player: CombatTarget, barriers: BarrierSystem) -> void:
	var here := at_altar(player.position)
	if here and not _at_altar:
		var recovered := player.hp < player.max_hp or barriers.mana[0] < BarrierSystem.MAX_MANA
		player.hp = player.max_hp
		barriers.mana[0] = BarrierSystem.MAX_MANA
		if (army != null and army.restore_camp_roster()) or recovered:
			_recovered_at = barriers.clock
	_at_altar = here

func draw(canvas: CanvasItem, font: Font, player: Vector2, clock: float, next_boss := false) -> void:
	_draw_altar(canvas, font, player, clock)
	PassageView.draw_exit(canvas, font, EXIT, FIELD.end.x, true, at_exit(player), ("[G] 보스 전장 진입" if next_boss else "[G] Map A로 출전"), "")

func draw_army(canvas: CanvasItem) -> void:
	if army == null:
		return
	for squad in army.squads:
		if squad.team != 0:
			continue
		var role := ArmyFormation.BATTLE_ROLES.find(squad.role)
		if role < 0:
			continue
		for soldier in squad.soldiers:
			if soldier.hp <= 0.0:
				continue
			var point := parade_position(role, soldier.formation_index, squad.soldiers.size())
			TroopPose.draw_camp_idle(canvas, soldier, point, Vector2.UP)
			var giant := squad.role == BattalionBattle.Role.GIANT_SKELETON
			var health_offset := GiantSkeletonPose.HEALTH_OFFSET if giant else Vector2(0, 19)
			var health_size := GiantSkeletonPose.HEALTH_SIZE if giant else Vector2(23, 3.5)
			CombatHealthView.draw(canvas, soldier, point + health_offset, health_size, BattalionBattle.ALLY_COLOR, army.clock)

static func parade_position(role: int, index: int, column_count: int) -> Vector2:
	var offset := (index - (column_count - 1) * 0.5) * PARADE_SPACING
	return PARADE_ANCHORS[role] + Vector2(offset, 0)

func _draw_altar(canvas: CanvasItem, font: Font, player: Vector2, clock: float) -> void:
	var near := at_altar(player)
	if near:
		canvas.draw_arc(ALTAR, REACH, 0.0, TAU, 64, Color(ALTAR_INK, 0.62), 2.0, true)
	var glow := 0.15 + 0.06 * sin(clock * 2.2)
	canvas.draw_texture_rect(_altar_halo, Rect2(ALTAR - Vector2(70, 147), Vector2(140, 140)), false, Color(ALTAR_INK, glow))
	var age := clock - _recovered_at
	if age < RECOVERY_TIME:
		var phase := age / RECOVERY_TIME
		canvas.draw_arc(ALTAR, lerpf(44.0, REACH, phase), 0.0, TAU, 48, Color(ALTAR_INK, 1.0 - phase), 4.0, true)
	var label := "[G]  업그레이드" if near else "회복 제단"
	_label(canvas, font, ALTAR + Vector2(0, -REACH - 12), label, ALTAR_INK)

static func _make_altar_halo() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture

static func _label(canvas: CanvasItem, font: Font, position: Vector2, label: String, ink: Color) -> void:
	var origin := position - Vector2(130, 0)
	canvas.draw_string_outline(font, origin, label, HORIZONTAL_ALIGNMENT_CENTER, 260.0, 24, 5, Color("#101624"))
	canvas.draw_string(font, origin, label, HORIZONTAL_ALIGNMENT_CENTER, 260.0, 24, ink)
