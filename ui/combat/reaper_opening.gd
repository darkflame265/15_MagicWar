extends RefCounted
# Screen-space narrative only: no combat time, input, RNG or new world entities.
const VAULT := preload("res://art/environment/reaper_corridor/wish_vault.webp")
const LightFx := preload("res://ui/combat/reaper_light.gd")
const DURATION := 20.0
const APPROVAL_AT := 11.2
const REVEAL_AT := 14.0
const WISH_LIMIT := 1000000000000
const GOLD := Color("#e8d4a0")
const JADE := Color("#a8e8d5")
var elapsed := 0.0
var active := false

func start() -> void:
	elapsed=0.0
	active=true

func clear() -> void:
	active=false
	elapsed=0.0

func advance(delta: float) -> bool:
	if not active:return false
	elapsed=minf(DURATION,elapsed+maxf(0.0,delta))
	if elapsed<DURATION:return false
	active=false
	return true

func wishes() -> int:
	if elapsed>=APPROVAL_AT:return WISH_LIMIT
	# The last few petitions arrive one at a time before the bell.
	var t:=clampf((elapsed-7.5)/2.65,0.0,1.0)
	if t<1.0:return WISH_LIMIT-3-ceili(125683.0*pow(1.0-t,3.0))
	return WISH_LIMIT-3+clampi(floori((elapsed-10.15)/0.35),0,2)

func _fade(from: float, to: float, edge:=0.5) -> float:
	return smoothstep(from,from+edge,elapsed)*(1.0-smoothstep(to-edge,to,elapsed))

func _center(canvas: CanvasItem, font: Font, value: String, center: Vector2, size: int, ink: Color) -> void:
	if ink.a<=0.001:return
	var at:=center-Vector2(font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x*0.5,0)
	canvas.draw_string_outline(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,size,6,Color(0.02,0.04,0.08,ink.a*0.68))
	canvas.draw_string(font,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,size,ink)

func _format_wishes(n: int) -> String:
	var digits:=str(n)
	var out:=""
	for i in digits.length():
		if i>0 and (digits.length()-i)%3==0:out+=","
		out+=digits.substr(i,1)
	return out

func _petitions(canvas: CanvasItem, focus: Vector2, intensity: float) -> void:
	var gather:=smoothstep(7.5,APPROVAL_AT,elapsed)
	for i in 46:
		var seed:=fmod(i*0.754878,1.0)
		var t:=fmod(elapsed*(0.12+seed*0.07)+i*0.42817+gather*0.5,1.0)
		var side:=1.0 if i%2 else -1.0
		var drift:=Vector2(side*(180.0+670.0*seed)*pow(1.0-t,2.2),(1.0-t)*(360+190*seed))
		var ink:=Color(GOLD,intensity*sin(PI*t)*(0.4+0.6*seed))
		LightFx.star(canvas,focus+drift,3.0+4.0*seed,ink)
	LightFx.pool(canvas,focus,Vector2(230,188),Color(GOLD,intensity*(0.19+0.15*gather)))
	if elapsed>=APPROVAL_AT:
		var pulse:=1.0-smoothstep(APPROVAL_AT,APPROVAL_AT+1.3,elapsed)
		LightFx.pool(canvas,focus,Vector2(660,410),Color(1,0.87,0.52,pulse*0.66))
		LightFx.pool(canvas,focus,Vector2(780,16),Color(1,0.95,0.74,pulse))

func draw(canvas: CanvasItem, font: Font, viewport: Vector2, player_screen: Vector2) -> void:
	if not active:return
	var scale_factor:=minf(viewport.x/1920.0,viewport.y/1080.0)
	var origin:=(viewport-Vector2(1920,1080)*scale_factor)*0.5
	# Keep only the travelling star between the two architectural silhouettes.
	var reveal:=smoothstep(REVEAL_AT,14.92,elapsed)
	var hall:=smoothstep(14.84,15.7,elapsed)
	var end_fade:=1.0-smoothstep(18.6,DURATION,elapsed)
	canvas.draw_rect(Rect2(Vector2.ZERO,viewport),Color(0.02,0.04,0.08,(1.0-hall*0.78)*end_fade))
	canvas.draw_set_transform(origin,0.0,Vector2.ONE*scale_factor)
	var focus:=Vector2(960,430)
	if reveal<1.0:
		var zoom:=1.0+0.075*smoothstep(0,15,elapsed)
		var lit:=0.42+0.58*smoothstep(0.0,7.5,elapsed)
		canvas.draw_texture_rect(VAULT,Rect2(focus*(1.0-zoom),Vector2(1920,1080)*zoom),false,Color(lit,lit,lit,1.0-reveal))
		_petitions(canvas,focus,(1.0-reveal)*(1.0-smoothstep(11.2,12.5,elapsed)))
		LightFx.pool(canvas,Vector2(960,892),Vector2(1040,322),Color(0.01,0.03,0.065,0.94*(1.0-reveal)))
		_center(canvas,font,"“그냥, 세상이 망해 버렸으면 좋겠어.”",Vector2(960,901),50,Color(Color.WHITE,_fade(0.18,3.82)))
		_center(canvas,font,"신들은 그 한마디도 소원으로 기록했다.",Vector2(960,901),44,Color(Color.WHITE,_fade(3.82,7.4)))
		if elapsed>=7.4:
			var a:=_fade(7.4,14.1,0.38)
			_center(canvas,font,"세계 멸망을 바란 소원",Vector2(960,802),34,Color(JADE,a))
			_center(canvas,font,_format_wishes(wishes())+"건",Vector2(960,893),70,Color(GOLD,a))
			_center(canvas,font,"1조 건에 이르자, 신들은 그 소원을 수리했다.",Vector2(960,970),39,Color(Color.WHITE,a*smoothstep(APPROVAL_AT,11.6,elapsed)))
	if elapsed>=REVEAL_AT:
		var target:=(player_screen-origin)/scale_factor
		var light:=focus.lerp(target,smoothstep(REVEAL_AT,15.8,elapsed))
		LightFx.pool(canvas,light,Vector2(190,145),Color(GOLD,0.4*end_fade))
		LightFx.star(canvas,light,36.0*(1.0-hall)+1.0,Color(1,0.94,0.74,1.0-hall))
		var speech:=_fade(15.12,19.7,0.55)
		LightFx.pool(canvas,Vector2(960,825),Vector2(1050,270),Color(0.015,0.025,0.06,speech))
		_center(canvas,font,"사령의 사신이여.",Vector2(960,797),38,Color(GOLD,speech))
		_center(canvas,font,"인간계에 내려가, 저들의 소원을 이루어라.",Vector2(960,874),47,Color(Color.WHITE,speech*smoothstep(15.87,16.33,elapsed)))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
