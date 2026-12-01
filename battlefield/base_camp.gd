class_name BaseCamp
extends RefCounted

const FIELD := Rect2(0, 0, 1920, 1080)
const START := Vector2(640, 540)
const ALTAR := Vector2(960, 540)
const ARMY_POST := Vector2(980, 780)
const EXIT := Vector2(1720, 540)
const RETURN_ENTRY := EXIT - Vector2(168, 0)
const MAP_A_EXIT := Vector2(112, 720)
const MAP_A_ENTRY := MAP_A_EXIT + Vector2(170, 0)
const REACH := 120.0
const ARMY_SIZE := 10
const RECOVERY_TIME := 0.7
const ALTAR_INK := Color("#c8a5ff")
const EXIT_INK := Color("#83d4e9")

var _at_altar := false
var _recovered_at := -INF
var army: BattalionBattle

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

func draw(canvas: CanvasItem, font: Font, player: Vector2, clock: float, returning: bool) -> void:
	var route := Rect2(Vector2(440, ALTAR.y - 51.0), Vector2(EXIT.x - 330.0, 102.0))
	canvas.draw_rect(route, Color("#253044"))
	for y in [route.position.y, route.end.y]:
		canvas.draw_line(Vector2(route.position.x, y), Vector2(route.end.x, y), Color("#39475c"), 1.5, true)
	var yard := Rect2(ARMY_POST - Vector2(82, 109), Vector2(137, 218))
	canvas.draw_rect(yard, Color("#1b2936"))
	canvas.draw_rect(yard, Color("#3b555e"), false, 2.0)
	_draw_altar(canvas, font, player, clock)
	var title := "Map A로 돌아가기" if returning else "첫 전투로 이동"
	var prompt := "[G]  Map A로 복귀" if returning else "[G]  출전"
	_draw_exit(canvas, font, EXIT, 1.0, prompt if at_exit(player) else title, at_exit(player))

static func draw_map_a_exit(canvas: CanvasItem, font: Font, player: Vector2) -> void:
	var near := at_map_a_exit(player)
	_draw_exit(canvas, font, MAP_A_EXIT, -1.0, "[G]  캠프로 복귀" if near else "베이스 캠프", near)

func draw_army(canvas: CanvasItem, clock: float) -> void:
	if army == null:
		return
	for squad in army.squads:
		if squad.team != 0:
			continue
		for soldier in squad.soldiers:
			if soldier.hp <= 0.0:
				continue
			var point := ARMY_POST + squad.facing * soldier.slot.x + squad.side * soldier.slot.y
			TroopPose.draw(canvas, squad, soldier, point, BattalionBattle.ALLY_COLOR, army.clock, clock, true)
			CombatHealthView.draw(canvas, soldier, point + Vector2(0, 19), Vector2(23, 3.5), BattalionBattle.ALLY_COLOR, army.clock)

func _draw_altar(canvas: CanvasItem, font: Font, player: Vector2, clock: float) -> void:
	var near := at_altar(player)
	canvas.draw_circle(ALTAR, REACH, Color(ALTAR_INK, 0.08 if near else 0.035), true, -1.0, true)
	canvas.draw_arc(ALTAR, REACH, 0.0, TAU, 48, Color(ALTAR_INK, 0.78 if near else 0.38), 2.0, true)
	canvas.draw_circle(ALTAR + Vector2(0, 8), 44.0, Color("#121625"), true, -1.0, true)
	canvas.draw_circle(ALTAR, 42.0, Color("#35304b"), true, -1.0, true)
	canvas.draw_arc(ALTAR, 36.0, 0.0, TAU, 32, Color("#8d76ae"), 2.0, true)
	var crystal := PackedVector2Array([ALTAR + Vector2(0, -43), ALTAR + Vector2(17, -14), ALTAR + Vector2(0, 16), ALTAR + Vector2(-17, -14)])
	canvas.draw_colored_polygon(crystal, ALTAR_INK)
	canvas.draw_colored_polygon(PackedVector2Array([crystal[0], crystal[1], crystal[2]]), Color("#7255ac"))
	canvas.draw_line(crystal[0], crystal[2], Color("#f2dcff"), 2.5, true)
	var age := clock - _recovered_at
	if age < RECOVERY_TIME:
		var phase := age / RECOVERY_TIME
		canvas.draw_arc(ALTAR, lerpf(44.0, REACH, phase), 0.0, TAU, 48, Color(ALTAR_INK, 1.0 - phase), 4.0, true)
	var label := "[G]  업그레이드" if near else "회복 제단"
	_label(canvas, font, ALTAR + Vector2(0, -REACH - 12), label, ALTAR_INK)

static func _draw_exit(canvas: CanvasItem, font: Font, center: Vector2, direction: float, title: String, near: bool) -> void:
	var gate := Rect2(center - Vector2(46, 66), Vector2(92, 132))
	canvas.draw_rect(gate, Color(EXIT_INK, 0.18 if near else 0.08))
	canvas.draw_rect(gate, Color(EXIT_INK, 0.85 if near else 0.42), false, 2.0)
	for x in [-15.0, 10.0]:
		var p := center + Vector2(x, 0)
		canvas.draw_polyline(PackedVector2Array([p + Vector2(-10 * direction, -15), p + Vector2(10 * direction, 0), p + Vector2(-10 * direction, 15)]), EXIT_INK, 3.0, true)
	_label(canvas, font, center + Vector2(0, -92), title, EXIT_INK)

static func _label(canvas: CanvasItem, font: Font, position: Vector2, label: String, ink: Color) -> void:
	var origin := position - Vector2(130, 0)
	canvas.draw_string_outline(font, origin, label, HORIZONTAL_ALIGNMENT_CENTER, 260.0, 24, 5, Color("#101624"))
	canvas.draw_string(font, origin, label, HORIZONTAL_ALIGNMENT_CENTER, 260.0, 24, ink)
