extends RefCounted

const VOID := Color("#100b21")
const EDGE := Color("#a15ae3")
const LIGHT := Color("#d5a8ff")
const SEGMENTS := 12

static func draw_rift(canvas: CanvasItem, portal: Vector2, age: float, opacity: float, phase: int) -> void:
	var opening := lerpf(0.18, 1.0, opacity)
	var center := portal + Vector2(0.0, -14.0)
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for index in range(SEGMENTS + 1):
		var t := float(index) / SEGMENTS
		var curve := sin(t * PI) * opening
		var sway := (sin(t * 8.2 + age * 6.7 + phase) * 5.0 + sin(t * 19.0 - age * 7.3) * 2.2) * curve
		var width := curve * (11.0 + sin(t * 15.0 - age * 5.0) * 3.2)
		var y := center.y + (t - 0.5) * 165.0 * opening
		left.append(Vector2(center.x + sway - width, y))
		right.append(Vector2(center.x + sway + width, y))
	var surface := left.duplicate()
	right.reverse()
	for index in range(1, right.size() - 1):
		surface.append(right[index])
	canvas.draw_polyline(left, Color(EDGE, opacity * 0.23), 14.0, true)
	canvas.draw_colored_polygon(surface, Color(VOID, opacity * 0.95))
	canvas.draw_polyline(right, Color(EDGE, opacity * 0.56), 2.0, true)
	canvas.draw_polyline(left, Color(LIGHT, opacity * 0.92), 2.2, true)
	for index in 12:
		var drift := fposmod(age * 1.6 + index * 0.211 + phase * 0.17, 1.0)
		var spread := sin(index * 4.09) * 67.0 * opening
		var ember := portal + Vector2(12.0 + drift * (62.0 + (index % 3) * 8.0), spread - 13.0 * drift)
		var fade := sin(drift * PI) * opacity
		canvas.draw_circle(ember, 2.4 + drift * 3.0, Color(VOID, fade * 0.26), true, -1.0, true)
		canvas.draw_line(ember, ember + Vector2(-6.0 * (1.0 - drift), 0.0), Color(EDGE, fade * 0.64), 1.2, true)

# A compact local exit for the actual safe landing. The same purple rift
# palette and a short connecting trace make distant fallback lanes read as
# portal materialization rather than unrelated units suddenly appearing.
# No body displacement, altered hitbox or extra simulation delay.
static func draw_exit(canvas, source: Vector2, landing: Vector2, radius: float, progress: float) -> void:
	if progress<0.0 or progress>=1.0:return
	var fade:=1.0-smoothstep(0.0,1.0,progress)
	var foot:=landing+Vector2(0,10.0)
	var center:=foot-Vector2(0,maxf(15.0,radius))
	var half_height:=maxf(23.0,radius*1.5)*lerpf(1.0,0.38,progress)
	var half_width:=maxf(7.0,radius*0.48)*lerpf(1.0,0.18,progress)
	var shape:=PackedVector2Array([center+Vector2(0,-half_height),center+Vector2(-half_width,-half_height*0.3),
		center+Vector2(-half_width*0.8,half_height*0.55),center+Vector2(0,half_height),
		center+Vector2(half_width,half_height*0.3),center+Vector2(half_width*0.65,-half_height*0.6)])
	var seam:=shape.duplicate()
	seam.append(shape[0])
	if source.distance_squared_to(landing)>24.0*24.0:
		var start:=source+Vector2(0,-14)
		var end:=center
		var bend:=start.lerp(end,0.5)+Vector2(0,-18.0)
		canvas.draw_polyline(PackedVector2Array([start,bend,end]),Color(EDGE,fade*0.38),2.0,true)
	canvas.draw_colored_polygon(shape,Color(VOID,fade*0.82))
	canvas.draw_polyline(seam,Color(LIGHT,fade*0.9),2.2,true)
