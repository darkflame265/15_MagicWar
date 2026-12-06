extends FieldBoss
## Standalone bullet-hell encounter; shares the existing target and projectile pipeline.
const LORD_HP := 600.0
const ART := "res://art/units/bosses/lord_mage.webp"
const NAMES := ["Aimed volley", "Crimson convergence", "Royal rings", "Judgment beam", "Crimson sanctuary", "Royal blades", "Cross judgment", "Crossing walls"]
enum Spell { AIMED, CONVERGENCE, RING, BEAM, SANCTUARY, BLADES, CROSS, WALLS }
const Patterns = preload("res://battlefield/encounters/lord_mage_patterns.gd")
const AwakenFX = preload("res://battlefield/encounters/lord_mage_awaken_fx.gd")
const PHASE2_ART := "res://art/units/bosses/lord_mage_phase2_miniature.webp"
var phase := 1
var tuning: Dictionary = Patterns.PHASE_ONE
var awakening := false
var awaken_at := -INF
var awaken_pending := false
var phase2_sprite: Texture2D
var extra_beams: Array[Dictionary] = []
var wall_queue: Array[Dictionary] = []
const PatternField = preload("res://battlefield/encounters/boss_pattern_field.gd")
var pattern_field := PatternField.new()
var pattern_damage := 0.0
var cast_duration := 0.0
var blade_queue: Array[Dictionary] = []
var blade_releases: Array[Dictionary] = []
const BLADE_READY := preload("res://art/units/bosses/effects/blade_ready.webp")
const BLADE_RELEASE := preload("res://art/units/bosses/effects/blade_release.webp")
const JUDGMENT_MARK := preload("res://art/units/bosses/effects/judgment_warning.webp")
var convergence_queue: Array[Dictionary] = []
var _convergence_serial := 0
const EMITTER_RADIUS := 62.0
const BODY_OFFSET := Vector2(0, -47)
const BODY_ATTACK_RADIUS := 57.0
var cast_at := -INF
var release_at := -INF
var hit_flash_at := -INF
const DIFFICULTY := 2
const WALL_SPACING := 12.0
const WALL_GAP := 180.0
const SANCTUARY_SPACING := 12.0
const SANCTUARY_GAP := 180.0
const BLADE_LOCK_TIME := 0.28
var _spell_bag: Array[int] = []
var _last_spell := -1
var _reserved_spell := -1
var _pattern_rng := RandomNumberGenerator.new()
var spell := Spell.AIMED
var wave := 0
var next_at := 0.0
var elapsed := 0.0
const BeamVisual = preload("res://combat/beam_visual.gd")
var beam_started := -INF
var beam_blocked := false
var sanctuary_y := INF
var sanctuary_wave := 0
var sanctuary_next := INF
var sanctuary_field := Rect2()
var sanctuary_active_y := 0.0
var beam_until := -INF
var beam_end := Vector2.ZERO
var beam_damage := 0.0
var sprite: Texture2D
var miniature := false
var defeated_at := -INF
var anchor: Vector2
var shield_at := 0.0
var arena_field: Rect2
const THREAT_RADIUS := 300.0
const KEEP_DISTANCE := 220.0
const PULSE_RADIUS := 220.0
var legion: BattalionBattle
var defense := ""
var defense_at := -INF
var defense_started := -INF
var defense_origin := Vector2.ZERO
var pulse_fx_at := -INF
var review_at := 0.0
var retreat_goal := Vector2.INF
var nearest_melee := INF
var opening_done := false
var opening_at := -INF


func _init(spawn_point: Vector2, arrival_time: float) -> void:
	super(spawn_point, arrival_time)
	max_hp = LORD_HP
	hp = max_hp
	hit_radius = 29.0
	anchor = spawn_point
	if ResourceLoader.exists("res://art/units/bosses/lord_mage_miniature.webp"):
		sprite = load("res://art/units/bosses/lord_mage_miniature.webp") as Texture2D
		miniature = true
	elif ResourceLoader.exists(ART):
		sprite = load(ART) as Texture2D
	if ResourceLoader.exists(PHASE2_ART):
		var awakened := load(PHASE2_ART) as Texture2D
		if awakened != null and awakened.get_size() == Vector2(1536,384):
			phase2_sprite = awakened
		else:
			push_warning("Lord Mage phase two atlas has an invalid size; retaining phase one art.")

# One projectile target per boss: no duplicate damage or native changes.
# Movement, shields and emission retain the original ground anchor.
func attack_center() -> Vector2:
	return position + BODY_OFFSET

func attack_radius() -> float:
	return BODY_ATTACK_RADIUS

