class_name CombatEffects
extends RefCounted

signal terrain_contact(point:Vector2, axis:Vector2)

const BODY := 0
const WALL := 1
const COUNTER := 2
const GUARD := 3
const PLAYER := 4
const SHIELD := 5
const ALLY := 6
const PLAYER_SHIELD := 10
const BOSS_SHIELD := 11
const SHIELD_INTERIOR_CONTACT := -2 # Native impact target sentinel.
const POOL_SIZE := 160
const REGULAR_SLOTS := 112
const SPARK_STRIDE := 12
const SPARK_FEATHER := 1.0
const TRAIL_SIZE := 15
const BEAM_FLASH_SLOTS := 24
const BEAM_FLASH_LIFE := 0.14
const BEAM_FINISH_DELAY := 0.058
const BEAM_FINISH_LIFE := 0.124
const BEAM_FINISH_DEDUP := 0.21

class Spark:
	var point := Vector2.ZERO
	var velocity := Vector2.ZERO
	var time := -10.0
	var life := 0.0
	var ink := Color.WHITE
	var width := 1.0

class BeamFlash:
	var point := Vector2.ZERO
	var axis := Vector2.RIGHT
	var tangent := Vector2.ZERO
	var ink := Color.WHITE
	var core := Color.WHITE
	var target_id := 0
	var size := 0.0
	var time := -INF

var _beam_flashes: Array[BeamFlash] = []
var _beam_flash_head := 0
# Conservative latest emission times; overwritten slots may only
# overestimate activity. Original slot order remains intact.
var _last_spark_emit := -10.0
var _last_flash_emit := -INF
var sparks: Array[Spark] = []
var trail := PackedVector2Array()
var trail_head := 0
var player_hit_at := -10.0
var player_hit_direction := Vector2.ZERO
var counter_at := -10.0
var counter_point := Vector2.ZERO
var _last_regular_at := -10.0
var _last_regular_point := Vector2.ZERO
var _last_guard_at := -10.0
var _last_guard_point := Vector2.ZERO
var _last_wall_at := -10.0
var _last_wall_point := Vector2.ZERO
var _spark_mesh: MultiMesh
var _spark_texture: Texture2D
var _spark_buffer := PackedFloat32Array()
var _regular_head := 0
var _priority_head := REGULAR_SLOTS
var _rng := RandomNumberGenerator.new()

const CONTACT_LIMIT := 24
const CONTACT_LIFE := 0.13
const Role = BattalionBattle.Role

class Contact:
	var time := -INF
	var target := 0
	var point := Vector2.ZERO
	var axis := Vector2.RIGHT
	var style := 0
	var guarded := false
	var claw := false
	var heavy := false
	var ink := Color.WHITE

var _contacts: Array[Contact] = []
var _contact_head := 0
var _contact_until := -INF

const SOUL_LIMIT := 24
const SOUL_PER_FRAME := 6
const SOUL_LIFT := 0.35
const SOUL_PULSE := 0.12
const SOUL_INK := Color("#c5a7f4")
const SOUL_CORE := Color("#f3e9ff")
const SOUL_HALO := Color("#8955db")
const SOUL_TAIL := Color("#6331a8")

class Soul:
	var origin := Vector2.ZERO
	var lift := Vector2.ZERO
	var bend := Vector2.ZERO
	var start := -INF
	var launch := -INF
	var arrival := -INF
	var paid := false
	var weight := 1

var _souls: Array[Soul] = []
var _soul_frame := -1
var _soul_emitted := 0
var _soul_seen := 0
var _soul_until := -INF
var _soul_pulse_at := -INF
var _soul_head := 0

func _init() -> void:
	for i in SOUL_LIMIT:
		_souls.append(Soul.new())
	for i in CONTACT_LIMIT:
		_contacts.append(Contact.new())
	for i in POOL_SIZE:
		sparks.append(Spark.new())
	for i in BEAM_FLASH_SLOTS:
		_beam_flashes.append(BeamFlash.new())
	trail.resize(TRAIL_SIZE)
	_rng.randomize()

static var _paused_at := -1
static var _paused_duration := 0
# Explicit deterministic test clock, never set by ordinary gameplay.
static var _profile_clock_usec := -1

static func ticks_usec() -> int:
	if _profile_clock_usec >= 0:return _profile_clock_usec
	var ticks := _paused_at if _paused_at >= 0 else Time.get_ticks_usec()
	return ticks - _paused_duration

