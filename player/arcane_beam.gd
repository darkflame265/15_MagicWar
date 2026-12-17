class_name ArcaneBeam
extends RefCounted

const BeamVisual = preload("res://combat/beam_visual.gd")
const EXTENSION := 0.05
const TICK_GAP := 0.08
const EPSILON := 0.00001
const RELAY_FLASH_LIFE := 0.18
const RELAY_CORE := Color("#cdeaff")
const RELAY_INK := Color("#8cc9f6")
const RELAY_GLOW := Color("#6253bd")
const RELAY_FLASH_CORE := Color("#f1fbff")
enum ImpactStyle { SUSTAIN, OPENING, PULSE, FINISHER }

const PULSE := 2
const HELIX := 3
const FINAL := 4
const FINAL_GLOW_WIDTH := 30.0
const FINAL_RETRACTION_TIME := 0.10
const FINAL_CORE := Color("#fff3d5")
const FINAL_FLASH_CORE := Color("#fff9ef")
const HALF_WIDTHS := [0.0, 6.0, 11.0, 15.0, 23.0]
const DAMAGE_PER_TICK := [0.0, 2.0, 3.0, 4.0, 5.0]
const TICK_COUNTS := [0, 1, 2, 3, 5]

var origins := PackedVector2Array()
var _hidden_portals := PackedByteArray()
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
var _shield_contacts := PackedByteArray()
var _final_target_contacts := PackedByteArray()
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
	_hidden_portals.resize(origins.size())
	for i in origins.size():
		_hidden_portals[i] = int(origins[i].is_equal_approx(caster))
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
	_shield_contacts.resize(count)
	_shield_contacts.fill(0)
	_final_target_contacts.resize(count if rank == FINAL else 0)
	_final_target_contacts.fill(0)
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

# Presentation-only samples emitted by the native combat owner.
func present_native(length: float, pulses: int, target_contact: bool, clock: float) -> void:
	_lengths[0] = length
	if _rank == FINAL:
		_final_target_contacts[0] = int(target_contact)
	if pulses != _ticks[0]:
		_ticks[0] = pulses
		_last_pulse_at[0] = clock
		if target_contact:
			_last_impact_at[0] = clock

func set_native_portal_hidden(hidden: bool) -> void:
	_hidden_portals[0] = int(hidden)

func start_relay(rank: int, origin: Vector2, target: Vector2, clock: float, damage: float, source_id: int) -> void:
	start(rank, origin, target, PackedVector2Array([origin]), clock, origin.distance_to(target))
	relay_source = source_id
	_relay_damage = maxf(1.0, roundf(damage))

