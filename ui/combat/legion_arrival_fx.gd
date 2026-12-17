extends RefCounted

const VOID := Color("#100b21")
const EDGE := Color("#a15ae3")
const LIGHT := Color("#d5a8ff")
const SEGMENTS := 12

static func draw_rift(canvas: CanvasItem, portal: Vector2, age: float, opacity: float, phase: int, forward := Vector2.RIGHT, half := 90.0, void_ink:=VOID, edge_ink:=EDGE, light_ink:=LIGHT) -> void:
	canvas.draw_set_transform(portal,forward.angle())
	var opening := lerpf(0.18, 1.0, opacity)
	var center := Vector2.ZERO
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for index in range(SEGMENTS + 1):
		var t := float(index) / SEGMENTS
		var curve := sin(t * PI) * opening
		var sway := (sin(t * 8.2 + age * 6.7 + phase) * 5.0 + sin(t * 19.0 - age * 7.3) * 2.2) * curve
		var width := curve * (11.0 + sin(t * 15.0 - age * 5.0) * 3.2)
		var y := center.y + (t - 0.5) * (half*2.0+24.0) * opening
		left.append(Vector2(center.x + sway - width, y))
		right.append(Vector2(center.x + sway + width, y))
	var surface := left.duplicate()
	right.reverse()
	for index in range(1, right.size() - 1):
		surface.append(right[index])
	canvas.draw_polyline(left, Color(edge_ink, opacity * 0.23), 14.0, true)
	canvas.draw_colored_polygon(surface, Color(void_ink, opacity * 0.95))
	canvas.draw_polyline(right, Color(edge_ink, opacity * 0.56), 2.0, true)
	canvas.draw_polyline(left, Color(light_ink, opacity * 0.92), 2.2, true)
	for index in 12:
		var drift := fposmod(age * 1.6 + index * 0.211 + phase * 0.17, 1.0)
		var spread := sin(index * 4.09) * half * opening
		var ember := Vector2(12.0 + drift * (62.0 + (index % 3) * 8.0), spread - 13.0 * drift)
		var fade := sin(drift * PI) * opacity
		canvas.draw_circle(ember, 2.4 + drift * 3.0, Color(void_ink, fade * 0.26), true, -1.0, true)
		canvas.draw_line(ember, ember + Vector2(-6.0 * (1.0 - drift), 0.0), Color(edge_ink, fade * 0.64), 1.2, true)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
