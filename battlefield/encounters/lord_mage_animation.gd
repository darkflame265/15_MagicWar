extends RefCounted
## Design B body art: one 8-cell 384px row per phase, plus awakening and death rows.
## Combat poses are authored frames selected by state; no procedural deformation.
const CELL := 384
const FRAMES := 8
const ROW_SIZE := Vector2(CELL*FRAMES,CELL)
const PATHS := ["res://art/units/bosses/lord/lord_phase1.webp","res://art/units/bosses/lord/lord_phase2.webp"]
const EXTRA_PATHS := {"awakening":"res://art/units/bosses/lord/lord_awakening.webp","death":"res://art/units/bosses/lord/lord_death.webp"}
enum Pose { IDLE, IDLE_BLINK, MOVE, WINDUP, RELEASE, GUARD, HIT, STUN }
const BLINK_PERIOD := 3.4
const BLINK_TIME := 0.16
const HIT_POSE_TIME := 0.16
const HIT_POSE_GAP := 0.9
const FACE_PLAYER_DEADZONE := 24.0
var atlases: Array[Texture2D] = [null,null]
var extra_atlases: Dictionary = {}
var actual_release_at := -INF
var last_release := -INF
var facing := 1.0
var _hit_pose_at := -INF

func _init() -> void:
	for i in PATHS.size():
		atlases[i] = load_atlas(PATHS[i],ROW_SIZE)
	for key in EXTRA_PATHS:
		var texture := load_atlas(EXTRA_PATHS[key],ROW_SIZE)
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

## Rapid player fire must not lock the body in a flinch; at most one short flinch per gap.
func notify_hit(now: float) -> void:
	if now-_hit_pose_at>=HIT_POSE_GAP:
		_hit_pose_at = now

func hit_active(now: float) -> bool:
	return now>=_hit_pose_at and now-_hit_pose_at<HIT_POSE_TIME

## Moving faces the travel direction; otherwise face the player with a dead zone.
func update_facing(motion_x: float, to_player_x: float, casting: bool) -> void:
	if not casting and absf(motion_x)>0.6:
		facing = signf(motion_x)
	elif absf(to_player_x)>FACE_PLAYER_DEADZONE:
		facing = signf(to_player_x)

## Locks the body toward the spell direction when a cast begins.
func face_toward(direction_x: float) -> void:
	if absf(direction_x)>0.15:
		facing = signf(direction_x)

static func load_atlas(path: String, expected: Vector2) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	var atlas := ResourceLoader.load(path,"Texture2D",ResourceLoader.CACHE_MODE_REUSE) as Texture2D
	if atlas == null or atlas.get_size()!=expected:
		push_warning("Invalid lord animation atlas: "+path)
		return null
	return atlas

static func region(index: int) -> Rect2:
	return Rect2(Vector2(clampi(index,0,FRAMES-1)*CELL,0),Vector2.ONE*CELL)

static func special_frame(state: String, progress: float, phase: int) -> int:
	var t := clampf(progress,0.0,1.0)
	if state == "awakening":
		if phase == 1:
			return mini(3,floori(t/0.52*4.0))
		return 4+clampi(floori((t-0.52)/0.48*4.0),0,3)
	return mini(7,floori(t*8.0))

static func idle_frame(now: float) -> int:
	return Pose.IDLE_BLINK if fposmod(now,BLINK_PERIOD)>=BLINK_PERIOD-BLINK_TIME else Pose.IDLE

## Highest-priority readable state wins. A flinch never interrupts a cast pose;
## during casts the hit is shown by the flash only.
static func combat_pose(now: float, stunned: bool, hit: bool, guard: bool, releasing: bool, winding: bool, moving: bool) -> int:
	if stunned:
		return Pose.STUN
	if guard:
		return Pose.GUARD
	if releasing:
		return Pose.RELEASE
	if winding:
		return Pose.WINDUP
	if hit:
		return Pose.HIT
	if moving:
		return Pose.MOVE
	return idle_frame(now)

func sample_body(phase: int, fallback: Texture2D, state: String, progress: float, pose := Pose.IDLE) -> Dictionary:
	var body := atlases[clampi(phase-1,0,1)]
	var cell := Vector2(fallback.get_width()/4.0,fallback.get_height()) if fallback != null else Vector2.ONE*CELL
	var result := {"texture":body if body!=null else fallback,"source":region(pose) if body!=null else Rect2(Vector2.ZERO,cell),"fixed_body":body!=null,"custom_action":false}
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
