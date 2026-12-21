extends FieldBoss
## Standalone bullet-hell encounter; shares the existing target and projectile pipeline.
const ContactShadow := preload("res://ui/combat/contact_shadow.gd")
const LORD_HP := 600.0
const ART := "res://art/units/bosses/lord_mage.webp"
const NAMES := ["Aimed volley", "Crimson convergence", "Royal rings", "Judgment beam", "Astral Trinity", "Royal blades", "Cross judgment", "Crossing walls"]
enum Spell { AIMED, CONVERGENCE, RING, BEAM, SPIRAL, BLADES, CROSS, WALLS }
const Patterns = preload("res://battlefield/encounters/lord_mage_patterns.gd")
const BodyAnimation = preload("res://battlefield/encounters/lord_mage_animation.gd")
var body_animation := BodyAnimation.new()
const GrimoireVisual = preload("res://battlefield/encounters/lord_mage_grimoire.gd")
var grimoire_visual := GrimoireVisual.new()
const AwakenFX = preload("res://battlefield/encounters/lord_mage_awaken_fx.gd")
const PHASE2_ART := "res://art/units/bosses/lord_mage_phase2_miniature.webp"
var phase := 1
var tuning: Dictionary = Patterns.PHASE_ONE
var awakening := false
var awaken_at := -INF
var awaken_pending := false
var phase2_sprite: Texture2D
const BeamPaths = preload("res://battlefield/encounters/lord_beam_paths.gd")
var beam_paths: Array[PackedVector2Array] = []
var beam_warning_segments := PackedVector2Array()
var beam_live_segments := PackedVector2Array()
var _beam_draw_segments: Array[Dictionary] = []
var _beam_path_revision := 0
# Per-segment canvas culling preserves the original draw order and pixels.
var split_beam_visuals := true
# Full, unobstructed rays have immutable geometry until the next cast.
var reuse_full_beam_trace := true
var _beam_full_paths: Array[PackedVector2Array] = []
var _beam_full_ready := false
var beam_full_trace_builds := 0
var beam_full_trace_hits := 0
var wall_queue: Array[Dictionary] = []
const PatternField = preload("res://battlefield/encounters/boss_pattern_field.gd")
var pattern_field := PatternField.new()
var pattern_damage := 0.0
var cast_duration := 0.0
const Blades = preload("res://battlefield/encounters/lord_mage_blades.gd")
var blades := Blades.new()
const BLADE_READY := preload("res://art/units/bosses/effects/blade_ready.webp")
const JUDGMENT_MARK := preload("res://art/units/bosses/effects/judgment_warning.webp")
const AWAKEN_GLOW := preload("res://art/units/bosses/effects/awakening_glow.svg")
# Feature positions measured from the current 4-cell phase-II atlas, in normalized cell coordinates.
const AWAKEN_EYES := [Vector2(0.539,0.190),Vector2(0.485,0.195),Vector2(0.548,0.290)]
const AWAKEN_HANDS := [
	[Vector2(0.413,0.475),Vector2(0.657,0.451)],
	[Vector2(0.375,0.261),Vector2(0.644,0.386)],
	[Vector2(0.365,0.415),Vector2(0.700,0.427)]
]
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
const SPIRAL_RADIUS := 38.0
const SPIRAL_PLAYER_CLEARANCE := 160.0
const SPIRAL_WINDUP := 0.8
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
var spiral_centers := PackedVector2Array()
var spiral_wave := 0
var spiral_next := INF
var spiral_visual_until := -INF
var beam_until := -INF
var beam_damage := 0.0
const BEAM_DAMAGE_INTERVAL := 0.5
const BEAM_WALL_DAMAGE := 7.0
var _beam_target_ready: Dictionary = {}
var _beam_wall_ready: Dictionary = {}
var _beam_clock := 0.0
var player_beam_guard: PlayerShield
var incoming_player_beam := false
var _beam_shield_ready := -INF
var _beam_shield_paid_this_tick := false
var _beam_has_shield_cutoff := false
var sprite: Texture2D
var miniature := false
var defeated_at := -INF
var anchor: Vector2
const PersonalShield = preload("res://battlefield/encounters/lord_mage_shield.gd")
var personal_shield := PersonalShield.new()
var arena_field: Rect2
const THREAT_RADIUS := 300.0
const KEEP_DISTANCE := 220.0
const PULSE_RADIUS := 220.0
# Arena/battle owns this encounter; the boss only observes the current army.
# A strong backlink would retain both ref-counted objects after a restart.
var _legion_ref: WeakRef
var legion: BattalionBattle:
	get:
		return _legion_ref.get_ref() as BattalionBattle if _legion_ref!=null else null
	set(value):
		_legion_ref=weakref(value) if value!=null else null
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
# One committed reposition at a time: the body is planted while casting and only
# glides between spells, so authored poses never slide across the floor.
var move_goal := Vector2.INF
var move_retreat := false
var move_started := -INF
var move_rest_until := -INF
var _patrol_side := 1.0
const MOVE_ARRIVE := 3.0
const MOVE_REST := 0.25
const MOVE_CAST_DELAY := 0.9
const PATROL_MIN := 40.0
const PATROL_MAX_TIME := 1.2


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

func activate_for_combat(now:float) -> void:
	if active or hp<=0.0:return
	active=true
	arrives_at=now
	next_at=now+2.15
	opening_at=now+1.5

func uses_army_front_targets() -> bool:
	return false