static func now() -> float:
	return ticks_usec() / 1000000.0

static func pause_clock() -> void:
	if _paused_at < 0:
		_paused_at = Time.get_ticks_usec()

static func resume_clock() -> void:
	if _paused_at >= 0:
		_paused_duration += Time.get_ticks_usec() - _paused_at
		_paused_at = -1

func reset(position: Vector2, keep_souls := false) -> void:
	if not keep_souls:
		_soul_frame = -1
		_soul_until = -INF
		_soul_pulse_at = -INF
		for soul in _souls:
			soul.arrival = -INF
	_contact_head = 0
	_contact_until = -INF
	for contact in _contacts:
		contact.time = -INF
	for spark in sparks:
		spark.time = -10.0
	for flash in _beam_flashes:
		flash.time = -INF
	_beam_flash_head = 0
	_last_spark_emit = -10.0
	_last_flash_emit = -INF
	trail.fill(position)
	trail_head = 0
	player_hit_at = -10.0
	counter_at = -10.0
	_last_regular_at = -10.0
	_last_guard_at = -10.0
	_last_wall_at = -10.0

func record_position(position: Vector2) -> void:
	trail_head = (trail_head + 1) % TRAIL_SIZE
	trail[trail_head] = position

func emit_volley_muzzle(origin: Vector2, direction: Vector2, time: float) -> void:
	_burst(origin, direction.orthogonal(), time, 4, ArcaneVolleyFx.INK, 120.0, true, false)

func draw_trail(canvas: CanvasItem, center: Vector2, speed: float, ink: Color) -> void:
	var strength := smoothstep(20.0, 315.0, speed)
	if strength <= 0.0:
		return
	var previous := center
	for age in range(1, TRAIL_SIZE):
		var point := trail[(trail_head + TRAIL_SIZE - age) % TRAIL_SIZE]
		var progress := float(age - 1) / (TRAIL_SIZE - 1)
		var fade := (1.0 - progress) * strength
		canvas.draw_line(previous, point, Color(ink, fade * 0.60), lerpf(2.0, 10.0, fade), true)
		previous = point
		if age % 3 == 0 and point.distance_squared_to(center) > 25.0:
			var size := 12.0 - progress * 7.0
			canvas.draw_colored_polygon(PackedVector2Array([point + Vector2.UP * size, point + Vector2.RIGHT * size, point + Vector2.DOWN * size, point + Vector2.LEFT * size]), Color(ink, fade * 0.54))

func emit_terrain_impact(point: Vector2, axis: Vector2, time: float) -> bool:
	if time - _last_wall_at < 0.048 and point.distance_squared_to(_last_wall_point) < 36.0 ** 2:
		return false
	_last_wall_at = time
	_last_wall_point = point
	terrain_contact.emit(point,axis)
	var direction := axis if axis != Vector2.ZERO else Vector2.RIGHT
	_burst(point, direction, time, 5, Color("#c6b49a"), 78.0, false, false, 1.55, 1.25)
	_burst(point, direction, time, 3, Color("#f5dfb5"), 162.0, true, false, 1.20)
	return true

func emit_impact(point: Vector2, axis: Vector2, kind: int, time: float) -> bool:
	var direction := axis if axis != Vector2.ZERO else Vector2.RIGHT
	match kind:
		BODY, BattleWeapons.PLAYER_BOLT_HIT:
			if time - _last_regular_at < 0.045 and point.distance_squared_to(_last_regular_point) < 52.0 * 52.0:
				return false
			_last_regular_at = time
			_last_regular_point = point
			var ink := ArcaneVolleyFx.CORE if kind == BattleWeapons.PLAYER_BOLT_HIT else Color("#ffd394")
			_burst(point, direction, time, 4, ink, 145.0, false, false)
		WALL:
			if time - _last_wall_at < 0.048 and point.distance_squared_to(_last_wall_point) < 54.0 * 54.0:
				return false
			_last_wall_at = time
			_last_wall_point = point
			_burst(point, direction, time, 5, Color("#84d8ff"), 150.0, true, false)
		GUARD:
			if time - _last_guard_at < 0.07 and point.distance_squared_to(_last_guard_point) < 54.0 * 54.0:
				return false
			_last_guard_at = time
			_last_guard_point = point
			_burst(point, direction, time, 9, Color("#9fffe1"), 220.0, true, true)
		COUNTER:
			if time - counter_at < 0.10 and point.distance_squared_to(counter_point) < 78.0 * 78.0:
				return false
			counter_at = time
			counter_point = point
			_burst(point, direction, time, 13, Color("#efd2ff"), 280.0, false, true)
		SHIELD, BattleWeapons.PLAYER_BOLT_GUARDED:
			if time - _last_wall_at < 0.048 and point.distance_squared_to(_last_wall_point) < 54.0 * 54.0:
				return false
			_last_wall_at = time
			_last_wall_point = point
			_burst(point, direction.orthogonal(), time, 5, Color("#fff2b5"), 160.0, true, false)
		ALLY:
			if time - _last_regular_at < 0.045 and point.distance_squared_to(_last_regular_point) < 52.0 * 52.0:
				return false
			_last_regular_at = time
			_last_regular_point = point
			_burst(point, direction, time, 5, Color("#ffbc8e"), 155.0, false, false)
		PLAYER:
			if time - player_hit_at < 0.075:
				return false
			player_hit_at = time
			player_hit_direction = -direction
			_burst(point, -direction, time, 7, Color("#ff7b8a"), 180.0, false, true)
	return true

