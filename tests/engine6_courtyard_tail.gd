extends "res://tests/engine6_tail_profile.gd"
func run()->void:
	case_specs=[["courtyard",LOC.LORD_COURTYARD,8.0,0],["boss2",LOC.LORD_DUEL,8.0,2]]
	await super.run()
