extends RefCounted
const DURATION := 2.5
const TRANSFORM_AT := 1.3
const NOTICE_DURATION := 1.5

static func phase_strength(phase: int, awakening: bool, age: float) -> float:
	if phase==2:
		return 1.0
	return smoothstep(0.0,0.8,age) if awakening else 0.0

static func flash_strength(age: float) -> float:
	if age<0.0:
		return 0.0
	var change := maxf(0.0,1.0-absf(age-TRANSFORM_AT)/0.18)
	var pulse := 1.0-smoothstep(DURATION,DURATION+0.32,age) if age>=DURATION else 0.0
	return maxf(change,pulse*0.75)

# Only the damage boundary is drawn here; the complex local aura runs on the GPU.
static func draw(canvas: CanvasItem, point: Vector2, elapsed: float) -> void:
	if elapsed>=1.75 and elapsed<DURATION:
		var progress := smoothstep(1.75,DURATION,elapsed)
		canvas.draw_arc(point,280.0,0.0,TAU,96,Color("#ff6c7e",0.55+progress*0.35),2.0,true)