func advance(delta: float, player: Vector2, _front: Vector2, _fire_line: Vector2, barriers: BarrierSystem, bullets: BulletField,
		bodies: PackedVector2Array, _rallied := false, _taunted := false, _cover: FormationCover = null, field := Rect2()) -> void:
	if hp>0.0 and not awakening and not is_planted(barriers.clock):
		body_animation.update_facing(position.x-previous.x,player.x-position.x,false)
	previous = position
	beam_damage = 0.0
	pattern_damage = 0.0
	pattern_field.shield_blocks=0
	arena_field = field
	var now := barriers.clock
	if hp <= 0.0:
		return
	if not active:
		if now < arrives_at:
			return
		activate_for_combat(now)
	if phase==1 and not awakening and hp<=max_hp*0.5:
		begin_awakening(now)
	if awakening:
		_advance_awakening(now,player,bullets)
		return
	_advance_wall_queue(now,bullets)
	# Already released sigils continue independently of the caster.
	_advance_spiral(now,bullets)
	if now < stun_until:
		_cancel_reserved_spell()
		defense = ""
		retreat_goal = Vector2.INF
		_end_move(now)
		pattern_field.clear()
		blades.clear()
		convergence_queue.clear()
		beam_until = -INF
		_clear_beam_paths()
		aiming = false
		wave = 0
		next_at = maxf(next_at, stun_until + 0.6)
		return
	personal_shield.tick(now,delta,attack_center(),attack_radius(),get_instance_id(),bullets,phase,incoming_player_beam)
	pattern_damage = pattern_field.advance(now, player, BattleStage.BULLET_HELL_HIT_RADIUS,player_beam_guard,barriers)
	if not pattern_field.fired_hazards.is_empty():
		_commit_spell(Spell.CROSS)
		body_animation.notify_release(now)
		for hazard in pattern_field.fired_hazards:
			_hold_grimoire(Spell.CROSS,float(hazard.end)+0.30)
	# Independent summons use a fixed per-sword preparation time.
	var blades_were_busy := blades.busy()
	for blade in blades.advance(now,player,field,_cover):
		_commit_spell(Spell.BLADES)
		bullets.spawn(blade.origin,blade.direction*float(tuning.blade.speed),1,float(tuning.blade.damage),12.0,BulletField.BOSS_BLADE)
		release_at = now
		body_animation.notify_release(now)
		_hold_grimoire(Spell.BLADES,now+0.30)
	if blades_were_busy and not blades.busy():
		# A completely blocked spawn area does not consume an unfired reserved spell.
		_cancel_reserved_spell()
		next_at = maxf(next_at,now+1.3*float(tuning.recovery))
	for i in range(convergence_queue.size()-1,-1,-1):
		var ring: Dictionary = convergence_queue[i]
		if now >= ring.fire:
			_commit_spell(Spell.CONVERGENCE)
			grimoire_convergence_until = maxf(grimoire_convergence_until,now+float(ring.radius)/float(tuning.convergence[4])+0.30)
			body_animation.notify_release(now)
			for axis: Vector2 in ring.axes:
				bullets.spawn(ring.center + axis * float(ring.radius), -axis * float(tuning.convergence[4]), 1, float(tuning.convergence[5]), float(ring.radius) / float(tuning.convergence[4]), BulletField.BOSS_ORB)
			convergence_queue.remove_at(i)
	if now < beam_until:
		_trace_beam(player, barriers, delta)
		return
	elapsed += delta
	if _advance_defense(now, delta, player, barriers, bullets, _cover, field):
		return
	_advance_move(now,delta,field,_cover)
	if blades.busy() or now < next_at:
		return
	if not aiming and wave == 0:
		if _reserved_spell >= 0:
			return
		# Finish a short glide before planting; a long one is cut off.
		if move_goal.is_finite():
			if now-move_started < MOVE_CAST_DELAY:
				return
			_end_move(now)
		spell = _reserve_spell()
		if spell == Spell.SPIRAL:
			spiral_centers = spiral_positions(field,player)
			spiral_wave = 0
		aim = position.direction_to(player)
		if aim == Vector2.ZERO:
			aim = Vector2.DOWN
		body_animation.face_toward(aim.x)
		aiming = true
		cast_at = now
		# Convergence keeps the same warning but phase two closes faster.
		cast_duration = SPIRAL_WINDUP if spell == Spell.SPIRAL else 0.50 if spell == Spell.CONVERGENCE else (float(tuning.beam[2]) if spell == Spell.BEAM else (0.75 if spell >= Spell.BLADES else 0.50)*float(tuning.cast))
		next_at = now + cast_duration
		if spell == Spell.BEAM:
			_prepare_beam()
		return
	aiming = false
	if spell not in [Spell.BLADES, Spell.CONVERGENCE, Spell.CROSS]:
		_commit_spell(spell)
	release_at = now
	if spell not in [Spell.BLADES, Spell.CONVERGENCE, Spell.CROSS]:
		body_animation.notify_release(now)
		_hold_grimoire(spell,now+0.30)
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
				_emit(bullets,position,Vector2.from_angle(angle),tuning.ring[3],tuning.ring[4],BulletField.BOSS_RING)
		Spell.BEAM:
			beam_started = now
			_beam_target_ready.clear()
			_beam_wall_ready.clear()
			_beam_shield_ready=-INF
			beam_until = now+float(tuning.beam[3])
			_hold_grimoire(Spell.BEAM,beam_until+0.30)
			_trace_beam(player,barriers,delta)
		Spell.SPIRAL:
			spiral_wave = 0
			spiral_next = now
			spiral_visual_until = now+float(tuning.spiral.duration)+0.30
			_advance_spiral(now,bullets)
		Spell.BLADES:
			blades.begin(now,tuning.blade)
			blades.summon_due(now,player,field,_cover)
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
		var recovery_time := 1.3 if spell == Spell.CONVERGENCE else (1.3 if spell >= Spell.BLADES else 0.32)*float(tuning.recovery)
		next_at = maxf(now,beam_until) + recovery_time
		if spell == Spell.SPIRAL:
			next_at = now+float(tuning.spiral.duration)+1.3
		if spell == Spell.CONVERGENCE:
			# Recovery begins only after the final ring reaches its original center.
			for ring in convergence_queue:
				next_at = maxf(next_at,float(ring.fire)+float(ring.radius)/float(tuning.convergence[4])+recovery_time)
	else:
		next_at = now + interval

## Casting, volleys, summons and the short release follow-through keep the feet planted.
func is_planted(now: float) -> bool:
	return aiming or wave>0 or now<beam_until or blades.busy() or not convergence_queue.is_empty() or now-release_at<0.25

func is_moving() -> bool:
	return move_goal.is_finite()

func _end_move(now: float) -> void:
	if move_goal.is_finite():
		move_rest_until = now+MOVE_REST
	move_goal = Vector2.INF
	move_retreat = false

