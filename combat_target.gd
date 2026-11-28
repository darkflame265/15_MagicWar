class_name CombatTarget
extends RefCounted

var team := 0
var position := Vector2.ZERO
var hp := 0.0
var max_hp := 0.0
var active := true
var last_damage_at := -INF

func can_be_targeted_by(attacker_team: int) -> bool:
	return active and hp > 0.0 and team != attacker_team

func take_damage(amount: float, clock: float) -> void:
	if amount <= 0.0 or hp <= 0.0:
		return
	hp = maxf(0.0, hp - amount)
	last_damage_at = clock
