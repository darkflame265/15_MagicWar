class_name ArcaneBeam
extends RefCounted

const EXTENSION := 0.05
const TICK_GAP := 0.08
const EPSILON := 0.00001
enum ImpactStyle { SUSTAIN, OPENING, PULSE, FINISHER }

const PULSE := 2
const HELIX := 3
const FINAL := 4
const HALF_WIDTHS := [0.0, 6.0, 11.0, 15.0, 23.0]
const DAMAGE_PER_TICK := [0.0, 11.0, 14.0, 17.0, 20.0]
const TICK_COUNTS := [0, 1, 2, 3, 5]

var origins := PackedVector2Array()
var impact_fx: Dictionary[int, Vector4] = {}
var chain_hits := PackedVector4Array()
var chain_profiles := PackedVector4Array()
var relay_arrivals := PackedVector2Array()
var relay_source := 0
var _relay_damage := 0.0
var _relay_arrived := false
var _chain_enabled := false
var _chain_used := PackedByteArray()
var _axes := PackedVector2Array()
var _lengths := PackedFloat32Array()
var _contacts := PackedByteArray()
var _ranges := PackedFloat32Array()
var _next_tick_at := PackedFloat64Array()
var _last_pulse_at := PackedFloat64Array()
var _last_impact_at := PackedFloat64Array()
var _ticks := PackedInt32Array()
var _rank := 0
var _started_at := 0.0
var _hit_bodies: Array[Dictionary] = [{}, {}, {}, {}, {}]
var _hit_walls: Array[Dictionary] = [{}, {}, {}, {}, {}]
var _strand := PackedVector2Array()
var _strand_colors := PackedColorArray()

func start(rank: int, caster: Vector2, target: Vector2, portals: PackedVector2Array, clock: float, reach: float, aims := PackedVector2Array(), chain := false) -> void:
	_rank = rank
	_started_at = clock
	relay_source = 0
	_relay_damage = 0.0
	_relay_arrived = false
	origins = portals.duplicate()
	_axes.resize(origins.size())
	for i in origins.size():
		_axes[i] = ArcaneVolley.axis(origins[i], aims[i] if i < aims.size() else target)
	var count := origins.size()
	_chain_enabled = chain
	_chain_used.resize(count if chain else 0)
	_chain_used.fill(0)
	_lengths.resize(count)
	_lengths.fill(0.0)
	_contacts.resize(count)
	_contacts.fill(0)
	_ranges.resize(count)
	_next_tick_at.resize(count)
	_next_tick_at.fill(clock)
	_last_pulse_at.resize(count)
	_last_pulse_at.fill(-INF)
	_last_impact_at.resize(count)
	_last_impact_at.fill(-INF)
	_ticks.resize(count)
	_ticks.fill(0)
	for i in count:
		_ranges[i] = ArcaneVolley.distance_to_range(caster, origins[i], _axes[i], reach)
	for hits in _hit_bodies:
		hits.clear()
	for hits in _hit_walls:
		hits.clear()

func start_relay(rank: int, origin: Vector2, target: Vector2, clock: float, damage: float, source_id: int) -> void:
	start(rank, origin, target, PackedVector2Array([origin]), clock, origin.distance_to(target))
	relay_source = source_id
	_relay_damage = damage / TICK_COUNTS[rank]

func advance(clock: float, battle: BattalionBattle, barriers: BarrierSystem, bullets: BulletField, multiplier: float, trace: Callable) -> void:
	impact_fx.clear()
	chain_hits.clear()
	chain_profiles.clear()
	relay_arrivals.clear()
	var relay := relay_source != 0
	var power: float = _relay_damage if relay else DAMAGE_PER_TICK[_rank] * multiplier
	var tick_limit: int = TICK_COUNTS[_rank]
	var alive := false
	for i in origins.size():
		var tick := _ticks[i]
		if clock + EPSILON < _next_tick_at[i]:
			alive = true
			continue
		if tick >= tick_limit:
			continue
		alive = true
		var extension := clampf((clock - _started_at) / EXTENSION, 0.0, 1.0) if tick == 0 else 1.0
		if extension <= EPSILON:
			continue
		var first_impact := bullets.impacts.size()
		var contact: Vector4 = trace.call(origins[i], _axes[i], _ranges[i] * extension, HALF_WIDTHS[_rank],
			power, battle, barriers, bullets, _hit_bodies[tick], _hit_walls[tick])
		_lengths[i] = contact.x
		_contacts[i] = int(contact.y)
		if tick == 0 and contact.y == 0.0 and extension < 1.0 - EPSILON:
			continue
		_ticks[i] += 1
		_next_tick_at[i] = clock + TICK_GAP if relay or tick == 0 else _next_tick_at[i] + TICK_GAP
		_last_pulse_at[i] = clock
		if bullets.impacts.size() > first_impact:
			_last_impact_at[i] = clock
			impact_fx[first_impact] = Vector4(contact.z, contact.w, impact_style(_rank, tick), _rank)
			var body := int(bullets.impacts[first_impact + 5])
			var point := Vector2(bullets.impacts[first_impact], bullets.impacts[first_impact + 1])
			if relay:
				if body < 0:
					_ticks[i] = tick_limit
				elif not _relay_arrived and body > 0:
					_relay_arrived = true
					relay_arrivals.append(point)
			elif _chain_enabled and _chain_used[i] == 0 and body > 0:
				_chain_used[i] = 1
				chain_hits.append(Vector4(point.x, point.y, body, power))
				chain_profiles.append(Vector4(_axes[i].x, _axes[i].y, _rank, 0.0))
	if not alive:
		origins.clear()

