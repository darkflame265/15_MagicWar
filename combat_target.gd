class_name CombatTarget
extends RefCounted

var team := 0
var position := Vector2.ZERO
var hp := 0.0
var active := true

func can_be_targeted_by(attacker_team: int) -> bool:
	return active and hp > 0.0 and team != attacker_team