func draw_attack_marker(canvas: CanvasItem, point: Vector2, detailed: bool) -> void:
	if hp <= 0.0:
		return
	var center := point + BODY_OFFSET
	var ink := Color("#ff9a9d")
	canvas.draw_circle(center, 5.0, Color("#351c2b"), true, -1.0, true)
	canvas.draw_circle(center, 3.0, ink, true, -1.0, true)
	canvas.draw_circle(center, 1.6, Color.WHITE, true, -1.0, true)
	if detailed:
		canvas.draw_arc(center, BODY_ATTACK_RADIUS, 0, TAU, 64, Color(ink, 0.8), 1.6, true)

func advance(delta: float, player: Vector2, _front: Vector2, _fire_line: Vector2, barriers: BarrierSystem, bullets: BulletField,
		bodies: PackedVector2Array, _rallied := false, _taunted := false, _cover: FormationCover = null, field := Rect2()) -> void:
	previous = position
	beam_damage = 0.0
	pattern_damage = 0.0
	arena_field = field
	var now := barriers.clock
	if hp <= 0.0:
		return
	if not active:
		if now < arrives_at:
			return
		active = true
		next_at = now + 2.15
		opening_at = now + 1.5
	if phase==1 and not awakening and hp<=max_hp*0.5:
		begin_awakening(now)
	if awakening:
		_advance_awakening(now,player,bullets)
		return
	_advance_wall_queue(now,bullets)
	# Already released sanctuary continues independently of the caster.
	_advance_sanctuary(now,bullets)
	if now < stun_until:
		_cancel_reserved_spell()
		defense = ""
		retreat_goal = Vector2.INF
		pattern_field.clear()
		blade_queue.clear()
		blade_releases.clear()
		convergence_queue.clear()
		beam_until = -INF
		aiming = false
		wave = 0
		next_at = maxf(next_at, stun_until + 0.6)
		return
	pattern_damage = pattern_field.advance(now, player, BattleStage.BULLET_HELL_HIT_RADIUS)
	if not pattern_field.fired_hazards.is_empty():
		_commit_spell(Spell.CROSS)
	# Each sword tracks independently until its final warning, then flies straight.
	for i in range(blade_queue.size()-1,-1,-1):
		var blade: Dictionary = blade_queue[i]
		if not blade.locked:
			var direction: Vector2 = blade.origin.direction_to(player)
			if direction != Vector2.ZERO:
				blade.direction = direction
			blade.locked = now >= float(blade.fire) - float(tuning.blade[4])
		if now >= blade.fire:
			_commit_spell(Spell.BLADES)
			bullets.spawn(blade.origin, blade.direction*float(tuning.blade[5]), 1, float(tuning.blade[6]), 12.0, BulletField.BOSS_BLADE)
			blade_releases.append({"origin":blade.origin,"direction":blade.direction,"start":now})
			blade_queue.remove_at(i)
	for i in range(blade_releases.size()-1,-1,-1):
		if now-float(blade_releases[i].start)>0.22:
			blade_releases.remove_at(i)
	for i in range(convergence_queue.size()-1,-1,-1):
		var ring: Dictionary = convergence_queue[i]
		if now >= ring.fire:
			_commit_spell(Spell.CONVERGENCE)
			for axis: Vector2 in ring.axes:
				bullets.spawn(ring.center + axis * float(ring.radius), -axis * float(tuning.convergence[4]), 1, float(tuning.convergence[5]), float(ring.radius) / float(tuning.convergence[4]) + 0.30, BulletField.BOSS_ORB)
			convergence_queue.remove_at(i)
	if now < beam_until:
		_trace_beam(player, barriers, delta)
		return
	elapsed += delta
	if _advance_defense(now, delta, player, barriers, bullets, _cover, field):
		return
	if not aiming or spell != Spell.BEAM:
		var target := retreat_goal
		var speed: float = tuning.move[3] if aiming or wave > 0 else tuning.move[0]
		if target.is_finite() and nearest_melee < 100.0 and not aiming and wave == 0:
			speed = tuning.move[1]
		if not target.is_finite() and not aiming and wave == 0:
			target = anchor + Vector2(sin(elapsed * 0.55) * field.size.x * 0.19, 0)
		if target.is_finite():
			var area := field.grow(-hit_radius-4.0)
			target = target.clamp(area.position, area.end)
			var step := position.move_toward(target,speed * movement_factor(now) * delta)
			position = step if _cover == null else _cover.constrain_step(position,step,hit_radius)
	if now >= shield_at:
		shield_at = now + 0.35
		var threat := bullets.incoming_direction(position, 1)
		if threat.length() >= 4.0:
			var direction := threat.normalized()
			var center := position + direction * 80.0
			var side := direction.orthogonal() * 54.0
			if barriers.place(1, position, center - side, center + side, bodies):
				shield_at = now + 8.0
	if now < next_at:
		return
	if not aiming and wave == 0:
		if _reserved_spell >= 0:
			return
		spell = _reserve_spell()
		if spell == Spell.SANCTUARY:
			sanctuary_y = sanctuary_spawn_y(field)
		aim = position.direction_to(player)
		if aim == Vector2.ZERO:
			aim = Vector2.DOWN
		aiming = true
		cast_at = now
		cast_duration = float(tuning.beam[2]) if spell == Spell.BEAM else (0.75 if spell >= Spell.BLADES else 0.50)*float(tuning.cast)
		next_at = now + cast_duration
		return
	aiming = false
	if spell not in [Spell.BLADES, Spell.CONVERGENCE, Spell.CROSS]:
		_commit_spell(spell)
	release_at = now
	var waves := 1
	var interval := 0.16
	match spell:
		Spell.AIMED:
			waves = tuning.aimed[1]
			interval = tuning.aimed[2]
			var direction := position.direction_to(player)
			var half := floori(float(tuning.aimed[0])*0.5)
			for i in range(-half,half+1):
				_emit(bullets,position,direction.rotated(i*0.095),tuning.aimed[3],tuning.aimed[4],BulletField.BOSS_CRYSTAL)
		Spell.CONVERGENCE:
			waves = tuning.convergence[1]
			interval = tuning.convergence[2]
			var gap := aim.angle()+wave*0.72
			for layer in int(tuning.convergence[0]):
				var radius := float(tuning.convergence_radius)+layer*110.0
				var count := ceili(float(tuning.convergence_count)*radius/float(tuning.convergence_radius))
				var axes := convergence_axes(count,gap+layer*0.10,wave*0.13+layer*0.05,float(tuning.convergence_gap))
				var start := now+layer*0.18
				_convergence_serial += 1
				convergence_queue.append({"serial":_convergence_serial,"center":player,"axes":axes,"radius":radius,"start":start,"fire":start+float(tuning.convergence[3])})
		Spell.RING:
			waves = tuning.ring[1]
			interval = tuning.ring[2]
			var count: int = tuning.ring[0]
			for i in count:
				var angle := TAU*i/count+wave*0.047
				if phase == 2:
					angle = TAU*i/count + wave*(0.062 if i%2==0 else -0.062)
				_emit(bullets,position,Vector2.from_angle(angle),tuning.ring[3],tuning.ring[4])
		Spell.BEAM:
			beam_started = now
			beam_until = now+float(tuning.beam[3])
			extra_beams.clear()
			if phase == 2:
				for i in 2:
					extra_beams.append({"axis":aim.rotated(-0.50 if i==0 else 0.50),"start":now+0.12*(i+1),"end":position,"blocked":false})
			_trace_beam(player,barriers,delta)
		Spell.SANCTUARY:
			sanctuary_field = field
			sanctuary_active_y = sanctuary_y
			sanctuary_wave = 0
			sanctuary_next = now
			_advance_sanctuary(now,bullets)
		Spell.BLADES:
			waves = tuning.blade[1]
			interval = tuning.blade[2]
			var center := player
			for i in int(tuning.blade[0]):
				var angle := -PI*0.5+(i-2)*0.72+sin(wave*1.4)*0.18 if phase==1 else TAU*i/9.0+wave*0.25
				var origin := (center+Vector2.from_angle(angle)*290.0).clamp(field.position+Vector2(30,30),field.end-Vector2(30,30))
				var direction := origin.direction_to(player)
				if direction == Vector2.ZERO:
					direction = Vector2.DOWN
				blade_queue.append({"origin":origin,"direction":direction,"fire":now+0.80+i*float(tuning.blade[3]),"locked":false})
		Spell.CROSS:
			waves = tuning.cross[0]
			interval = 1.35 if phase==2 else 1.1
			var x := player.x
			var y := player.y
			var radius: float = tuning.cross[1]
			var warning: float = tuning.cross[2]
			var damage: float = tuning.cross[3]
			pattern_field.add_line(Vector2(x,field.position.y),Vector2(x,field.end.y),radius,now,warning,damage,spell_color())
			pattern_field.add_line(Vector2(field.position.x,y),Vector2(field.end.x,y),radius,now,warning+0.25,damage,spell_color())
			if phase==2:
				for i in 2:
					var axis := Vector2.from_angle(PI*0.25+i*PI*0.5)
					var length := field.size.length()
					pattern_field.add_line(player-axis*length,player+axis*length,radius,now,warning+0.50+i*0.25,damage,spell_color())
		Spell.WALLS:
			waves = tuning.wall[2]
			interval = tuning.wall[3]
			var from_left := wave%2==0
			var gap_y := clampf(player.y+sin(wave*1.4)*120.0,field.position.y+480.0,field.end.y-280.0)
			_emit_wall(bullets,field,from_left,gap_y)
			if phase==2:
				wall_queue.append({"fire":now+0.35,"field":field,"left":not from_left,"gap":gap_y})

	wave += 1
	if wave >= waves:
		wave = 0
		_attack_index += 1
		next_at = maxf(now + (float(tuning.sanctuary[3])*(int(tuning.sanctuary[2])-1) if spell == Spell.SANCTUARY else 0.0), beam_until) + (1.3 if spell >= Spell.BLADES or spell == Spell.CONVERGENCE else 0.32)*float(tuning.recovery)
	else:
		next_at = now + interval

