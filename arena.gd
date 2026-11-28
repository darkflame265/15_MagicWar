extends Node2D

const ARENA := Rect2(48, 130, 1824, 902)
const BODY_RADIUS := 14.0
const FLIGHT_SPEED := 380.0
const FLIGHT_ACCELERATION := 2350.0
const FLIGHT_BRAKING := 1900.0
const COVER_COLOR := Color("#9fffe1")
const PLAYER_COLOR := Color("#57dfff")
const PLAYER_RING := Color("#64ff91")
const PLAYER_OUTLINE := Color("#dcf8ff")
const PLAYER_MARKER_RADIUS := 16.0
const ENEMY_COLOR := Color("#ff697f")
const FOCUS_DURATION := 700000
const FOCUS_SCALE := 0.3
const FOCUS_REUSE := 350000


var barriers := BarrierSystem.new()
var battle: BattalionBattle
var field_boss: FieldBoss
var field_counter_point := Vector2.ZERO
var field_counter_until := 0.0
var field_next_counter := 0.0
var encounter: CounterEncounter
var tactics: TacticalTrial
var spells := BattleSpells.new()
var blink_preview := false
var blink_focus_at := 0
var counter_feedback := CounterFeedback.new()
var combat_fx := CombatEffects.new()
var camera := Camera2D.new()
var hud := Node2D.new()
var bullets := BulletField.new()
var bodies := PackedVector2Array()
var old_player := Vector2.ZERO
var old_boss := Vector2.ZERO
var player_hp := 100.0
var player_support := SupportStatus.new()
var _blocked_player_hit := false
var support_ready_at := PackedFloat32Array([0.0, 0.0, 0.0])
var support_cast_at := PackedFloat32Array([-10.0, -10.0, -10.0])
var support_centers := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var player_velocity := Vector2.ZERO
var boss_hp := 260.0
var stroke: BarrierStroke
var pending_path := PackedVector2Array()
var _inspected_target: CombatTarget
var focus_paid := false
var focus_deadline := 0
var focus_ready_at := 0
var fire_at := 0.0
var boss_fire_at := 1.0
var boss_aim := Vector2.ZERO
var boss_volley := 0
var circles: Array[Vector3] = []
var stress := false
var benchmark := false
var frame_times := PackedFloat64Array()
var benchmark_start := 0
var last_frame := 0
var benchmark_focus_at := 3000000
var worst_tick := 0.0
var rng := RandomNumberGenerator.new()
var _font: Font
var _battle_skill_bar := BattleSkillBar.new()

func _ready() -> void:
	_font = ThemeDB.fallback_font
	add_child(bullets)
	add_child(counter_feedback)
	camera.name = "BattleCamera"
	camera.enabled = false
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.limit_right = int(BattalionBattle.FIELD.end.x)
	camera.limit_bottom = int(BattalionBattle.FIELD.end.y)
	camera.limit_left = 0
	camera.limit_top = 0
	add_child(camera)
	var hud_layer := CanvasLayer.new()
	hud_layer.name = "HudLayer"
	add_child(hud_layer)
	hud.name = "Hud"
	hud_layer.add_child(hud)
	hud.draw.connect(_draw_hud)
	rng.randomize()
	var args := OS.get_cmdline_user_args()
	benchmark = "--benchmark" in args
	if benchmark:
		Engine.max_fps = 0 if "--uncapped" in args else 120
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		DisplayServer.window_set_size(Vector2i(1920, 1080))
	get_window().focus_exited.connect(_lose_focus)
	var use_stress := "--stress" in args or benchmark
	var use_counter := "--counter" in args and not use_stress
	var use_tactics := "--tactics" in args and not use_stress and not use_counter and not "--duel" in args and not "--battle" in args
	_reset(use_stress, not use_counter and not use_tactics and not "--duel" in args, use_counter, use_tactics)

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func _reset(use_stress: bool, use_battle: bool = false, use_counter: bool = false, use_tactics: bool = false) -> void:
	_inspected_target = null
	_cancel_focus()
	counter_feedback.stop()
	stress = use_stress
	battle = null
	field_boss = null
	field_counter_until = 0.0
	field_next_counter = 0.0
	encounter = CounterEncounter.new() if use_counter else null
	barriers = BarrierSystem.new()
	spells = BattleSpells.new()
	blink_focus_at = 0
	tactics = TacticalTrial.new(barriers, spells) if use_tactics else null
	blink_preview = false
	bullets.clear()
	bodies = PackedVector2Array([Vector2(410, 565), Vector2(1510, 565)])
	if tactics != null:
		bodies[0] = Vector2(515, 638)
	if encounter != null:
		bodies[0] = Vector2(535, 555)
		encounter.collect(bodies[0])
	if use_battle or stress:
		battle = BattalionBattle.new()
		battle.setup(stress, barriers, spells)
		bodies[0] = Vector2(1530, 1000) if stress else Vector2(1320, 1000)
		battle.collect_bodies(bodies[0])
	old_player = bodies[0]
	combat_fx.reset(bodies[0])
	old_boss = bodies[1]
	camera.enabled = battle != null
	camera.position = bodies[0]
	camera.force_update_scroll()
	player_hp = 100.0
	player_support = SupportStatus.new()
	support_ready_at.fill(0.0)
	support_cast_at.fill(-10.0)
	player_velocity = Vector2.ZERO
	boss_hp = 260.0
	fire_at = 0.0
	boss_fire_at = 1.0
	boss_aim = Vector2.ZERO
	boss_volley = 0
	focus_ready_at = 0
	pending_path.clear()
	circles.clear()

func _input(event: InputEvent) -> void:
	if _spell_cover() != null and event is InputEventKey and event.physical_keycode == KEY_F and not event.echo:
		if event.pressed and _playing() and barriers.clock >= spells.ready[3] and stroke == null:
			blink_preview = true
			blink_focus_at = Time.get_ticks_usec() + 200000
		elif not event.pressed and blink_preview:
			_release_blink(get_global_mouse_position())
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE:
				_cancel_focus()
				blink_preview = false
			KEY_1: _cast_support(SupportStatus.Skill.SHIELD)
			KEY_2: _cast_support(SupportStatus.Skill.HEAL)
			KEY_3: _cast_support(SupportStatus.Skill.POWER)
			KEY_R: _reset(stress, battle != null, encounter != null, tactics != null)
			KEY_Q:
				if _spell_cover() != null and _playing():
					spells.shoot(bodies[0], get_global_mouse_position(), barriers.clock, bullets)
			KEY_E:
				if _spell_cover() != null and _playing():
					spells.summon(get_global_mouse_position(), barriers.clock, _wall_bounds(), _spell_cover())
			KEY_F1: _reset(false)
			KEY_F2: _reset(not stress, true)
			KEY_F3: _reset(false, true)
			KEY_F4: _reset(false, false, true)
			KEY_F6: _reset(false, false, false, true)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and encounter != null and _playing():
		var aim: Vector2 = get_canvas_transform().affine_inverse() * event.position
		if encounter.fire_counter(aim, barriers.clock, bullets, player_support.attack_multiplier(barriers.clock)):
			fire_at = barriers.clock + 0.16
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and battle != null and _playing() and barriers.clock < field_counter_until:
		var aim: Vector2 = field_counter_point.direction_to(get_canvas_transform().affine_inverse() * event.position)
		if aim != Vector2.ZERO:
			CounterEncounter.launch_counter(field_counter_point, aim, bullets, player_support.attack_multiplier(barriers.clock))
			field_counter_until = 0.0
			fire_at = barriers.clock + 0.16
	if event is InputEventMouseMotion and stroke != null:
		var point: Vector2 = get_canvas_transform().affine_inverse() * event.position
		_sample_stroke(point)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		var cursor: Vector2 = get_canvas_transform().affine_inverse() * event.position
		if event.pressed and stroke == null and _playing() and _wall_bounds().has_point(cursor):
			blink_preview = false
			blink_focus_at = 0
			_end_slow_motion()
			_begin_focus(cursor)
		elif not event.pressed and stroke != null:
			_sample_stroke(cursor, true)
			pending_path = stroke.points
			_cancel_focus()

