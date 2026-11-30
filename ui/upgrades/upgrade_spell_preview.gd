class_name UpgradeSpellPreview
extends Node2D

const SIZE := Vector2i(640, 300)
const BOUNDS := Rect2(Vector2.ZERO, Vector2(SIZE))
const CONSTELLATION_SCALE := Vector2(0.78, 0.51)
const CASTER := Vector2(258, 147)
const TARGET := Vector2(572, 146)
const CHAIN_TARGET := Vector2(498, 221)
const DEMO_BOLT_SPEED := 650.0
const TRACKING_CURSOR := Vector2(563, 89)
const TARGET_MARKER := [Vector2(0, -17), Vector2(17, 0), Vector2(0, 17), Vector2(-17, 0), Vector2(0, -17)]
const NO_TARGETS := [Vector2(-2000, -2000), Vector2(-2000, -2000)]

var rank := -1
var beam_rank := 0
var _tracking := false
var _ricochet := false
var _chain_fx := ArcaneVolleyFx.ChainFx.new()
var _chain_target := CombatTarget.new()
var _demo_target := CombatTarget.new()
var _beam := ArcaneBeamField.new()
var _demo_fx := CombatEffects.new()
var _preview_contact_at := -INF
var _clock := 0.0
var _fire_at := 0.16
var _volley := ArcaneVolley.new()
var _fx := ArcaneVolleyFx.new()
var _bullets := BulletField.new()
var _barriers := BarrierSystem.new()
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_demo_target.team = 1
	_demo_target.hp = 1.0
	_demo_target.position = TARGET
	_chain_target.team = 1
	_chain_target.hp = 1.0
	_chain_target.position = CHAIN_TARGET
	add_child(_bullets)

func set_configuration(next_rank: int, next_beam_rank: int, tracking := false, ricochet := false) -> void:
	if rank == next_rank and beam_rank == next_beam_rank and _tracking == tracking and _ricochet == ricochet:
		return
	rank = next_rank
	beam_rank = next_beam_rank
	_tracking = tracking
	_ricochet = ricochet
	_chain_fx.clear()
	_beam.clear()
	_demo_fx.reset(CASTER)
	_preview_contact_at = -INF
	_volley = ArcaneVolley.new()
	_volley.rank = next_rank
	_volley.beam_rank = next_beam_rank
	_volley.auto_tracking = tracking
	_rng.seed = 7302
	_clock = 0.0
	_fire_at = 0.16
	_fx.clear()
	_bullets.clear()

func advance(delta: float) -> void:
	_clock += delta
	_barriers.clock = _clock
	var aim := _aim()
	if rank == ArcaneVolley.CONSTELLATION:
		_volley.fill_constellation(_clock, _rng, _fire_at)
		while not _volley.pending.is_empty() and _volley.pending[0].fire_at <= _clock:
			var portal: ArcaneVolley.Portal = _volley.pending.pop_front()
			var offset := ArcaneVolley.world_offset(ArcaneVolley.axis(CASTER, aim), portal.offset * CONSTELLATION_SCALE)
			_emit(PackedVector2Array([CASTER + offset]))
	else:
		var radius := BarrierSystem.REACH * 0.70
		_volley.reserve_regular(_clock, _fire_at, radius, _rng)
		if _clock + ArcaneVolley.TIME_EPSILON >= _volley.regular_at:
			_fire_at = _volley.regular_at + ArcaneVolley.regular_interval(rank)
			_emit(_volley.take_regular(CASTER, aim, radius, _rng))
	if beam_rank > 0:
		_bullets.impacts.clear()
		_beam.advance(_clock, null, _barriers, _bullets, 1.0, _trace_demo_beam)
		for index in _beam.impact_fx:
			var impact: Vector4 = _beam.impact_fx[index]
			var point := Vector2(_bullets.impacts[index], _bullets.impacts[index + 1])
			var axis := Vector2(_bullets.impacts[index + 2], _bullets.impacts[index + 3])
			_demo_fx.emit_beam_impact(point, axis, Vector2.ZERO, int(impact.z), int(impact.w), _clock)
			if int(_bullets.impacts[index + 5]) == 1:
				_preview_contact_at = _clock
		for point in _beam.relay_arrivals:
			_chain_fx.arrive(point, _clock)
		for index in _beam.chain_hits.size():
			var hit: Vector4 = _beam.chain_hits[index]
			var profile: Vector4 = _beam.chain_profiles[index]
			var point := Vector2(hit.x, hit.y)
			var aim_next := CHAIN_TARGET if int(hit.z) == 1 else TARGET
			_beam.fire_relay(int(profile.z), point, aim_next, _clock, hit.w * BattleWeapons.CHAIN_DAMAGE_FACTOR, int(hit.z))
			_chain_fx.depart(point, Vector2(profile.x, profile.y), point.direction_to(aim_next), _clock)
	elif _tracking or _ricochet:
		var bodies := PackedVector2Array([Vector2(-2000, -2000), TARGET])
		var units := PackedVector4Array([Vector4.ZERO, Vector4(1, 0, 0, 0)])
		var body_ids := PackedInt64Array([0, _demo_target.get_instance_id()])
		if _ricochet:
			bodies.append(CHAIN_TARGET)
			units.append(Vector4(1, 0, 0, 0))
			body_ids.append(_chain_target.get_instance_id())
		_bullets.advance(delta, _barriers, bodies, false, units, BOUNDS.grow(15.0), BOUNDS,
			PackedFloat32Array(), null, Vector2.ZERO, Callable(), body_ids)
		if _bullets.damage_by_body[1] > 0.0:
			_preview_contact_at = _clock
		_chain_fx.record_bolts(_bullets, _clock)
		for index in _bullets.chain_hits.size():
			var hit: Vector4 = _bullets.chain_hits[index]
			var incoming: Vector2 = _bullets.chain_velocities[index]
			var point := Vector2(hit.x, hit.y)
			var target := _chain_target if int(hit.z) == 1 else _demo_target
			var axis := point.direction_to(target.position)
			_bullets.spawn_guided(point, axis * incoming.length(), 0, 1.0, 0.40, BattleWeapons.CHAIN_FOLLOWUP_BOLT,
				target, _clock, false, body_ids[int(hit.z)])
			_chain_fx.depart(point, incoming.normalized(), axis, _clock)
	else:
		_bullets.advance(delta, _barriers, PackedVector2Array(NO_TARGETS), false, PackedVector4Array(), BOUNDS.grow(15.0))
	queue_redraw()