# Reserve one entry; only an actual release consumes it. Cancellation leaves it in this bag.
func _reserve_spell() -> Spell:
	if _reserved_spell >= 0:
		return _reserved_spell as Spell
	if _spell_bag.is_empty():
		for id in NAMES.size():
			_spell_bag.append(id)
		for i in range(_spell_bag.size()-1,0,-1):
			var j := _pattern_rng.randi_range(0,i)
			var temp := _spell_bag[i]
			_spell_bag[i] = _spell_bag[j]
			_spell_bag[j] = temp
		if _spell_bag.size()>1 and _spell_bag.back()==_last_spell:
			var j := _pattern_rng.randi_range(0,_spell_bag.size()-2)
			var temp := _spell_bag[j]
			_spell_bag[j] = _spell_bag[-1]
			_spell_bag[-1] = temp
	_reserved_spell = _spell_bag.back()
	return _reserved_spell as Spell

func _commit_spell(id: Spell) -> void:
	if _reserved_spell == int(id):
		_last_spell = _spell_bag.pop_back()
		_reserved_spell = -1

func _cancel_reserved_spell() -> void:
	_reserved_spell = -1

# Convenience for deterministic selection tests.
func _next_spell() -> Spell:
	var selected := _reserve_spell()
	_commit_spell(selected)
	return selected