func _advance_move(now: float, delta: float, field: Rect2, cover: FormationCover) -> void:
	if is_planted(now):
		return
	if retreat_goal.is_finite() and not move_retreat and now>=move_rest_until:
		# Commit to one escape; it is not re-aimed every tactical review.
		move_goal = retreat_goal
		move_retreat = true
		move_started = now
	elif not move_goal.is_finite() and now>=move_rest_until and now<next_at-0.45:
		# A single patrol leg that fits inside the recovery gap.
		_patrol_side = -_patrol_side
		var patrol := anchor+Vector2(_patrol_side*field.size.x*0.19,0.0)
		var reach := float(tuning.move[0])*minf(next_at-now-0.3,PATROL_MAX_TIME)
		var goal := position.move_toward(patrol,reach)
		if goal.distance_to(position)>=PATROL_MIN:
			move_goal = goal
			move_started = now
	if not move_goal.is_finite():
		return
	var area := field.grow(-hit_radius-4.0)
	move_goal = move_goal.clamp(area.position,area.end)
	var speed := float(tuning.move[1] if move_retreat else tuning.move[0])*movement_factor(now)
	var step := position.move_toward(move_goal,speed*delta)
	var next := step if cover == null else cover.constrain_step(position,step,hit_radius)
	var progress := next.distance_to(position)
	position = next
	# Arrived, or pressed against cover: stop instead of gliding in place.
	if position.distance_to(move_goal)<=MOVE_ARRIVE or progress<speed*delta*0.15:
		_end_move(now)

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
	if _reserved_spell==Spell.SPIRAL and not is_finite(spiral_next):
		spiral_centers.clear()
		spiral_visual_until=-INF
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

# Three fixed emitters. Prefer the closest safe triangular layout to pressure
# the player without spawning on them; never track after the warning appears.
static func spiral_positions(field: Rect2, player: Vector2) -> PackedVector2Array:
	var result := PackedVector2Array()
	var best_clearance := -1.0
	var safe_clearance := INF
	var safe_result := PackedVector2Array()
	for layout in [[Vector2(0.24,0.32),Vector2(0.76,0.32),Vector2(0.50,0.76)],[Vector2(0.24,0.76),Vector2(0.76,0.76),Vector2(0.50,0.32)]]:
		var points := PackedVector2Array()
		var clearance := INF
		for uv: Vector2 in layout:
			var point := field.position+field.size*uv
			points.append(point)
			clearance = minf(clearance,point.distance_squared_to(player))
		if clearance>best_clearance:
			best_clearance=clearance
			result=points
		if clearance>=SPIRAL_PLAYER_CLEARANCE*SPIRAL_PLAYER_CLEARANCE and clearance<safe_clearance:
			safe_clearance=clearance
			safe_result=points
	return safe_result if not safe_result.is_empty() else result

static func spiral_angle(index: int, arm: int, wave_index: int, config: Dictionary, _phase_id: int) -> float:
	var spin := -1.0 if index==1 else 1.0
	return index*TAU/9.0+TAU*arm/int(config.arms)+spin*deg_to_rad(float(config.rotation))*wave_index

# Start outside the arena; all boss projectile kinds ignore neutral terrain.
const OFFSCREEN_SPAWN_MARGIN := 80.0

static func wall_spawn_x(field: Rect2, left: bool) -> float:
	return field.position.x-OFFSCREEN_SPAWN_MARGIN if left else field.end.x+OFFSCREEN_SPAWN_MARGIN

func _advance_spiral(now: float, bullets: BulletField) -> void:
	if now+0.00001 < spiral_next:
		return
	var config: Dictionary = tuning.spiral
	var arms: int = config.arms
	for index in spiral_centers.size():
		for arm in arms:
			var axis := Vector2.from_angle(spiral_angle(index,arm,spiral_wave,config,phase))
			bullets.spawn(spiral_centers[index]+axis*SPIRAL_RADIUS,axis*float(config.speed),1,float(config.damage),12.0,BulletField.BOSS_SANCTUARY)
	_hold_grimoire(Spell.SPIRAL,now+0.30)
	spiral_wave += 1
	spiral_next = spiral_next+float(config.interval) if spiral_wave < ceili(float(config.duration)/float(config.interval)) else INF

func _spiral_visible(now: float) -> bool:
	return not spiral_centers.is_empty() and ((aiming and spell==Spell.SPIRAL) or is_finite(spiral_next) or now<spiral_visual_until)

func _draw_spiral(canvas: CanvasItem, now: float) -> void:
	var config: Dictionary = tuning.spiral
	var opacity := 1.0
	if aiming and spell==Spell.SPIRAL:
		opacity=0.55+0.45*cast_progress(now)
	elif not is_finite(spiral_next):
		opacity=clampf((spiral_visual_until-now)/0.30,0.0,1.0)
	var ink := Color(SpellPalette.color_for(Spell.SPIRAL),opacity)
	for index in spiral_centers.size():
		var center := spiral_centers[index]
		canvas.draw_circle(center,SPIRAL_RADIUS,Color(ink,opacity*0.12),true,-1.0,true)
		_sigil(canvas,center,SPIRAL_RADIUS,spiral_angle(index,0,spiral_wave,config,phase),ink)
		for arm in int(config.arms):
			var axis := Vector2.from_angle(spiral_angle(index,arm,spiral_wave,config,phase))
			canvas.draw_line(center+axis*19.0,center+axis*SPIRAL_RADIUS,Color(ink,opacity*0.9),2.0,true)
		canvas.draw_circle(center,4.5,Color("#f1ddff",opacity),true,-1.0,true)

func _emit_wall(bullets: BulletField, field: Rect2, left: bool, gap: float) -> void:
	var x := wall_spawn_x(field,left)
	var direction := Vector2.RIGHT if left else Vector2.LEFT
	for y in wall_rows(field,gap,tuning.wall[0],tuning.wall[1]):
		bullets.spawn(Vector2(x,y),direction*float(tuning.wall[4]),1,float(tuning.wall[5]),12.0,BulletField.BOSS_WALL)