func _trace_demo_beam(origin: Vector2, axis: Vector2, reach: float, half_width: float, _damage: float,
		_battle: BattalionBattle, _barrier_system: BarrierSystem, field: BulletField, hit_bodies: Dictionary, _hit_walls: Dictionary,
		next_damage: Dictionary[int, float], clock: float, excluded := -1) -> Vector4:
	var contact := INF
	var tip := origin + axis * reach
	var id := -1
	var targets := PackedVector2Array([TARGET, CHAIN_TARGET]) if _ricochet else PackedVector2Array([TARGET])
	for i in targets.size():
		if i + 1 == excluded:
			continue
		var hit := BulletSimulation.body_contact(origin, tip, targets[i], 12.0 + half_width - 3.5)
		if hit < contact:
			contact = hit
			id = i + 1
	if id < 0:
		return Vector4(reach, 0, 0, 0)
	if not hit_bodies.has(id):
		hit_bodies[id] = true
		if clock + ArcaneBeam.EPSILON >= next_damage.get(id, -INF):
			next_damage[id] = clock + ArcaneBeam.TICK_GAP
			var point := origin.lerp(tip, contact)
			field.impacts.append_array(PackedFloat32Array([point.x, point.y, axis.x, axis.y, CombatEffects.BODY, id]))
	return Vector4(reach * contact, 1, 0, 0)


func _emit(portals: PackedVector2Array) -> void:
	var aim := _aim()
	if beam_rank > 0:
		_beam.fire(beam_rank, CASTER, TARGET, portals, _clock, TARGET.distance_to(CASTER) + 55.0, PackedVector2Array(), _ricochet)
		return
	for origin in portals:
		var direction := ArcaneVolley.axis(origin, TARGET if _tracking else aim)
		var kind := BattleWeapons.CHAIN_SOURCE_BOLT if _ricochet else BattleWeapons.PLAYER_BOLT
		if _tracking:
			_bullets.spawn_guided(origin, direction * DEMO_BOLT_SPEED, 0, 1.0, 0.8, kind, _demo_target, _clock, true)
		else:
			_bullets.spawn(origin, direction * DEMO_BOLT_SPEED, 0, 1.0, 0.8, kind)
		_fx.fire(origin, direction, _clock)


func _aim() -> Vector2:
	return TRACKING_CURSOR if _tracking else TARGET

func _draw() -> void:
	draw_rect(BOUNDS, Color("#07091a"))
	UpgradeArt.halo(self, CASTER + Vector2(-12.0, 0.0), 155.0, Color("#7649e358"))
	UpgradeArt.sigil(self, CASTER, 111.0, Color("#a173f243"))
	draw_line(Vector2(0.0, 226.0), Vector2(SIZE.x, 226.0), Color("#8162b229"), 1.0)
	UpgradeArt.gem(self, CASTER, 9.0, Color("#d9c9ff"))
	if beam_rank > 0 or _tracking or _ricochet:
		var flash := 1.0 - clampf((_clock - _preview_contact_at) / 0.085, 0.0, 1.0)
		var diamond := PackedVector2Array()
		for offset: Vector2 in TARGET_MARKER:
			diamond.append(TARGET + offset)
		draw_polyline(diamond, Color("#8264ad").lerp(Color("#faecff"), flash), 2.0, true)
	if _ricochet:
		UpgradeArt.gem(self, CHAIN_TARGET, 13.0, Color("#9473bb"))
	if _tracking:
		ArcaneVolleyFx.draw_tracking_mark(self, TARGET, 27.0, 0.8)
		draw_line(TRACKING_CURSOR - Vector2(7, 0), TRACKING_CURSOR + Vector2(7, 0), Color("#b7a3e7"), 1.4, true)
		draw_line(TRACKING_CURSOR - Vector2(0, 7), TRACKING_CURSOR + Vector2(0, 7), Color("#b7a3e7"), 1.4, true)
	if beam_rank > 0:
		_beam.draw(self, _clock, _fx.draw_active_beam_portal.bind(BOUNDS), 1.45)
		_demo_fx.draw_impacts(self, _clock)
	_fx.draw(self, _clock, BOUNDS, CASTER, _aim(), _volley, CONSTELLATION_SCALE, TARGET if _tracking else Vector2.INF)
	_chain_fx.draw(self, _clock, BOUNDS)
