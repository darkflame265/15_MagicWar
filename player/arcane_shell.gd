class_name ArcaneShell
extends RefCounted

const FIRST_KIND := 11
const CHAIN_KIND := 15
const RELAY_KIND := 19
const FINAL := 4
const SPEED := 760.0
const DIRECT := [0.0, 1.0, 1.0, 2.0, 2.0]
const SPLASH := [0.0, 1.0, 1.0, 1.0, 1.0]
const RADII := [0.0, 44.0, 58.0, 72.0, 84.0]
const EXTRA_TARGETS := [0, 1, 2, 2, 2]
const ECHO_DELAY := 0.18
const ECHO_DAMAGE := 1.0
const ECHO_TARGETS := 2
const FX_LIVES := [0.0, 0.17, 0.22, 0.25, 0.24]
const ECHO_LIFE := 0.21
const ECHO_STYLE := 8
const FX_LIMIT := 48

class Echo:
	var point: Vector2
	var due: float
	var scale: float
	var direct_id: int

var echoes: Array[Echo] = []
var _native_echoes: Array[Echo] = []
var _fx := PackedVector4Array()
var _styles := PackedByteArray()
var _cursor := 0
var _last_fx_clock := -INF

func clear() -> void:
	echoes.clear()
	_native_echoes.clear()
	_fx.clear()
	_styles.clear()
	_cursor = 0
	_last_fx_clock = -INF

static func rank_of(kind: int) -> int:
	return (kind - FIRST_KIND) % FINAL + 1

static func spawn(field: BulletField, rank: int, origin: Vector2, direction: Vector2, power: float,
		life: float, kind_start: int, clock: float, target: CombatTarget = null, exclude_id := 0,
		speed := SPEED, range_circle := Vector3.ZERO) -> void:
	var kind := kind_start + rank - 1
	if target == null:
		field.spawn(origin, direction * speed, 0, power, life, kind, true, range_circle)
	else:
		field.spawn_guided(origin, direction * speed, 0, power, life, kind, target, clock, kind_start != RELAY_KIND, exclude_id, true, range_circle)

func flash(point: Vector2, rank: int, clock: float, echo := false) -> void:
	var style := rank | (ECHO_STYLE if echo else 0)
	if _fx.size() < FX_LIMIT:
		_fx.append(Vector4(point.x, point.y, RADII[rank], clock))
		_styles.append(style)
	else:
		_fx[_cursor] = Vector4(point.x, point.y, RADII[rank], clock)
		_styles[_cursor] = style
		_cursor = (_cursor + 1) % FX_LIMIT
	_last_fx_clock=maxf(_last_fx_clock,Vector4(0,0,0,clock).w)

# Presentation only: the native core schedules and applies the echo damage.
func present_native_flash(point: Vector2, rank: int, clock: float, echo: bool) -> void:
	flash(point,rank,clock,echo)
	if rank==FINAL and not echo:
		var signal_echo := Echo.new()
		signal_echo.point=point
		signal_echo.due=clock+ECHO_DELAY
		_native_echoes.append(signal_echo)

func expire_native_echoes(clock: float) -> void:
	for i in range(_native_echoes.size()-1,-1,-1):
		if clock>=_native_echoes[i].due:
			_native_echoes.remove_at(i)

func clear_native_echoes() -> void:
	_native_echoes.clear()

func may_draw(clock: float) -> bool:
	return clock-_last_fx_clock<.25 or not echoes.is_empty() or not _native_echoes.is_empty()

func draw(canvas: CanvasItem, clock: float, view: Rect2) -> void:
	for i in _fx.size():
		var burst := _fx[i]
		var point := Vector2(burst.x, burst.y)
		var echo := (_styles[i] & ECHO_STYLE) != 0
		var rank := _styles[i] & (ECHO_STYLE - 1)
		var age := (clock - burst.w) / (ECHO_LIFE if echo else float(FX_LIVES[rank]))
		if age >= 0.0 and age < 1.0 and view.has_point(point):
			_draw_blast(canvas, point, burst.z, rank, age, echo)
	_draw_echo_signals(canvas,clock,view,echoes)
	_draw_echo_signals(canvas,clock,view,_native_echoes)

