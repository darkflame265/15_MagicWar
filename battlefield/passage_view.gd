class_name PassageView
extends RefCounted

const ENTRANCE := preload("res://art/environment/passages/arrival_threshold.webp")
const EXIT := preload("res://art/environment/passages/forward_gate.webp")
const OPEN_INK := Color("#dfc5ff")
static func draw_entrance(canvas: CanvasItem, center: Vector2) -> void:
	var size := Vector2(140.0, 140.0 * ENTRANCE.get_height() / ENTRANCE.get_width())
	canvas.draw_texture_rect(ENTRANCE, Rect2(center - size * 0.5, size), false)

static func draw_boss_floor(canvas: CanvasItem, field: Rect2) -> void:
	var center := field.get_center()
	var ring := Color("#4e6279")
	var radius := 346.0
	canvas.draw_circle(center, radius, Color("#202a39"), true, -1.0, true)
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