# Even angular spacing keeps the outer ring just as dense as the inner ring.
# Both opposing escape lanes remain open; their orientation changes each wave.
static func convergence_axes(count: int, escape_angle: float, rotation: float, gap_half: float) -> PackedVector2Array:
	var axes := PackedVector2Array()
	for i in count:
		var angle := TAU*i/count+rotation
		if absf(angle_difference(angle,escape_angle))<gap_half or absf(angle_difference(angle,escape_angle+PI))<gap_half:
			continue
		axes.append(Vector2.from_angle(angle))
	return axes

static func wall_rows(field: Rect2, gap_y: float, spacing := WALL_SPACING, gap := WALL_GAP) -> PackedFloat32Array:
	var rows := PackedFloat32Array()
	var count := maxi(1, ceili(field.size.y / spacing))
	for i in count:
		var y := field.position.y + field.size.y * (i + 0.5) / count
		if absf(y - gap_y) >= gap * 0.5:
			rows.append(y)
	return rows

# Dense horizontal rain, with two readable moving safe passages.
static func sanctuary_columns(field: Rect2, wave_index: int, spacing := SANCTUARY_SPACING, gap := SANCTUARY_GAP) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	var count := maxi(1, ceili(field.size.x / spacing))
	var half_gap := minf(gap * 0.5, field.size.x * 0.08)
	var shift := sin(wave_index * 0.75) * field.size.x * 0.10
	var first := field.position.x + field.size.x * 0.30 + shift
	var second := field.position.x + field.size.x * 0.70 + shift
	for i in count:
		var x := field.position.x + field.size.x * (i + 0.5) / count
		if absf(x-first) >= half_gap and absf(x-second) >= half_gap:
			result.append(x)
	return result

# Start outside the arena; only sanctuary projectiles ignore terrain walls.
static func sanctuary_spawn_y(field: Rect2) -> float:
	return field.position.y-80.0

func _advance_sanctuary(now: float, bullets: BulletField) -> void:
	if now < sanctuary_next:
		return
	var down := phase==1 or sanctuary_wave%2==0
	var y := sanctuary_active_y if down else sanctuary_field.end.y+80.0
	var direction := Vector2.DOWN if down else Vector2.UP
	for x in sanctuary_columns(sanctuary_field,sanctuary_wave,tuning.sanctuary[0],tuning.sanctuary[1]):
		bullets.spawn(Vector2(x,y),direction*float(tuning.sanctuary[4]),1,tuning.sanctuary[5],12.0,BulletField.BOSS_SANCTUARY)
	sanctuary_wave += 1
	sanctuary_next = now+float(tuning.sanctuary[3]) if sanctuary_wave < int(tuning.sanctuary[2]) else INF

func _emit_wall(bullets: BulletField, field: Rect2, left: bool, gap: float) -> void:
	var x := field.position.x+20.0 if left else field.end.x-20.0
	var direction := Vector2.RIGHT if left else Vector2.LEFT
	for y in wall_rows(field,gap,tuning.wall[0],tuning.wall[1]):
		_emit(bullets,Vector2(x,y),direction,tuning.wall[4],tuning.wall[5],BulletField.BOSS_SANCTUARY)