func _draw_echo_signals(canvas: CanvasItem, clock: float, view: Rect2, signals: Array[Echo]) -> void:
	for signal_echo in signals:
		var remaining := (signal_echo.due - clock) / ECHO_DELAY
		if remaining > 0.0 and remaining <= 1.0 and view.has_point(signal_echo.point):
			var radius := lerpf(5.0, 15.0, remaining)
			var phase := (1.0 - remaining) * 4.2
			canvas.draw_circle(signal_echo.point, radius * 0.62, Color("#a96cf97a"), true, -1.0, true)
			canvas.draw_arc(signal_echo.point, radius, phase, phase + TAU * 0.83, 18, Color("#d3a7ff"), 2.3, true)
			canvas.draw_circle(signal_echo.point, radius * 0.31 + 1.4, Color("#f8e6ff"), true, -1.0, true)

func _draw_blast(canvas: CanvasItem, point: Vector2, reach: float, rank: int, age: float, echo: bool) -> void:
	var fade := 1.0 - age
	var radius := reach * lerpf(0.18, 1.0, 1.0 - fade * fade)
	if echo:
		var violet := Color("#bd86ff")
		canvas.draw_arc(point, radius, 0, TAU, 28, Color(violet, fade * 0.85), 3.0, true)
		canvas.draw_arc(point, radius * 0.73, age * 2.6, age * 2.6 + TAU * 0.73, 22, Color("#fff0ff", fade * 0.7), 1.8, true)
		_draw_blast_core(canvas, point, 13.0, age, Color("#fae7ff"))
		return
	match rank:
		1:
			canvas.draw_arc(point, radius, 0, TAU, 24, Color("#ffc465", fade), 2.4, true)
			_draw_blast_core(canvas, point, 10.0, age, Color("#fff1cd"))
		2:
			var ember := Color("#ff9051", fade)
			for i in 5:
				var angle := i * TAU / 5.0 + age * 0.3
				var axis := Vector2.from_angle(angle)
				canvas.draw_arc(point, radius, angle - 0.41, angle + 0.41, 7, ember, 3.0, true)
				canvas.draw_line(point + axis * radius * 0.62, point + axis * minf(reach, radius * 1.12), ember, 2.0, true)
			_draw_blast_core(canvas, point, 14.0, age, Color("#fff1d1"))
		3:
			var violet := Color("#be60ec")
			canvas.draw_circle(point, radius * 0.88, Color(violet, fade * 0.09), true, -1.0, true)
			canvas.draw_arc(point, radius, 0, TAU, 28, Color(violet, fade * 0.40), 8.0, true)
			for i in 3:
				var angle := i * TAU / 3.0 - age * 1.1
				canvas.draw_arc(point, radius * 0.91, angle, angle + 1.53, 11, Color("#f1b8ff", fade * 0.9), 2.5, true)
			_draw_blast_core(canvas, point, 16.0, age, Color("#fff0ff"))
		_:
			var gold := Color("#ffe2a2")
			canvas.draw_circle(point, radius * 0.86, Color(gold, fade * 0.07), true, -1.0, true)
			canvas.draw_arc(point, radius, 0, TAU, 28, Color(gold, fade * 0.79), 4.5, true)
			for i in 4:
				var axis := Vector2.from_angle(i * PI * 0.5 + 0.38)
				canvas.draw_line(point + axis * radius * 0.68, point + axis * radius, Color("#fff3d8", fade * 0.8), 2.1, true)
			_draw_blast_core(canvas, point, 17.0, age, Color("#fff7e7"))

func _draw_blast_core(canvas: CanvasItem, point: Vector2, radius: float, age: float, ink: Color) -> void:
	var fade := 1.0 - smoothstep(0.0, 0.39, age)
	if fade > 0.0:
		canvas.draw_circle(point, radius * fade * 1.65, Color(ink, fade * 0.24), true, -1.0, true)
		canvas.draw_circle(point, radius * fade, Color(ink, fade), true, -1.0, true)
