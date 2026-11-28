class_name TroopPose
extends RefCounted

const MINIATURE_ATLAS := preload("res://art/troops/miniature_atlas.png")
const MINIATURE_REGION := Vector2(88, 64)
const MINIATURE_BODY := Rect2(-18, -16, 44, 32)
const SHIELD_READY_ROW := 0
const SHIELD_BRACE_ROW := 1
const ARCHER_IDLE_ROW := 2
const ARCHER_RELEASE_ROW := 6
const ARCHER_POWER_OFFSET := 6
const MAGE_ROW := 14
const CLERIC_ROW := 15

static func draw(canvas: CanvasItem, squad: BattalionBattle.Squad, soldier: BattalionBattle.Soldier, position: Vector2, color: Color, clock: float, now: float, miniatures: bool) -> void:
	var hit := clampf(1.0 - (now - soldier.hit_at) / 0.12, 0.0, 1.0)
	var point := position + soldier.hit_direction * hit * (2.0 if soldier.shield_hit else 5.0)
	var ink := color.lerp(Color.WHITE, hit * 0.84)
	if clock < soldier.stun_until:
		BattleSpells.draw_stun(canvas, point, clock)
	var powered := soldier.support.attack_multiplier(clock) > 1.0
	var power_color: Color = SupportStatus.COLORS[SupportStatus.Skill.POWER]
	var facing := squad.facing
	var about_to_release := clock >= soldier.stun_until and squad.state == BattalionBattle.State.AIM and soldier.ward_points.is_empty() and soldier.evade_point == Vector2.ZERO and not soldier.firing_blocked and (soldier.cover_slot < 0 or soldier.peeking)
	var recoil := clampf((soldier.shot_flash_until - clock) / 0.12, 0.0, 1.0)
	var locked := soldier.attack_direction
	if locked == Vector2.ZERO:
		locked = facing
	match squad.role:
		BattalionBattle.Role.SHIELD:
			var front := soldier.guard_facing if soldier.guard_facing != Vector2.ZERO else facing
			if miniatures:
				var row := SHIELD_BRACE_ROW if soldier.shield_hit and hit > 0.30 else SHIELD_READY_ROW
				_draw_miniature(canvas, soldier, point, front, clock, row, hit)
			else:
				canvas.draw_rect(Rect2(point - Vector2.ONE * 10, Vector2.ONE * 20), ink.darkened(0.27))
				var side := front.orthogonal() * 17.0
				var guard := point + front * (13.0 - hit * 4.0)
				canvas.draw_line(guard - side, guard + side, Color("#fff2b5").lerp(ink, 1.0 - hit), 4.0, true)
		BattalionBattle.Role.RANGED:
			var front := locked if about_to_release or recoil > 0.0 else facing
			var pull := clampf(1.0 - (squad.volley_at - clock) / BattalionBattle.windup(squad.role), 0.0, 1.0) if about_to_release else 0.0
			if miniatures:
				var row := ARCHER_IDLE_ROW
				if about_to_release:
					row += clampi(roundi(pull * 3.0), 1, 3)
				elif recoil > 0.0:
					row = ARCHER_RELEASE_ROW + int(recoil >= 0.7)
				if powered:
					row += ARCHER_POWER_OFFSET
				_draw_miniature(canvas, soldier, point, front, clock, row, hit)
			else:
				canvas.draw_circle(point, 8.0, ink)
				var start := front.angle() - 1.0
				var bow := point + front * (12.0 - recoil * 4.0)
				canvas.draw_arc(bow, 11.0, start, start + 2.0, 12, power_color if powered else Color("#e2bb82"), 2.6, true)
				var string := bow + front * (6.0 - pull * 11.0)
				canvas.draw_polyline(PackedVector2Array([bow + Vector2.from_angle(start) * 11, string, bow + Vector2.from_angle(start + 2.0) * 11]), Color("#f7edcf"), 1.2, true)
				if about_to_release:
					canvas.draw_line(string, bow + front * 17.0, Color.WHITE, 1.6, true)
		BattalionBattle.Role.MAGE:
			var casting_ward := not soldier.ward_points.is_empty()
			if miniatures:
				var front := locked if about_to_release or recoil > 0.0 else facing
				if casting_ward:
					front = point.direction_to(soldier.ward_points[soldier.ward_points.size() >> 1])
				_draw_miniature(canvas, soldier, point, front, clock, MAGE_ROW, hit)
			else:
				canvas.draw_colored_polygon(PackedVector2Array([point + Vector2.UP * 12, point + Vector2.RIGHT * 10, point + Vector2.DOWN * 12, point + Vector2.LEFT * 10]), ink)
			canvas.draw_arc(point, 13.0, 0, TAU, 16, Color("#d9a9ff"), 2.0, true)
			if casting_ward:
				var arc := soldier.ward_points
				var glow := BarrierCastFx.ward_ink(squad.team)
				var progress := clampf((clock - soldier.ward_cast_at) / WardPlanner.WINDUP, 0.0, 1.0)
				BarrierCastFx.draw_seed(canvas, soldier.ward_cast_origin, arc[arc.size() >> 1], progress, glow)
			elif about_to_release or recoil > 0.0:
				var center := point + locked * 29.0
				var charge := clampf(1.0 - (squad.volley_at - clock) / BattalionBattle.windup(squad.role), 0.0, 1.0) if about_to_release else recoil
				canvas.draw_arc(center, 14.0 + 4.0 * charge, 0, TAU, 22, power_color if powered else Color("#e0b3ff"), 3.0, true)
				canvas.draw_arc(center, 9.0, clock * 5.0, clock * 5.0 + TAU * 0.72, 14, Color.WHITE, 1.6, true)
				canvas.draw_circle(center, 2.0 + charge * 6.0, Color("#f4d9ff"))
			_draw_ward_timer(canvas, soldier, point, clock)

		BattalionBattle.Role.CLERIC:
			var head := cleric_staff(point, squad, soldier)
			if miniatures:
				var patient := soldier.heal_patient
				var front := point.direction_to(patient.position) if soldier.heal_at >= 0.0 and patient != null else facing
				_draw_miniature(canvas, soldier, point, front, clock, CLERIC_ROW, hit)
			else:
				canvas.draw_colored_polygon(PackedVector2Array([point + Vector2(-5, -13), point + Vector2(5, -13), point + Vector2(9, 12), point + Vector2(-9, 12)]), ink.darkened(0.1))
				canvas.draw_line(point + Vector2(0, -7), point + Vector2(0, 9), ink.lightened(0.35), 2.5, true)
			canvas.draw_line(head + Vector2(0, 23), head, Color("#e3cda1"), 3, true)
			_draw_cleric_status(canvas, soldier, head, point, clock)

		BattalionBattle.Role.KNIGHT:
			squad.knight.draw(canvas, point, facing, ink, clock)

	if clock - soldier.cleric_heal_at < 0.48:
		_draw_heal_burst(canvas, point, clock - soldier.cleric_heal_at)
	soldier.support.draw_on(canvas, point, 17.0, clock)