## One presentation action per native HP-loss event, using the same fixed pools.
# Native damage already resolved. Keep beam, boss and giant presentations intact.
func emit_troop_impact(point: Vector2, axis: Vector2, kind: int, guarded: bool, style: int,
		target: BattalionBattle.Soldier, source: BattalionBattle.Soldier, time: float) -> bool:
	var id := target.get_instance_id()
	if style < 0 or style > 3 or target.field_role in [Role.GIANT_SKELETON, Role.RESERVED_BOSS_PROXY] or (
			source != null and source.field_role in [Role.GIANT_SKELETON, Role.RESERVED_BOSS_PROXY]):
		return emit_native_impact(point, axis, kind, guarded, style, id, time)
	if time < _contact_until:
		for recent in _contacts:
			if recent.target == id and time - recent.time < 0.07 and (recent.guarded or not guarded):
				return false
	var hit := _contacts[_contact_head]
	_contact_head = (_contact_head + 1) % CONTACT_LIMIT
	hit.time = time
	hit.target = id
	hit.axis = axis.normalized() if not axis.is_zero_approx() else Vector2.RIGHT
	hit.point = point - hit.axis * (12.0 if guarded else 6.0)
	hit.style = style
	hit.guarded = guarded
	hit.claw = source != null and source.undead and source.field_role == Role.SKELETON
	hit.heavy = source != null and source.field_role == Role.KNIGHT
	_contact_until = time + CONTACT_LIFE
	var metal := guarded or target.field_role in [Role.SHIELD, Role.KNIGHT, Role.WARRIOR]
	var bone := target.undead and not metal
	var material := Color("#ffbc85")
	if metal:
		material = Color("#ffdf95")
	elif bone:
		material = Color("#f6e2bd")
	elif target.field_role == Role.MAGE:
		material = Color("#c098fc")
	elif target.field_role == Role.CLERIC:
		material = Color("#ffecaf")
	hit.ink = Color("#fff3bf") if guarded else Color("#d2edff")
	if not guarded:
		if style == 2: hit.ink = Color("#ca91ff")
		elif style == 3 or hit.claw: hit.ink = Color("#ffedcc")
		elif kind == BattleWeapons.PLAYER_BOLT_HIT: hit.ink = ArcaneVolleyFx.CORE
	_burst(hit.point, hit.axis.orthogonal() if metal else hit.axis, time,
			6 if guarded else 4, material, 208.0 if metal else (94.0 if bone else 130.0),
			metal, guarded, 1.45 if bone else 0.88, 1.15 if bone else 1.0)
	return true

