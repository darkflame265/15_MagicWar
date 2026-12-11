extends Node
const CUES := [
	preload("res://art/audio/lord_mage/seal_break.wav"),
	preload("res://art/audio/lord_mage/gather.wav"),
	preload("res://art/audio/lord_mage/transform.wav"),
	preload("res://art/audio/lord_mage/shockwave.wav")
]
const BASE := preload("res://art/audio/lord_mage/royal_overture.wav")
const LAYER := preload("res://art/audio/lord_mage/forbidden_power_layer.wav")
var _cues: Array[AudioStreamPlayer] = []
var _base: AudioStreamPlayer
var _layer: AudioStreamPlayer
var _owner := 0
var _last_age := -1.0
var _mix := 0.0
var _last_volume:=-60.0

func _ready() -> void:
	for i in CUES.size():
		var voice := AudioStreamPlayer.new()
		voice.stream = CUES[i]
		voice.volume_db = -11.0 if i<2 else -8.0
		add_child(voice)
		_cues.append(voice)
	_base = _music(BASE,-23.0)
	_layer = _music(LAYER,-60.0)

func _music(stream: AudioStreamWAV, volume: float) -> AudioStreamPlayer:
	var voice := AudioStreamPlayer.new()
	var loop := stream.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_begin = 0
	loop.loop_end = roundi(loop.get_length()*loop.mix_rate)
	voice.stream = loop
	voice.volume_db = volume
	add_child(voice)
	return voice

func sync(owner: int, phase: int, awakening: bool, age: float, delta: float) -> void:
	if owner!=_owner:
		clear()
		_owner = owner
		if DisplayServer.get_name()!="headless":
			# Both tracks run together; revealing the second retains their rhythmic alignment.
			_base.play()
			_layer.play()
	if age>=0.0:
		var marks := [0.0,0.3,1.3,2.5]
		for i in marks.size():
			if _last_age<float(marks[i]) and age>=float(marks[i]) and age-float(marks[i])<0.35:
				if DisplayServer.get_name()!="headless":
					_cues[i].play()
	_last_age = age
	var target := 1.0 if phase==2 else (0.25 if awakening else 0.0)
	_mix = move_toward(_mix,target,maxf(0.0,delta)*1.8)
	var volume := -60.0 if _mix<0.001 else maxf(-60.0,linear_to_db(_mix)-21.0)
	if _last_volume!=volume:
		_last_volume=volume
		_layer.volume_db=volume

func clear() -> void:
	_owner = 0
	_last_age = -1.0
	_mix = 0.0
	_last_volume=-60.0
	for voice in _cues:
		voice.stop()
	if _base!=null:
		_base.stop()
		_layer.stop()
		_layer.volume_db = -60.0
