class_name CombatHealthView
extends RefCounted

const HIT_DISPLAY_TIME := 1.5
const WOUNDED_INK := Color("#ffb45e")
const CRITICAL_INK := Color("#ff6961")

static func format_amount(amount: float) -> String:
	if amount > 0.0 and amount < 0.1:
		return "<0.1"
	return ("%.1f" % amount).trim_suffix(".0")

static func is_visible(target: CombatTarget, clock: float) -> bool:
	return target.active and target.hp > 0.0 and target.hp < target.max_hp and (
		target.hp <= target.max_hp * 0.5 or clock - target.last_damage_at < HIT_DISPLAY_TIME)

static func draw(canvas: CanvasItem, target: CombatTarget, center: Vector2, size: Vector2, team_ink: Color, clock: float) -> void:
	if not is_visible(target, clock):
		return
	var ratio := target.hp / target.max_hp
	var ink := team_ink
	if ratio <= 0.25:
		ink = CRITICAL_INK
	elif ratio <= 0.5:
		ink = WOUNDED_INK
	draw_bar(canvas, target, center, size, ink, clock)

static func draw_bar(canvas: CanvasItem, target: CombatTarget, center: Vector2, size: Vector2, ink: Color, clock: float) -> void:
	var ratio := clampf(target.hp / target.max_hp, 0.0, 1.0)
	var bounds := Rect2(center - size * 0.5, size)
	var danger := clampf((target.danger_until - clock) / 0.65, 0.0, 1.0)
	if danger > 0.0:
		ink = ink.lerp(CRITICAL_INK, danger)
		canvas.draw_rect(bounds.grow(3.0), Color(CRITICAL_INK, danger * 0.7), false, 1.0)
	canvas.draw_rect(bounds.grow(1.0), Color("#101722"))
	canvas.draw_rect(bounds, Color("#344355"))
	canvas.draw_rect(Rect2(bounds.position, Vector2(size.x * ratio, size.y)), ink)