func _draw_contacts(canvas: CanvasItem, time: float, view: Rect2) -> void:
	if time >= _contact_until: return
	var bounds := view.grow(36.0)
	for hit in _contacts:
		var age := (time - hit.time) / CONTACT_LIFE
		if age < 0.0 or age >= 1.0 or (view.has_area() and not bounds.has_point(hit.point)):
			continue
		var ink := Color(hit.ink, (1.0 - age) * 0.94)
		var side := hit.axis.orthogonal()
		var center := hit.point + hit.axis * (age * 4.0)
		if hit.guarded:
			var angle := (-hit.axis).angle()
			canvas.draw_arc(hit.point + hit.axis * 10.0, 10.0 + age * 5.0, angle - 0.95, angle + 0.95, 10, ink, 1.8, true)
		elif hit.style == 1:
			var span := 10.0 if hit.claw else (22.0 if hit.heavy else 16.0)
			var sweep := (side + hit.axis * (0.65 - age * 0.45)).normalized() * span
			for i in (3 if hit.claw else 1):
				var mid := center + hit.axis * ((i - 1) * 4.0 if hit.claw else 0.0)
				var bend := hit.axis * (2.5 if hit.claw else 6.0)
				var width := hit.axis * (1.5 if hit.claw else (4.0 if hit.heavy else 2.8))
				canvas.draw_colored_polygon(PackedVector2Array([mid - sweep - bend,
					mid + width, mid + sweep - bend, mid]), ink)
		elif hit.style == 3:
			canvas.draw_line(center - hit.axis * 9.0, center + hit.axis * 4.0, ink, 1.6, true)
		else:
			canvas.draw_arc(center, 3.0 + age * 10.0, 0, TAU, 14, ink, 1.5, true)

func emit_native_impact(point: Vector2, axis: Vector2, kind: int, guarded: bool, style: int, target_id: int, time: float) -> bool:
	if style==1:
		emit_melee_impact(point,axis,guarded,time)
		return true
	if style==3 and not guarded:
		if time-_last_regular_at<0.045 and point.distance_squared_to(_last_regular_point)<52.0*52.0:return false
		_last_regular_at=time
		_last_regular_point=point
		_burst(point,axis,time,4,Color("#fff0c7"),145.0,false,false)
		return true
	if style==2 and not guarded:
		if time-_last_regular_at<0.045 and point.distance_squared_to(_last_regular_point)<52.0*52.0:return false
		_last_regular_at=time
		_last_regular_point=point
		_burst(point,axis,time,4,Color("#bb70ff"),145.0,false,false)
		return true
	if absi(style)>=100:
		var code:=absi(style)-100
		var rank:=int(code/10.0)
		var pulse:=code%10
		if rank>=1 and rank<=ArcaneBeam.FINAL:
			if rank==ArcaneBeam.FINAL:
				if not guarded and ArcaneBeam.impact_style(rank,pulse)==ArcaneBeam.ImpactStyle.FINISHER:
					emit_final_beam_finish(target_id,point,axis,style<0,time)
					return true
				return emit_impact(point,axis,kind,time)
			return emit_beam_impact(point,axis,axis.orthogonal() if guarded else Vector2.ZERO,ArcaneBeam.impact_style(rank,pulse),-rank if style<0 else rank,time)
	return emit_impact(point,axis,kind,time)

func emit_melee_impact(point: Vector2, axis: Vector2, blocked: bool, time: float) -> void:
	var spray := axis.orthogonal() if blocked else axis
	var ink := Color("#fff2b5") if blocked else Color("#ffd394")
	_burst(point, spray, time, 6 if blocked else 4, ink, 170.0, blocked, false)

func emit_beam_impact(point: Vector2, axis: Vector2, tangent: Vector2, style: int, signed_rank: int, time: float) -> bool:
	var relay := signed_rank < 0
	var blocked := tangent != Vector2.ZERO
	var direction := tangent if blocked else axis
	var ink := Color("#aee9ff") if blocked else Color("#bb70ff")
	var count := 3
	var speed := 129.0
	var flash_size := 0.0
	match style:
		ArcaneBeam.ImpactStyle.OPENING:
			count = 7
			speed = 208.0
			flash_size = 15.0
		ArcaneBeam.ImpactStyle.PULSE:
			count = 8
			speed = 206.0
			flash_size = 20.0
			if not blocked:
				ink = Color("#f69ddb")
	if relay and not blocked:
		ink = ArcaneBeam.RELAY_INK
	_burst(point, direction, time, count, ink, speed, blocked, false)
	if flash_size > 0.0:
		var core := ArcaneBeam.RELAY_FLASH_CORE if relay else Color("#fff4ff")
		_burst(point, direction, time, 2, core, 105.0, blocked, true)
		var flash := _beam_flashes[_beam_flash_head]
		_beam_flash_head = (_beam_flash_head + 1) % BEAM_FLASH_SLOTS
		flash.point = point
		flash.axis = axis
		flash.tangent = tangent
		flash.ink = ink
		flash.core = core if relay else Color("#fff3ff")
		flash.target_id = 0
		flash.size = flash_size
		flash.time = time
		_last_flash_emit=maxf(_last_flash_emit,time)
	return true


