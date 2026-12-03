class_name Workstation
extends RefCounted

enum Kind { TREE, ANVIL, HAY, TILL_SOIL, COOK, CHOP_FIREWOOD }
const HAY_PERIOD := 3.0
const ANVIL_PERIOD := 2.1
const SOIL_PERIOD := 3.2
const COOK_PERIOD := 5.6
const FIREWOOD_PERIOD := 2.8
const FIREWOOD_IMPACT := 1.30 / FIREWOOD_PERIOD
const FIREWOOD_RECOVERY := 2.10 / FIREWOOD_PERIOD
var log_split := false
var worked_ground := PackedVector2Array()
var kind: Kind
var position := Vector2.ZERO
var worker_position := Vector2.ZERO
var contact_point := Vector2.ZERO
var worker_facing := Vector2.RIGHT
var worker_id := 0
var offset := 0.0
var period := ANVIL_PERIOD
var impact_phase := 0.82 / ANVIL_PERIOD
var last_cycle := -1
var contact_cycle := -1
var carried_point := Vector2.INF
var last_impact_at := -INF
var impact_count := 0
var active := false
var carrying := false
var deposited := false
var dropped_at := Vector2.INF
var sound_pending := false

static func phase_at(clock: float, shift: float, duration: float) -> float:
	return fposmod(clock + shift, duration) / duration

static func cycle_at(clock: float, shift: float, duration: float) -> int:
	return floori((clock + shift) / duration)

static func impact_due(clock: float, shift: float, duration: float, phase: float, previous_cycle: int) -> bool:
	return cycle_at(clock, shift, duration) != previous_cycle and phase_at(clock, shift, duration) >= phase

func configure(type: Kind, object_point: Vector2, standing: Vector2, contact: Vector2, id: int, shift: float) -> void:
	kind = type
	position = object_point
	worker_position = standing
	contact_point = contact
	worker_id = id
	offset = shift
	if kind == Kind.HAY:
		period = HAY_PERIOD
		impact_phase = 0.18
	elif kind == Kind.TILL_SOIL:
		period = SOIL_PERIOD
		impact_phase = 0.54
	elif kind == Kind.COOK:
		period = COOK_PERIOD
		impact_phase = 0.23
	elif kind == Kind.CHOP_FIREWOOD:
		period = FIREWOOD_PERIOD
		impact_phase = FIREWOOD_IMPACT

static func pose_at(type: Kind, clock: float, shift: float, duration: float) -> int:
	var p := phase_at(clock, shift, duration)
	if type == Kind.CHOP_FIREWOOD:
		if p < 0.50 / FIREWOOD_PERIOD:
			return 0
		if p < FIREWOOD_IMPACT:
			return 1
		if p < 1.50 / FIREWOOD_PERIOD:
			return 2
		return 3 if p < FIREWOOD_RECOVERY else 0
	if type == Kind.TILL_SOIL:
		if p < 0.18:
			return 0
		if p < 0.37:
			return 1
		if p < 0.54:
			return 2
		if p < 0.68:
			return 3
		return 4 if p < 0.88 else 0
	if type == Kind.COOK:
		# Stir through three separately painted arm poses, then pause.
		if p < 0.15 or p >= 0.83:
			return 0
		return mini(3,int(fposmod((p-0.15)*8.0,4.0))+1)
	if type == Kind.HAY:
		if p < 0.18:
			return 3
		if p < 0.36:
			return 0
		if p < 0.62:
			return 1
		if p < 0.82:
			return 2
		return 3
	return 0 if p < 0.82 / ANVIL_PERIOD else (1 if p < 1.02 / ANVIL_PERIOD else (2 if p < 1.35 / ANVIL_PERIOD else 3))

func frame(clock: float) -> int:
	if kind == Kind.CHOP_FIREWOOD and log_split:
		var p := phase_at(clock,offset,period)
		# Finish the current hit/recovery, then wait for an explicit restock.
		if not active or contact_cycle != cycle_at(clock,offset,period) or p >= FIREWOOD_RECOVERY:
			return 0
	return pose_at(kind,clock,offset,period)

