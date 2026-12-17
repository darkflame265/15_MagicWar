class_name CounterFeedback
extends Node

const PLAYER_HIT_INTERVAL := 0.10
const AMBIENT_INTERVAL := 0.25
const BARRIER_INTERVAL := 0.20
const PERSONAL_SHIELD_INTERVAL := 0.15
const WEAPON_INTERVAL := 0.08
const CROSS_BLOCK_INTERVAL := 0.12
var _last_cue := {}
var _critical_hp := false
var _vitality := AudioStreamPlayer.new()
var _guard := AudioStreamPlayer.new()
var _impact := AudioStreamPlayer.new()
var _light := AudioStreamPlayer.new()
var _hurt := AudioStreamPlayer.new()
var _shield := AudioStreamPlayer.new()
var _personal_shield := AudioStreamPlayer.new()
var _cross_block := AudioStreamPlayer.new()
var _ambient := AudioStreamPlayer.new()
var _weapon := AudioStreamPlayer.new()

var _laser: AudioStreamWAV
var _flame: AudioStreamWAV

func _ready() -> void:
	_guard.volume_db = -13.0
	_guard.stream = _tone(0.16, 830.0, 275.0, 0.14)
	_impact.volume_db = -13.0
	_impact.stream = _tone(0.19, 195.0, 58.0, 0.45)
	add_child(_guard)
	add_child(_impact)
	_light.volume_db = -23.0
	_light.stream = _tone(0.055, 660.0, 280.0, 0.48)
	add_child(_light)
	_hurt.volume_db = -15.0
	_hurt.stream = _tone(0.13, 145.0, 46.0, 0.62)
	add_child(_hurt)
	_shield.volume_db = -24.0
	_shield.stream = _tone(0.085, 970.0, 460.0, 0.19)
	add_child(_shield)
	_personal_shield.stream = _shield.stream
	_personal_shield.volume_db = -24.0
	add_child(_personal_shield)
	# Distinct short, lower-energy impact; generated once, not per beam.
	_cross_block.stream = _tone(0.18, 510.0, 105.0, 0.28)
	_cross_block.volume_db = -12.0
	add_child(_cross_block)
	_ambient.stream = _light.stream
	_ambient.volume_db = -29.0
	add_child(_ambient)
	_weapon.volume_db = -20.0
	_laser = _tone(0.10, 1120.0, 440.0, 0.12)
	_flame = _tone(0.20, 200.0, 65.0, 0.72)
	add_child(_weapon)
	_vitality.volume_db=-23.0
	_vitality.stream=_tone(0.40,124.0,72.0,0.10)
	add_child(_vitality)




func stop() -> void:
	_guard.stop()
	_impact.stop()
	_light.stop()
	_hurt.stop()
	_shield.stop()
	_personal_shield.stop()
	_cross_block.stop()
	_ambient.stop()
	_last_cue.clear()
	_weapon.stop()
	_vitality.stop()
	_critical_hp=false


# One low resonant warning on entry; hysteresis avoids repeated cues
# from small heal/damage oscillations. No heartbeat loop.
func vitality_warning(hp: float,maximum: float,active: bool) -> bool:
	if hp<=0.0 or maximum<=0.0 or hp/maximum>0.25:
		_critical_hp=false
		return false
	if not active or _critical_hp or hp/maximum>0.20:
		return false
	_critical_hp=true
	if DisplayServer.get_name()!="headless" and not _vitality.playing:
		_vitality.play()
	return true

func weapon(slot: BattleWeapons.Weapon) -> bool:
	if DisplayServer.get_name()=="headless":
		return false
	var stream:=_laser if slot==BattleWeapons.Weapon.LASER else _flame
	# Reassigning the same WAV restarts its envelope and clips rapid attacks.
	# Let the current cue finish. Switching weapon may replace it once.
	if _weapon.playing and _weapon.stream==stream:
		return false
	if not claim_cue(&"weapon",Time.get_ticks_usec()*0.000001,WEAPON_INTERVAL):
		return false
	if _weapon.stream!=stream:
		_weapon.stream=stream
	_weapon.play()
	return true

func guard() -> void:
	if DisplayServer.get_name() != "headless" and not _guard.playing:
		_guard.play()

func impact() -> void:
	if DisplayServer.get_name() != "headless" and not _impact.playing:
		_impact.play()

# Monotonic real time: combat time dilation must not increase audible repetition.
func claim_cue(cue: StringName, now: float, interval: float) -> bool:
	if now-float(_last_cue.get(cue,-INF))<interval:
		return false
	_last_cue[cue] = now
	return true

func _play_limited(player: AudioStreamPlayer, cue: StringName, interval: float) -> void:
	if DisplayServer.get_name() != "headless" and not player.playing and claim_cue(cue,Time.get_ticks_usec()*0.000001,interval):
		player.play()

func light() -> void:
	_play_limited(_light,&"player_hit",PLAYER_HIT_INTERVAL)

func ambient() -> void:
	_play_limited(_ambient,&"ambient",AMBIENT_INTERVAL)

func hurt() -> void:
	if DisplayServer.get_name() != "headless" and not _hurt.playing:
		_hurt.play()

func shield() -> void:
	_play_limited(_shield,&"barrier",BARRIER_INTERVAL)

func personal_shield() -> void:
	_play_limited(_personal_shield,&"personal_shield",PERSONAL_SHIELD_INTERVAL)

func cross_block() -> void:
	_play_limited(_cross_block,&"cross_block",CROSS_BLOCK_INTERVAL)

func _tone(length: float, initial: float, last: float, grit: float) -> AudioStreamWAV:
	const RATE := 22050
	var samples := PackedByteArray()
	var count := roundi(RATE * length)
	samples.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 144
	var phase := 0.0
	for i in count:
		var t := float(i) / count
		phase += TAU * lerpf(initial, last, t) / RATE
		var envelope := minf(1.0, t * 48.0) * pow(1.0 - t, 2.5)
		var wave := sin(phase) * (1.0 - grit) + rng.randf_range(-grit, grit)
		samples.encode_s16(i * 2, roundi(wave * envelope * 26000))
	var result := AudioStreamWAV.new()
	result.mix_rate = RATE
	result.format = AudioStreamWAV.FORMAT_16_BITS
	result.data = samples
	return result