static func _draw_miniature(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, front: Vector2, clock: float, row: int, hit: float) -> void:
	# Each team's three columns contain the left step, standing pose, and right step.
	var column := soldier.team * 3 + 1
	if soldier.velocity.length_squared() > 16.0 ** 2:
		column += roundi(sin(clock * 21.0 + soldier.formation_index * 1.7))
	var region := Rect2(Vector2(column, row) * MINIATURE_REGION, MINIATURE_REGION)
	var brightness := 1.0 + hit * 0.55
	canvas.draw_set_transform(point, front.angle())
	canvas.draw_texture_rect_region(MINIATURE_ATLAS, MINIATURE_BODY, region, Color(brightness, brightness, brightness))
	canvas.draw_set_transform(Vector2.ZERO)

static func _draw_cleric_status(canvas: CanvasItem, soldier: BattalionBattle.Soldier, head: Vector2, point: Vector2, clock: float) -> void:
	var gold := Color("#ffdf91")
	if clock < soldier.heal_ready:
		var progress := 1.0 - clampf((soldier.heal_ready - clock) / BattalionBattle.HEAL_COOLDOWN, 0.0, 1.0)
		_draw_timer_ring(canvas, point + BarrierCastFx.TIMER_OFFSET, progress, gold)
		canvas.draw_arc(head, 5.5, 0, TAU, 12, Color("#907f66"), 1.8, true)
		return
	if soldier.heal_at >= 0.0:
		var progress := clampf(1.0 - (soldier.heal_at - clock) / BattalionBattle.HEAL_WINDUP, 0.0, 1.0)
		canvas.draw_arc(head, 5.5 + progress * 3.0, -PI * 0.5, -PI * 0.5 + TAU * maxf(0.02, progress), 16, gold, 2.4, true)
		canvas.draw_circle(head, 1.8 + progress * 2.4, Color("#fff7d4"), true, -1.0, true)
	elif clock >= maxf(soldier.stun_until, soldier.blink_until):
		canvas.draw_arc(head, 5.5, 0, TAU, 12, gold, 1.8, true)
		canvas.draw_circle(head, 2.1, Color("#fff2bc"), true, -1.0, true)
		var ready_age := clock - soldier.heal_ready
		if soldier.heal_ready > 0.0 and ready_age < 0.22:
			canvas.draw_arc(point + Vector2(0, -24), 5.7 + ready_age * 22.0, 0, TAU, 14, Color(gold, 1.0 - ready_age / 0.22), 1.6, true)