func _advance_wall_queue(now: float, bullets: BulletField) -> void:
	for i in range(wall_queue.size()-1,-1,-1):
		var item: Dictionary = wall_queue[i]
		if now>=item.fire:
			_emit_wall(bullets,item.field,item.left,item.gap)
			wall_queue.remove_at(i)

# Read the existing battle grid only on the tactical review tick.
func _near_melee(center: Vector2, radius: float) -> Array[BattalionBattle.Soldier]:
	var result: Array[BattalionBattle.Soldier] = []
	if legion == null:
		return result
	var low := legion._cell(center - Vector2.ONE * radius)
	var high := legion._cell(center + Vector2.ONE * radius)
	for y in range(low.y,high.y+1):
		for x in range(low.x,high.x+1):
			for unit: BattalionBattle.Soldier in legion._grid.get(Vector2i(x,y),[]):
				if unit.team == 0 and unit.active and unit.hp > 0.0 and unit.field_role in [BattalionBattle.Role.SKELETON, BattalionBattle.Role.GIANT_SKELETON, BattalionBattle.Role.KNIGHT] and unit.position.distance_squared_to(center) <= radius*radius:
					result.append(unit)
	return result

func _safe_destination(radius: float, field: Rect2, cover: FormationCover, player: Vector2) -> Vector2:
	var area := field.grow(-hit_radius-8.0)
	var best := Vector2.INF
	var best_score := -INF
	for i in 12:
		var point := (position + Vector2.from_angle(TAU*i/12.0)*radius).clamp(area.position,area.end)
		if point.distance_to(position) < 60.0:
			continue
		if cover != null and not cover.outside_ruins(point,point,hit_radius+4.0).is_equal_approx(point):
			continue
		if cover != null and not cover.clear_travel(position,point,hit_radius):
			continue
		var score := 0.0
		var nearest := THREAT_RADIUS
		for unit in _near_melee(point,THREAT_RADIUS):
			var distance := unit.position.distance_to(point)
			nearest = minf(nearest,distance)
			score -= (THREAT_RADIUS-distance)*0.35
		score += nearest + minf(point.distance_to(player),300.0)*0.08
		if score > best_score:
			best_score = score
			best = point
	return best

func _advance_defense(now: float, _delta: float, player: Vector2, _barriers: BarrierSystem, bullets: BulletField, cover: FormationCover, field: Rect2) -> bool:
	if not opening_done:
		if defense == "opening":
			if now < defense_at:
				return true
			for ring in 2:
				for i in 80:
					_emit(bullets,position,Vector2.from_angle(TAU*i/80.0+ring*0.035),210.0+ring*100.0,1.2)
			opening_done = true
			defense = ""
			next_at = now+0.55
		elif now >= opening_at:
			_begin_defense("opening",now,0.65)
		return true
	if now < review_at:
		return false
	review_at = now+0.2
	nearest_melee = INF
	for unit in _near_melee(position,THREAT_RADIUS):
		nearest_melee = minf(nearest_melee,position.distance_to(unit.position))
	retreat_goal = Vector2.INF
	if nearest_melee < float(tuning.move[2]):
		retreat_goal = _safe_destination(tuning.move[2],field,cover,player)
	return false

func _release_pulse(now: float, player: Vector2, radius: float, damage: float) -> void:
	pulse_fx_at = now
	if player.distance_to(defense_origin) <= radius+BattleStage.BULLET_HELL_HIT_RADIUS:
		pattern_damage += damage
	if legion != null:
		for unit in legion.living_targets(0):
			if not unit is BattalionBattle.Soldier or unit.position.distance_to(defense_origin)>radius+unit.hit_radius:
				continue
			var soldier := unit as BattalionBattle.Soldier
			var outward := defense_origin.direction_to(soldier.position)
			if outward == Vector2.ZERO:
				outward = Vector2.RIGHT
			soldier.take_damage(soldier.support.remaining_damage(damage,legion.clock),legion.clock)
			legion._mark_hit(soldier,outward,false,CombatEffects.now())
			if soldier.hp>0.0:
				legion._constrain_soldier_step(soldier,legion._within_field(soldier.position+outward*180.0))
				soldier.velocity = Vector2.ZERO
				soldier.stun_until = maxf(soldier.stun_until,legion.clock+0.25)

func begin_awakening(clock: float) -> void:
	if phase==2 or awakening or hp<=0.0:
		return
	hp = max_hp*0.5
	awakening = true
	awaken_pending = true
	awaken_at = clock
	defense = ""
	defense_origin = position
	retreat_goal = Vector2.INF
	aiming = false
	wave = 0
	opening_done = true
	stun_until = clock
	beam_until = -INF
	extra_beams.clear()
	wall_queue.clear()
	sanctuary_next = INF
	pattern_field.clear()
	blade_queue.clear()
	blade_releases.clear()
	convergence_queue.clear()

