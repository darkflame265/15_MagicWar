class_name BattleStage
extends RefCounted

enum Stage { MAP_A, MAP_B }

const TITLES := ["MAP A", "MAP B"]
const STARTS := [Vector2(1320, 1000), Vector2(1240, 1000)]
const MAP_B_BOSS_ENTRY := Vector2(2240, 1000)
const MAX_SURVIVAL_GOLD := 6
const LINK_TOP := 865.0
const LINK_BOTTOM := 1135.0
const LINK_MARGIN := 72.0
const ARRIVAL_INSET := 200.0
const MAP_B_COVER := [
	Vector4(1390, 820, 1510, 820), Vector4(1690, 1180, 1810, 1180),
	Vector4(1450, 540, 1510, 585), Vector4(1720, 1460, 1790, 1515)]

var battle: BattalionBattle
var barriers: BarrierSystem
var spells: BattleSpells
var bullets: BulletField
var boss: FieldBoss
var cleared := false
var survival_gold := 0
var standalone_allies := false
var received_survivors := false
var deployed_roster: Array[BattalionBattle.SurvivorSquad] = []
var counter_point := Vector2.ZERO
var counter_until := 0.0
var next_counter := 0.0

static func boundary(stage: Stage, field: Rect2) -> float:
	return field.end.x - LINK_MARGIN if stage == Stage.MAP_A else field.position.x + LINK_MARGIN

static func arrival(stage: Stage, field: Rect2, y: float) -> Vector2:
	var x := field.end.x - ARRIVAL_INSET if stage == Stage.MAP_A else field.position.x + ARRIVAL_INSET
	return Vector2(x, clampf(y, LINK_TOP + 35.0, LINK_BOTTOM - 35.0))

static func crossed_link(stage: Stage, field: Rect2, from: Vector2, to: Vector2) -> bool:
	var x := boundary(stage, field)
	var direction := 1.0 if stage == Stage.MAP_A else -1.0
	if (to.x - x) * direction < 0.0:
		return false
	if (from.x - x) * direction >= 0.0:
		return to.y >= LINK_TOP and to.y <= LINK_BOTTOM and (from.y < LINK_TOP or from.y > LINK_BOTTOM or (to.x - from.x) * direction > 0.0)
	var y := lerpf(from.y, to.y, (x - from.x) / (to.x - from.x))
	return y >= LINK_TOP and y <= LINK_BOTTOM

static func draw_link(canvas: CanvasItem, font: Font, stage: Stage, field: Rect2) -> void:
	var x := boundary(stage, field)
	var sign_x := 1.0 if stage == Stage.MAP_A else -1.0
	var ink := Color("#84d9ff")
	var area := Rect2(x if sign_x > 0.0 else x - LINK_MARGIN, LINK_TOP, LINK_MARGIN, LINK_BOTTOM - LINK_TOP)
	canvas.draw_rect(area, Color("#224963"))
	canvas.draw_dashed_line(Vector2(x, LINK_TOP), Vector2(x, LINK_BOTTOM), ink, 3.0, 13.0)
	for y in [LINK_TOP + 45.0, (LINK_TOP + LINK_BOTTOM) * 0.5, LINK_BOTTOM - 45.0]:
		var p := Vector2(x + sign_x * 30.0, y)
		canvas.draw_polyline(PackedVector2Array([p + Vector2(-10.0 * sign_x, -10), p + Vector2(9.0 * sign_x, 0), p + Vector2(-10.0 * sign_x, 10)]), ink, 3.0, true)
	var label_x := x - 175.0 if sign_x > 0.0 else x - 15.0
	canvas.draw_string(font, Vector2(label_x, LINK_TOP - 15.0), "TO " + TITLES[1 - stage], HORIZONTAL_ALIGNMENT_CENTER, 190, 22, ink)
