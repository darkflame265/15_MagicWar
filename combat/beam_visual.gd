extends RefCounted
const EPSILON := 0.00001
const EXTENSION := 0.05
const FADE_TIME := 0.12

static func draw_taper(canvas: CanvasItem, origin: Vector2, axis: Vector2, length: float, cap: float,
		width: float, ink: Color, tip_ink: Color, soft_end := false) -> void:
	var shoulder := origin + axis * (length - cap)
	if length > cap + EPSILON:
		canvas.draw_line(origin, shoulder, ink, width, true)
	var tip := origin + axis * length
	var side := axis.orthogonal() * width * 0.5
	var midpoint := shoulder.lerp(tip, 0.56)
	if soft_end:
		var mid_side := side * 0.92
		var tip_side := side * 0.82
		var dim := Color(ink, ink.a * 0.31)
		var polygon := PackedVector2Array([shoulder + side, midpoint + mid_side, tip + tip_side,
			tip - tip_side, midpoint - mid_side, shoulder - side])
		canvas.draw_polygon(polygon, PackedColorArray([ink, dim, tip_ink, tip_ink, dim, ink]))
		return
	var mid_edge := side * 0.57
	var mid_ink := ink.lerp(tip_ink, 0.46)
	var polygon := PackedVector2Array([shoulder + side, midpoint + mid_edge, tip, midpoint - mid_edge, shoulder - side])
	canvas.draw_polygon(polygon, PackedColorArray([ink, mid_ink, tip_ink, mid_ink, ink]))

# Shared tapered ray primitives; boss palette and timing are independent of damage.
static func draw_boss(canvas: CanvasItem, origin: Vector2, tip: Vector2, width: float, age: float, opacity: float, blocked: bool = false, awakened := false, palette := Color.TRANSPARENT) -> void:
	var length := origin.distance_to(tip)
	if length <= EPSILON or opacity <= 0.0:
		return
	var axis := origin.direction_to(tip)
	var cap := minf(length,36.0)
	var pulse := 1.0-smoothstep(0.0,0.10,age)
	var gold := palette if palette.a>0.0 else (Color("#e54b65") if awakened else Color("#e4a04e"))
	var core := gold.lerp(Color.WHITE,0.85)
	draw_taper(canvas,origin,axis,length,cap,width,Color(gold,opacity*0.25),Color(gold,0),not blocked)
	draw_taper(canvas,origin,axis,length,cap,width*0.58,Color(gold.lerp(Color.WHITE,0.20),opacity*0.66),Color(gold,0),not blocked)
	draw_taper(canvas,origin,axis,length,cap,width*(0.18+pulse*0.10),Color(core,opacity),Color(core,opacity if blocked else 0.0),not blocked)
	# Both authored strands share the same sampled axis and taper envelope.
	# Keep their independent phase, colors, vertex order and AA draw order.
	var pieces := clampi(ceili(length/14.0),2,88)
	var first := PackedVector2Array()
	var second := PackedVector2Array()
	first.resize(pieces+1)
	second.resize(pieces+1)
	var normal := axis.orthogonal()
	var age_phase := age*65.0
	for i in range(pieces+1):
		var distance := length*i/pieces
		var phase := distance*TAU/110.0-age_phase
		var envelope := smoothstep(0.0,24.0,distance)*smoothstep(0.0,cap,length-distance)
		var center := origin+axis*distance
		first[i]=center+normal*sin(phase)*width*0.37*envelope
		second[i]=center+normal*sin(phase+PI)*width*0.37*envelope
	var strand_ink := gold.lerp(Color.WHITE,0.65)
	canvas.draw_polyline(first,Color(strand_ink,opacity*0.75),1.8,true)
	canvas.draw_polyline(second,Color(strand_ink,opacity*0.35),1.8,true)
	# Directional energy streaks travel down the already reached portion.
	var streak_ink := Color(core,opacity*0.45)
	for i in 12:
		var distance := fposmod(age*2400.0+i*length/12.0,length)
		var side := normal*sin(i*2.4)*width*0.37
		canvas.draw_line(origin+axis*maxf(0.0,distance-35.0)+side,origin+axis*distance+side,streak_ink,1.3,true)
	canvas.draw_circle(origin, width*(0.22+pulse*0.2),Color(core,opacity*0.85),true,-1,true)
	if blocked:
		canvas.draw_circle(tip,width*0.33,Color(gold,opacity*0.35),true,-1,true)
		canvas.draw_arc(tip,width*0.45,0,TAU,32,Color(core,opacity*0.85),2,true)
