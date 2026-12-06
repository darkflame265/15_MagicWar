class_name StageExitZone
extends RefCounted

const DWELL := 0.25
var elapsed := 0.0
var active_index := -1

func reset() -> void:
	elapsed = 0.0
	active_index = -1

func advance(delta: float, point: Vector2, zones: Array[Rect2]) -> int:
	var index := -1
	for i in zones.size():
		if zones[i].has_point(point):
			index = i
			break
	if index < 0:
		reset()
		return -1
	if index != active_index:
		reset()
		active_index = index
	elapsed += maxf(delta, 0.0)
	if elapsed >= DWELL:
		reset()
		return index
	return -1

static func east(field: Rect2, center_y: float, height: float = 200.0, width: float = 110.0) -> Rect2:
	return Rect2(field.end.x-width, center_y-height*0.5, width, height).intersection(field)

static func draw_zone(canvas: CanvasItem, font: Font, region: Rect2, title: String, clock: float, progress: float = 0.0) -> void:
	var ink := Color("#87eac0")
	canvas.draw_rect(region, Color(ink, 0.12 + progress*0.10))
	canvas.draw_rect(region.grow(-2.0), Color(ink, 0.80), false, 2.0)
	var x := region.get_center().x + sin(clock*2.8)*5.0
	for y in range(int(region.position.y+24), int(region.end.y-12), 46):
		for offset in [-9.0, 5.0]:
			var center := Vector2(x+offset, y)
			canvas.draw_polyline(PackedVector2Array([center+Vector2(-5,-7), center+Vector2(3,0), center+Vector2(-5,7)]), Color(ink,0.80), 2.0, true)
	var anchor := Vector2(region.position.x-225.0, region.get_center().y-15.0)
	canvas.draw_string_outline(font,anchor,title,HORIZONTAL_ALIGNMENT_RIGHT,210,19,5,Color("#101624"))
	canvas.draw_string(font,anchor,title,HORIZONTAL_ALIGNMENT_RIGHT,210,19,ink)
