class_name TroopPose
extends RefCounted

static func draw(canvas: CanvasItem, squad: BattalionBattle.Squad, soldier: BattalionBattle.Soldier, position: Vector2, color: Color, clock: float, now: float) -> void:
	var hit := clampf(1.0 - (now - soldier.hit_at) / 0.12, 0.0, 1.0)
	var point := position + soldier.hit_direction * hit * (2.0 if soldier.shield_hit else 5.0)
	var ink := color.lerp(Color.WHITE, hit * 0.84)
	if clock < soldier.stun_until:
		BattleSpells.draw_stun(canvas, point, clock)
	var powered := soldier.support.attack_multiplier(clock) > 1.0
	var power_color: Color = SupportStatus.COLORS[SupportStatus.Skill.POWER]
	var facing := squad.facing
	var about_to_release := clock >= soldier.stun_until and squad.state == BattalionBattle.State.AIM and clock >= squad.casting_until and (soldier.cover_slot < 0 or squad.danger == Vector2.ZERO)
	var recoil := clampf((squad.flash_until - clock) / 0.12, 0.0, 1.0)
	var locked := soldier.attack_direction
	if locked == Vector2.ZERO:
		locked = facing
	match squad.role:
		BattalionBattle.Role.SHIELD:
			canvas.draw_rect(Rect2(point - Vector2.ONE * 10, Vector2.ONE * 20), ink.darkened(0.27))
			var front := soldier.guard_facing if soldier.guard_facing != Vector2.ZERO else facing
			var side := front.orthogonal() * 17.0
			var guard := point + front * (13.0 - hit * 4.0)
			canvas.draw_line(guard - side, guard + side, Color("#fff2b5").lerp(ink, 1.0 - hit), 4.0, true)
		BattalionBattle.Role.RANGED:
			canvas.draw_circle(point, 8.0, ink)
			var front := locked if about_to_release or recoil > 0.0 else facing
			var start := front.angle() - 1.0
			var bow := point + front * (12.0 - recoil * 4.0)
			canvas.draw_arc(bow, 11.0, start, start + 2.0, 12, power_color if powered else Color("#e2bb82"), 2.6, true)
			var pull := clampf(1.0 - (squad.volley_at - clock) / BattalionBattle.windup(squad.role), 0.0, 1.0) if about_to_release else 0.0
			var string := bow + front * (6.0 - pull * 11.0)
			canvas.draw_polyline(PackedVector2Array([bow + Vector2.from_angle(start) * 11, string, bow + Vector2.from_angle(start + 2.0) * 11]), Color("#f7edcf"), 1.2, true)
			if about_to_release:
				canvas.draw_line(string, bow + front * 17.0, Color.WHITE, 1.6, true)
		BattalionBattle.Role.MAGE:
			canvas.draw_colored_polygon(PackedVector2Array([point + Vector2.UP * 12, point + Vector2.RIGHT * 10, point + Vector2.DOWN * 12, point + Vector2.LEFT * 10]), ink)
			canvas.draw_arc(point, 13.0, 0, TAU, 16, Color("#d9a9ff"), 2.0, true)
			if squad.ward_caster == soldier and clock < squad.casting_until:
				canvas.draw_arc(point, 20.0, clock * 4.0, clock * 4.0 + TAU, 8, Color.SKY_BLUE, 3.0, true)
			elif about_to_release or recoil > 0.0:
				var center := point + locked * 29.0
				var charge := clampf(1.0 - (squad.volley_at - clock) / BattalionBattle.windup(squad.role), 0.0, 1.0) if about_to_release else recoil
				canvas.draw_arc(center, 14.0 + 4.0 * charge, 0, TAU, 22, power_color if powered else Color("#e0b3ff"), 3.0, true)
				canvas.draw_arc(center, 9.0, clock * 5.0, clock * 5.0 + TAU * 0.72, 14, Color.WHITE, 1.6, true)
				canvas.draw_circle(center, 2.0 + charge * 6.0, Color("#f4d9ff"))

		BattalionBattle.Role.CLERIC:
			var casting := squad.healer == soldier and squad.patient != null
			var head := cleric_staff(point, squad, soldier)
			canvas.draw_colored_polygon(PackedVector2Array([point + Vector2(-5, -13), point + Vector2(5, -13), point + Vector2(9, 12), point + Vector2(-9, 12)]), ink.darkened(0.1))
			canvas.draw_line(point + Vector2(0, -7), point + Vector2(0, 9), ink.lightened(0.35), 2.5, true)
			canvas.draw_line(head + Vector2(0, 23), head, Color("#e3cda1"), 3, true)
			canvas.draw_arc(head, 5.5, 0, TAU, 12, Color("#ffe5a3"), 2.2, true)
			if casting:
				canvas.draw_circle(head, 3.5, Color("#fff7d4"))

	if clock - soldier.cleric_heal_at < 0.48:
		_draw_heal_burst(canvas, point, clock - soldier.cleric_heal_at)
	soldier.support.draw_on(canvas, point, 17.0, clock)
static func cleric_staff(point: Vector2, squad: BattalionBattle.Squad, soldier: BattalionBattle.Soldier) -> Vector2:
	var side := -1.0 if squad.facing.x < 0.0 else 1.0
	if squad.healer == soldier and squad.patient != null:
		return point + Vector2(side * 12, -14) + point.direction_to(squad.patient.position) * 5
	return point + Vector2(side * 12, -12)

static func draw_heal(canvas: CanvasItem, squad: BattalionBattle.Squad, fraction: float, clock: float) -> void:
	if squad.healer == null or squad.patient == null:
		return
	var healer := squad.healer
	var patient := squad.patient
	var from := cleric_staff(healer.previous.lerp(healer.position, fraction), squad, healer)
	var to := patient.previous.lerp(patient.position, fraction)
	var gold := Color("#ffdd8e")
	var progress := clampf(1.0 - (squad.heal_at - clock) / BattalionBattle.HEAL_WINDUP, 0, 1)
	canvas.draw_line(from, to, Color(gold, 0.28), 6, true)
	canvas.draw_line(from, to, gold, 1.6, true)
	canvas.draw_arc(to, 17, 0, TAU * maxf(0.02, progress), 22, gold, 2, true)
	for i in 5:
		var mote := from.lerp(to, fposmod(progress * 1.5 + i * 0.2, 1.0))
		canvas.draw_circle(mote + Vector2.UP * (i % 3) * 2, 2.4, gold)

static func _draw_heal_burst(canvas: CanvasItem, point: Vector2, age: float) -> void:
	var fade := 1.0 - age / 0.48
	var gold := Color(Color("#ffeab9"), fade)
	canvas.draw_arc(point, 8 + age * 62, 0, TAU, 22, gold, 2.3, true)
	for i in 8:
		var axis := Vector2.from_angle(i * TAU / 8)
		var mote := point + axis * (10 + age * (40 + i % 3 * 10)) + Vector2.UP * age * 28
		canvas.draw_line(mote, mote - axis * (5 * fade), gold, 2.2, true)
