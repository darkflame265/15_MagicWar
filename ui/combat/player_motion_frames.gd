extends RefCounted
# Visual-only timing. PlayerPose keeps the original art for unavailable clips.
const DURATIONS := {
	&"move_start": [50.0,70.0],
	&"glide": [110.0,110.0,110.0,110.0],
	&"move_stop": [65.0,90.0,105.0],
	&"turn": [50.0,70.0],
}
const SPEED_EPS := 0.5

var clip: StringName = &""
var sector := 2
var frame := -1
var coast_frame := 0
var _elapsed_ms := 0.0
var _wanted := false
var _moving := false
var _suspended := false

func reset(facing:=2) -> void:
	sector=clampi(facing,0,7)
	_wanted=false
	_moving=false
	_suspended=false
	_begin(&"")

func _begin(next: StringName) -> void:
	# A high hem passes through the middle drawing on the way down.
	coast_frame = 1 if next == &"move_stop" and clip == &"glide" and frame == 2 else 0
	clip=next
	_elapsed_ms=0.0
	frame=-1 if next==&"" else 0

# Pass the already authoritative velocity, input intent and displayed sector.
# suspend when existing dash/cast/guard/ritual/defeat owns the pose.
# The caller does not consume movement, change physics or delay any action.
func advance(delta: float, velocity: Vector2, intent: Vector2, facing: int, suspend: bool=false) -> void:
	var wanted:=intent.length_squared()>0.0001
	var moving:=velocity.length_squared()>SPEED_EPS*SPEED_EPS
	facing=clampi(facing,0,7)
	var changed:=facing!=sector
	var small_turn := absi(facing - sector) in [1, 7]
	sector=facing
	if suspend:
		_wanted=wanted
		_moving=moving
		_suspended=true
		_begin(&"")
		return
	if _suspended:
		_suspended=false
		_begin(&"glide" if wanted and moving else &"move_start" if wanted else &"")
	elif wanted and (not _wanted or (moving and not _moving and clip in [&"", &"move_stop"])):
		_begin(&"move_start")
	elif not wanted and _wanted:
		_begin(&"move_stop" if _moving or clip==&"move_start" else &"")
	elif wanted and not moving and _moving:
		_begin(&"move_stop")
	elif wanted and moving and changed and small_turn and clip == &"glide":
		# Preserve the wave phase when steering into an adjacent direction.
		_tick(delta * 1000.0, wanted, moving)
	elif wanted and changed and (moving or clip==&"move_start" or clip==&"turn"):
		_begin(&"turn")
	else:
		_tick(maxf(0.0,delta)*1000.0,wanted,moving)
	_wanted=wanted
	_moving=moving

func _tick(ms: float,wanted: bool,moving: bool) -> void:
	if clip==&"":return
	_elapsed_ms+=ms
	var times: Array=DURATIONS[clip]
	var total:=0.0
	for duration in times:total+=float(duration)
	if _elapsed_ms>=total:
		if clip==&"glide":
			if not wanted or not moving:
				_begin(&"")
				return
			_elapsed_ms=fposmod(_elapsed_ms,total)
		elif clip==&"move_start" or clip==&"turn":
			var rest:=_elapsed_ms-total
			_begin(&"glide" if wanted and moving else &"")
			if clip!=&"":_tick(rest,wanted,moving)
			return
		elif clip==&"move_stop":
			_begin(&"glide" if wanted and moving else &"")
			return
	var end:=0.0
	for i in times.size():
		end+=float(times[i])
		if _elapsed_ms<end:
			frame=1 if clip == &"glide" and i == 3 else i
			return

# Stable retained key. No frame means caller retains the original art.
func selection() -> Array:
	return [clip,sector,frame]
