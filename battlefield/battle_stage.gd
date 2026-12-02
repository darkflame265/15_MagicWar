class_name BattleStage
extends RefCounted

enum Stage { MAP_A, MAP_B }

const TITLES := ["MAP A", "MAP B"]
const MAP_A_FIELD := Rect2(0, 0, 2400, 1440)
const MAP_A_ALLY_START := Vector2(320, 720)
const MAP_A_ENEMY_START := Vector2(1970, 720)
const STARTS := [Vector2(150, 585), Vector2(1240, 1000)]
const MAP_B_BOSS_ENTRY := Vector2(2240, 1000)
const MAX_SURVIVAL_GOLD := 6
const LINK_HALF_HEIGHT := 135.0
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
var cleared_at := -INF
var survival_gold := 0
var army_rewards := 0
var victory_revived := 0
var deployment_ranks := PackedInt32Array()
var standalone_allies := false
var received_survivors := false
var deployed_roster: Array[BattalionBattle.SurvivorSquad] = []
var counter_point := Vector2.ZERO
var counter_until := 0.0
var next_counter := 0.0

static func boundary(stage: Stage, field: Rect2) -> float:
	return field.end.x - LINK_MARGIN if stage == Stage.MAP_A else field.position.x + LINK_MARGIN

static func link_center(stage: Stage, field: Rect2) -> Vector2:
	return Vector2(boundary(stage, field), field.get_center().y)

static func arrival(stage: Stage, field: Rect2, offset_y: float) -> Vector2:
	var x := field.end.x - ARRIVAL_INSET if stage == Stage.MAP_A else field.position.x + ARRIVAL_INSET
	var y := field.get_center().y + clampf(offset_y, -LINK_HALF_HEIGHT + 35.0, LINK_HALF_HEIGHT - 35.0)
	return Vector2(x, y)

static func crossed_link(stage: Stage, field: Rect2, from: Vector2, to: Vector2) -> bool:
	var x := boundary(stage, field)
	var direction := 1.0 if stage == Stage.MAP_A else -1.0
	if (to.x - x) * direction < 0.0:
		return false
	var link_top := field.get_center().y - LINK_HALF_HEIGHT
	var link_bottom := field.get_center().y + LINK_HALF_HEIGHT
	if (from.x - x) * direction >= 0.0:
		return to.y >= link_top and to.y <= link_bottom and (from.y < link_top or from.y > link_bottom or (to.x - from.x) * direction > 0.0)
	var y := lerpf(from.y, to.y, (x - from.x) / (to.x - from.x))
	return y >= link_top and y <= link_bottom

static func draw_link(canvas: CanvasItem, font: Font, stage: Stage, field: Rect2, unlocked := true) -> void:
	var x := boundary(stage, field)
	var sign_x := 1.0 if stage == Stage.MAP_A else -1.0
	var ink := Color("#84d9ff") if unlocked else Color("#ff697f")
	var link_top := field.get_center().y - LINK_HALF_HEIGHT
	var link_bottom := field.get_center().y + LINK_HALF_HEIGHT
	var area := Rect2(x if sign_x > 0.0 else x - LINK_MARGIN, link_top, LINK_MARGIN, link_bottom - link_top)
	canvas.draw_rect(area, Color("#224963") if unlocked else Color("#542a39"))
	canvas.draw_dashed_line(Vector2(x, link_top), Vector2(x, link_bottom), ink, 3.0, 13.0)
	for y in [link_top + 45.0, (link_top + link_bottom) * 0.5, link_bottom - 45.0]:
		var p := Vector2(x + sign_x * 30.0, y)
		if unlocked:
			canvas.draw_polyline(PackedVector2Array([p + Vector2(-10.0 * sign_x, -10), p + Vector2(9.0 * sign_x, 0), p + Vector2(-10.0 * sign_x, 10)]), ink, 3.0, true)
		else:
			canvas.draw_line(p + Vector2(-10, -10), p + Vector2(10, 10), ink, 3.0, true)
			canvas.draw_line(p + Vector2(-10, 10), p + Vector2(10, -10), ink, 3.0, true)
	var label_x := x - 175.0 if sign_x > 0.0 else x - 15.0
	canvas.draw_string(font, Vector2(label_x, link_top - 15.0), "TO MAP B" if unlocked else ("CLEAR TO OPEN" if stage == Stage.MAP_A else "NO RETURN"), HORIZONTAL_ALIGNMENT_CENTER, 190, 22, ink)