func _spell_cover() -> FormationCover:
	if tactics != null:
		return tactics.cover
	if battle != null and not stress:
		return battle.cover
	return null

func _blink_plan(cursor: Vector2) -> Array:
	var player := bodies[0]
	var targets := tactics.spell_targets(player) if tactics != null else battle.spell_targets(player)
	var occupied: PackedVector2Array = targets[2]
	if field_boss != null and field_boss.active:
		occupied.append(field_boss.position)
	return [targets[0], targets[1], BattleSpells.landing(player, cursor, targets[1], occupied, _wall_bounds(), _spell_cover())]

func _release_blink(cursor: Vector2) -> void:
	blink_focus_at = 0
	if stroke == null:
		_end_slow_motion()
	var plan := _blink_plan(cursor)
	var landing: PackedVector2Array = plan[2]
	if not _playing() or barriers.clock < spells.ready[3]:
		blink_preview = false
		return
	if landing.is_empty():
		return
	blink_preview = false
	var from := bodies[0]
	if tactics != null:
		tactics.teleport(plan[0], landing, cursor - from)
	else:
		battle.teleport(plan[0], landing, cursor - from)
	spells.blink_from = from
	spells.blink_to = cursor
	spells.blink_echoes = plan[1]
	spells.blink_at = barriers.clock
	spells.ready[3] = barriers.clock + BattleSpells.COOLDOWNS[3]
	bodies[0] = cursor
	old_player = cursor
	player_velocity = Vector2.ZERO
	combat_fx.reset(cursor)

func _draw_blink(cursor: Vector2) -> void:
	var plan := _blink_plan(cursor)
	var landing: PackedVector2Array = plan[2]
	var ink := Color("#81f5df") if not landing.is_empty() else Color("#ff748a")
	draw_arc(bodies[0], BattleSpells.BLINK_REACH, 0, TAU, 52, Color(ink, 0.48), 2.0, true)
	for point in plan[1]:
		draw_arc(point, 16, 0, TAU, 12, Color(ink, 0.9), 2.0, true)
	draw_dashed_line(bodies[0], cursor, Color(ink, 0.52), 2.0, 14.0)
	draw_arc(cursor, 27, 0, TAU, 24, ink, 2.5, true)
	for i in range(landing.size() - 1):
		draw_circle(landing[i], 7.0, Color(ink, 0.55))

func _sample_stroke(point: Vector2, final: bool = false) -> void:
	var bounds := TacticalTrial.FIELD if tactics != null else (BattalionBattle.FIELD if battle != null else ARENA)
	stroke.sample(point.clamp(bounds.position, bounds.end), final)

func _cast_support(skill: SupportStatus.Skill) -> void:
	var clock := barriers.clock
	if stress or not _playing() or clock < support_ready_at[skill]:
		return
	var center := bodies[0]
	player_hp = player_support.apply(skill, player_hp, 100.0, clock)
	if tactics != null:
		tactics.apply_support(skill, center, clock)
	elif battle != null:
		battle.apply_support(skill, center)
	elif encounter != null and center.distance_squared_to(CounterEncounter.ARTILLERY) <= SupportStatus.REACH * SupportStatus.REACH:
		encounter.artillery_health = encounter.artillery_support.apply(skill, encounter.artillery_health, CounterEncounter.ARTILLERY_HP, clock)
	support_ready_at[skill] = clock + SupportStatus.COOLDOWNS[skill]
	support_cast_at[skill] = clock
	support_centers[skill] = center

func _hurt_player(damage: float) -> void:
	var remaining := player_support.remaining_damage(damage, barriers.clock)
	_blocked_player_hit = damage > 0.0 and remaining <= 0.0
	player_hp = maxf(0.0, player_hp - remaining)

func _begin_focus(cursor: Vector2) -> void:
	stroke = BarrierStroke.new(cursor)
	focus_paid = not _start_slow_motion()

func _start_slow_motion() -> bool:
	var now := Time.get_ticks_usec()
	if focus_deadline > 0 or now < focus_ready_at or barriers.mana[0] < BarrierSystem.FOCUS_COST:
		return false
	focus_deadline = now + FOCUS_DURATION
	Engine.time_scale = FOCUS_SCALE
	return true

func _end_slow_motion() -> void:
	if focus_deadline == 0:
		return
	barriers.mana[0] = maxf(0.0, barriers.mana[0] - BarrierSystem.FOCUS_COST)
	focus_paid = true
	focus_deadline = 0
	focus_ready_at = Time.get_ticks_usec() + FOCUS_REUSE
	Engine.time_scale = 1.0

func _cancel_focus() -> void:
	_end_slow_motion()
	stroke = null
	blink_focus_at = 0
	blink_preview = false

func _lose_focus() -> void:
	_inspected_target = null
	blink_preview = false
	_cancel_focus()
	pending_path.clear()

func _playing() -> bool:
	if tactics != null:
		return player_hp > 0.0 and not tactics.won
	if encounter != null:
		return player_hp > 0.0 and not encounter.won
	return stress or (player_hp > 0.0 and (field_boss.hp > 0.0 if field_boss != null else boss_hp > 0.0))

func _wall_bounds() -> Rect2:
	return TacticalTrial.FIELD if tactics != null else (BattalionBattle.FIELD if battle != null else ARENA)

func _process(_delta: float) -> void:
	if battle != null:
		camera.position = old_player.lerp(bodies[0], Engine.get_physics_interpolation_fraction())
		camera.force_update_scroll()
	var now := Time.get_ticks_usec()
	if stroke != null:
		_sample_stroke(get_global_mouse_position())
	if blink_focus_at > 0 and now >= blink_focus_at:
		blink_focus_at = 0
		_start_slow_motion()
	if focus_deadline > 0 and now >= focus_deadline:
		_end_slow_motion()
	if benchmark:
		if benchmark_start == 0:
			benchmark_start = now
		var elapsed := now - benchmark_start
		if elapsed >= benchmark_focus_at:
			_begin_focus(bodies[0] + Vector2(65, -65))
			benchmark_focus_at += 3000000
		elif stroke != null and focus_paid:
			_cancel_focus()
		if elapsed >= 2000000 and last_frame != 0:
			frame_times.append((now - last_frame) / 1000.0)
		if elapsed >= 12000000:
			_report_benchmark()
		last_frame = now
	_inspected_target = null
	if battle != null and not stress and get_window().has_focus() and Input.is_physical_key_pressed(KEY_ALT):
		_inspected_target = _hovered_target(get_viewport().get_mouse_position(), Engine.get_physics_interpolation_fraction())
	queue_redraw()
	hud.queue_redraw()

