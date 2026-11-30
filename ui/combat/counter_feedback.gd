class_name CounterFeedback
extends Node

var _guard := AudioStreamPlayer.new()
var _impact := AudioStreamPlayer.new()
var _light := AudioStreamPlayer.new()
var _hurt := AudioStreamPlayer.new()
var _shield := AudioStreamPlayer.new()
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
	_weapon.volume_db = -20.0
	_laser = _tone(0.10, 1120.0, 440.0, 0.12)
	_flame = _tone(0.20, 200.0, 65.0, 0.72)
	add_child(_weapon)

func stop() -> void:
	_guard.stop()
	_impact.stop()
	_light.stop()
	_hurt.stop()
	_shield.stop()
	_weapon.stop()

func weapon(slot: BattleWeapons.Weapon) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_weapon.stream = _laser if slot == BattleWeapons.Weapon.LASER else _flame
	_weapon.play()

func guard() -> void:
	if DisplayServer.get_name() != "headless" and not _guard.playing:
		_guard.play()

func impact() -> void:
	if DisplayServer.get_name() != "headless" and not _impact.playing:
		_impact.play()

func light() -> void:
	if DisplayServer.get_name() != "headless" and not _light.playing:
		_light.play()

func hurt() -> void:
	if DisplayServer.get_name() != "headless" and not _hurt.playing:
		_hurt.play()

func shield() -> void:
	if DisplayServer.get_name() != "headless" and not _shield.playing:
		_shield.play()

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