func draw(canvas: CanvasItem, clock: float, draw_portal: Callable, scale := 1.0) -> void:
	for i in origins.size():
		var pulse_age := clock - _last_pulse_at[i]
		var ending: bool = _ticks[i] == TICK_COUNTS[_rank]
		var fade := 1.0 - smoothstep(0.037, TICK_GAP, pulse_age) if ending else 1.0
		if fade <= 0.0:
			continue
		var age := clock - _started_at
		if _lengths[i] > EPSILON:
			_draw_ray(canvas, i, age, pulse_age, fade, ending, scale)
		if relay_source == 0:
			draw_portal.call(canvas, origins[i], _axes[i], _rank, fade, age, clock - _last_impact_at[i])

func _draw_ray(canvas: CanvasItem, index: int, age: float, pulse_age: float, fade: float, ending: bool, scale: float) -> void:
	var origin := origins[index]
	var axis := _axes[index]
	var length := _lengths[index]
	var tip := origin + axis * length
	var width: float = HALF_WIDTHS[_rank] * 2.0 * scale
	var pulse := 1.0 - smoothstep(0.0, 0.052, pulse_age)
	var core := Color("#fff5ff")
	var rim := Color("#ac69ff")
	var core_width := width * (0.13 + pulse * 0.11)
	match _rank:
		PULSE:
			core = Color("#fff0fb")
			rim = Color("#f074d9")
			core_width = width * (0.14 + pulse * 0.29)
		HELIX:
			rim = Color("#926dff")
		FINAL:
			var collapse := smoothstep(0.015, TICK_GAP, pulse_age) if ending else 0.0
			width *= lerpf(1.0, 0.24, collapse)
			core_width = width * (0.35 + pulse * (0.24 if ending else 0.13))
			core = Color("#fff7e4")
			rim = Color("#bd65ff")
	var bright := fade * (0.56 + pulse * 0.44)
	var extending := _ticks[index] == 0
	var contact := _contacts[index] != 0
	var soft_end := not extending and not contact
	var cap := minf(length, 40.0 if soft_end else clampf(width * 1.12, 24.0, 40.0))
	if contact:
		cap *= 0.63
	var tip_ink := Color(core, (0.92 if extending else 0.64) * fade) if extending or contact else Color(core, 0.0)
	_draw_taper(canvas, origin, axis, length, cap, width, Color(rim, fade * 0.21), Color(rim, 0.0), soft_end)
	_draw_taper(canvas, origin, axis, length, cap * (0.88 if soft_end else 1.0), maxf(2.0, width * 0.57),
		Color(rim.lightened(0.22), fade * (0.44 + pulse * 0.15)), Color(rim, 0.0), soft_end)
	_draw_taper(canvas, origin, axis, length, cap * (0.76 if soft_end else 1.0), maxf(1.5, core_width),
		Color(core, bright), tip_ink, soft_end)
	if extending:
		var nose := minf(cap * 1.3, length)
		_draw_taper(canvas, tip - axis * nose, axis, nose, nose, maxf(2.0, width * 0.33), Color(core, fade * 0.36), tip_ink)
	match _rank:
		PULSE:
			if pulse_age >= 0.0 and pulse_age < 0.062:
				var front := lerpf(0.15, 1.0, pulse_age / 0.062) * length
				var span := minf(front, minf(length * 0.35, 136.0))
				_draw_taper(canvas, origin + axis * (front - span), axis, span, minf(cap, span),
					maxf(2.0, width * 0.40), Color(core, bright * 0.68), Color(core, 0.0), soft_end)
		HELIX:
			_draw_helix(canvas, origin, axis, length, age, width, fade, cap)
		FINAL:
			var edge := axis.orthogonal() * width * 0.31
			var shoulder := tip - axis * cap
			var rail_ink := Color("#d8aeff", bright * 0.61)
			var rail_colors := PackedColorArray([rail_ink, rail_ink, Color(rail_ink, 0.0)])
			for side in [-edge, edge]:
				if length > cap:
					var rail_end: Vector2 = tip + side * 0.74 if soft_end else tip
					var rail := PackedVector2Array([origin + side, shoulder + side * 0.82, rail_end])
					canvas.draw_polyline_colors(rail, rail_colors, maxf(1.0, width * 0.038), true)

func _draw_taper(canvas: CanvasItem, origin: Vector2, axis: Vector2, length: float, cap: float,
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

func _draw_helix(canvas: CanvasItem, origin: Vector2, axis: Vector2, length: float, age: float, width: float, fade: float, cap: float) -> void:
	var pieces := clampi(ceili(length / 10.0), 2, 88)
	_strand.resize(pieces + 1)
	_strand_colors.resize(pieces + 1)
	var side := axis.orthogonal() * width * 0.44
	var far_ink := Color("#663cbe", fade * 0.39)
	var near_ink := Color("#f7d3ff", fade * 0.98)
	for strand in 2:
		for i in range(pieces + 1):
			var distance := length * i / pieces
			var phase := distance * TAU / 98.0 - age * 48.0 + strand * PI
			var end_fade := smoothstep(0.0, cap, length - distance)
			var taper := smoothstep(0.0, 24.0, distance) * end_fade
			_strand[i] = origin + axis * distance + side * sin(phase) * taper
			var ink := far_ink.lerp(near_ink, smoothstep(-0.22, 0.9, cos(phase)))
			_strand_colors[i] = Color(ink, ink.a * end_fade)
		canvas.draw_polyline_colors(_strand, _strand_colors, maxf(1.5, width * 0.087), true)

static func impact_style(rank: int, tick: int) -> ImpactStyle:
	if rank == FINAL and tick == TICK_COUNTS[rank] - 1:
		return ImpactStyle.FINISHER
	if tick == 0:
		return ImpactStyle.OPENING
	return ImpactStyle.PULSE if rank == PULSE else ImpactStyle.SUSTAIN