func _advance_awakening(now: float, player: Vector2, bullets: BulletField) -> void:
	if awaken_pending:
		bullets.clear()
		awaken_pending = false
	if now-awaken_at >= 1.3 and phase==1:
		phase = 2
		tuning = Patterns.PHASE_TWO
		if phase2_sprite != null:
			sprite = phase2_sprite
			miniature = true
	if now-awaken_at < AwakenFX.DURATION:
		return
	awakening = false
	_release_pulse(now,player,float(tuning.awakening_pulse[0]),float(tuning.awakening_pulse[1]))
	for ring in 2:
		for i in 96:
			_emit(bullets,position,Vector2.from_angle(TAU*i/96.0+ring*0.035),260.0+ring*90.0,1.5)
	_spell_bag.clear()
	_reserved_spell = -1
	_last_spell = -1
	next_at = now+0.65
	review_at = now

func _begin_defense(kind: String, now: float, warning: float) -> void:
	defense = kind
	defense_started = now
	defense_at = now+warning
	defense_origin = position
	# Interrupt casting; existing live projectiles remain, pending attacks are cancelled.
	aiming = false
	wave = 0
	blade_queue.clear()
	convergence_queue.clear()
	pattern_field.clear()

func defense_label() -> String:
	if awakening:
		return "ROYAL AWAKENING"
	match defense:
		"opening": return "ROYAL OVERTURE"
	return "RETREAT" if retreat_goal.is_finite() else ""

func hit_lightning(clock: float, duration := BattleSpells.LIGHTNING_STUN) -> void:
	if not active or hp <= 0.0 or awakening:
		return
	_cancel_reserved_spell()
	stun_until = maxf(stun_until, clock + duration)
	defense = ""
	pattern_field.clear()
	blade_queue.clear()
	blade_releases.clear()
	convergence_queue.clear()
	aiming = false
	wave = 0
	beam_until = -INF
	beam_damage = 0.0
	next_at = maxf(next_at, stun_until + 0.6)

func take_damage(amount: float, clock: float) -> void:
	if awakening:
		return
	if phase==1 and amount>0.0 and hp>0.0 and hp-amount<=max_hp*0.5:
		begin_awakening(clock)
		return
	var was_alive := hp > 0.0
	var before := hp
	super(amount, clock)
	if hp < before and clock - hit_flash_at >= 0.16:
		hit_flash_at = clock
	if was_alive and hp <= 0.0:
		defeated_at = clock
		extra_beams.clear()
		wall_queue.clear()
		sanctuary_next = INF
		defense = ""
		pattern_field.clear()
		blade_queue.clear()
		blade_releases.clear()
		convergence_queue.clear()
		aiming = false
		beam_until = -INF

func _emit(bullets: BulletField, origin: Vector2, direction: Vector2, speed: float, power: float, kind := BulletField.BOSS_ORB) -> void:
	bullets.spawn(origin + direction * (EMITTER_RADIUS if origin.is_equal_approx(position) else 32.0), direction * speed, 1, power, 12.0, kind)

func _trace_beam(player: Vector2, barriers: BarrierSystem, delta: float) -> void:
	var damaged_walls := {}
	var main := _beam_contact(aim,beam_started,barriers,delta,damaged_walls)
	beam_end = main.end
	beam_blocked = main.blocked
	for ray in extra_beams:
		var contact := _beam_contact(ray.axis,ray.start,barriers,delta,damaged_walls)
		ray.end = contact.end
		ray.blocked = contact.blocked
	beam_damage = beam_damage_at(player,BattleStage.BULLET_HELL_HIT_RADIUS,delta)

func _beam_contact(axis: Vector2, started: float, barriers: BarrierSystem, delta: float, damaged_walls: Dictionary) -> Dictionary:
	var extension := clampf((barriers.clock-started)/BeamVisual.EXTENSION,0.0,1.0)
	var end := position+axis*(arena_field.size.length()+100.0)*extension
	var nearest := position.distance_to(end)
	var blocker: BarrierSystem.Wall
	if extension>0.0:
		for wall in barriers.walls:
			if wall.team!=0 or (wall.hp<=0.0 and not damaged_walls.has(wall)) or wall.deploy_at>barriers.clock:
				continue
			for i in range(1,wall.points.size()):
				var hit: Variant = Geometry2D.segment_intersects_segment(position,end,wall.points[i-1],wall.points[i])
				if hit is Vector2 and position.distance_to(hit)<nearest:
					nearest = position.distance_to(hit)
					blocker = wall
	if blocker!=null and not damaged_walls.has(blocker):
		damaged_walls[blocker] = true
		blocker.hp = maxf(0.0,blocker.hp-13.0*delta)
	return {"end":position+axis*nearest,"blocked":blocker!=null}

