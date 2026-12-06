class_name SupportStatus
extends RefCounted

enum Skill { SHIELD, HEAL, POWER }

const REACH := 230.0
const SHIELD_HP := 4.0
const SHIELD_DURATION := 2.5
const HEAL_AMOUNT := 5.0
const POWER_DURATION := 5.0
const POWER_BONUS := 2
const AURA_POWER_BONUS := 1
const COOLDOWNS := [12.0, 18.0, 15.0]
const COLORS := [Color("#8bdfff"), Color("#82ffbb"), Color("#ffd479")]
const LABELS := ["SHIELD", "HEAL", "POWER"]

var shield := 0.0
var shield_until := 0.0
var absorb_flash_until := 0.0
var heal_until := 0.0
var power_until := 0.0
var aura_power := false
var heal_credit := 0.0

func reset() -> void:
	shield = 0.0
	shield_until = 0.0
	absorb_flash_until = 0.0
	heal_until = 0.0
	power_until = 0.0
	aura_power = false
	heal_credit = 0.0

func apply_aura(aura: int, hp: float, maximum: float, clock: float, delta: float, shield_pulse: bool) -> float:
	aura_power = aura == Skill.POWER
	if aura == Skill.SHIELD and shield_pulse and (not shielded(clock) or shield < 8.0):
		shield = 8.0
		shield_until = clock + 4.0
	if aura == Skill.HEAL:
		heal_credit += delta
		if heal_credit >= 2.5:
			var ticks := floorf(heal_credit / 2.5)
			heal_credit -= ticks * 2.5
			return minf(maximum, hp + ticks)
	else:
		heal_credit = 0.0
	return hp

func apply(skill: Skill, hp: float, maximum: float, clock: float) -> float:
	if hp <= 0.0:
		return hp
	match skill:
		Skill.SHIELD:
			shield = SHIELD_HP
			shield_until = clock + SHIELD_DURATION
		Skill.HEAL:
			if hp < maximum:
				heal_until = clock + 0.45
			return minf(maximum, hp + HEAL_AMOUNT)
		Skill.POWER:
			power_until = clock + POWER_DURATION
	return hp

func remaining_damage(damage: float, clock: float) -> float:
	if damage <= 0.0 or not shielded(clock):
		return damage
	var absorbed := minf(shield, damage)
	shield -= absorbed
	absorb_flash_until = clock + 0.12
	return damage - absorbed

func shielded(clock: float) -> bool:
	return shield > 0.0 and clock < shield_until

func attack_bonus(clock: float) -> float:
	return float(POWER_BONUS if clock < power_until else (AURA_POWER_BONUS if aura_power else 0))

# Compatibility for older test and preview callers; no percentage damage bonus.
func attack_multiplier(_clock: float) -> float:
	return 1.0

func draw_on(canvas: CanvasItem, point: Vector2, radius: float, clock: float) -> void:
	if shielded(clock) or clock < absorb_flash_until:
		var flashed := clock < absorb_flash_until
		canvas.draw_arc(point, radius, PI / 6, PI / 6 + TAU, 6, Color.WHITE if flashed else Color(COLORS[Skill.SHIELD], 0.8), 2.8 if flashed else 1.7, true)
	if clock < heal_until:
		var intensity := (heal_until - clock) / 0.45
		for i in 5:
			var mote := point + Vector2((i - 2) * radius * 0.43, radius - (1.0 - intensity) * (26.0 + i * 4.0))
			canvas.draw_circle(mote, 2.0, Color(COLORS[Skill.HEAL], intensity))
		canvas.draw_circle(point, radius - 3.0, Color(COLORS[Skill.HEAL], intensity * 0.42))
		canvas.draw_arc(point, radius + (1.0 - intensity) * 9.0, 0.0, TAU, 20, Color(COLORS[Skill.HEAL], intensity), 1.5, true)
	if clock < power_until or aura_power:
		for side in [-1.0, 1.0]:
			var side_mark := point + Vector2(side * (radius + 3.0), 0.0)
			canvas.draw_line(side_mark + Vector2(0.0, -3.0), side_mark + Vector2(0.0, 3.0), COLORS[Skill.POWER], 2.0, true)