func emit_final_beam_finish(id: int, point: Vector2, axis: Vector2, relay: bool, time: float) -> void:
	for existing in _beam_flashes:
		if existing.target_id == id and time - existing.time < BEAM_FINISH_DEDUP:
			return
	var flash := _beam_flashes[_beam_flash_head]
	_beam_flash_head = (_beam_flash_head + 1) % BEAM_FLASH_SLOTS
	flash.point = point
	flash.axis = axis
	flash.core = ArcaneBeam.RELAY_FLASH_CORE if relay else ArcaneBeam.FINAL_FLASH_CORE
	flash.target_id = id
	flash.time = time
	_last_flash_emit=maxf(_last_flash_emit,time)

func _burst(point: Vector2, axis: Vector2, time: float, amount: int, ink: Color, speed: float, along_wall: bool, priority: bool, width_scale:=1.0, life_scale:=1.0) -> void:
	_last_spark_emit=maxf(_last_spark_emit,time)
	for i in amount:
		var slot := _priority_head if priority else _regular_head
		if priority:
			_priority_head = REGULAR_SLOTS + (_priority_head - REGULAR_SLOTS + 1) % (POOL_SIZE - REGULAR_SLOTS)
		else:
			_regular_head = (_regular_head + 1) % REGULAR_SLOTS
		var spark := sparks[slot]
		var facing := -axis if along_wall and i % 2 == 1 else axis
		var spread := 0.22 if along_wall else 0.90
		spark.point = point
		spark.velocity = facing.rotated(_rng.randf_range(-spread, spread)) * speed * _rng.randf_range(0.55, 1.25)
		spark.time = time
		spark.life = minf(0.23, (_rng.randf_range(0.11, 0.23) if priority else _rng.randf_range(0.08, 0.15))*life_scale)
		spark.ink = ink
		spark.width = (_rng.randf_range(2.5, 4.8) if priority else _rng.randf_range(1.4, 2.6))*width_scale

func prepare_batched_sparks() -> void:
	if _spark_mesh != null:
		return
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_spark_mesh = MultiMesh.new()
	_spark_mesh.transform_format = MultiMesh.TRANSFORM_2D
	_spark_mesh.use_colors = true
	_spark_mesh.mesh = quad
	_spark_mesh.instance_count = POOL_SIZE
	_spark_buffer.resize(POOL_SIZE * SPARK_STRIDE)
	var image := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	for y in 24:
		for x in 24:
			var edge := minf(minf(x + 0.5, 23.5 - x), minf(y + 0.5, 23.5 - y))
			image.set_pixel(x, y, Color(Color.WHITE, clampf(edge / 4.0, 0.0, 1.0)))
	_spark_texture = ImageTexture.create_from_image(image)

func _draw_sparks(canvas: CanvasItem, time: float, view: Rect2) -> void:
	var cull := view.has_area()
	var spark_view := view.grow(3.5)
	var count := 0
	var batch := _spark_mesh != null
	for spark in sparks:
		var age := time - spark.time
		if age >= spark.life:
			continue
		var fade := 1.0 - age / spark.life
		var position := spark.point + spark.velocity * age * (0.6 + fade * 0.4)
		var tail := position - spark.velocity * (0.018 + fade * 0.015)
		if cull and not spark_view.intersects(Rect2(position, Vector2.ZERO).expand(tail), true):
			continue
		var color := Color(spark.ink, fade)
		if not batch:
			canvas.draw_line(position, tail, color, spark.width, true)
			continue
		var offset := count * SPARK_STRIDE
		var axis := tail.direction_to(position)
		var side := axis.orthogonal() * (spark.width + SPARK_FEATHER * 2.0)
		var span := position - tail + axis * SPARK_FEATHER * 2.0
		var center := (position + tail) * 0.5
		_spark_buffer[offset] = span.x
		_spark_buffer[offset + 1] = side.x
		_spark_buffer[offset + 3] = center.x
		_spark_buffer[offset + 4] = span.y
		_spark_buffer[offset + 5] = side.y
		_spark_buffer[offset + 7] = center.y
		_spark_buffer[offset + 8] = color.r
		_spark_buffer[offset + 9] = color.g
		_spark_buffer[offset + 10] = color.b
		_spark_buffer[offset + 11] = color.a
		count += 1
	if count > 0:
		_spark_mesh.buffer = _spark_buffer
		_spark_mesh.visible_instance_count = count
		canvas.draw_multimesh(_spark_mesh, _spark_texture)

