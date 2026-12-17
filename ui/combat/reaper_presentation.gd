extends Node2D
# Fixed audio voices and one screen-space transition overlay, no simulation owner.
const Opening=preload("res://ui/combat/reaper_opening.gd")
const ARRIVAL_TIME := 1.5
const ARRIVAL_FADE_TIME := 0.35
const AMBIENT_DB := -15.0
const STREAMS := {
	&"wish_gather":preload("res://art/audio/reaper_corridor/wish_gather.wav"),
	&"approval":preload("res://art/audio/reaper_corridor/approval.wav"),
	&"divine":preload("res://art/audio/reaper_corridor/divine.wav"),
	&"seal_hit":preload("res://art/audio/reaper_corridor/seal_note.wav"),
	&"seal_break":preload("res://art/audio/reaper_corridor/seal_break.wav"),
	&"crossing":preload("res://art/audio/reaper_corridor/passage.wav"),
}
const VOLUMES := {&"wish_gather":-14.0,&"approval":-10.0,&"divine":-12.0,&"seal_hit":-14.0,&"seal_break":-9.0,&"crossing":-12.0}
const AMBIENCE = preload("res://art/audio/reaper_corridor/ambience.wav")
var voices: Dictionary={}
var ambience: AudioStreamPlayer
var cue_counts: Dictionary={}
var _strike:=0
var corridor_active:=false
var arrival_remaining:=0.0
var arrival_from_corridor:=false
var fade:=0.0

func _ready() -> void:
	z_index=100
	hide()
	for key in STREAMS:
		var voice:=AudioStreamPlayer.new()
		voice.stream=STREAMS[key]
		voice.volume_db=VOLUMES[key]
		add_child(voice)
		voices[key]=voice
	ambience=AudioStreamPlayer.new()
	var loop:=AMBIENCE.duplicate() as AudioStreamWAV
	loop.loop_mode=AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin=0
	loop.loop_end=roundi(loop.get_length()*loop.mix_rate)
	ambience.stream=loop
	ambience.volume_db=AMBIENT_DB
	add_child(ambience)

func cue(key: StringName) -> void:
	cue_counts[key]=int(cue_counts.get(key,0))+1
	if DisplayServer.get_name()!="headless":
		var voice:AudioStreamPlayer=voices[key]
		voice.play()

func start_corridor() -> void:
	corridor_active=true
	ambience.volume_db=AMBIENT_DB
	if DisplayServer.get_name()!="headless":ambience.play()

func story_step(before: float, after: float) -> void:
	if not corridor_active:return
	if before<7.5 and after>=7.5:cue(&"wish_gather")
	if before<Opening.APPROVAL_AT and after>=Opening.APPROVAL_AT:cue(&"approval")
	if before<Opening.REVEAL_AT and after>=Opening.REVEAL_AT:cue(&"divine")

func finish_story() -> void:
	for key in [&"wish_gather",&"approval",&"divine"]:
		if voices.has(key):voices[key].stop()

func seal_contact(broken: bool) -> void:
	if not corridor_active:return
	if not broken:
		voices[&"seal_hit"].pitch_scale=1.0 if _strike==0 else 1.25992
		_strike+=1
	cue(&"seal_break" if broken else &"seal_hit")

func _set_fade(value: float) -> void:
	fade=clampf(value,0.0,1.0)
	visible=fade>0.0
	if visible:queue_redraw()

func exit_progress(held: float) -> void:
	var weight:=smoothstep(0.0,0.25,held)
	if fade!=weight:
		_set_fade(weight)
		if corridor_active:ambience.volume_db=AMBIENT_DB-35.0*weight

func begin_arrival(from_corridor:=true) -> void:
	# Called after the canonical reset has stopped every corridor voice.
	arrival_remaining=ARRIVAL_TIME
	arrival_from_corridor=from_corridor
	_set_fade(1.0 if from_corridor else 0.0)
	cue(&"crossing")

func advance_arrival(delta: float) -> bool:
	if arrival_remaining<=0.0:return false
	arrival_remaining=maxf(0.0,arrival_remaining-maxf(0.0,delta))
	_set_fade(1.0-smoothstep(0.0,ARRIVAL_FADE_TIME,arrival_elapsed()) if arrival_from_corridor else 0.0)
	return arrival_remaining<=0.0

func arrival_elapsed() -> float:
	return ARRIVAL_TIME-arrival_remaining

func hud_alpha() -> float:
	return 1.0-smoothstep(0.0,0.32,arrival_remaining)

func arrival_player_offset() -> Vector2:
	if arrival_remaining<=0.0:return Vector2.ZERO
	var glide:=smoothstep(0.35,1.2,arrival_elapsed())
	return Vector2(-65.0*(1.0-glide),-9.0*sin(PI*glide))

func arrival_player_alpha() -> float:
	return smoothstep(0.32,0.68,arrival_elapsed()) if arrival_remaining>0.0 else 1.0

func clear() -> void:
	arrival_from_corridor=false
	corridor_active=false
	arrival_remaining=0.0
	_set_fade(0.0)
	cue_counts.clear()
	_strike=0
	for voice in voices.values():voice.stop()
	if ambience!=null:
		ambience.stop()
		ambience.volume_db=AMBIENT_DB

func _draw() -> void:
	if fade>0.0:
		draw_rect(get_viewport_rect(),Color(0.025,0.055,0.065,fade))
