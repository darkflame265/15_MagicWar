extends RefCounted
## The sovereign's body remains still during combat. Only transformations and defeat animate.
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