func emit_soul(point: Vector2, player: Vector2, time: float, id: int, paid: bool) -> void:
	var frame := Engine.get_process_frames()
	if frame != _soul_frame:
		_soul_frame = frame
		_soul_emitted = 0
		_soul_seen = 0
	_soul_seen += 1
	# Bound clustering even for a single very large native event packet.
	if _soul_seen > 32:
		return
	if _soul_emitted >= SOUL_PER_FRAME:
		var nearest: Soul
		var best := 96.0 * 96.0
		for i in SOUL_PER_FRAME:
			var candidate := _souls[(_soul_head - 1 - i + SOUL_LIMIT) % SOUL_LIMIT]
			var squared := candidate.origin.distance_squared_to(point)
			if squared < best:
				best = squared
				nearest = candidate
		if nearest != null:
			nearest.weight = mini(4, nearest.weight + 1)
			nearest.paid = nearest.paid or paid
		return
	var soul := _souls[_soul_head]
	if soul.arrival > time:
		for i in range(1, SOUL_LIMIT):
			var slot := (_soul_head + i) % SOUL_LIMIT
			if _souls[slot].arrival <= time:
				_souls[_soul_head] = _souls[slot]
				_souls[slot] = soul
				soul = _souls[_soul_head]
				break
		if soul.arrival > time:
			_soul_seen = 33
			return
	_soul_head = (_soul_head + 1) % SOUL_LIMIT
	_soul_emitted += 1
	soul.origin = point + Vector2.UP * 7.0
	soul.paid = paid
	soul.weight = 1
	# Stable variation without consuming simulation or impact RNG.
	var side := 1.0 if id % 2 else -1.0
	soul.lift = Vector2(side * (3 + id % 5), -12 - id % 9)
	var distance := point.distance_to(player)
	soul.bend = point.direction_to(player).orthogonal() * side * minf(distance * 0.22, 24.0 + id % 25)
	soul.start = time + 0.08 + (id % 5) * 0.009
	soul.launch = time + SOUL_LIFT
	soul.arrival = soul.launch + clampf(distance * 0.0013, 0.26, 0.72)
	_soul_until = maxf(_soul_until, soul.arrival + SOUL_PULSE)

func has_souls(time: float) -> bool:
	return time < _soul_until

func draw_souls(canvas: CanvasItem, time: float, view: Rect2, player: Vector2) -> void:
	var target := player + Vector2.UP * 9.0
	var bounds := view.grow(28.0)
	var active := 0
	for soul in _souls:
		if soul.arrival > time:
			active += 1
		elif soul.paid and time - soul.arrival < SOUL_PULSE and soul.arrival >= _soul_pulse_at + 0.1:
			_soul_pulse_at = soul.arrival
	for soul in _souls:
		if time < soul.start or time >= soul.arrival:
			continue
		var age := time - soul.start
		var launch := soul.launch
		var rise := clampf(age / maxf(0.01, launch - soul.start), 0.0, 1.0)
		var flight := clampf((time - launch) / (soul.arrival - launch), 0.0, 1.0)
		var t := flight * flight
		var from := soul.origin + soul.lift * (rise * (2.0 - rise))
		from.x += sin(rise * TAU) * 1.8
		var p := from.lerp(target, t) + soul.bend * (4.0 * t * (1.0 - t))
		if not bounds.has_point(p):
			continue
		var fade := minf(1.0, age * 10.0) * minf(1.0, (soul.arrival - time) * 14.0)
		var alpha := fade * (1.0 if soul.paid else 0.46) * (0.74 if active > 12 else 1.0)
		var radius := (3.2 + 0.24 * (soul.weight - 1)) * sqrt(fade)
		var tangent := (target - from + soul.bend * (4.0 - 8.0 * t)).normalized()
		var axis := Vector2.UP.lerp(tangent, minf(1.0, flight * 5.0)).normalized()
		var tail := p - axis * (5.0 + 22.0 * flight)
		canvas.draw_line(tail, p, Color(SOUL_TAIL, alpha * 0.55), radius, true)
		canvas.draw_line(tail.lerp(p, 0.45), p, Color(SOUL_INK, alpha * 0.78), radius * 0.55, true)
		canvas.draw_circle(p, radius * 1.65, Color(SOUL_HALO, alpha * 0.20), true, -1.0, true)
		canvas.draw_circle(p, radius, Color(SOUL_INK, alpha * 0.70), true, -1.0, true)
		canvas.draw_circle(p + axis * radius * 0.25, radius * 0.52, Color(SOUL_CORE, alpha), true, -1.0, true)
		if active <= 4 and rise < 1.0:
			for i in 2:
				var mote := soul.origin + Vector2(12.0 * i - 6.0, -8.0) * rise
				canvas.draw_circle(mote, 1.0, Color(SOUL_INK, alpha * (1.0 - rise)), true, -1.0, true)
	var pulse := (time - _soul_pulse_at) / SOUL_PULSE
	if pulse >= 0.0 and pulse < 1.0 and bounds.has_point(target):
		var k := 1.0 - pulse
		canvas.draw_circle(target, 10.0 * k, Color(SOUL_HALO, 0.32 * k), true, -1.0, true)
		for i in 4:
			var ray := Vector2.from_angle(i * PI * 0.5 + pulse * 0.5)
			canvas.draw_line(target + ray * 3.0 * k, target + ray * 11.0 * k, Color(SOUL_CORE, 0.8 * k), 1.4, true)