func _advance_wall_queue(now: float, bullets: BulletField) -> void:
	for i in range(wall_queue.size()-1,-1,-1):
		var item: Dictionary = wall_queue[i]
		if now>=item.fire:
			_emit_wall(bullets,item.field,item.left,item.gap)
			_hold_grimoire(Spell.WALLS,now+0.30)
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
			if legion.try_duel_priest_escape(soldier, damage, defense_origin):
				continue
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
	personal_shield.interrupt(clock,attack_center())
	awakening = true
	awaken_pending = true
	awaken_at = clock
	body_animation.clear_release()
	grimoire_hold_until = -INF
	grimoire_hold_pattern = -1
	grimoire_convergence_until = -INF
	grimoire_visual.reset_visual()
	defense = ""
	defense_origin = position
	retreat_goal = Vector2.INF
	_end_move(clock)
	aiming = false
	wave = 0
	opening_done = true
	stun_until = clock
	beam_until = -INF
	_clear_beam_paths()
	wall_queue.clear()
	spiral_next = INF
	spiral_centers.clear()
	spiral_visual_until = -INF
	pattern_field.clear()
	blades.clear()
	convergence_queue.clear()

func _advance_awakening(now: float, player: Vector2, bullets: BulletField) -> void:
	if awaken_pending:
		bullets.clear()
		awaken_pending = false
	if now-awaken_at >= AwakenFX.TRANSFORM_AT and phase==1:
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
	body_animation.clear_release()
	grimoire_hold_until = -INF
	grimoire_hold_pattern = -1
	grimoire_convergence_until = -INF
	grimoire_visual.reset_visual()
	defense_at = now+warning
	defense_origin = position
	# Interrupt casting; existing live projectiles remain, pending attacks are cancelled.
	_clear_beam_paths()
	aiming = false
	wave = 0
	blades.clear()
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
	personal_shield.interrupt(clock,attack_center())
	stun_until = maxf(stun_until, clock + duration)
	body_animation.clear_release()
	grimoire_hold_until = -INF
	grimoire_hold_pattern = -1
	grimoire_convergence_until = -INF
	grimoire_visual.reset_visual()
	defense = ""
	pattern_field.clear()
	blades.clear()
	convergence_queue.clear()
	aiming = false
	wave = 0
	beam_until = -INF
	_clear_beam_paths()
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
		body_animation.notify_hit(clock)
	if was_alive and hp <= 0.0:
		personal_shield.reset()
		defeated_at = clock
		_clear_beam_paths()
		wall_queue.clear()
		spiral_next = INF
		spiral_centers.clear()
		spiral_visual_until = -INF
		defense = ""
		pattern_field.clear()
		blades.clear()
		convergence_queue.clear()
		aiming = false
		beam_until = -INF

func _emit(bullets: BulletField, origin: Vector2, direction: Vector2, speed: float, power: float, kind := BulletField.BOSS_ORB) -> void:
	bullets.spawn(origin + direction * (EMITTER_RADIUS if origin.is_equal_approx(position) else 32.0), direction * speed, 1, power, 12.0, kind)

func _prepare_beam() -> void:
	_beam_full_ready=false
	_beam_full_paths.clear()
	beam_paths = BeamPaths.build(position,aim,arena_field,int(tuning.beam[0]),phase==2)
	beam_warning_segments = BeamPaths.segments(beam_paths)
	beam_live_segments.clear()
	_beam_draw_segments.clear()
	_beam_path_revision += 1

func _clear_beam_paths() -> void:
	_beam_full_ready=false
	_beam_full_paths.clear()
	if beam_paths.is_empty() and beam_warning_segments.is_empty() and beam_live_segments.is_empty():
		return
	beam_paths.clear()
	beam_warning_segments.clear()
	beam_live_segments.clear()
	_beam_draw_segments.clear()
	_beam_path_revision += 1

func beam_hazard_active(now: float) -> bool:
	return not beam_warning_segments.is_empty() and hp>0.0 and not awakening and now>=stun_until and ((aiming and spell==Spell.BEAM) or now<beam_until)

func beam_escape_goal(point: Vector2, radius: float, now: float, cover: FormationCover=null) -> Vector2:
	if not beam_hazard_active(now):
		return Vector2.INF
	# Full warned path remains conservative even when a destructible barrier
	# currently blocks it; no ally depends on a wall surviving the next tick.
	return BeamPaths.escape_goal(point,radius,float(tuning.beam[1]),beam_warning_segments,arena_field,cover)

func _full_beam_unblocked(barriers: BarrierSystem) -> bool:
	if player_beam_guard!=null and player_beam_guard.is_protecting():return false
	if beam_paths.is_empty() or barriers.clock-beam_started-0.12*(beam_paths.size()-1)<BeamVisual.EXTENSION:
		return false
	for wall in barriers.walls:
		if not wall.terrain and wall.team==0 and wall.hp>0.0 and wall.deploy_at<=barriers.clock:
			return false
	return true

func _reuse_full_trace() -> void:
	if not _beam_full_ready or _beam_full_paths!=beam_paths:
		_beam_full_ready=true
		_beam_full_paths=beam_paths.duplicate()
		beam_live_segments.clear()
		_beam_draw_segments.clear()
		for ray_index in beam_paths.size():
			var path := beam_paths[ray_index]
			for i in range(1,path.size()):
				var a := path[i-1]
				var b := path[i]
				if a.distance_to(b)<=BeamPaths.EPS or a.distance_squared_to(b)<=BeamPaths.EPS:
					continue
				beam_live_segments.append(a)
				beam_live_segments.append(b)
				_beam_draw_segments.append({"a":a,"b":b,"age":0.0,"blocked":i<path.size()-1,"ray_index":ray_index})
		beam_full_trace_builds+=1
	else:
		beam_full_trace_hits+=1
	for segment in _beam_draw_segments:
		segment.age=_beam_clock-beam_started-0.12*int(segment.ray_index)