func _physics_process(delta: float) -> void:
	if not _playing():
		return
	var started := Time.get_ticks_usec()
	barriers.advance(delta)
	old_player = bodies[0]
	old_boss = bodies[1]
	if not pending_path.is_empty():
		barriers.place_path(pending_path, _wall_bounds(), bodies[0])
		pending_path.clear()
	var bounds := _wall_bounds()
	var movement := _move_direction()
	var acceleration := FLIGHT_BRAKING if movement == Vector2.ZERO else FLIGHT_ACCELERATION
	player_velocity = player_velocity.move_toward(movement * FLIGHT_SPEED, acceleration * delta)
	var destination := bodies[0] + player_velocity * delta
	bodies[0] = destination.clamp(bounds.position + Vector2.ONE * BODY_RADIUS, bounds.end - Vector2.ONE * BODY_RADIUS)
	if bodies[0].x != destination.x:
		player_velocity.x = 0.0
	if bodies[0].y != destination.y:
		player_velocity.y = 0.0
	combat_fx.record_position(bodies[0])
	if get_window().has_focus() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and barriers.clock >= fire_at:
		_fire_player()
		fire_at = barriers.clock + (0.13 if encounter != null else 0.075)
	if tactics != null:
		_advance_tactics(delta)
	elif encounter != null:
		_advance_counter(delta)
	elif battle != null:
		_advance_battle(delta)
	else:
		_update_boss(delta)
		var hits := bullets.advance(delta, barriers, bodies, false)
		_hurt_player(hits.x)
		boss_hp = maxf(0.0, boss_hp - hits.y)
	if not stress:
		_play_impact_feedback()
	if not _playing():
		_cancel_focus()
	while not circles.is_empty() and circles[0].z <= barriers.clock:
		circles.pop_front()
	if benchmark and benchmark_start != 0 and started - benchmark_start >= 2000000:
		worst_tick = maxf(worst_tick, (Time.get_ticks_usec() - started) / 1000.0)

func _placement_bodies() -> PackedVector2Array:
	if encounter != null:
		return encounter.positions
	return battle.collision_positions if battle != null else bodies

func _view_bounds() -> Rect2:
	var viewport := get_viewport_rect()
	return Rect2(get_canvas_transform().affine_inverse() * viewport.position, viewport.size)

func _advance_tactics(delta: float) -> void:
	var clock := barriers.clock
	tactics.advance(clock, bodies[0], bullets)
	var area_damage := tactics.player_damage
	tactics.collect(bodies[0])
	bullets.advance(delta, barriers, tactics.positions, false, tactics.units, TacticalTrial.FIELD.grow(120), TacticalTrial.FIELD)
	tactics.apply_hits(bullets.damage_by_body, clock)
	_hurt_player(tactics.player_damage)
	if area_damage > 0.0:
		var kind := CombatEffects.SHIELD if _blocked_player_hit else CombatEffects.PLAYER
		combat_fx.emit_impact(bodies[0], tactics.hurt_direction, kind, CombatEffects.now())
		if not _blocked_player_hit:
			counter_feedback.hurt()

func _advance_counter(delta: float) -> void:
	encounter.advance(delta, barriers.clock, bodies[0], bullets)
	encounter.collect(bodies[0])
	var damage := bullets.advance(delta, barriers, encounter.positions, false, encounter.units)
	_hurt_player(damage.x)
	encounter.apply_hits(bullets.damage_by_body, barriers.clock)
	if encounter.claim_counter(barriers.walls, barriers.clock):
		counter_feedback.guard()

func _play_impact_feedback() -> void:
	var time := CombatEffects.now()
	var ordinary := false
	var heavy := false
	var shielded := false
	var hurt := false
	for index in range(0, bullets.impacts.size(), 6):
		var point := Vector2(bullets.impacts[index], bullets.impacts[index + 1])
		var axis := Vector2(bullets.impacts[index + 2], bullets.impacts[index + 3])
		var kind := int(bullets.impacts[index + 4])
		var body := int(bullets.impacts[index + 5])
		if kind == BattleSpells.LIGHTNING_IMPACT:
			spells.bolt_until = barriers.clock
			spells.lightning_hit = point
			spells.lightning_hit_at = barriers.clock
			if tactics != null:
				tactics.hit_lightning(body, barriers.clock)
			elif battle != null:
				if field_boss != null and body >= 0 and body == battle.boss_body:
					field_boss.hit_lightning(barriers.clock)
				else:
					battle.hit_lightning(body, barriers.clock)
			combat_fx.emit_impact(point, axis, CombatEffects.GUARD, time)
			continue
		if kind == CombatEffects.PLAYER and _blocked_player_hit:
			kind = CombatEffects.SHIELD
		if encounter != null and (kind == CombatEffects.BODY or kind == CombatEffects.COUNTER):
			encounter.register_hit(body, axis, kind == CombatEffects.COUNTER, time)
			if encounter.is_artillery(body):
				kind = CombatEffects.ALLY
				hurt = hurt or time - encounter.artillery_hit_at < 0.08
		elif battle != null and body > 0:
			var team := battle.note_projectile_hit(body, axis, kind == CombatEffects.SHIELD, time)
			if team == 0 and kind == CombatEffects.BODY:
				kind = CombatEffects.ALLY
		if combat_fx.emit_impact(point, axis, kind, time):
			ordinary = ordinary or kind == CombatEffects.BODY
			heavy = heavy or kind == CombatEffects.COUNTER
			shielded = shielded or kind == CombatEffects.SHIELD or kind == CombatEffects.WALL
			hurt = hurt or kind == CombatEffects.PLAYER
	if battle != null:
		for impact in battle.charge_impacts:
			ordinary = combat_fx.emit_impact(Vector2(impact.x, impact.y), Vector2(impact.z, impact.w), CombatEffects.BODY, time) or ordinary
		if battle.charge_damage > 0.0:
			var kind := CombatEffects.SHIELD if _blocked_player_hit else CombatEffects.PLAYER
			combat_fx.emit_impact(bodies[0], battle.charge_direction, kind, time)
			shielded = shielded or _blocked_player_hit
			hurt = hurt or not _blocked_player_hit
	if hurt:
		counter_feedback.hurt()
	if shielded:
		counter_feedback.shield()
	if heavy:
		counter_feedback.impact()
	elif ordinary:
		counter_feedback.light()

func _advance_battle(delta: float) -> void:
	if field_boss != null:
		var front := battle.front_position(field_boss.position, bodies[0])
		var fire_line := battle.front_position(field_boss.position, bodies[0], true)
		var boss_taunted := spells.taunts(field_boss.position)
		if boss_taunted:
			front = spells.point
			fire_line = spells.point
		field_boss.advance(delta, bodies[0], front, fire_line, barriers, bullets, battle.collision_positions, battle.rally_count > 0, boss_taunted)
	battle.advance(delta, bullets, bodies[0], field_boss, player_hp)
	battle.collect_bodies(bodies[0], field_boss)
	battle.apply_charge(field_boss, bodies[0])
	if stress:
		_stress_volley()
	var hits := bullets.advance(delta, barriers, battle.collision_positions, stress, battle.collision_units, BattalionBattle.FIELD.grow(180), _view_bounds())
	if stress:
		return
	battle.wards.observe_impacts(bullets.impacts, battle.collision_units, barriers.clock, delta)
	_hurt_player(hits.x + battle.charge_damage)
	battle.apply_damage(bullets.damage_by_body, bullets.absorbed, bodies[0])
	if barriers.clock >= field_next_counter:
		for wall in barriers.walls:
			if wall.team == 0 and not wall.squad_ward and wall.marked_absorbed > 0.0:
				field_counter_point = wall.midpoint()
				field_counter_until = barriers.clock + CounterEncounter.CHARGE_WINDOW
				field_next_counter = barriers.clock + 1.4
				counter_feedback.guard()
				break
	if battle.boss_body >= 0:
		field_boss.take_damage(bullets.damage_by_body[battle.boss_body], battle.clock)
	if player_hp > 0.0 and field_boss == null and (
		battle.command_squad.count == 0 or battle.clock + FieldBoss.WARNING_TIME >= BattalionBattle.DURATION):
		var spawn_point := battle.command_squad.center
		field_boss = FieldBoss.new(spawn_point, minf(BattalionBattle.DURATION, barriers.clock + FieldBoss.WARNING_TIME))

