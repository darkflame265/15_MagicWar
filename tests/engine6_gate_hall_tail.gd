extends "res://tests/engine6_tail_profile.gd"
func run()->void:
	case_specs=[["gate",LOC.LORD_GATE,8.0,0],["hall",LOC.LORD_HALL,8.0,0]]
	await super.run()
