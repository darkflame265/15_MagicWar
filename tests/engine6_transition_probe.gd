extends "res://tests/engine6_scripted_input_arena.gd"
var transition_control:=false
var phases: Dictionary={}
var entry_ticks:=0
func _advance_campaign_transition(delta: float, live_boss: FieldBoss, phase: String) -> void:
	phases[phase]=int(phases.get(phase,0))+1
	if transition_control:
		battle.advance(delta,bullets,bodies[0],live_boss,player_hp,player_velocity,player_target)
	else:
		super._advance_campaign_transition(delta,live_boss,phase)
func _advance_native_entry_deployment(map: BattleStage,delta: float) -> void:
	entry_ticks+=1
	super._advance_native_entry_deployment(map,delta)
