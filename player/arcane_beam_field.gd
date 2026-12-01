class_name ArcaneBeamField
extends RefCounted

const INITIAL_CAPACITY := 16

var impact_fx: Dictionary[int, Vector4] = {}
var chain_hits := PackedVector4Array()
var chain_profiles := PackedVector4Array()
var relay_arrivals := PackedVector2Array()
var _active: Array[ArcaneBeam] = []
var _available: Array[ArcaneBeam] = []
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

func clear() -> void:
	_available.append_array(_active)
	_active.clear()
	_target_ready.clear()
	impact_fx.clear()
	chain_hits.clear()
	chain_profiles.clear()
	relay_arrivals.clear()

func advance(clock: float, battle: BattalionBattle, barriers: BarrierSystem, bullets: BulletField, multiplier: float, trace: Callable) -> void:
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
		if beam.relay_source != 0:
			var excluded := battle.collision_ids.find(beam.relay_source) if battle != null else beam.relay_source
			var relay_ready: Dictionary[int, float] = {}
			pulse_trace = trace.bind(relay_ready, clock, excluded, false)
		beam.advance(clock, battle, barriers, bullets, multiplier, pulse_trace)
		impact_fx.merge(beam.impact_fx)
		chain_hits.append_array(beam.chain_hits)
		chain_profiles.append_array(beam.chain_profiles)
		relay_arrivals.append_array(beam.relay_arrivals)
		if beam.origins.is_empty():
			_available.append(beam)
			_active.remove_at(index)
		else:
			index += 1

func draw(canvas: CanvasItem, clock: float, draw_portal: Callable, scale := 1.0) -> void:
	for beam in _active:
		beam.draw(canvas, clock, draw_portal, scale)