func advance(clock: float, battle: BattalionBattle, barriers: BarrierSystem, bullets: BulletField, multiplier: float, trace: Callable, refresh: Callable=Callable(), refresh_active:=true) -> void:
	impact_fx.clear()
	chain_hits.clear()
	chain_profiles.clear()
	relay_arrivals.clear()
	var relay := relay_source != 0
	var power: float = _relay_damage if relay else DAMAGE_PER_TICK[_rank] + multiplier
	var tick_limit: int = TICK_COUNTS[_rank]
	var alive := false
	for i in origins.size():
		var tick := _ticks[i]
		if clock + EPSILON < _next_tick_at[i]:
			if tick<tick_limit and refresh.is_valid() and (refresh_active or _shield_contacts[i]!=0):
				var live: Vector4=refresh.call(origins[i],_axes[i],_ranges[i],HALF_WIDTHS[_rank],battle,barriers)
				if live.y==-2 or _shield_contacts[i]!=0:
					_lengths[i]=live.x
					_contacts[i]=int(live.y!=0)
					_shield_contacts[i]=int(live.y==-2)
					if _rank==FINAL:_final_target_contacts[i]=int(live.y>0)
			alive = true
			continue
		if tick >= tick_limit:
			if _ends_on_target(i) and clock < _last_pulse_at[i] + FINAL_RETRACTION_TIME:
				alive = true
			continue
		alive = true
		var extension := clampf((clock - _started_at) / EXTENSION, 0.0, 1.0) if tick == 0 else 1.0
		if extension <= EPSILON:
			continue
		var first_impact := bullets.impacts.size()
		var contact: Vector4 = trace.call(origins[i], _axes[i], _ranges[i] * extension, HALF_WIDTHS[_rank],
			power, battle, barriers, bullets, _hit_bodies[tick], _hit_walls[tick])
		# The trace reports the body index, 0 for a miss, or -1 for a blocked ray.
		var contact_body := int(contact.y)
		_lengths[i] = contact.x
		_contacts[i] = int(contact_body != 0)
		_shield_contacts[i]=int(contact_body==-2)
		if _rank == FINAL:
			_final_target_contacts[i] = int(contact_body > 0)
		if tick == 0 and contact_body == 0 and extension < 1.0 - EPSILON:
			continue
		_ticks[i] += 1
		_next_tick_at[i] = clock + TICK_GAP if relay or tick == 0 else _next_tick_at[i] + TICK_GAP
		_last_pulse_at[i] = clock
		if bullets.impacts.size() > first_impact:
			_last_impact_at[i] = clock
			# A negative rank selects the relay impact palette while keeping the tick style.
			impact_fx[first_impact] = Vector4(contact.z, contact.w, impact_style(_rank, tick), -_rank if relay else _rank)
			var body := int(bullets.impacts[first_impact + 5])
			var point := Vector2(bullets.impacts[first_impact], bullets.impacts[first_impact + 1])
			if relay:
				if body < 0:
					_ticks[i] = tick_limit
				elif not _relay_arrived and body > 0:
					_relay_arrived = true
					relay_arrivals.append(point)
		if _chain_enabled and _chain_used[i] == 0 and contact_body > 0:
			# Each ray can relay even when another ray already applied this damage tick.
			_chain_used[i] = 1
			var point := origins[i] + _axes[i] * contact.x
			chain_hits.append(Vector4(point.x, point.y, contact_body, power))
			chain_profiles.append(Vector4(_axes[i].x, _axes[i].y, _rank, 0.0))
	if not alive:
		origins.clear()

func threat_to(center: Vector2, radius: float, clock: float, battle: BattalionBattle, barriers: BarrierSystem, preview: Callable) -> bool:
	for i in origins.size():
		if _ticks[i]>=TICK_COUNTS[_rank]:continue
		if _next_tick_at[i]>clock+0.08:continue
		var end:=origins[i]+_axes[i]*_ranges[i]
		var t:=PlayerShield.beam_contact(origins[i],end,center,radius,HALF_WIDTHS[_rank])
		if t==INF:continue
		var excluded:=battle.collision_ids.find(relay_source) if relay_source!=0 else -1
		var ray: Vector4=preview.call(origins[i],_axes[i],_ranges[i],HALF_WIDTHS[_rank],battle,barriers,excluded)
		# Body traces use the native projectile-expanded hit boundary.
		# An actual first hit on the boss is a threat even if that boundary
		# is slightly earlier than the geometric centreline intersection.
		if ray.y==-2 or (battle.boss_body>=0 and int(ray.y)==battle.boss_body) or ray.x+0.01>=t*_ranges[i]:return true
	return false

func draw(canvas: CanvasItem, clock: float, draw_portal: Callable, scale := 1.0) -> void:
	for i in origins.size():
		var pulse_age := clock - _last_pulse_at[i]
		var ending: bool = _ticks[i] == TICK_COUNTS[_rank]
		var retracting := ending and _ends_on_target(i)
		var fade_end := FINAL_RETRACTION_TIME if retracting else TICK_GAP
		var fade := 1.0 - smoothstep(0.037, fade_end, pulse_age) if ending else 1.0
		if fade <= 0.0:
			continue
		var age := clock - _started_at
		if _lengths[i] > EPSILON:
			_draw_ray(canvas, i, age, pulse_age, fade, ending, scale)
		if relay_source == 0 and _hidden_portals[i] == 0:
			var portal_fade := fade * (1.0 - smoothstep(0.0, 0.052, pulse_age)) if retracting else fade
			if portal_fade > 0.0:
				draw_portal.call(canvas, origins[i], _axes[i], _rank, portal_fade, age, clock - _last_impact_at[i])

func _ends_on_target(index: int) -> bool:
	return _rank == FINAL and _final_target_contacts[index] != 0

func _retracted_distance(index: int, pulse_age: float, ending: bool) -> float:
	if ending and _ends_on_target(index):
		return _lengths[index] * smoothstep(0.0, FINAL_RETRACTION_TIME, pulse_age)
	return 0.0