func beam_damage_at(point: Vector2, radius: float, delta: float) -> float:
	var reach := float(tuning.beam[1])*0.5+radius
	if position.distance_squared_to(beam_end)>0.001 and point.distance_to(Geometry2D.get_closest_point_to_segment(point,position,beam_end))<=reach:
		return float(tuning.beam[4])*delta
	for ray in extra_beams:
		var tip: Vector2 = ray.end
		if position.distance_squared_to(tip)>0.001 and point.distance_to(Geometry2D.get_closest_point_to_segment(point,position,tip))<=reach:
			return float(tuning.beam[4])*delta
	return 0.0

func spell_color() -> Color:
	if phase==2:
		return Color("#ff79b6")
	match spell:
		Spell.CONVERGENCE:
			return Color("#ff657d")
		Spell.AIMED, Spell.BLADES:
			return Color("#71cfff")
		Spell.BEAM, Spell.CROSS:
			return Color("#ffdb81")
		Spell.WALLS, Spell.SANCTUARY:
			return Color("#c99aff")
	return Color("#ffb9c9")

func cast_progress(now: float) -> float:
	return clampf((now-cast_at)/maxf(cast_duration,0.01),0,1) if aiming else 0.0

func visual_frame(now: float) -> int:
	if hp <= 0.0:
		return 3
	if awakening or not defense.is_empty():
		return 2 if miniature else 1
	if miniature and ((spell in [Spell.CROSS, Spell.WALLS] and (aiming or wave > 0)) or now < beam_until or (spell == Spell.SANCTUARY and (aiming or wave > 0))):
		return 2
	return 1 if aiming or wave > 0 or not blade_queue.is_empty() or not convergence_queue.is_empty() or now < beam_until or now - release_at < 0.18 else 0

func _sigil(canvas: CanvasItem, point: Vector2, radius: float, angle: float, ink: Color) -> void:
	canvas.draw_arc(point, radius, 0, TAU, 64, ink, 1.5, true)
	canvas.draw_arc(point, radius * 0.82, 0, TAU, 48, Color(ink, ink.a * 0.6), 1.0, true)
	for i in 6:
		var axis := Vector2.RIGHT.rotated(angle + i * TAU / 6.0)
		canvas.draw_line(point + axis * radius * 0.84, point + axis * radius, ink, 2.0, true)
		var side := axis.orthogonal() * 4.0
		var tip := point + axis * radius
		canvas.draw_polyline(PackedVector2Array([tip - axis * 7.0, tip + side, tip + axis * 7.0, tip - side, tip - axis * 7.0]), ink, 1.3, true)