func _trace_beam(player: Vector2, barriers: BarrierSystem, delta: float) -> void:
	_beam_clock = barriers.clock
	_beam_shield_paid_this_tick=false
	_beam_has_shield_cutoff=false
	if reuse_full_beam_trace and _full_beam_unblocked(barriers):
		_reuse_full_trace()
		beam_damage=beam_damage_at(player,BattleStage.BULLET_HELL_HIT_RADIUS,delta,0)
		return
	_beam_full_ready=false
	beam_live_segments.clear()
	_beam_draw_segments.clear()
	var damaged_walls := {}
	for ray_index in beam_paths.size():
		var path := beam_paths[ray_index]
		var age := barriers.clock-beam_started-0.12*ray_index
		if age<=0.0:
			continue
		var total := 0.0
		for i in range(1,path.size()):
			total += path[i-1].distance_to(path[i])
		var remaining := total*clampf(age/BeamVisual.EXTENSION,0.0,1.0)
		for i in range(1,path.size()):
			var a := path[i-1]
			var length := a.distance_to(path[i])
			if length<=BeamPaths.EPS:
				continue
			if remaining<=BeamPaths.EPS:
				break
			var end := path[i] if remaining>=length-BeamPaths.EPS else a.lerp(path[i],remaining/length)
			var contact := _beam_contact(a,end,barriers,damaged_walls,player)
			var tip: Vector2 = contact.end
			if a.distance_squared_to(tip)>BeamPaths.EPS:
				beam_live_segments.append(a)
				beam_live_segments.append(tip)
				# Draw a solid joint at the reflection point, not a fading tip.
				var joint := i<path.size()-1 and tip.is_equal_approx(path[i])
				_beam_draw_segments.append({"a":a,"b":tip,"age":age,"blocked":contact.blocked or joint})
				if contact.get("shield",false):
					_beam_draw_segments[-1].shield=true
					_beam_has_shield_cutoff=true
			if contact.blocked:
				break
			remaining -= length
	beam_damage = beam_damage_at(player,BattleStage.BULLET_HELL_HIT_RADIUS,delta,0)

func _beam_contact(origin: Vector2, end: Vector2, barriers: BarrierSystem, damaged_walls: Dictionary, player:=Vector2.INF) -> Dictionary:
	var nearest := origin.distance_to(end)
	var axis := origin.direction_to(end)
	var blocker: BarrierSystem.Wall
	for wall in barriers.walls:
		if wall.terrain or wall.team!=0 or (wall.hp<=0.0 and not damaged_walls.has(wall)) or wall.deploy_at>barriers.clock:
			continue
		for i in range(1,wall.points.size()):
			var hit: Variant = Geometry2D.segment_intersects_segment(origin,end,wall.points[i-1],wall.points[i])
			if hit is Vector2 and origin.distance_to(hit)<nearest:
				nearest = origin.distance_to(hit)
				blocker = wall
	if player.is_finite() and player_beam_guard!=null and (player_beam_guard.is_protecting() or _beam_shield_paid_this_tick):
		var t:=PlayerShield.beam_contact(origin,end,player,player_beam_guard.radius,float(tuning.beam[1])*0.5)
		var distance:=origin.distance_to(end)*t
		if t<INF and distance<=nearest:
			var tip:=origin.lerp(end,t)
			var blocked:=true
			if not _beam_shield_paid_this_tick and _beam_clock+0.000001>=_beam_shield_ready:
				var left:=player_beam_guard.absorb_beam(barriers.mana[0],float(tuning.beam[4]),player,tip,axis)
				barriers.mana[0]=maxf(0.0,left)
				blocked=left>=0.0
				if blocked:
					_beam_shield_ready=_beam_clock+BEAM_DAMAGE_INTERVAL
					_beam_shield_paid_this_tick=true
			if blocked:return {"end":tip,"blocked":true,"shield":true}
	if blocker!=null and not damaged_walls.has(blocker):
		damaged_walls[blocker] = true
		if _beam_clock + 0.000001 >= float(_beam_wall_ready.get(blocker,-INF)):
			_beam_wall_ready[blocker] = _beam_clock + BEAM_DAMAGE_INTERVAL
			blocker.hp = maxf(0.0,roundf(blocker.hp)-BEAM_WALL_DAMAGE)
	return {"end":end if blocker==null else origin+axis*nearest,"blocked":blocker!=null}

# Near-future threat only, without mutating warning paths or mana.
func player_beam_threat(point: Vector2, radius: float, now: float, barriers: BarrierSystem) -> bool:
	return player_beam_threat_cost(point,radius,now,barriers)>0.0

func player_beam_threat_cost(point: Vector2, radius: float, now: float, barriers: BarrierSystem) -> float:
	if hp<=0.0 or awakening or now<stun_until:return 0.0
	var cost:=pattern_field.beam_threat_cost(point,radius,now)
	if not (now<beam_until or (aiming and spell==Spell.BEAM and now+0.08>=next_at)):return cost
	for path in beam_paths:
		for i in range(1,path.size()):
			var a:=path[i-1]
			var b:=path[i]
			var t:=PlayerShield.beam_contact(a,b,point,radius,float(tuning.beam[1])*0.5)
			var stop:=1.0
			for wall in barriers.walls:
				if wall.terrain or wall.team!=0 or wall.hp<=0.0 or wall.deploy_at>now:continue
				for j in range(1,wall.points.size()):
					var hit: Variant=Geometry2D.segment_intersects_segment(a,b,wall.points[j-1],wall.points[j])
					if hit is Vector2:stop=minf(stop,a.distance_to(hit)/maxf(0.001,a.distance_to(b)))
			if t<INF and t<=stop:return maxf(cost,float(tuning.beam[4]))
			if stop<1.0:break
	return cost

func beam_damage_at(point: Vector2, radius: float, _delta: float, target_id: int = 0) -> float:
	if _beam_clock + 0.000001 < float(_beam_target_ready.get(target_id,-INF)):
		return 0.0
	var reach := float(tuning.beam[1])*0.5+radius
	# The ordinary cached path remains allocation-free and unchanged.
	if not _beam_has_shield_cutoff:
		if not BeamPaths.touches(point,reach,beam_live_segments):return 0.0
	else:
		var touched:=false
		for segment in _beam_draw_segments:
			var a: Vector2=segment.a
			var b: Vector2=segment.b
			if segment.get("shield",false) and (point-b).dot(b-a)>0.0:continue
			if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,a,b))<=reach*reach:
				touched=true
				break
		if not touched:return 0.0
	_beam_target_ready[target_id] = _beam_clock + BEAM_DAMAGE_INTERVAL
	return float(tuning.beam[4])

