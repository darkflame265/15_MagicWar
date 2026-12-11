extends "res://tests/engine6_tail_profile.gd"
# Default production policy, longer Village A samples on both ends.
func run() -> void:
	case_specs=[
		["village_long_a",LOC.VILLAGE_A,12.0,0],
		["entrance",LOC.VILLAGE_ENTRANCE,5.0,0],
		["forest",LOC.FOREST_PATH,5.0,0],
		["gate",LOC.LORD_GATE,5.0,0],
		["courtyard",LOC.LORD_COURTYARD,5.0,0],
		["hall",LOC.LORD_HALL,5.0,0],
		["boss1",LOC.LORD_DUEL,6.0,1],
		["boss2",LOC.LORD_DUEL,6.0,2],
		["village_long_b",LOC.VILLAGE_A,12.0,0]]
	await super.run()