func draw_lord(canvas: CanvasItem, point: Vector2, now: float) -> void:
	var fade := 1.0 if hp > 0.0 else 1.0 - clampf((now - defeated_at) / 1.2, 0.0, 1.0)
	if fade <= 0.0:
		return
	var ink := Color("#e46bb4") if phase==2 else Color("#ffd18a")
	var casting := visual_frame(now) in [1, 2]
	if casting:
		ink = spell_color()
	pattern_field.draw(canvas, now)
	if awakening:
		AwakenFX.draw(canvas,point,now-awaken_at)
	if phase==2 and hp>0.0:
		_sigil(canvas,point-Vector2(0,48),92.0,now*0.9,Color("#d55bad",0.65))
	if not defense.is_empty():
		var progress := clampf((now-defense_started)/maxf(0.01,defense_at-defense_started),0.0,1.0)
		var color := Color("#ffc58b")
		var radius := float(tuning.awakening_pulse[0])
		_sigil(canvas,defense_origin,radius,now,Color(color,0.9))
		canvas.draw_arc(defense_origin,radius*progress,0,TAU,64,Color(color,0.65),3.0,true)
	if now-pulse_fx_at < 0.35:
		var age := clampf((now-pulse_fx_at)/0.35,0,1)
		canvas.draw_arc(defense_origin,float(tuning.awakening_pulse[0])*age,0,TAU,64,Color("#ffd5a0",1.0-age),12.0,true)
	for blade in blade_queue:
		var o: Vector2 = blade.origin
		var d: Vector2 = blade.direction
		canvas.draw_set_transform(o,d.angle(),Vector2.ONE)
		canvas.draw_texture_rect(BLADE_READY,Rect2(-22,-22,44,44),false)
		canvas.draw_set_transform(Vector2.ZERO)
		var locked: bool = blade.locked
		canvas.draw_line(o+d*23,o+d*145,Color("#d6f5ff",0.85) if locked else Color("#71cfff",0.25),2.0 if locked else 1.2,true)
	for effect in blade_releases:
		var o: Vector2 = effect.origin
		var d: Vector2 = effect.direction
		var fade_fx := clampf(1.0-(now-float(effect.start))/0.22,0,1)
		canvas.draw_set_transform(o,d.angle(),Vector2.ONE)
		canvas.draw_texture_rect(BLADE_RELEASE,Rect2(-36,-29,72,58),false,Color(1,1,1,fade_fx*0.65))
		canvas.draw_set_transform(Vector2.ZERO)
	var release := clampf(1.0 - (now - release_at) / 0.20, 0.0, 1.0)
	if hp > 0.0:
		canvas.draw_circle(point, 49.0, Color("#241525", 0.24), true, -1.0, true)
		_sigil(canvas, point, EMITTER_RADIUS, now * 0.55, Color(ink, 0.8 if casting else 0.30))
		if casting:
			for i in 6:
				var orb := point + Vector2.RIGHT.rotated(now * 0.55 + i * TAU / 6.0) * EMITTER_RADIUS
				canvas.draw_circle(orb, 6.0 + release * 3.0, Color(ink, 0.36), true, -1.0, true)
				canvas.draw_circle(orb, 2.5, Color("#fff0cc"), true, -1.0, true)
		if release > 0.0:
			canvas.draw_arc(point, EMITTER_RADIUS + (1.0 - release) * 28.0, 0, TAU, 48, Color(ink, release * 0.65), 2.0, true)
		if aiming and spell == Spell.SANCTUARY:
			for x in sanctuary_columns(arena_field,0,tuning.sanctuary[0],tuning.sanctuary[1]):
				canvas.draw_line(Vector2(x,arena_field.position.y+4.0),Vector2(x,arena_field.position.y+42.0),Color("#a4ddff",0.65),3.0,true)
		elif aiming and spell == Spell.BEAM:
			var axes := [aim] if phase==1 else [aim,aim.rotated(-0.50),aim.rotated(0.50)]
			for axis: Vector2 in axes:
				var end := point+axis*(arena_field.size.length()+100.0)
				canvas.draw_line(point,end,Color(ink,0.13),tuning.beam[1],true)
				canvas.draw_line(point,end,Color(ink,0.75),3.0,true)
		elif aiming and spell in [Spell.AIMED, Spell.RING]:
			var spread := PI if spell == Spell.RING else 0.38
			canvas.draw_arc(point, EMITTER_RADIUS + 12.0, aim.angle() - spread, aim.angle() + spread, 48, Color(ink, 0.8), 2.5, true)
		if beam_until>-INF and now-beam_until<BeamVisual.FADE_TIME:
			var fade_beam := 1.0-clampf((now-beam_until)/BeamVisual.FADE_TIME,0,1)
			BeamVisual.draw_boss(canvas,position,beam_end,float(tuning.beam[1])*fade_beam,now-beam_started,fade_beam,beam_blocked)
			for ray in extra_beams:
				if now>=ray.start:
					BeamVisual.draw_boss(canvas,position,ray.end,float(tuning.beam[1])*fade_beam,now-float(ray.start),fade_beam,ray.blocked)

	var frame := visual_frame(now)
	var float_offset := sin(now * 2.6) * 3.0 if hp > 0.0 else 0.0
	var rect := Rect2(point - Vector2(78, 129 + float_offset), Vector2(156, 156))
	var flash := clampf(1.0 - (now - hit_flash_at) / 0.10, 0.0, 1.0)
	if sprite != null:
		var cell := Vector2(sprite.get_width() / 4.0, sprite.get_height())
		var source := Rect2(Vector2(frame * cell.x, 0), cell)
		canvas.draw_texture_rect_region(sprite, rect, source, Color((1.0 if phase==1 or phase2_sprite!=null else 1.25)+flash*0.5, (1.0 if phase==1 or phase2_sprite!=null else 0.62)+flash*0.5,1.0+flash*0.5,fade))
	else:
		canvas.draw_circle(point, hit_radius, Color("#71364b", fade), true, -1.0, true)
	if casting and hp > 0.0:
		var focus := point + Vector2(38,-57-float_offset)
		var glow := 9.0 + cast_progress(now)*8.0
		canvas.draw_circle(focus,glow,Color(ink,0.20),true,-1,true)
		canvas.draw_arc(focus,glow,0,TAU,24,ink,2,true)
		canvas.draw_circle(focus,3.0,Color.WHITE,true,-1,true)
		if spell == Spell.BLADES:
			canvas.draw_texture_rect(BLADE_READY,Rect2(focus-Vector2(20,20),Vector2(40,40)),false)
		elif spell == Spell.CROSS:
			canvas.draw_texture_rect(JUDGMENT_MARK,Rect2(focus-Vector2(23,23),Vector2(46,46)),false)
	if flash > 0.0 and hp > 0.0:
		canvas.draw_arc(point, hit_radius + 10.0 + (1.0 - flash) * 10.0, 0, TAU, 32, Color("#fff3dd", flash * 0.7), 1.5, true)