const SpellPalette = preload("res://battlefield/encounters/lord_spell_palette.gd")
var grimoire_hold_until := -INF
var grimoire_hold_pattern := -1
var grimoire_convergence_until := -INF

func spell_color() -> Color:
	return SpellPalette.color_for(int(spell))

func _hold_grimoire(id: int, until: float) -> void:
	grimoire_hold_pattern = id
	grimoire_hold_until = until

func grimoire_pattern_id(now: float) -> int:
	if hp<=0.0 or awakening or now<stun_until:
		return -1
	if aiming or wave>0:
		return int(spell)
	if now<beam_until:
		return Spell.BEAM
	if blades.busy():
		return Spell.BLADES
	if not convergence_queue.is_empty() or now<grimoire_convergence_until:
		return Spell.CONVERGENCE
	if not pattern_field.hazards.is_empty():
		return Spell.CROSS
	if is_finite(spiral_next):
		return Spell.SPIRAL
	if not wall_queue.is_empty():
		return Spell.WALLS
	return grimoire_hold_pattern if now<grimoire_hold_until else -1

func grimoire_pattern_active(now: float) -> bool:
	return grimoire_pattern_id(now)>=0

func cast_progress(now: float) -> float:
	return clampf((now-cast_at)/maxf(cast_duration,0.01),0,1) if aiming else 0.0

func visual_frame(now: float) -> int:
	if hp <= 0.0:
		return 3
	if awakening or not defense.is_empty():
		return 2 if miniature else 1
	if miniature and ((spell in [Spell.CROSS, Spell.WALLS] and (aiming or wave > 0)) or now < beam_until or (spell == Spell.SPIRAL and (aiming or is_finite(spiral_next)))):
		return 2
	return 1 if aiming or wave > 0 or blades.busy() or not convergence_queue.is_empty() or now < beam_until or now - release_at < 0.18 else 0

func _sigil(canvas: CanvasItem, point: Vector2, radius: float, angle: float, ink: Color) -> void:
	_sigil_circles(canvas,point,radius,ink)
	_sigil_spokes(canvas,point,radius,angle,ink)

const StrokeBatch=preload("res://ui/combat/aa_stroke_batch.gd")
var use_sigil_stroke_batch:=true

func _sigil_circles(canvas: CanvasItem,point: Vector2,radius: float,ink: Color) -> void:
	if use_sigil_stroke_batch:
		var batch:=StrokeBatch.new()
		_append_sigil_circles(batch,point,radius,ink)
		batch.draw(canvas)
	else:
		canvas.draw_arc(point, radius, 0, TAU, 64, ink, 1.5, true)
		canvas.draw_arc(point, radius * 0.82, 0, TAU, 48, Color(ink, ink.a * 0.6), 1.0, true)

func _append_sigil_circles(batch,point: Vector2,radius:float,ink:Color) -> void:
	batch.arc(point,radius,0,TAU,64,ink,1.5)
	batch.arc(point,radius*.82,0,TAU,48,Color(ink,ink.a*.6),1.0)


func _sigil_spokes(canvas: CanvasItem,point: Vector2,radius: float,angle: float,ink: Color) -> void:
	# For authored radii >=32 the six spokes (including diamonds and
	# feather) are disjoint. Only reorder across different spokes.
	if use_sigil_stroke_batch and radius>=32.0:
		var batch:=StrokeBatch.new()
		for i in 6:
			var axis:=Vector2.RIGHT.rotated(angle+i*TAU/6.0)
			canvas.draw_line(point+axis*radius*.84,point+axis*radius,ink,2.0,true)
			var side:=axis.orthogonal()*4.0
			var tip:=point+axis*radius
			batch.stroke(PackedVector2Array([tip-axis*7.0,tip+side,tip+axis*7.0,tip-side,tip-axis*7.0]),ink,1.3)
		batch.draw(canvas)
		return
	for i in 6:
		var axis := Vector2.RIGHT.rotated(angle + i * TAU / 6.0)
		canvas.draw_line(point + axis * radius * 0.84, point + axis * radius, ink, 2.0, true)
		var side := axis.orthogonal() * 4.0
		var tip := point + axis * radius
		canvas.draw_polyline(PackedVector2Array([tip - axis * 7.0, tip + side, tip + axis * 7.0, tip - side, tip - axis * 7.0]), ink, 1.3, true)

enum VisualLayer { PATTERN, AWAKEN, DEFENSE, RING, CUE, BEAM, BODY }

func visual_layer_is_local(layer: int) -> bool:
	return layer in [VisualLayer.AWAKEN, VisualLayer.RING, VisualLayer.BODY] or (layer==VisualLayer.CUE and not ((spell==Spell.SPIRAL and not spiral_centers.is_empty()) or (aiming and spell in [Spell.WALLS, Spell.BEAM])))

func visual_layer_active(layer: int, now: float) -> bool:
	if hp<=0.0 and now-defeated_at>=1.2:
		return false
	match layer:
		VisualLayer.PATTERN: return not pattern_field.hazards.is_empty()
		VisualLayer.AWAKEN: return awakening
		VisualLayer.DEFENSE: return not defense.is_empty() or now-pulse_fx_at<0.35
		VisualLayer.RING: return hp>0.0
		VisualLayer.CUE: return hp>0.0 and (_spiral_visible(now) or (aiming and spell in [Spell.WALLS, Spell.BEAM, Spell.AIMED, Spell.RING]))
		VisualLayer.BEAM: return hp>0.0 and beam_until>-INF and now-beam_until<BeamVisual.FADE_TIME
		VisualLayer.BODY: return true
	return false

