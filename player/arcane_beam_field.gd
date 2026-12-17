class_name ArcaneBeamField
extends RefCounted

const INITIAL_CAPACITY := 16

var impact_fx: Dictionary[int, Vector4] = {}
var chain_hits := PackedVector4Array()
var chain_profiles := PackedVector4Array()
var relay_arrivals := PackedVector2Array()
var _active: Array[ArcaneBeam] = []
var _available: Array[ArcaneBeam] = []
var _native_rays: Dictionary[int, ArcaneBeam] = {}
var _native_expiry: Dictionary[int, float] = {}
var _target_ready: Dictionary[int, float] = {}

func _init() -> void:
	for i in INITIAL_CAPACITY:
		_available.append(ArcaneBeam.new())

func fire(rank: int, caster: Vector2, target: Vector2, portals: PackedVector2Array, clock: float, reach: float, aims := PackedVector2Array(), chain := false) -> void:
	var beam := _acquire()
	beam.start(rank, caster, target, portals, clock, reach, aims, chain)

func fire_relay(rank: int, origin: Vector2, target: Vector2, clock: float, damage: float, source_id: int) -> void:
	var beam := _acquire()
	beam.start_relay(rank, origin, target, clock, damage, source_id)

func _acquire() -> ArcaneBeam:
	var beam: ArcaneBeam = ArcaneBeam.new() if _available.is_empty() else _available.pop_back()
	_active.append(beam)
	return beam

func present_native(serial: int, rank: int, pulses: int, origin: Vector2, axis: Vector2,
		length: float, target_contact: bool, hidden: bool, clock: float, relay := false) -> void:
	var beam := _native_rays.get(serial) as ArcaneBeam
	if beam == null:
		beam = ArcaneBeam.new() if _available.is_empty() else _available.pop_back()
		beam.start(rank, origin, origin + axis, PackedVector2Array([origin]), clock, length)
		# Native supplies the actual caster-relative visibility; start() uses
		# the ray origin as a synthetic caster for presentation only.
		beam.set_native_portal_hidden(hidden)
		if relay:
			beam.relay_source = -1
		_native_rays[serial] = beam
	beam.present_native(length, pulses, target_contact, clock)
	_native_expiry[serial] = clock + ArcaneBeam.FINAL_RETRACTION_TIME + ArcaneBeam.TICK_GAP

func expire_native(clock: float) -> void:
	for serial in _native_expiry.keys():
		if clock >= _native_expiry[serial]:
			_available.append(_native_rays[serial])
			_native_rays.erase(serial)
			_native_expiry.erase(serial)

func clear() -> void:
	_available.append_array(_active)
	_available.append_array(_native_rays.values())
	_native_rays.clear()
	_native_expiry.clear()
	_active.clear()
	_target_ready.clear()
	impact_fx.clear()
	chain_hits.clear()
	chain_profiles.clear()
	relay_arrivals.clear()

func advance(clock: float, battle: BattalionBattle, barriers: BarrierSystem, bullets: BulletField, multiplier: float, trace: Callable, refresh: Callable=Callable(), refresh_active:=true) -> void:
	impact_fx.clear()
	chain_hits.clear()
	chain_profiles.clear()
	relay_arrivals.clear()
	if _active.is_empty():
		_target_ready.clear()
		return
	var timed_trace := trace.bind(_target_ready, clock)
	var index := 0
	while index < _active.size():
		var beam := _active[index]
		var pulse_trace := timed_trace
		var pulse_refresh := refresh
		if beam.relay_source != 0:
			var excluded := battle.collision_ids.find(beam.relay_source) if battle != null else beam.relay_source
			var relay_ready: Dictionary[int, float] = {}
			pulse_trace = trace.bind(relay_ready, clock, excluded, false)
			if refresh.is_valid():pulse_refresh=refresh.bind(excluded)
		beam.advance(clock, battle, barriers, bullets, multiplier, pulse_trace,pulse_refresh,refresh_active)
		impact_fx.merge(beam.impact_fx)
		chain_hits.append_array(beam.chain_hits)
		chain_profiles.append_array(beam.chain_profiles)
		relay_arrivals.append_array(beam.relay_arrivals)
		if beam.origins.is_empty():
			_available.append(beam)
			_active.remove_at(index)
		else:
			index += 1

func threat_to(center: Vector2, radius: float, clock: float, battle: BattalionBattle, barriers: BarrierSystem, preview: Callable) -> bool:
	for ray in _active:
		if ray.threat_to(center,radius,clock,battle,barriers,preview):return true
	return false

func may_draw() -> bool:
	return not _active.is_empty() or not _native_rays.is_empty()

func draw(canvas: CanvasItem, clock: float, draw_portal: Callable, scale := 1.0) -> void:
	for beam in _active:
		beam.draw(canvas, clock, draw_portal, scale)
	for beam in _native_rays.values():
		beam.draw(canvas, clock, draw_portal, scale)