func load_firewood(clock: float) -> bool:
	# Only a future physically supported placement action may replace the
	# split log. Never teleport a new log onto the stump during a swing.
	if kind != Kind.CHOP_FIREWOOD or not active or not log_split:
		return false
	if frame(clock) != 0 or phase_at(clock,offset,period) >= FIREWOOD_IMPACT:
		return false
	log_split = false
	return true

func cargo_point(clock: float) -> Vector2:
	# Tool tips in the original 256x192 work cells at 0.25 world scale.
	var tip := Vector2(204,120) if frame(clock) == 1 else Vector2(211,144)
	return worker_position + Vector2(-24,-30) + tip * 0.25

func advance(clock: float, enabled: bool) -> void:
	if not enabled:
		stop(clock)
		return
	var cycle := cycle_at(clock, offset, period)
	var p := phase_at(clock, offset, period)
	if not active:
		# A resumed worker waits for the next strike if the contact already passed.
		if p >= impact_phase:
			last_cycle = cycle
		active = true
	if kind == Kind.CHOP_FIREWOOD and log_split:
		return
	if impact_due(clock, offset, period, impact_phase, last_cycle):
		last_cycle = cycle
		var end := impact_phase + 0.15 if kind == Kind.TREE else (0.36 if kind == Kind.HAY else 1.02 / ANVIL_PERIOD)
		if kind == Kind.TILL_SOIL:
			end = 0.68
		elif kind == Kind.COOK:
			end = 0.45
		elif kind == Kind.CHOP_FIREWOOD:
			end = 1.50 / FIREWOOD_PERIOD
		# A large tick jump beyond the contact pose must not create a late hit.
		if p < end:
			contact_cycle = cycle
			last_impact_at = clock
			impact_count += 1
			sound_pending = true
			if kind == Kind.CHOP_FIREWOOD:
				log_split = true
			if kind == Kind.TILL_SOIL and not worked_ground.has(contact_point):
				worked_ground.append(contact_point)
	if kind == Kind.HAY:
		carrying = contact_cycle == cycle and p >= 0.36 and p < 0.82
		if carrying:
			carried_point = cargo_point(clock)
		if contact_cycle == cycle and p >= 0.82:
			deposited = true
			carried_point = Vector2.INF

func stop(clock: float) -> void:
	if carrying and carried_point.is_finite():
		dropped_at = Vector2(carried_point.x, contact_point.y)
	carrying = false
	carried_point = Vector2.INF
	contact_cycle = -1
	active = false
	sound_pending = false
	# The object remains; only ongoing contact effects are stopped.
	last_impact_at = -INF

func effect_age(clock: float) -> float:
	return clock - last_impact_at if active else INF

func take_sound() -> bool:
	var result := sound_pending
	sound_pending = false
	return result

func draw_impact(canvas: CanvasItem, clock: float, opacity := 1.0) -> void:
	var age := effect_age(clock)
	if age < 0.0 or age >= 0.28:
		return
	var p := age / 0.28
	if kind == Kind.COOK:
		return
	if kind == Kind.TILL_SOIL:
		for i in 5:
			var axis := Vector2.from_angle(-2.9 + i*0.64)
			var at := contact_point+axis*(2.0+p*12.0)+Vector2(0,p*p*7.0)
			canvas.draw_circle(at,1.4*(1.0-p)+0.5,Color(Color("#987048"),opacity*(1.0-p)))
		return
	var ink := Color("#ffd28c") if kind == Kind.ANVIL else Color("#c7a25b")
	for i in (5 if kind == Kind.ANVIL else 4):
		var axis := Vector2.from_angle(-2.92 + i * 0.55)
		var at := contact_point + axis * (2.0 + p * (14.0 if kind == Kind.ANVIL else 9.0)) + Vector2(0, p*p*7.0)
		canvas.draw_line(at, at + axis * (2.0 if kind == Kind.ANVIL else 2.8), Color(ink,opacity*(1.0-p)*0.85), 1.2, true)
