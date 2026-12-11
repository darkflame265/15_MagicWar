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
var shared_preparation_ticks:=0
var script_army_ticks:=0
var script_ticks_with_native:=0
func _advance_shared_preparation(delta: float) -> void:
	shared_preparation_ticks+=1
	super._advance_shared_preparation(delta)
func _advance_script_army_tick(delta: float, live_boss: FieldBoss) -> void:
	script_army_ticks+=1
	if is_instance_valid(_engine6):script_ticks_with_native+=1
	super._advance_script_army_tick(delta,live_boss)