func _move_direction() -> Vector2:
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var up := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var down := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	return Vector2(int(right) - int(left), int(down) - int(up)).limit_length(1.0) if get_window().has_focus() else Vector2.ZERO

func _fire_player() -> void:
	var origin := bodies[0] + Vector2.from_angle(rng.randf_range(0.0, TAU)) * (sqrt(rng.randf()) * BarrierSystem.REACH)
	var direction := origin.direction_to(get_global_mouse_position())
	bullets.spawn(origin, (direction if direction != Vector2.ZERO else Vector2.RIGHT) * 1280.0, 0, (7.0 if encounter != null or tactics != null else 11.0) * player_support.attack_multiplier(barriers.clock), 2.1)
	circles.append(Vector3(origin.x, origin.y, barriers.clock + 0.16))

func _update_boss(delta: float) -> void:
	bodies[1].y = move_toward(bodies[1].y, 565.0 + sin(barriers.clock * 0.85) * 175.0, 210.0 * delta)
	var remaining := boss_fire_at - barriers.clock
	if remaining <= 0.48 and boss_aim == Vector2.ZERO:
		boss_aim = bodies[1].direction_to(bodies[0])
	if remaining > 0.0:
		return
	var fan := boss_volley % 2 == 1
	var shot_count := 35 if fan else 21
	for i in shot_count:
		var fraction := float(i) / (shot_count - 1) - 0.5
		var direction := boss_aim.rotated(fraction * (1.35 if fan else 0.15))
		var speed := 530.0 if fan else 610.0 + float(i % 5) * 88.0
		bullets.spawn(bodies[1] + direction * 22.0, direction * speed, 1, 6.0, 4.0)
	boss_volley += 1
	boss_aim = Vector2.ZERO
	boss_fire_at = barriers.clock + 1.7

func _stress_volley() -> void:
	if barriers.clock < boss_fire_at:
		return
	var center := bodies[0]
	var wall_center := center + Vector2(80, 0)
	barriers.place(0, center, wall_center - Vector2(0, 53), wall_center + Vector2(0, 53), _placement_bodies())
	for i in 450:
		var offset := Vector2(242 + (i % 8) * 2, (i % 103) - 51)
		bullets.spawn(center + offset, Vector2(-1200, 0), 1, 4.0, 1.0)
	boss_fire_at = barriers.clock + 1.25

func _draw() -> void:
	if encounter != null or tactics != null:
		draw_rect(get_viewport_rect(), Color("#101624"))
	var field := TacticalTrial.FIELD if tactics != null else (BattalionBattle.FIELD if battle != null else ARENA)
	draw_rect(field, Color("#151f30"))
	if battle != null:
		for lane_y in [570, 1000, 1430]:
			draw_rect(Rect2(150, lane_y - 96, 2900, 192), Color("#19283a"))
		draw_line(Vector2(1600, 80), Vector2(1600, 1920), Color("#364862"), 2.0)
	for x in range(80, int(field.end.x), 80):
		draw_line(Vector2(x, field.position.y), Vector2(x, field.end.y), Color("#1d2a40"))
	for y in range(160, int(field.end.y), 80):
		draw_line(Vector2(field.position.x, y), Vector2(field.end.x, y), Color("#1d2a40"))
	draw_rect(field, Color("#314764"), false, 2.0)
	for wall in barriers.walls:
		if wall.terrain:
			_draw_wall(wall)
	var fraction := Engine.get_physics_interpolation_fraction()
	var player := old_player.lerp(bodies[0], fraction)
	var boss := old_boss.lerp(bodies[1], fraction)
	if tactics != null:
		TacticalView.draw_world(self, tactics, player, barriers.clock, _font)
	elif encounter != null:
		_draw_encounter()
	elif battle != null:
		var soldier := _inspected_target as BattalionBattle.Soldier
		if soldier != null:
			var center := soldier.previous.lerp(soldier.position, fraction)
			TroopRangeView.draw(self, battle.squads[soldier.squad_index], soldier, center)
		_draw_battalions(fraction)
		_draw_field_objectives(fraction)
		if field_boss != null and barriers.clock < field_boss.stun_until:
			BattleSpells.draw_stun(self, field_boss.position, barriers.clock)
	else:
		if boss_aim != Vector2.ZERO:
			draw_line(boss, boss + boss_aim * 1350.0, Color(1, 0.3, 0.42, 0.28), 2.0, true)
		draw_circle(boss, BODY_RADIUS, ENEMY_COLOR, true, -1.0, true)
	combat_fx.draw_trail(self, player, player_velocity.length(), PLAYER_COLOR)
	_draw_player(player)
	player_support.draw_on(self, player, 31.0, barriers.clock)
	_draw_support_casts()
	spells.draw_world(self, barriers.clock)
	if blink_preview and _spell_cover() != null:
		_draw_blink(get_global_mouse_position())
	for circle in circles:
		var origin := Vector2(circle.x, circle.y)
		draw_arc(origin, 17, 0, TAU, 20, PLAYER_COLOR, 2.0, true)
		draw_arc(origin, 11, 0, TAU, 8, PLAYER_COLOR, 1.0, true)
	for wall in barriers.walls:
		if not wall.terrain:
			_draw_wall(wall)
	_draw_wall_breaks()
	combat_fx.draw_impacts(self, CombatEffects.now())
	if stroke != null:
		var reserved := 0.0 if focus_paid else BarrierSystem.FOCUS_COST
		var valid := barriers.can_place_path(stroke.points, _wall_bounds(), reserved)
		var color := PLAYER_COLOR if valid else ENEMY_COLOR
		if stroke.points.size() > 1:
			draw_polyline(stroke.points, color, 4.0, true)
		draw_circle(stroke.points[0], 5.0, color)
		draw_string(_font, stroke.points[-1] + Vector2(15, -12), "%.0f MP / %.0f HP" % [barriers.cost(stroke.length), barriers.health(stroke.length)], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, color)

func _draw_support_casts() -> void:
	for skill in support_cast_at.size():
		var age := barriers.clock - support_cast_at[skill]
		if age < 0.35:
			var progress := age / 0.35
			var radius := lerpf(48.0, SupportStatus.REACH, sqrt(progress))
			draw_arc(support_centers[skill], radius, 0.0, TAU, 56, Color(SupportStatus.COLORS[skill], (1.0 - progress) * 0.9), 3.0 - progress, true)

