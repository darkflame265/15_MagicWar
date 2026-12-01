class_name TacticalView
extends RefCounted

const MINT := Color("#86e8ba")
const GOLD := Color("#ffd094")
const PURPLE := Color("#deb0ff")
const RED := Color("#ff847b")
const SKILL_NAMES := ["Shield", "Heal", "Power", "Wall", "Lightning", "Golem", "Blink"]
const KEYS := ["1", "2", "3", "RMB", "Q", "E", "F"]
const COLORS := [Color("#8bdfff"), Color("#82ffbb"), Color("#ffd479"), Color("#efc5ff"), Color("#b9a4ff"), Color("#e6b787"), Color("#81dfff")]

static func draw_world(canvas: CanvasItem, trial: TacticalTrial, player: Vector2, clock: float, font: Font) -> void:
	for ally in trial.allies:
		if ally.hp <= 0.0:
			continue
		TroopPose.draw_team_ring(canvas, ally.point + Vector2(0, 8.0), 14.0, true)
		var ink := Color.WHITE if clock < ally.hit_until else MINT
		if ally.group == 1:
			canvas.draw_rect(Rect2(ally.point - Vector2.ONE * 9, Vector2.ONE * 18), ink)
			var face := ally.point + ally.facing * 13.0
			var side := ally.facing.orthogonal() * 17.0
			canvas.draw_line(face - side, face + side, Color.WHITE, 4.0, true)
		elif ally.mage:
			canvas.draw_circle(ally.point, 9.0, ink)
			canvas.draw_arc(ally.point, 13.0, 0, TAU, 16, PURPLE, 2.6, true)
			if clock < ally.cast_until:
				canvas.draw_arc(ally.point, 19 + 2 * sin(clock * 12), 0, TAU, 8, Color.SKY_BLUE, 3.0, true)
		else:
			canvas.draw_circle(ally.point, 8.0, ink)
			canvas.draw_arc(ally.point + Vector2(3, 0), 9, ally.facing.angle() - 1.1, ally.facing.angle() + 1.1, 12, GOLD, 2.1, true)
		CombatHealthView.draw_bar(canvas, ally, ally.point + Vector2(0, 16), Vector2(18, 2.4), MINT, clock)
		ally.support.draw_on(canvas, ally.point, 15.0, clock)
	for group in [1, 2]:
		var point := trial.group_at(group, player)
		if point != Vector2.ZERO:
			var label := point + (Vector2(18, -62) if group == 1 else Vector2(-100, -62))
			canvas.draw_string(font, label, "SHIELDS" if group == 1 else "BOWS / MAGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, MINT)
	for enemy in trial.enemies:
		if enemy.hp <= 0.0:
			continue
		var ink := Color.WHITE if clock < enemy.flash_until else RED
		var size := 23.0 if enemy.kind == TacticalTrial.AttackType.CHARGE else 15.0
		TroopPose.draw_team_ring(canvas, enemy.point + Vector2(0, size * 0.75), size + 4.0, false)
		canvas.draw_circle(enemy.point, size, ink)
		if enemy.kind == TacticalTrial.AttackType.MAGIC:
			canvas.draw_arc(enemy.point, 21, 0, TAU, 24, PURPLE, 3.0, true)
		elif enemy.kind == TacticalTrial.AttackType.CHARGE:
			canvas.draw_line(enemy.point + Vector2(19, -19), enemy.point - Vector2(35, 19), GOLD, 5.0, true)
		canvas.draw_line(enemy.point + Vector2(-size, size + 12), enemy.point + Vector2(-size + size * 2.0 * enemy.hp / enemy.max_hp, size + 12), RED, 3.0)
		if clock < enemy.stopped_until:
			BattleSpells.draw_stun(canvas, enemy.point, clock)
	for attack in trial.attacks:
		_draw_attack(canvas, trial, attack, player, clock, font)
static func _draw_attack(canvas: CanvasItem, trial: TacticalTrial, attack: TacticalTrial.Attack, player: Vector2, clock: float, font: Font) -> void:
	if attack.source.kind == TacticalTrial.AttackType.CHARGE:
		var direction := attack.origin.direction_to(attack.target)
		var side := direction.orthogonal() * 52.0
		var end := attack.target + direction * 90.0
		canvas.draw_colored_polygon(PackedVector2Array([attack.origin - side, end - side, end + side, attack.origin + side]), Color(RED, 0.20))
		canvas.draw_dashed_line(attack.origin, end, RED, 2.0, 16.0)
		if attack.launched:
			var progress := clampf((clock - attack.launch_at) / (attack.first_impact - attack.launch_at), 0.0, 1.0)
			canvas.draw_circle(attack.origin.lerp(end, progress), 22.0, GOLD)
		return
	if attack.source.kind == TacticalTrial.AttackType.ARROW:
		if not attack.launched:
			for end in attack.lanes:
				var hit := trial.first_contact(attack, end, player)
				var stop := attack.origin.lerp(end, minf(1.0, hit.y))
				canvas.draw_dashed_line(attack.origin, stop, Color(GOLD, 0.52), 2.0, 12)
			canvas.draw_arc(attack.origin, 23, 0, TAU, 22, GOLD, 2.0)
		return
	var ink := PURPLE
	var remaining := clampf((attack.first_impact - clock) / maxf(0.01, attack.first_impact - attack.launch_at + 1.16), 0.0, 1.0)
	canvas.draw_circle(attack.target, 91, Color(ink, 0.075))
	canvas.draw_arc(attack.target, 91, 0, TAU, 44, Color(ink, 0.72), 2.0, true)
	canvas.draw_arc(attack.target, maxf(8, 91 * remaining), clock, clock + TAU, 6, ink, 2.0, true)
	if not attack.launched:
		canvas.draw_arc(attack.origin, 32, 0, TAU, 24, ink, 2.5, true)
		canvas.draw_string(font, attack.origin + Vector2(-44, -42), "CASTING", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)

static func draw_bar(canvas: CanvasItem, font: Font, size: Vector2, support: PackedFloat32Array, tactical: PackedFloat32Array, clock: float) -> void:
	var start := Vector2(size.x * 0.5 - 438.0, size.y - 72.0)
	for i in KEYS.size():
		var point := start + Vector2(i * 124.0 + (9.0 if i > 2 else 0.0), 0)
		var deadline := support[i] if i < 3 else tactical[i - 3]
		var remaining := maxf(0.0, deadline - clock)
		var color: Color = COLORS[i]
		canvas.draw_rect(Rect2(point, Vector2(116, 51)), Color("#142238f1"))
		canvas.draw_rect(Rect2(point, Vector2(116, 51)), Color(color, 0.39 if remaining > 0 else 0.85), false, 2.0)
		_draw_skill_icon(canvas, point + Vector2(17, 16), i, color)
		canvas.draw_string(font, point + Vector2(29, 22), KEYS[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
		canvas.draw_string(font, point + Vector2(8, 43), SKILL_NAMES[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)
		var label := "" if i == 3 else ("%.1fs" % remaining if remaining > 0.0 else "READY")
		canvas.draw_string(font, point + Vector2(66, 42), label, HORIZONTAL_ALIGNMENT_RIGHT, 43, 13, Color.WHITE)

static func _draw_skill_icon(canvas: CanvasItem, center: Vector2, index: int, ink: Color) -> void:
	match index:
		0:
			canvas.draw_polyline(PackedVector2Array([center + Vector2(-6, -6), center + Vector2(6, -6), center + Vector2(5, 2), center + Vector2(0, 7), center + Vector2(-5, 2), center + Vector2(-6, -6)]), ink, 2.0)
		1:
			canvas.draw_line(center - Vector2(6, 0), center + Vector2(6, 0), ink, 2.5)
			canvas.draw_line(center - Vector2(0, 6), center + Vector2(0, 6), ink, 2.5)
		2:
			canvas.draw_polyline(PackedVector2Array([center + Vector2(-6, 2), center + Vector2(0, -5), center + Vector2(6, 2)]), ink, 2.3)
			canvas.draw_line(center, center + Vector2(0, 7), ink, 2.1)
		3:
			canvas.draw_arc(center, 6.0, 0, TAU, 16, ink, 2.0, true)
			canvas.draw_circle(center, 2.0, ink)
		4:
			canvas.draw_polyline(PackedVector2Array([center + Vector2(4, -7), center + Vector2(-4, 1), center + Vector2(3, 1), center + Vector2(-3, 7)]), ink, 2.0)
		5:
			canvas.draw_rect(Rect2(center - Vector2.ONE * 6, Vector2.ONE * 12), ink)
			canvas.draw_line(center - Vector2(4, 0), center + Vector2(4, 0), Color("#142238"), 2.0)
		6:
			canvas.draw_arc(center - Vector2(4, 0), 5.0, -1.3, 1.3, 10, ink, 2.0)
			canvas.draw_arc(center + Vector2(4, 0), 5.0, 1.8, 4.5, 10, ink, 2.0)