func draw_beam_segment(canvas: CanvasItem, index: int, now: float) -> void:
	if index<0 or index>=_beam_draw_segments.size() or hp<=0.0 or beam_until<=-INF or now-beam_until>=BeamVisual.FADE_TIME:
		return
	var fade_beam := 1.0-clampf((now-beam_until)/BeamVisual.FADE_TIME,0,1)
	var segment := _beam_draw_segments[index]
	BeamVisual.draw_boss(canvas,segment.a,segment.b,float(tuning.beam[1])*fade_beam,float(segment.age),fade_beam,segment.blocked,phase==2,SpellPalette.color_for(Spell.BEAM))

func draw_lord(canvas: CanvasItem, point: Vector2, now: float) -> void:
	draw_lord_layer(canvas,point,now,-1)
	draw_lord_shield(canvas,point,now)

# Semantic signatures cover only exact dependencies of static cue/ring commands.
func retained_cue_key(now: float) -> Array:
	var casting:=visual_frame(now) in [1,2]
	return [phase,spell,aim,arena_field,tuning.beam[1],casting,spell_color(),_beam_path_revision,spiral_centers,spiral_wave,now if _spiral_visible(now) and (aiming or not is_finite(spiral_next)) else 0.0]

func retained_ring_key(now: float) -> Array:
	var casting:=visual_frame(now) in [1,2]
	var ink:=spell_color() if casting else (Color("#e46bb4") if phase==2 else Color("#ffd18a"))
	return [phase,Color(ink,0.8 if casting else 0.30)]

func retained_ring_effect_key(now: float) -> Array:
	var release:=clampf(1.0-(now-release_at)/0.20,0.0,1.0)
	var casting:=visual_frame(now) in [1,2]
	if phase==1 and casting:return [now,phase,spell_color(),release]
	if release>0.0:return [release,phase,casting,spell_color()]
	return []

func draw_retained_ring(canvas: CanvasItem,now: float,part: int) -> void:
	var casting:=visual_frame(now) in [1,2]
	var ink:=spell_color() if casting else (Color("#e46bb4") if phase==2 else Color("#ffd18a"))
	var ring_ink:=Color(ink,0.8 if casting else 0.30)
	if part==0:
		canvas.draw_circle(Vector2.ZERO,49.0,Color("#241525",0.24),true,-1.0,true)
		ContactShadow.draw(canvas,Vector2.ZERO,Vector2(37,14),0.34)
		if phase==1:_sigil_circles(canvas,Vector2.ZERO,EMITTER_RADIUS,ring_ink)
	elif part==1:
		if phase==1:_sigil_spokes(canvas,Vector2.ZERO,EMITTER_RADIUS,0.0,ring_ink)
	else:
		var release:=clampf(1.0-(now-release_at)/0.20,0.0,1.0)
		if casting and phase==1:
			for i in 6:
				var orb:=Vector2.RIGHT.rotated(now*0.55+i*TAU/6.0)*EMITTER_RADIUS
				canvas.draw_circle(orb,6.0+release*3.0,Color(ink,0.36),true,-1.0,true)
				canvas.draw_circle(orb,2.5,Color("#fff0cc"),true,-1.0,true)
		if release>0.0:
			canvas.draw_arc(Vector2.ZERO,EMITTER_RADIUS+(1.0-release)*28.0,0,TAU,48,Color(ink,release*0.65),2.0,true)

