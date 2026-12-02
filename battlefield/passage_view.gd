class_name PassageView
extends RefCounted

const ENTRANCE := preload("res://art/environment/passages/arrival_threshold.webp")
const EXIT := preload("res://art/environment/passages/forward_gate.webp")
const OPEN_INK := Color("#dfc5ff")
const ROOM_GATES := [
	preload("res://art/environment/passages/altar_gate_east.webp"),
	preload("res://art/environment/passages/treasure_gate_east.webp"),
	preload("res://art/environment/passages/elite_gate_east.webp"),
	preload("res://art/environment/passages/boss_gate_east.webp"),
]
const GATE_WIDTHS := [164.0, 218.0, 181.0, 244.0]
const CHEST := preload("res://art/environment/passages/treasure_chest.webp")

static func draw_entrance(canvas: CanvasItem, center: Vector2) -> void:
	var size := Vector2(140.0, 140.0 * ENTRANCE.get_height() / ENTRANCE.get_width())
	canvas.draw_texture_rect(ENTRANCE, Rect2(center - size * 0.5, size), false)

static func draw_altar_prompt(canvas: CanvasItem, font: Font, gateway: Vector2, right_edge: float, unlocked: bool) -> void:
	var title := "[G] 제단으로 이동" if unlocked else "해골을 소생시키면 열림"
	_draw_exit_label(canvas, font, gateway - Vector2(0, 185), right_edge, unlocked, title)

static func draw_room_gate(canvas: CanvasItem, font: Font, foot: Vector2, right_edge: float, kind: CampaignGates.Kind, nearby: bool, age := INF) -> void:
	var art: Texture2D = ROOM_GATES[kind]
	var width: float = GATE_WIDTHS[kind]
	var size := Vector2(width, width * art.get_height() / art.get_width())
	var x := minf(foot.x - width * 0.55, right_edge - width - 12.0)
	var region := Rect2(x, foot.y - size.y * 0.91, size.x, size.y)
	canvas.draw_texture_rect(art, region, false)
	if kind == CampaignGates.Kind.BOSS and age < 0.65:
		var opening := smoothstep(0.0, 0.65, age)
		var seal := region.position + region.size * Vector2(0.57, 0.54)
		var stroke := Color("#adf8ff", (1.0 - opening) * 0.91)
		canvas.draw_arc(seal + Vector2.LEFT * opening * 21.0, 25.0, PI * 0.5, PI * 1.5, 24, stroke, 3.2, true)
		canvas.draw_arc(seal + Vector2.RIGHT * opening * 21.0, 25.0, -PI * 0.5, PI * 0.5, 24, stroke, 3.2, true)
	if nearby:
		_draw_exit_label(canvas, font, Vector2(region.get_center().x, region.position.y - 13.0), right_edge,
			true, "[G] %s 입장" % CampaignGates.TITLES[kind])

static func draw_chest(canvas: CanvasItem, font: Font, foot: Vector2, opened: bool, nearby: bool) -> void:
	var size := Vector2(105.0, 105.0 * CHEST.get_height() / CHEST.get_width())
	var region := Rect2(foot - size * Vector2(0.5, 0.87), size)
	canvas.draw_texture_rect(CHEST, region, false, Color("#686359") if opened else Color.WHITE)
	if nearby:
		_draw_exit_label(canvas, font, foot - Vector2(0, size.y + 10.0), INF, not opened, "빈 상자" if opened else "[G] 보물상자 열기")

static func draw_room_floor(canvas: CanvasItem, field: Rect2, kind: CampaignGates.Kind) -> void:
	var center := field.get_center()
	if kind == CampaignGates.Kind.ELITE:
		var lane := Rect2(Vector2(field.position.x + 66.0, center.y - 116.0), Vector2(field.size.x - 132.0, 232.0))
		canvas.draw_rect(lane, Color("#302731"))
		for side: float in [-1.0, 1.0]:
			var y := center.y + side * 116.0
			canvas.draw_line(Vector2(lane.position.x, y), Vector2(lane.end.x, y), Color("#66424e"), 3.0, true)
		return
	var treasure := kind == CampaignGates.Kind.TREASURE
	var ring := Color("#7b624e") if treasure else Color("#4e6279")
	var radius := 118.0 if treasure else 346.0
	canvas.draw_circle(center, radius, Color("#28262d") if treasure else Color("#202a39"), true, -1.0, true)
	canvas.draw_arc(center, radius, 0.0, TAU, 56, ring, 3.0, true)
	canvas.draw_arc(center, radius + 14.0, 0.0, TAU, 56, Color(ring, 0.45), 2.0, true)

static func draw_exit(canvas: CanvasItem, font: Font, center: Vector2, right_edge: float, unlocked: bool, nearby: bool, prompt: String, locked_prompt: String) -> void:
	var size := Vector2(200.0 * EXIT.get_width() / EXIT.get_height(), 200.0)
	var region := Rect2(center - size * 0.5, size)
	var tint := Color.WHITE if unlocked else Color("#8b8297")
	canvas.draw_texture_rect(EXIT, region, false, tint)
	if nearby:
		_draw_exit_label(canvas, font, center + Vector2(0, -size.y * 0.5 - 12.0), right_edge, unlocked, prompt if unlocked else locked_prompt)

static func _draw_exit_label(canvas: CanvasItem, font: Font, anchor: Vector2, right_edge: float, unlocked: bool, title: String) -> void:
	var ink := OPEN_INK if unlocked else Color("#c9bdcc")
	var label_width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x
	var origin := Vector2(minf(anchor.x - label_width * 0.5, right_edge - label_width - 14.0), anchor.y)
	canvas.draw_string_outline(font, origin, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, 6, Color("#101624"))
	canvas.draw_string(font, origin, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, ink)
