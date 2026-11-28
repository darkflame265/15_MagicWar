class_name CombatHealthView
extends RefCounted

const HIT_DISPLAY_TIME := 1.5
const WOUNDED_INK := Color("#ffb45e")
const CRITICAL_INK := Color("#ff6961")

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
	var bounds := Rect2(center - size * 0.5, size)
	canvas.draw_rect(bounds.grow(1.0), Color("#101722"))
	canvas.draw_rect(bounds, Color("#344355"))
	canvas.draw_rect(Rect2(bounds.position, Vector2(size.x * ratio, size.y)), ink)