func draw_lord_layer(canvas: CanvasItem, point: Vector2, now: float, layer: int) -> void:
	var fade := 1.0 if hp > 0.0 else 1.0 - clampf((now - defeated_at) / 1.2, 0.0, 1.0)
	if fade <= 0.0:
		return
	var ink := Color("#e46bb4") if phase==2 else Color("#ffd18a")
	var frame := visual_frame(now)
	var casting := frame in [1, 2]
	if casting:
		ink = spell_color()
	if layer == -1 or layer == VisualLayer.PATTERN:
		pattern_field.draw(canvas, now, phase==2)
	if layer == -1 or layer == VisualLayer.AWAKEN:
		if awakening:
			AwakenFX.draw(canvas,point,now-awaken_at)
	if layer == -1 or layer == VisualLayer.DEFENSE:
		if not defense.is_empty():
			var progress := clampf((now-defense_started)/maxf(0.01,defense_at-defense_started),0.0,1.0)
			var color := Color("#ffc58b")
			var radius := float(tuning.awakening_pulse[0])
			_sigil(canvas,defense_origin,radius,now,Color(color,0.9))
			canvas.draw_arc(defense_origin,radius*progress,0,TAU,64,Color(color,0.65),3.0,true)
		if now-pulse_fx_at < 0.35:
			var age := clampf((now-pulse_fx_at)/0.35,0,1)
			canvas.draw_arc(defense_origin,float(tuning.awakening_pulse[0])*age,0,TAU,64,Color(Color("#ff6a78") if phase==2 else Color("#ffd5a0"),1.0-age),12.0,true)
	if layer == -1 or layer == VisualLayer.RING:
		var release := clampf(1.0 - (now - release_at) / 0.20, 0.0, 1.0)
		if hp > 0.0:
			canvas.draw_circle(point, 49.0, Color("#241525", 0.24), true, -1.0, true)
			ContactShadow.draw(canvas,point,Vector2(37,14),0.34)
			# Phase-II rings are rendered by the persistent shader layer.
			if phase==1:
				_sigil(canvas, point, EMITTER_RADIUS, now * 0.55, Color(ink, 0.8 if casting else 0.30))
			if casting and phase==1:
				for i in 6:
					var orb := point + Vector2.RIGHT.rotated(now * 0.55 + i * TAU / 6.0) * EMITTER_RADIUS
					canvas.draw_circle(orb, 6.0 + release * 3.0, Color(ink, 0.36), true, -1.0, true)
					canvas.draw_circle(orb, 2.5, Color("#fff0cc"), true, -1.0, true)
			if release > 0.0:
				canvas.draw_arc(point, EMITTER_RADIUS + (1.0 - release) * 28.0, 0, TAU, 48, Color(ink, release * 0.65), 2.0, true)
	if layer == -1 or layer == VisualLayer.CUE:
		if hp > 0.0:
			if _spiral_visible(now):
				_draw_spiral(canvas,now)
			elif aiming and spell == Spell.WALLS and phase==2:
				# Cosmetic edge cue, not a new hazard or a filled danger zone.
				for x in [arena_field.position.x+20.0,arena_field.end.x-20.0]:
					canvas.draw_line(Vector2(x,arena_field.position.y+140),Vector2(x,arena_field.end.y-140),Color(ink,0.48),3.0,true)
			elif aiming and spell == Spell.BEAM:
				for i in range(0,beam_warning_segments.size(),2):
					var a := beam_warning_segments[i]
					var b := beam_warning_segments[i+1]
					canvas.draw_line(a,b,Color(ink,0.19),tuning.beam[1],true)
					canvas.draw_line(a,b,Color(ink,0.85),3.0,true)
				for path in beam_paths:
					if path.size()==3:
						canvas.draw_arc(path[1],10.0,0.0,TAU,24,Color(ink,0.85),2.0,true)
			elif aiming and spell in [Spell.AIMED, Spell.RING]:
				var spread := PI if spell == Spell.RING else 0.38
				canvas.draw_arc(point, EMITTER_RADIUS + 12.0, aim.angle() - spread, aim.angle() + spread, 48, Color(ink, 0.8), 2.5, true)
	if layer == -1 or layer == VisualLayer.BEAM:
		if hp > 0.0:
			if beam_until>-INF and now-beam_until<BeamVisual.FADE_TIME:
				var fade_beam := 1.0-clampf((now-beam_until)/BeamVisual.FADE_TIME,0,1)
				for index in _beam_draw_segments.size():
					var segment := _beam_draw_segments[index]
					BeamVisual.draw_boss(canvas,segment.a,segment.b,float(tuning.beam[1])*fade_beam,float(segment.age),fade_beam,segment.blocked,phase==2,SpellPalette.color_for(Spell.BEAM))
	if layer == -1 or layer == VisualLayer.BODY:
		var action := ""
		var action_progress := 0.0
		if hp<=0.0:
			action = "death"
			action_progress = (now-defeated_at)/1.2
		elif awakening:
			action = "awakening"
			action_progress = (now-awaken_at)/AwakenFX.DURATION
		var motion := position-previous
		var moving := is_moving() and motion.length_squared()>0.05
		var pose := BodyAnimation.Pose.IDLE
		if action.is_empty():
			var releasing := body_animation.is_releasing(now) or wave>0 or now<beam_until or blades.busy() or not convergence_queue.is_empty()
			pose = BodyAnimation.combat_pose(now,now<stun_until,body_animation.hit_active(now),not defense.is_empty(),releasing,aiming,moving)
		var sample := body_animation.sample_body(phase,sprite,action,action_progress,pose)
		var float_offset := sin(now * 1.8) * 1.5 if hp > 0.0 else 0.0
		# Authored design-B frames stand on the ground pivot; only the legacy art floats.
		var body_float := 0.0 if sample.fixed_body or sample.custom_action else float_offset
		var rect := Rect2(point - Vector2(78, 129 + body_float), Vector2(156, 156))
		var flash := clampf(1.0 - (now - hit_flash_at) / 0.10, 0.0, 1.0)
		var body_texture: Texture2D = sample.texture
		if body_texture != null:
			var source: Rect2 = sample.source
			var face := body_animation.facing if sample.fixed_body or sample.custom_action else 1.0
			var pivot := rect.position+Vector2(rect.size.x*0.5,rect.size.y*0.83)
			var local := Rect2(rect.position-pivot,rect.size)
			canvas.draw_set_transform(pivot,0.0,Vector2(face,1.0))
			if phase==2 and hp>0.0 and not awakening and moving:
				var direction := motion.normalized()
				for i in range(3,0,-1):
					var trail := Rect2(local.position-Vector2(direction.x*face,direction.y)*(float(i)*12.0),local.size)
					canvas.draw_texture_rect_region(body_texture,trail,source,Color(0.75,0.20,0.34,0.16/float(i)))
			var tint := 1.0 if phase==1 or sample.fixed_body or phase2_sprite!=null else 1.25
			var green := 1.0 if phase==1 or sample.fixed_body or phase2_sprite!=null else 0.62
			canvas.draw_texture_rect_region(body_texture, local, source, Color(tint+flash*0.5, green+flash*0.5,1.0+flash*0.5,fade))
			canvas.draw_set_transform(Vector2.ZERO)
			# Legacy art only: design B paints its own crimson eyes.
			if phase==2 and hp>0.0 and not awakening and not sample.custom_action and not sample.fixed_body:
				_draw_awaken_glow(canvas,rect.position+AWAKEN_EYES[0]*rect.size,13.0,0.56+0.16*sin(now*4.0))
		else:
			canvas.draw_circle(point, hit_radius, Color("#71364b", fade), true, -1.0, true)
		if phase==2 and hp>0.0 and awakening:
			var change := AwakenFX.flash_strength(now-awaken_at)
			if change>0.0:
				_draw_awaken_glow(canvas,point-Vector2(0,55),150.0,change*0.52)
		if hp>0.0 and not awakening and now>=stun_until and grimoire_visual.texture!=null:
			var book_pattern := grimoire_pattern_id(now)
			grimoire_visual.draw(canvas,point+Vector2(67.0*body_animation.facing,-57-float_offset),now,book_pattern,phase,aiming,cast_progress(now),book_pattern>=0,-INF,AWAKEN_GLOW)
		if casting and hp > 0.0 and (grimoire_visual.texture==null or awakening or now<stun_until):
			var focus := point + Vector2(38.0*body_animation.facing,-57-float_offset)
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

func draw_lord_shield(canvas: CanvasItem, point: Vector2, now: float) -> void:
	var fade := 1.0 if hp > 0.0 else 1.0 - clampf((now - defeated_at) / 1.2, 0.0, 1.0)
	if fade <= 0.0:
		return
	personal_shield.shield.draw(canvas,point+BODY_OFFSET,CombatEffects.now())

static func _draw_awaken_glow(canvas: CanvasItem, point: Vector2, diameter: float, opacity: float) -> void:
	canvas.draw_texture_rect(AWAKEN_GLOW,Rect2(point-Vector2.ONE*diameter*0.5,Vector2.ONE*diameter),false,Color(1,1,1,opacity))
