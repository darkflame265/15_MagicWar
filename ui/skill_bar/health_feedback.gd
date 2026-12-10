extends RefCounted
# Presentation only. The fill always shows actual HP; trail is lost HP.
const HOLD := 0.12
const FADE := 0.38
const FLASH := 0.12
const SHAKE := 0.18
const HEAL := 0.28
var hp := 0.0
var maximum := 0.0
var trail := 0.0
var trail_start := 0.0
var trail_age := 1.0
var hit_age := 1.0
var heal_age := 1.0
var heal_from := 0.0
var shake_strength := 0.0
var pulse_time := 0.0

func reset() -> void:
	maximum=0.0
	pulse_time=0.0

func advance(value: float, cap: float, delta: float) -> void:
	cap=maxf(1.0,cap)
	value=clampf(value,0.0,cap)
	var dt:=maxf(0.0,delta)
	if maximum!=cap or (hp<=0.0 and value>0.0):
		maximum=cap
		hp=value
		trail=value
		trail_start=value
		trail_age=1.0
		hit_age=1.0
		heal_age=1.0
		shake_strength=0.0
		pulse_time=0.0
		return
	trail_age+=dt
	hit_age+=dt
	heal_age+=dt
	pulse_time=fmod(pulse_time+dt,1.2)
	if value<hp:
		trail_start=maxf(trail,hp)
		trail_age=0.0
		hit_age=0.0
		heal_age=1.0
		shake_strength=clampf(1.0+(hp-value)/cap*20.0,1.0,6.0)
	elif value>hp:
		heal_from=hp
		heal_age=0.0
		trail_start=value
		trail_age=1.0
		hit_age=1.0
	hp=value
	trail=lerpf(trail_start,hp,smoothstep(0.0,FADE,maxf(0.0,trail_age-HOLD)))
	trail=clampf(trail,hp,maximum)

func ratio() -> float:
	return hp/maxf(1.0,maximum)

func ink() -> Color:
	return Color("#f35b72") if ratio()<=0.2 else (Color("#dcb16c") if ratio()<=0.5 else Color("#b99bdb"))

func warning() -> float:
	return (0.5-0.5*cos(TAU*pulse_time/1.2)) if hp>0.0 and ratio()<=0.2 else 0.0

func shake_offset() -> Vector2:
	var decay:=1.0-clampf(hit_age/SHAKE,0.0,1.0)
	return Vector2(sin(hit_age*100.0)*shake_strength*decay,0.0)

func hit_light() -> float:
	return 1.0-clampf(hit_age/FLASH,0.0,1.0)

func heal_light() -> float:
	return 1.0-clampf(heal_age/HEAL,0.0,1.0)