static func _draw_ward_timer(canvas: CanvasItem, mage: BattalionBattle.Soldier, point: Vector2, clock: float) -> void:
	var center := point + BarrierCastFx.TIMER_OFFSET
	var ink := BarrierCastFx.ward_ink(mage.team)
	if not mage.ward_points.is_empty():
		var progress := clampf((clock - mage.ward_cast_at) / WardPlanner.WINDUP, 0.0, 1.0)
		_draw_timer_ring(canvas, center, progress, ink.lightened(0.15))
		canvas.draw_circle(center, 2.2, ink, true, -1.0, true)
	elif clock < mage.ward_ready:
		var progress := 1.0 - clampf((mage.ward_ready - clock) / WardPlanner.COOLDOWN, 0.0, 1.0)
		_draw_timer_ring(canvas, center, progress, ink)
	elif mage.ward_ready > 0.0 and clock - mage.ward_ready < BarrierCastFx.READY_FLASH_TIME:
		var fade := 1.0 - (clock - mage.ward_ready) / BarrierCastFx.READY_FLASH_TIME
		canvas.draw_arc(center, lerpf(10.0, 5.7, fade), 0.0, TAU, 14, Color(ink, fade), 2.0, true)

static func _draw_timer_ring(canvas: CanvasItem, center: Vector2, progress: float, ink: Color) -> void:
	canvas.draw_circle(center, 7.0, Color("#151a27ed"), true, -1.0, true)
	canvas.draw_arc(center, 5.7, 0, TAU, 14, Color("#70788a"), 2.2, true)
	if progress > 0.0:
		canvas.draw_arc(center, 5.7, -PI * 0.5, -PI * 0.5 + TAU * progress, 14, ink, 2.2, true)

static func cleric_staff(point: Vector2, squad: BattalionBattle.Squad, soldier: BattalionBattle.Soldier) -> Vector2:
	var side := -1.0 if squad.facing.x < 0.0 else 1.0
	var patient := soldier.heal_patient
	if soldier.heal_at >= 0.0 and patient != null:
		return point + Vector2(side * 12, -14) + point.direction_to(patient.position) * 5
	return point + Vector2(side * 12, -12)

static func draw_heal(canvas: CanvasItem, squad: BattalionBattle.Squad, fraction: float, clock: float) -> void:
	for healer in squad.soldiers:
		if healer.hp <= 0.0 or healer.heal_at < 0.0 or clock < healer.heal_at:
			continue
		var patient := healer.heal_patient
		if patient != null and patient.hp > 0.0:
			_draw_heal_beam(canvas, squad, healer, patient, fraction, clock)

static func _draw_heal_beam(canvas: CanvasItem, squad: BattalionBattle.Squad, healer: BattalionBattle.Soldier, patient: BattalionBattle.Soldier, fraction: float, clock: float) -> void:
	var from := cleric_staff(healer.previous.lerp(healer.position, fraction), squad, healer)
	var to := patient.previous.lerp(patient.position, fraction)
	var gold := Color("#ffdd8e")
	var flow := (clock - healer.heal_at) * 2.2
	canvas.draw_line(from, to, Color(gold, 0.28), 6, true)
	canvas.draw_line(from, to, gold, 1.6, true)
	canvas.draw_arc(to, 17, 0, TAU, 22, gold, 2, true)
	for i in 5:
		var mote := from.lerp(to, fposmod(flow + i * 0.2, 1.0))
		canvas.draw_circle(mote + Vector2.UP * (i % 3) * 2, 2.4, gold)

static func _draw_heal_burst(canvas: CanvasItem, point: Vector2, age: float) -> void:
	var fade := 1.0 - age / 0.48
	var gold := Color(Color("#ffeab9"), fade)
	canvas.draw_arc(point, 8 + age * 62, 0, TAU, 22, gold, 2.3, true)
	for i in 8:
		var axis := Vector2.from_angle(i * TAU / 8)
		var mote := point + axis * (10 + age * (40 + i % 3 * 10)) + Vector2.UP * age * 28
		canvas.draw_line(mote, mote - axis * (5 * fade), gold, 2.2, true)
