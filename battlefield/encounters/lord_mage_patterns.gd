extends RefCounted
# Phase one is the existing encounter; phase two changes both timing and geometry.
const PHASE_ONE := {
	"aimed":[9,11,0.16,408.0,1.4],
	"convergence":[1,5,1.12,0.72,420.0,1.2],
	"convergence_radius":360.0,"convergence_count":120,"convergence_gap":0.12,
	"ring":[72,9,0.24,239.0,1.2],
	"beam":[1,48.0,0.95,0.8,8.0],
	"sanctuary":[12.0,180.0,5,0.85,245.0,1.2],
	"blade":[5,3,1.85,0.22,0.28,610.0,1.5],
	"cross":[3,30.0,0.9,3.0],
	"wall":[12.0,180.0,5,0.85,270.0,1.2],
	"move":[160.0,280.0,220.0,110.0],
	"awakening_pulse":[220.0,3.0],
	"cast":1.0,"recovery":1.0
}
const PHASE_TWO := {
	"aimed":[13,15,0.13,510.0,1.8],
	"convergence":[2,6,1.12,0.55,520.0,1.5],
	"convergence_radius":440.0,"convergence_count":160,"convergence_gap":0.10,
	"ring":[96,12,0.18,300.0,1.5],
	"beam":[3,56.0,0.80,1.2,10.0],
	"sanctuary":[10.0,130.0,8,0.75,310.0,1.5],
	"blade":[9,4,2.15,0.16,0.22,780.0,2.2],
	"cross":[4,35.0,0.75,4.0],
	"wall":[10.0,120.0,7,0.85,340.0,1.5],
	"move":[210.0,330.0,270.0,150.0],
	"awakening_pulse":[280.0,4.5],
	"cast":0.8,"recovery":0.65
}
static func profile(phase: int) -> Dictionary:
	return PHASE_TWO if phase == 2 else PHASE_ONE
