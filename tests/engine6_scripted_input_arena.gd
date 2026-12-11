extends "res://battlefield/arena.gd"
# Test-only controller: the production physics loop owns movement, attack
# reservation, collision, cooldowns and terminal states. No HP overrides.
var test_move:=Vector2.ZERO
var test_aim:=Vector2.ZERO
var test_fire:=false
func _move_direction() -> Vector2:
	return test_move
func _attack_requested() -> bool:
	return test_fire and _can_use_abilities() and not _wait_for_attack_release
func _advance_arcane_attack(requested: bool,target: Vector2) -> void:
	super._advance_arcane_attack(requested,test_aim if test_fire else target)