func _draw_encounter() -> void:
	var clock := barriers.clock
	var artillery := CounterEncounter.ARTILLERY
	var artillery_hit := clampf(1.0 - (CombatEffects.now() - encounter.artillery_hit_at) / 0.35, 0.0, 1.0)
	if artillery_hit > 0.0:
		var note := "ARTILLERY HIT" if encounter.artillery_health > 0.0 else "ARTILLERY LOST"
		draw_string(_font, artillery + Vector2(-65, -43), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(ENEMY_COLOR, artillery_hit))
	if encounter.artillery_health > 0.0:
		encounter.artillery_support.draw_on(self, artillery, 34.0, clock)
		for offset in [Vector2(0, 0), Vector2(-19, -15), Vector2(-19, 15)]:
			draw_rect(Rect2(artillery + offset - Vector2(7, 7), Vector2(14, 14)), COVER_COLOR)
		draw_arc(artillery, 29, 0, TAU, 28, COVER_COLOR, 2.0, true)
		draw_string(_font, artillery + Vector2(-48, 53), "ARTILLERY", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COVER_COLOR)
	if encounter.aiming:
		var direction := encounter.attack_from.direction_to(encounter.attack_target)
		var normal := direction.orthogonal() * 19.0
		var end := encounter.attack_target + direction * 48.0
		draw_colored_polygon(PackedVector2Array([encounter.attack_from - normal, end - normal, end + normal, encounter.attack_from + normal]), Color(1.0, 0.35, 0.2, 0.16))
		draw_dashed_line(encounter.attack_from, end, Color("#f6a004"), 2.5, 13.0)
		draw_arc(encounter.attack_target, 32, 0, TAU, 34, Color("#ffb36b"), 2.0, true)
	for enemy in encounter.enemies:
		if enemy.hp <= 0.0:
			continue
		var since_hit := CombatEffects.now() - enemy.hit_at
		var flash_time := 0.13 if enemy.heavy_hit else 0.065
		var hit_strength := clampf(1.0 - since_hit / flash_time, 0.0, 1.0)
		var offset := enemy.hit_direction * hit_strength * (6.0 if enemy.heavy_hit else 3.0) if encounter.phase < 2 else Vector2.ZERO
		var center := enemy.position + offset
		var size := 24.0 if encounter.phase == 2 else 16.0
		draw_circle(center, size, ENEMY_COLOR.lerp(Color.WHITE, hit_strength), true, -1.0, true)
		if enemy.shield:
			var direction := 1.0 if encounter.phase == 1 else -1.0
			draw_arc(center, size + 5.0, -0.76 if direction > 0 else TAU * 0.5 - 0.76, 0.76 if direction > 0 else TAU * 0.5 + 0.76, 12, Color("#ffd899"), 3.0, true)
		var meter := Rect2(center + Vector2(-size, size + 9.0), Vector2(size * 2.0 * enemy.hp / enemy.max_hp, 3.0))
		draw_rect(meter, ENEMY_COLOR)
	if encounter.has_charge(clock):
		var point := encounter.charge_position
		draw_arc(point, 30, 0, TAU, 36, Color("#e7bfff"), 4.0, true)
		draw_arc(point, 21, clock * 2.0, clock * 2.0 + TAU * 0.75, 28, Color.WHITE, 2.0, true)
		draw_string(_font, point + Vector2(-45, -40), "LMB COUNTER", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#e7bfff"))
func _draw_wall(wall: BarrierSystem.Wall) -> void:
	if wall.hp <= 0.0:
		return
	var points := wall.points
	if wall.terrain:
		var a := points[0]
		var b := points[1]
		if battle != null and not stress and not battle.cover.ruins.is_empty() and wall == battle.cover.ruins[0]:
			_draw_stone_wall(a, b)
			return
		draw_line(a, b, Color("#090f19"), 15.0, true)
		draw_line(a, b, Color("#53677b"), 8.0, true)
		var side := a.direction_to(b).orthogonal() * 3.0
		draw_line(a + side, b + side, Color("#adbdc9"), 2.0, true)
		for t in [0.25, 0.68]:
			var split: Vector2 = a.lerp(b, t)
			draw_line(split - side, split + side + a.direction_to(b) * 2.5, Color("#28394a"), 2.0, true)
		return
	var fade := clampf((wall.expires_at - barriers.clock) / 0.2, 0.0, 1.0)
	var color := BarrierCastFx.ward_ink(wall.team) if wall.squad_ward else (ENEMY_COLOR if wall.team == 1 else (COVER_COLOR if points.size() > 2 else PLAYER_COLOR))
	var age := barriers.clock - wall.deploy_at
	if age < 0.0:
		if wall.cast_origin.is_finite():
			BarrierCastFx.draw_seed(self, wall.cast_origin, wall.midpoint(), 1.0 + age / BarrierSystem.DEPLOY_DELAY, color)
		elif points.size() == 2:
			draw_dashed_line(points[0], points[1], color, 5.0, 9.0)
		else:
			for i in range(1, points.size(), 2):
				draw_line(points[i - 1], points[i], color, 5.0, true)
		return
	if wall.squad_ward:
		var flash := 1.0 - clampf(age / 0.20, 0.0, 1.0)
		draw_polyline(points, Color(color, (0.19 + flash * 0.23) * fade), 16.0, true)
		draw_polyline(points, Color(color, fade), 6.0, true)
		draw_polyline(points, Color(Color.WHITE, fade * (0.65 + flash * 0.35)), 2.0, true)
		for knot in points:
			draw_circle(knot, 3.0, Color(color, fade), true, -1.0, true)
	else:
		_draw_player_wall_surface(wall, color, fade)
	if wall.cast_origin.is_finite() and age < BarrierCastFx.ARRIVAL_TIME:
		BarrierCastFx.draw_arrival(self, wall, age, color)

func _draw_player_wall_surface(wall: BarrierSystem.Wall, color: Color, fade: float) -> void:
	var points := wall.points
	draw_polyline(points, Color(color.darkened(0.58), fade), 8.0, true)
	var remaining_length := wall.length * clampf(wall.hp / wall.max_hp, 0.0, 1.0)
	var lit := PackedVector2Array([points[0]])
	for i in range(1, points.size()):
		var length := points[i - 1].distance_to(points[i])
		if remaining_length <= length:
			lit.append(points[i - 1].lerp(points[i], remaining_length / maxf(length, 0.001)))
			break
		lit.append(points[i])
		remaining_length -= length
	if lit.size() > 1:
		draw_polyline(lit, Color(color, fade), 8.0, true)

func _draw_stone_wall(a: Vector2, b: Vector2) -> void:
	var axis := a.direction_to(b)
	var side := axis.orthogonal()
	if side.x < 0.0:
		side = -side
	draw_line(a + side * 2.0, b + side * 2.0, Color("#0c1119"), 15.0, true)
	draw_line(a + side * 2.5, b + side * 2.5, Color("#505154"), 10.0, true)
	var stones := PackedFloat32Array([0.0, 0.19, 0.34, 0.56, 0.70, 0.86, 1.0])
	for i in stones.size() - 1:
		var start := a.lerp(b, stones[i]) + axis * 0.6
		var end := a.lerp(b, stones[i + 1]) - axis * 0.6
		var cap := Color("#a8a08f").darkened(float(i % 3) * 0.075)
		draw_colored_polygon(PackedVector2Array([start - side * 4.0, end - side * 4.0,
			end + side * 3.0, start + side * 3.0]), cap)
		draw_line(start - side * 3.8, end - side * 3.8, cap.lightened(0.16), 1.1, true)
		draw_line(start + side * 3.0, end + side * 3.0, Color("#62605a"), 1.2, true)

func _draw_wall_breaks() -> void:
	var now := CombatEffects.now()
	for effect in barriers.breaks:
		var age := now - effect.started_at
		if age >= BarrierSystem.BREAK_DURATION:
			continue
		var ink := Color("#91edff") if effect.curved_ward else COVER_COLOR
		if effect.team == 1:
			ink = ENEMY_COLOR
		var flash := 1.0 - clampf(age / 0.11, 0.0, 1.0)
		if flash > 0.0:
			draw_circle(effect.origin, 5.0 + age * 80.0, Color(Color.WHITE, flash * 0.85), true, -1.0, true)
			draw_arc(effect.origin, 8.0 + age * 140.0, 0.0, TAU, 24, Color(ink, flash), 2.0, true)
		for index in effect.fragments.size():
			var fragment := effect.fragments[index]
			var a := Vector2(fragment.x, fragment.y)
			var b := Vector2(fragment.z, fragment.w)
			var center := a.lerp(b, 0.5)
			var crack_at := minf(0.105, effect.origin.distance_to(center) * 0.00055)
			var flight := maxf(0.0, age - crack_at)
			var alpha := 1.0 - age / BarrierSystem.BREAK_DURATION
			var axis := a.direction_to(b)
			var outward := effect.origin.direction_to(center) + axis.orthogonal() * (-0.65 if index % 2 == 0 else 0.65)
			center += outward * flight * (67.0 + (index % 4) * 14.0)
			var shard := (b - a).rotated(flight * (5.0 if index % 2 == 0 else -6.0)) * 0.43
			draw_line(center - shard, center + shard, Color(ink, alpha * 0.24), 8.0, true)
			draw_line(center - shard, center + shard, Color(ink.lerp(Color.WHITE, flash), alpha), 3.0, true)
			if flight > 0.0:
				draw_circle(center + shard, 2.0 * alpha, Color(Color.WHITE, alpha), true, -1.0, true)

func _draw_battalions(fraction: float) -> void:
	var now := CombatEffects.now()
	var view := _view_bounds().grow(30)
	var health_bars: Array[BattalionBattle.Soldier] = []
	for squad in battle.squads:
		if squad.count == 0:
			continue
		var color := BattalionBattle.ALLY_COLOR if squad.team == 0 else BattalionBattle.ENEMY_COLOR
		if squad.state == BattalionBattle.State.AIM:
			draw_dashed_line(squad.center, squad.aiming_at, Color(color, 0.35), 2.0, 12.0)
		for soldier in squad.soldiers:
			if soldier.hp <= 0.0:
				continue
			var point := soldier.previous.lerp(soldier.position, fraction)
			if not view.has_point(point):
				continue
			TroopPose.draw(self, squad, soldier, point, color, battle.clock, now, not stress)
			if not stress and CombatHealthView.is_visible(soldier, battle.clock):
				health_bars.append(soldier)
		if squad.role == BattalionBattle.Role.CLERIC:
			TroopPose.draw_heal(self, squad, fraction, battle.clock)
	for soldier in health_bars:
		var knight := battle.squads[soldier.squad_index].role == BattalionBattle.Role.KNIGHT
		var point := soldier.previous.lerp(soldier.position, fraction)
		var offset := Vector2(0, 30.0 if knight else 12.0)
		var size := Vector2(32, 4) if knight else Vector2(18, 3.5)
		var ink := BattalionBattle.ALLY_COLOR if soldier.team == 0 else BattalionBattle.ENEMY_COLOR
		CombatHealthView.draw(self, soldier, point + offset, size, ink, battle.clock)
	if barriers.clock < field_counter_until:
		draw_arc(field_counter_point, 30, 0, TAU, 34, Color("#e7bfff"), 3.0, true)
		draw_string(_font, field_counter_point + Vector2(-49, -39), "LMB COUNTER", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#e7bfff"))

func _draw_field_objectives(fraction: float) -> void:
	if stress:
		return
	if battle.rally_count > 0:
		draw_arc(battle.rally_point, 30, 0, TAU, 24, BattalionBattle.ALLY_COLOR, 2.0, true)
		draw_string(_font, battle.rally_point + Vector2(36, 6), "ESCORT %d / 3" % battle.rally_count, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, BattalionBattle.ALLY_COLOR)
	if field_boss == null:
		var command := battle.command_squad
		draw_arc(command.center, 104, 0, TAU, 40, Color("#ffcd79"), 2.0, true)
		draw_string(_font, command.center + Vector2(-45, -111), "COMMAND", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#ffcd79"))
		return
	var point := field_boss.previous.lerp(field_boss.position, fraction)
	if not field_boss.active:
		draw_arc(point, 68, 0, TAU, 40, ENEMY_COLOR, 3.0, true)
		draw_string(_font, point + Vector2(-66, -80), "BOSS INCOMING", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ENEMY_COLOR)
		return
	_draw_boss_attack()
	var forward := field_boss.aim if field_boss.aim != Vector2.ZERO else Vector2.LEFT
	var side := forward.orthogonal()
	var cape := PackedVector2Array([point + forward * 3, point - forward * 28 + side * 20, point - forward * 20, point - forward * 28 - side * 20])
	draw_colored_polygon(cape, Color("#923b56"))
	draw_rect(Rect2(point - Vector2.ONE * 13, Vector2.ONE * 26), Color("#e69a61"))
	draw_arc(point, 24, 0, TAU, 28, Color("#ffdf88"), 2.4, true)
	draw_line(point + side * 15 - forward * 11, point + side * 15 + forward * 33, Color("#ffdf88"), 3.7, true)
	draw_colored_polygon(PackedVector2Array([point + side * 15 + forward * 42, point + side * 21 + forward * 29, point + side * 9 + forward * 29]), Color.WHITE)
	if field_boss.recovering:
		draw_string(_font, point + Vector2(-49, -30), "RECOVERING", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#ffe1a0"))
	CombatHealthView.draw(self, field_boss, point + Vector2(0, 36), Vector2(46, 4), BattalionBattle.ENEMY_COLOR, battle.clock)

func _draw_boss_attack() -> void:
	if not field_boss.aiming and not field_boss.dashing:
		return
	var color := Color("#ff9258")
	match field_boss.pattern:
		FieldBoss.Pattern.CHARGE:
			var width := field_boss.aim.orthogonal() * FieldBoss.CHARGE_WIDTH
			var a := field_boss.charge_start
			var b := field_boss.charge_end
			draw_colored_polygon(PackedVector2Array([a + width, b + width, b - width, a - width]), Color(color, 0.20))
			draw_line(a + width, b + width, color, 2.0, true)
			draw_line(a - width, b - width, color, 2.0, true)
			draw_dashed_line(a, b, color, 2.0, 24.0)
		FieldBoss.Pattern.FLANK:
			for wing in field_boss.wing_origins:
				draw_arc(wing, 31, 0, TAU, 32, color, 3.0, true)
				draw_circle(wing, 8.0, color)
				draw_dashed_line(wing, field_boss.locked_target, color, 2.5, 18.0)
		FieldBoss.Pattern.SPEAR:
			for angle in [-0.114, 0.114]:
				draw_line(field_boss.position, field_boss.position + field_boss.aim.rotated(angle) * 1050.0, Color(color, 0.65), 2.0, true)

func _draw_player(center: Vector2) -> void:
	draw_arc(center, 25.0, 0, TAU, 48, Color("#13261b"), 5.5, true)
	draw_arc(center, 25.0, 0, TAU, 48, PLAYER_RING, 2.8, true)
	var hit_fade := clampf(1.0 - (CombatEffects.now() - combat_fx.player_hit_at) / 0.25, 0.0, 1.0)
	var direction := combat_fx.player_hit_direction
	var silhouette := PackedVector2Array()
	for edge in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		var corner: Vector2 = edge * PLAYER_MARKER_RADIUS
		corner -= direction * corner.dot(direction) * hit_fade * 0.25
		silhouette.append(center + corner)
	draw_colored_polygon(silhouette, PLAYER_COLOR)
	silhouette.append(silhouette[0])
	draw_polyline(silhouette, PLAYER_OUTLINE.lerp(Color("#ff475d"), hit_fade), 2.0 + hit_fade, true)
	if hit_fade > 0.0:
		var tip := center + direction * 35.0
		var side := direction.orthogonal() * 7.0
		draw_polyline(PackedVector2Array([tip - direction * 7.0 - side, tip, tip - direction * 7.0 + side]), Color(ENEMY_COLOR, hit_fade), 3.0, true)
	draw_circle(center, 3.0, Color.WHITE, true, -1.0, true)

func _draw_hud() -> void:
	if tactics != null:
		_draw_tactical_hud()
		return
	if battle != null and not stress:
		_battle_skill_bar.draw(hud, _font, get_viewport_rect().size, get_viewport().get_mouse_position(), support_ready_at, spells, barriers, stroke, focus_paid, _playing())
	elif not stress:
		_draw_support_hud()
	hud.draw_rect(Rect2(0, 0, get_viewport_rect().size.x, 122), Color("#101624ee"))
	if encounter != null:
		_draw_counter_hud()
		return
	hud.draw_string(_font, Vector2(48, 48), "MAGICWAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
	var status := "DUEL"
	if battle != null:
		status = "STRESS / MOVING ARMIES" if stress else ("FIELD BOSS" if field_boss != null and field_boss.active else "BATTLEFIELD")
	if not _playing():
		status = "VICTORY / R to restart" if player_hp > 0.0 else "DEFEAT / R to restart"
	hud.draw_string(_font, Vector2(48, 83), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#a3bdd8"))
	_draw_meter(Vector2(490, 38), "PLAYER", player_hp, 100.0, PLAYER_COLOR)
	if battle == null or stress:
		_draw_meter(Vector2(720, 38), "FOCUS", barriers.mana[0], 100.0, Color("#a897ff"))
	if battle != null:
		hud.draw_string(_font, Vector2(950, 38), "ALLIES %d    ENEMIES %d" % [battle.counts.x, battle.counts.y], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
		if not stress:
			var objective := "DEFEAT COMMAND  /  AUTO BOSS IN %ds" % maxi(0, ceili(BattalionBattle.DURATION - battle.clock))
			if field_boss != null:
				if field_boss.active:
					objective = "SUPPORT XP %d" % floori(battle.xp)
				else:
					objective = "BOSS ARRIVES IN %ds" % maxi(0, ceili(field_boss.arrives_at - barriers.clock))
			hud.draw_string(_font, Vector2(950, 70), objective, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#a3bdd8"))
		_draw_threats()
	else:
		_draw_meter(Vector2(950, 38), "OPPONENT", boss_hp, 260.0, ENEMY_COLOR)
	hud.draw_string(_font, Vector2(1450, 48), "%d FPS    %d bullets" % [Engine.get_frames_per_second(), bullets.count], HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color.WHITE)
	var mode := "Drag wall"
	var help := "WASD / Arrows   Move     LMB   Fire     RMB   %s     R   Reset     F1   Duel     F2   Stress     F3   Battle     F4   Siege     F6   Tactics" % mode
	if battle != null and not stress:
		help = "WASD  Move     LMB  Fire     R  Restart     F4  Siege     F6  Tactics"
	hud.draw_string(_font, Vector2(48, 111), help, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#a3bdd8"))
	if _inspected_target != null:
		_draw_health_tooltip(get_viewport().get_mouse_position(), _inspected_target)

func _troop_at(cursor: Vector2, fraction: float) -> BattalionBattle.Soldier:
	var selected: BattalionBattle.Soldier
	var best_distance := INF
	for squad in battle.squads:
		if squad.count == 0:
			continue
		var radius := 23.0 if squad.role == BattalionBattle.Role.KNIGHT else 15.0
		for soldier in squad.soldiers:
			if soldier.hp <= 0.0:
				continue
			var position := soldier.previous.lerp(soldier.position, fraction)
			var distance := position.distance_squared_to(cursor)
			if distance <= radius ** 2 and distance < best_distance:
				best_distance = distance
				selected = soldier
	return selected

func _hovered_target(cursor: Vector2, fraction: float) -> CombatTarget:
	var viewport := get_viewport_rect().size
	if not get_viewport_rect().has_point(cursor) or cursor.y < 122.0 or BattleSkillBar.screen_rect(viewport).has_point(cursor) or stroke != null or blink_preview:
		return null
	var world_cursor := get_canvas_transform().affine_inverse() * cursor
	var soldier := _troop_at(world_cursor, fraction)
	if field_boss != null and field_boss.active and field_boss.hp > 0.0:
		var boss_position := field_boss.previous.lerp(field_boss.position, fraction)
		var distance := world_cursor.distance_squared_to(boss_position)
		if distance <= 29.0 ** 2 and (soldier == null or distance <= world_cursor.distance_squared_to(soldier.previous.lerp(soldier.position, fraction))):
			return field_boss
	return soldier

func _draw_health_tooltip(cursor: Vector2, target: CombatTarget) -> void:
	var viewport := get_viewport_rect().size
	var health := "<0.1" if target.hp < 0.1 else str(snappedf(target.hp, 0.1))
	var label := "HP  %s / %d" % [health, int(target.max_hp)]
	var soldier := target as BattalionBattle.Soldier
	var detail := "VANGUARD" if soldier == null else _troop_status_label(soldier)
	var ranges := "" if soldier == null else TroopRangeView.label(battle.squads[soldier.squad_index].role)
	var label_width := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
	var detail_width := _font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var range_width := _font.get_string_size(ranges, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var box_size := Vector2(maxf(label_width, maxf(detail_width, range_width)) + 23.0, 36.0)
	box_size.y += (21.0 if not detail.is_empty() else 0.0) + (21.0 if not ranges.is_empty() else 0.0)
	var position := (cursor + Vector2(17, -box_size.y - 7.0)).clamp(Vector2(6, 126), viewport - box_size - Vector2.ONE * 6)
	var ink := BattalionBattle.ALLY_COLOR if target.team == 0 else BattalionBattle.ENEMY_COLOR
	hud.draw_rect(Rect2(position, box_size), Color("#101624f0"))
	hud.draw_rect(Rect2(position, Vector2(3, box_size.y)), ink)
	hud.draw_string(_font, position + Vector2(12, 25), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color.WHITE)
	if not detail.is_empty():
		hud.draw_string(_font, position + Vector2(12, 46), detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, CombatHealthView.WOUNDED_INK)
	if not ranges.is_empty():
		hud.draw_string(_font, position + Vector2(12, 46 if detail.is_empty() else 67), ranges, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#bfcede"))

func _troop_status_label(soldier: BattalionBattle.Soldier) -> String:
	var role := battle.squads[soldier.squad_index].role
	if role == BattalionBattle.Role.CLERIC and soldier.heal_ready > battle.clock:
		return "Heal ready in %.1fs" % maxf(0.1, soldier.heal_ready - battle.clock)
	if role != BattalionBattle.Role.MAGE:
		return ""
	if soldier.ward_ready > battle.clock:
		return "Ward ready in %.1fs" % maxf(0.1, soldier.ward_ready - battle.clock)
	if not soldier.ward_points.is_empty():
		return "Ward casting"
	if battle.clock < maxf(soldier.stun_until, soldier.blink_until):
		return "Ward interrupted"
	match soldier.ward_status:
		WardPlanner.Status.COVERED: return "Ward: lane already covered"
		WardPlanner.Status.OUT_OF_RANGE: return "Ward: outside cast range"
		WardPlanner.Status.TOO_LATE: return "Ward: impact before deployment"
		_: return "Ward ready"

func _draw_tactical_hud() -> void:
	var size := get_viewport_rect().size
	var clock := barriers.clock
	hud.draw_rect(Rect2(0, 0, size.x, 142), Color("#101624"))
	hud.draw_string(_font, Vector2(48, 47), "MAGICWAR / TACTICAL TRIAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
	var status: String = TacticalTrial.PHASES[tactics.phase]
	if tactics.won:
		status = "VICTORY / R RESTART"
	elif player_hp <= 0.0:
		status = "DEFEAT / R RESTART"
	hud.draw_string(_font, Vector2(48, 82), "%d / 3   %s" % [tactics.phase + 1, status], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, TacticalView.GOLD)
	_draw_meter(Vector2(555, 45), "PLAYER", player_hp, 100.0, PLAYER_COLOR)
	var survivors := 0
	for ally in tactics.allies:
		if ally.hp > 0.0:
			survivors += 1
	hud.draw_string(_font, Vector2(800, 51), "ALLIES  %d / %d" % [survivors, tactics.allies.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, TacticalView.MINT)
	if clock < tactics.notice_until:
		hud.draw_string(_font, Vector2(1090, 51), tactics.notice, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, TacticalView.PURPLE)
	_draw_meter(Vector2(1400, 45), "FOCUS", barriers.mana[0], 100.0, Color("#a897ff"))
	var hint := "RMB  Draw wall     Q  Lightning     E  Golem     F  Aim / release to blink     R  Restart     F3  Army     F4  Siege"
	hud.draw_string(_font, Vector2(48, 116), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#a3bdd8"))
	TacticalView.draw_bar(hud, _font, size, support_ready_at, spells.ready, clock)

func _draw_support_hud() -> void:
	var size := get_viewport_rect().size
	var start := Vector2(size.x * 0.5 - 225.0, size.y - 62.0)
	for skill in support_ready_at.size():
		var point := start + Vector2(skill * 152.0, 0.0)
		var remaining := maxf(0.0, support_ready_at[skill] - barriers.clock)
		var ink: Color = SupportStatus.COLORS[skill]
		hud.draw_rect(Rect2(point, Vector2(144.0, 42.0)), Color("#101624ed"))
		hud.draw_rect(Rect2(point, Vector2(144.0, 42.0)), Color(ink, 0.45 if remaining > 0.0 else 0.85), false, 1.5)
		var label := "%d  %s" % [skill + 1, SupportStatus.LABELS[skill]]
		hud.draw_string(_font, point + Vector2(10.0, 25.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
		var ready := "%.0fs" % ceilf(remaining) if remaining > 0.0 else "READY"
		hud.draw_string(_font, point + Vector2(87.0, 25.0), ready, HORIZONTAL_ALIGNMENT_RIGHT, 47, 14, Color.WHITE)

func _draw_counter_hud() -> void:
	var status: String = CounterEncounter.WAVE_NAMES[encounter.phase]
	if encounter.won:
		status = "VICTORY / %.0fs / R to restart" % encounter.finish_at
	elif player_hp <= 0.0:
		status = "DEFEAT / R to restart"
	elif encounter.intermission():
		status = "NEXT FORMATION INCOMING"
	hud.draw_string(_font, Vector2(48, 43), "MAGICWAR / COUNTER SIEGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color.WHITE)
	hud.draw_string(_font, Vector2(48, 76), "%d / 3    %s" % [encounter.phase + 1, status], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#ffb36b"))
	_draw_meter(Vector2(490, 36), "PLAYER", player_hp, 100.0, PLAYER_COLOR)
	_draw_meter(Vector2(720, 36), "MANA", barriers.mana[0], 100.0, Color("#a897ff"))
	_draw_meter(Vector2(950, 36), "ARTILLERY", encounter.artillery_health, CounterEncounter.ARTILLERY_HP, COVER_COLOR)
	var prompt := "Block an orange volley to charge a counter."
	if encounter.has_charge(barriers.clock):
		prompt = "COUNTER READY   Click LMB   %.1fs" % (encounter.charge_until - barriers.clock)
	hud.draw_string(_font, Vector2(1200, 47), prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#e7bfff"))
	var wall_mode := "drag wall"
	var controls := "WASD / Arrows  Move     LMB  Fire     RMB  %s     R  Restart     F1  Duel     F2  Stress     F3  Army     F4  Siege" % wall_mode
	hud.draw_string(_font, Vector2(48, 108), controls, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#a3bdd8"))

func _draw_threats() -> void:
	if stress:
		return
	var screen := get_viewport_rect()
	var safe := Rect2(Vector2(35, 160), screen.size - Vector2(70, 195))
	var objective := field_boss.position if field_boss != null else battle.command_squad.center
	_draw_threat_arrow(get_canvas_transform() * objective, screen, safe, Color("#ffcd79"))
	for squad in battle.squads:
		if squad.team == 0 or squad.count == 0 or (squad.waypoint == Vector2.ZERO and squad.state != BattalionBattle.State.AIM):
			continue
		_draw_threat_arrow(get_canvas_transform() * squad.center, screen, safe, ENEMY_COLOR)

func _draw_threat_arrow(point: Vector2, screen: Rect2, safe: Rect2, color: Color) -> void:
	if screen.has_point(point):
		return
	var edge := point.clamp(safe.position, safe.end)
	var axis := edge.direction_to(point)
	var across := axis.orthogonal()
	hud.draw_colored_polygon(PackedVector2Array([edge + axis * 12, edge - axis * 8 + across * 9, edge - axis * 8 - across * 9]), color)

func _draw_meter(origin: Vector2, label: String, value: float, maximum: float, color: Color) -> void:
	hud.draw_string(_font, origin, "%s  %d" % [label, ceil(value)], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color)
	hud.draw_rect(Rect2(origin + Vector2(0, 8), Vector2(180, 6)), Color("#314764"))
	hud.draw_rect(Rect2(origin + Vector2(0, 8), Vector2(180 * value / maximum, 6)), color)

func _report_benchmark() -> void:
	frame_times.sort()
	var size := frame_times.size()
	var total := 0.0
	var over := 0
	for ms in frame_times:
		total += ms
		if ms > 1000.0 / 120.0:
			over += 1
	print("MAGICWAR benchmark bodies=%d bullets=%d size=%s avg_fps=%.1f p99_ms=%.2f max_ms=%.2f over_8.33ms=%d/%d max_tick_ms=%.2f" % [battle.counts.x + battle.counts.y, bullets.count, get_window().size, 1000.0 * size / total, frame_times[ceili(size * 0.99) - 1], frame_times[-1], over, size, worst_tick])
	get_tree().quit()
