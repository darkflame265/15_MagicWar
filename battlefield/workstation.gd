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
# Production firewood sites use a longer cycle with physical hand loading.
const FIREWOOD_LOOP := 5.6
var firewood_auto := false
var firewood_time := 0.0
var firewood_start_delay := 0.0
var firewood_tick := -INF
var firewood_surface := 0 # 0 intact, 1 split, 2 empty
var firewood_cargo := 0 # 0 none, 1 split, 2 intact
var firewood_deposits := 0
var firewood_drop_kind := 0
var firewood_drop_at := Vector2.INF

func enable_firewood_loop(clock: float, start_delay := 0.0) -> void:
	firewood_auto = true
	firewood_time = 0.0
	firewood_start_delay = maxf(0.0,start_delay)
	firewood_tick = clock

func firewood_reload_frame() -> int:
	var t := firewood_time
	if t < 2.10:
		return -1
	if t < 2.70:
		return mini(3,int((t-2.10)/0.15))
	if t < 3.30:
		return maxi(1,3-int((t-2.70)/0.15))
	if t < 3.65:
		return 0
	if t < 4.25:
		return mini(2,int((t-3.65)/0.20))
	if t < 4.85:
		return maxi(0,2-int((t-4.25)/0.20))
	return 0

func _advance_firewood(clock: float) -> void:
	if not active:
		active = true
		firewood_tick = clock
		return
	var elapsed := clampf(clock-firewood_tick,0.0,0.12)
	firewood_tick = clock
	if firewood_start_delay > 0.0:
		var waiting := minf(elapsed,firewood_start_delay)
		firewood_start_delay -= waiting
		elapsed -= waiting
	var before := firewood_time
	firewood_time += elapsed
	var t := firewood_time
	if before < 1.30 and t >= 1.30 and firewood_surface == 0:
		firewood_surface = 1
		log_split = true
		last_impact_at = clock
		impact_count += 1
		sound_pending = true
	if before < 2.70 and t >= 2.70 and firewood_surface == 1:
		firewood_surface = 2
		firewood_cargo = 1
	if before < 3.30 and t >= 3.30 and firewood_cargo == 1:
		firewood_cargo = 0
		firewood_deposits += 1
	if before < 3.65 and t >= 3.65 and firewood_surface == 2:
		firewood_cargo = 2
	if before < 4.25 and t >= 4.25 and firewood_cargo == 2:
		firewood_cargo = 0
		firewood_surface = 0
		log_split = false
	if t >= FIREWOOD_LOOP:
		firewood_time = fposmod(t,FIREWOOD_LOOP)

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
	if kind == Kind.CHOP_FIREWOOD and firewood_auto:
		return pose_at(kind,firewood_time,0.0,FIREWOOD_PERIOD)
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
	if kind == Kind.CHOP_FIREWOOD and firewood_auto:
		_advance_firewood(clock)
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
	if kind == Kind.CHOP_FIREWOOD and firewood_auto and active:
		if firewood_cargo != 0:
			firewood_drop_kind = firewood_cargo
			firewood_drop_at = Vector2(CivilianPose.firewood_grip(worker_position,maxi(0,firewood_reload_frame())).x,worker_position.y+12)
			firewood_cargo = 0
		# Resume from a valid physical state after a temporary interruption;
		# combat itself never re-enables preparation.
		firewood_time = 2.10 if firewood_surface == 1 else (3.30 if firewood_surface == 2 else 0.0)
		firewood_tick = -INF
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

# The impact draw has no commands outside this exact interval.
func visual_impact_age(clock: float) -> float:
	var age:=effect_age(clock)
	return age if age>=0.0 and age<0.28 else INF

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
