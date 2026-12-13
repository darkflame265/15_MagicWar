extends RefCounted
# Phase one is the existing encounter; phase two changes both timing and geometry.
const PHASE_ONE := {
	"aimed":[9,11,0.16,326.4,1.0],
	"convergence":[1,3,1.12,1.2,420.0,1.0],
	"convergence_radius":360.0,"convergence_count":48,"convergence_gap":0.12,
	"ring":[72,9,0.24,191.2,1.0],
	"beam":[3,48.0,0.95,0.8,4.0],
	"spiral":{"arms":3,"interval":0.16,"rotation":12.0,"speed":220.0,"duration":3.0,"damage":1.0},
	"blade":{"count":25,"min_interval":0.12,"max_interval":0.45,"min_distance":200.0,"windup":0.8,"lock":0.25,"speed":610.0,"damage":2.0},
	"cross":[3,30.0,0.9,3.0],
	"wall":[12.0,180.0,5,0.85,270.0,1.0],
	"move":[160.0,280.0,220.0,110.0],
	"awakening_pulse":[220.0,3.0],
	"cast":1.0,"recovery":1.0
}
const PHASE_TWO := {
	"aimed":[13,15,0.13,408.0,2.0],
	"convergence":[1,5,1.12,1.2,546.0,1.0],
	"convergence_radius":360.0,"convergence_count":48,"convergence_gap":0.12,
	"ring":[96,12,0.18,240.0,2.0],
	"beam":[3,56.0,1.20,1.2,5.0],
	"spiral":{"arms":4,"interval":0.13,"rotation":15.0,"speed":260.0,"duration":4.0,"damage":2.0},
	"blade":{"count":45,"min_interval":0.07,"max_interval":0.30,"min_distance":180.0,"windup":0.8,"lock":0.20,"speed":1014.0,"damage":2.0},
	"cross":[4,35.0,0.75,4.0],
	"wall":[10.0,120.0,7,0.85,340.0,2.0],
	"move":[210.0,330.0,270.0,150.0],
	"awakening_pulse":[280.0,5.0],
	"cast":0.8,"recovery":0.65
}
static func profile(phase: int) -> Dictionary:
	return PHASE_TWO if phase == 2 else PHASE_ONE
