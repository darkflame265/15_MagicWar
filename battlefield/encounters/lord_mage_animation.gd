extends RefCounted
## The sovereign's body remains still during combat. Only transformations and defeat animate.
## Combat liveliness uses only a procedural pose of that same single frame.
const CELL := 384
const PATHS := ["res://art/units/bosses/animation/lord_body_phase1.webp","res://art/units/bosses/animation/lord_body_phase2.webp"]
const EXTRA_PATHS := {"awakening":"res://art/units/bosses/animation/lord_awakening.webp","death":"res://art/units/bosses/animation/lord_death.webp"}
var atlases: Array[Texture2D] = [null,null]
var extra_atlases: Dictionary = {}
var actual_release_at := -INF
var last_release := -INF

func _init() -> void:
	for i in PATHS.size():
		atlases[i] = load_atlas(PATHS[i],Vector2(384,384))
	for key in EXTRA_PATHS:
		var texture := load_atlas(EXTRA_PATHS[key],Vector2(1536,768))
		if texture != null:
			extra_atlases[key] = texture

func notify_release(now: float) -> void:
	last_release = now
	actual_release_at = now

func is_releasing(now: float) -> bool:
	return now>=last_release and now-last_release<0.25

func clear_release() -> void:
	last_release = -INF
	actual_release_at = -INF

static func load_atlas(path: String, expected: Vector2) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	var atlas := ResourceLoader.load(path,"Texture2D",ResourceLoader.CACHE_MODE_REUSE) as Texture2D
	if atlas == null or atlas.get_size()!=expected:
		push_warning("Invalid lord animation atlas: "+path)
		return null
	return atlas

static func region(index: int) -> Rect2:
	return Rect2(Vector2(index%4,floori(index/4.0))*CELL,Vector2.ONE*CELL)

static func special_frame(state: String, progress: float, phase: int) -> int:
	var t := clampf(progress,0.0,1.0)
	if state == "awakening":
		if phase == 1:
			return mini(3,floori(t/0.52*4.0))
		return 4+clampi(floori((t-0.52)/0.48*4.0),0,3)
	return mini(7,floori(t*8.0))

## Feet-pivoted pose of the fixed combat frame. Origin is a pixel offset.
## lean: -1..1 horizontal motion, cast/guard: 0..1 windups, ages are seconds (<0 = none).
static func combat_pose(now: float, lean: float, cast: float, release_age: float, hit_age: float, stunned: bool, guard: float) -> Transform2D:
	var breath := sin(now*1.8)
	var angle := clampf(lean,-1.0,1.0)*0.08
	var sx := 1.0-breath*0.006
	var sy := 1.0+breath*0.012
	var offset := Vector2.ZERO
	var c := clampf(cast,0.0,1.0)
	sx += c*0.025
	sy -= c*0.035
	offset.x += sin(now*40.0)*0.8*clampf((c-0.7)/0.3,0.0,1.0)
	var g := clampf(guard,0.0,1.0)
	sx += g*0.04
	sy -= g*0.05
	if release_age>=0.0:
		var r := clampf(1.0-release_age/0.22,0.0,1.0)
		sx -= r*0.035
		sy += r*0.06
		offset.y -= r*5.0
	if hit_age>=0.0:
		var h := clampf(1.0-hit_age/0.14,0.0,1.0)
		offset.x += sin(hit_age*90.0)*1.5*h
		sy -= h*0.02
	if stunned:
		angle += sin(now*7.0)*0.045
		sy -= 0.03
		offset.y += 2.0
	return Transform2D(angle,Vector2(sx,sy),0.0,offset)

func sample_body(phase: int, fallback: Texture2D, state: String, progress: float) -> Dictionary:
	var body := atlases[clampi(phase-1,0,1)]
	var cell := Vector2(fallback.get_width()/4.0,fallback.get_height()) if fallback != null else Vector2.ONE*CELL
	var result := {"texture":body if body!=null else fallback,"source":Rect2(Vector2.ZERO,Vector2.ONE*CELL if body!=null else cell),"fixed_body":body!=null,"custom_action":false}
	if state in ["awakening","death"]:
		if extra_atlases.has(state):
			result.texture = extra_atlases[state]
			result.source = region(special_frame(state,progress,phase))
			result.custom_action = true
		elif state=="death" and fallback!=null:
			result.texture = fallback
			result.source = Rect2(Vector2(3*cell.x,0),cell)
			result.custom_action = true
	return result