func may_draw_impacts(time: float) -> bool:
	return has_souls(time) or time-_last_spark_emit<.231 or time-_last_flash_emit<BEAM_FLASH_LIFE or time-_last_guard_at<.11 or time-counter_at<.19

func draw_impacts(canvas: CanvasItem, time: float, view := Rect2()) -> void:
	_draw_contacts(canvas, time, view)
	_draw_sparks(canvas, time, view)
	var cull := view.has_area()
	for flash in _beam_flashes:
		var elapsed := time - flash.time
		if elapsed < 0.0 or elapsed >= BEAM_FLASH_LIFE:
			continue
		if cull and not view.grow(maxf(24.0, flash.size * 1.3 + 4.0)).has_point(flash.point):
			continue
		if flash.target_id != 0:
			if elapsed >= BEAM_FINISH_DELAY and elapsed < BEAM_FINISH_LIFE:
				var finish := 1.0 - smoothstep(BEAM_FINISH_DELAY, BEAM_FINISH_LIFE, elapsed)
				canvas.draw_line(flash.point - flash.axis * (8.0 + 10.0 * finish), flash.point, Color(flash.core, finish * 0.82), 2.4, true)
				canvas.draw_circle(flash.point, 4.2 * finish, Color(flash.core, finish), true, -1.0, true)
			continue
		var fade := 1.0 - elapsed / BEAM_FLASH_LIFE
		var size := flash.size * lerpf(1.0, 0.24, fade)
		var spark_ink := Color(flash.core, fade * 0.9)
		if flash.tangent == Vector2.ZERO:
			for angle in [-0.4, 0.4]:
				var shard := flash.axis.rotated(angle) * size
				canvas.draw_line(flash.point - shard * 0.24, flash.point + shard, Color(flash.ink, fade * 0.77), 1.7, true)
			canvas.draw_line(flash.point - flash.axis * size * 0.2, flash.point + flash.axis * size * 0.6, spark_ink, 2.5, true)
		else:
			var side := flash.tangent * size
			canvas.draw_line(flash.point - side, flash.point + side, Color(flash.ink, fade * 0.85), 2.1, true)
			canvas.draw_line(flash.point - side * 0.42, flash.point + side * 0.42, spark_ink, 2.5, true)
	var guard_age := time - _last_guard_at
	if guard_age < 0.11 and (not cull or view.grow(8.0).has_point(_last_guard_point)):
		var fade := 1.0 - guard_age / 0.11
		canvas.draw_circle(_last_guard_point, 4.0 + fade * 3.0, Color(0.85, 1.0, 0.96, fade), true, -1.0, true)
	var age := time - counter_at
	if age < 0.19 and (not cull or view.grow(58.0).has_point(counter_point)):
		var fade := 1.0 - age / 0.19
		canvas.draw_arc(counter_point, lerpf(56.0, 10.0, fade), 0, TAU, 27, Color(0.94, 0.78, 1.0, fade), 3.0, true)