func _draw_ray(canvas: CanvasItem, index: int, age: float, pulse_age: float, fade: float, ending: bool, scale: float) -> void:
	var axis := _axes[index]
	var retracted := _retracted_distance(index, pulse_age, ending)
	var origin := origins[index] + axis * retracted
	var length := _lengths[index] - retracted
	if length <= EPSILON:
		return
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
			var collapse := 1.0
			if ending:
				collapse = lerpf(1.0, 0.72, smoothstep(0.0, FINAL_RETRACTION_TIME, pulse_age)) if _ends_on_target(index) \
					else 1.0 - smoothstep(0.020, TICK_GAP, pulse_age)
			width = FINAL_GLOW_WIDTH * scale * collapse
			pulse = 1.0 - smoothstep(0.0, 0.070, age)
			core_width = (7.0 + pulse * 2.5) * scale * collapse
			core = FINAL_CORE
			rim = Color("#ac71ed")
	var relay := relay_source != 0
	var middle := rim.lightened(0.22)
	if relay:
		core = RELAY_CORE
		middle = RELAY_INK
		rim = RELAY_GLOW
		fade *= 0.87
	var bright := fade * (0.56 + pulse * 0.44)
	var extending := _ticks[index] == 0
	var contact := _contacts[index] != 0
	var soft_end := not extending and not contact
	var cap := minf(length, 40.0 if soft_end else clampf(width * 1.12, 24.0, 40.0))
	if contact:
		cap *= 0.63
	var tip_ink := Color(core, (0.92 if extending else 0.64) * fade) if extending or contact else Color(core, 0.0)
	var glow_alpha := 0.12 if _rank == FINAL else 0.21
	var middle_alpha := 0.23 if _rank == FINAL else 0.44
	BeamVisual.draw_taper(canvas, origin, axis, length, cap, width, Color(rim, fade * glow_alpha), Color(rim, 0.0), soft_end)
	BeamVisual.draw_taper(canvas, origin, axis, length, cap * (0.88 if soft_end else 1.0), maxf(2.0, width * 0.57),
		Color(middle, fade * (middle_alpha + pulse * 0.15)), Color(middle if relay else rim, 0.0), soft_end)
	BeamVisual.draw_taper(canvas, origin, axis, length, cap * (0.76 if soft_end else 1.0), maxf(1.5, core_width),
		Color(core, bright), tip_ink, soft_end)
	if extending:
		var nose := minf(cap * 1.3, length)
		var front_glow := 0.68 if _rank == FINAL else 0.36
		BeamVisual.draw_taper(canvas, tip - axis * nose, axis, nose, nose, maxf(2.0, width * 0.33), Color(core, fade * front_glow), tip_ink)
	if _shield_contacts[index]!=0:
		canvas.draw_circle(tip,maxf(3.0,width*0.24),Color(core,fade*0.62),true,-1,true)
		canvas.draw_arc(tip,maxf(5.0,width*0.4),0,TAU,16,Color(rim,fade*0.8),1.5,true)
	match _rank:
		PULSE:
			if pulse_age >= 0.0 and pulse_age < 0.062:
				var front := lerpf(0.15, 1.0, pulse_age / 0.062) * length
				var span := minf(front, minf(length * 0.35, 136.0))
				BeamVisual.draw_taper(canvas, origin + axis * (front - span), axis, span, minf(cap, span),
					maxf(2.0, width * 0.40), Color(core, bright * 0.68), Color(core, 0.0), soft_end)
		HELIX:
			_draw_helix(canvas, origin, axis, length, age, width, fade, cap)

func _draw_helix(canvas: CanvasItem, origin: Vector2, axis: Vector2, length: float, age: float, width: float, fade: float, cap: float) -> void:
	var pieces := clampi(ceili(length / 10.0), 2, 88)
	_strand.resize(pieces + 1)
	_strand_colors.resize(pieces + 1)
	var side := axis.orthogonal() * width * 0.44
	var relay := relay_source != 0
	var far_ink := Color(RELAY_GLOW if relay else Color("#663cbe"), fade * 0.39)
	var near_ink := Color(RELAY_INK if relay else Color("#f7d3ff"), fade * 0.98)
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
