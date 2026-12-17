extends RefCounted
# Screen-space narrative only: no combat time, input, RNG or new world entities.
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
	return mini(WISH_LIMIT-1,int(lerpf(0.0,float(WISH_LIMIT),pow(clampf((elapsed-7.5)/(APPROVAL_AT-7.5),0.0,1.0),0.45))))

func _fade(from: float, to: float, edge:=0.5) -> float:
	return smoothstep(from,from+edge,elapsed)*(1.0-smoothstep(to-edge,to,elapsed))

func _center(canvas: CanvasItem, font: Font, value: String, center: Vector2, size: int, ink: Color) -> void:
	var width:=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	canvas.draw_string(font,center-Vector2(width*0.5,0),value,HORIZONTAL_ALIGNMENT_LEFT,-1,size,ink)

func _format_wishes(n: int) -> String:
	var digits:=str(n)
	var out:=""
	for i in digits.length():
		if i>0 and (digits.length()-i)%3==0:out+=","
		out+=digits.substr(i,1)
	return out

func draw(canvas: CanvasItem, font: Font, viewport: Vector2, player_screen: Vector2) -> void:
	if not active:return
	# Work in a stable 1920x1080 composition, safely centered on wide screens.
	var scale_factor:=minf(viewport.x/1920.0,viewport.y/1080.0)
	var origin:=(viewport-Vector2(1920,1080)*scale_factor)*0.5
	var reveal:=smoothstep(REVEAL_AT,15.6,elapsed)
	var end_fade:=1.0-smoothstep(18.6,DURATION,elapsed)
	var darkness:=1.0-reveal*0.76 if elapsed<18.6 else 0.24*end_fade
	canvas.draw_rect(Rect2(Vector2.ZERO,viewport),Color(0.025,0.04,0.065,darkness))
	canvas.draw_set_transform(origin,0.0,Vector2.ONE*scale_factor)
	var center:=Vector2(960,430)
	if elapsed<15.6:
		var sky_alpha:=1.0-reveal
		# Deterministic, bounded motes. All are abstract light effects, not sprites.
		for i in 96:
			var angle:=float(i)*2.399963
			var phase:=fmod(float(i)*0.618034,1.0)
			var radius:=lerpf(100.0,840.0,phase)
			var gather:=smoothstep(3.5,11.0,elapsed)
			var orbit:=Vector2(cos(angle+elapsed*0.025),sin(angle+elapsed*0.025)*0.62)
			var point:=center+orbit*lerpf(radius,38.0+phase*105.0,gather)
			var glow:=(0.18+0.60*pow(0.5+0.5*sin(elapsed*1.4+float(i)),2.0))*sky_alpha*smoothstep(0.0,2.0,elapsed+phase)
			canvas.draw_circle(point,2.0+phase*2.0,Color(JADE,glow))
		var halo:=smoothstep(5.0,11.0,elapsed)*sky_alpha
		for i in 4:
			canvas.draw_arc(center,90.0+float(i)*25.0,elapsed*0.1+float(i),elapsed*0.1+float(i)+TAU*0.82,80,Color(GOLD,halo*(0.16-float(i)*0.025)),2.0,true)
		var a:=_fade(0.1,4.3)
		_center(canvas,font,"태초부터 인간은 수많은 소원을 빌어 왔다.",Vector2(960,815),38,Color(Color.WHITE,a))
		a=_fade(4.0,7.8)
		_center(canvas,font,"그중에는 이런 소원도 있었다.",Vector2(960,744),32,Color(Color.WHITE,a))
		_center(canvas,font,"‘그냥 세상이 망했으면 좋겠다.’",Vector2(960,805),46,Color(GOLD,a))
		if elapsed>=7.6 and elapsed<14.0:
			var panel_alpha:=_fade(7.6,14.0,0.45)
			var panel:=Rect2(530,255,860,385)
			canvas.draw_rect(panel,Color(0.035,0.06,0.095,0.94*panel_alpha))
			canvas.draw_rect(panel,Color(GOLD,0.56*panel_alpha),false,2.0)
			_center(canvas,font,"소원 관리 기록",Vector2(960,325),29,Color(JADE,panel_alpha))
			_center(canvas,font,"세계 멸망",Vector2(960,390),44,Color(Color.WHITE,panel_alpha))
			_center(canvas,font,_format_wishes(wishes()),Vector2(960,470),58,Color(GOLD,panel_alpha))
			var bar:=Rect2(650,502,620,5)
			canvas.draw_rect(bar,Color(GOLD,0.14*panel_alpha))
			canvas.draw_rect(Rect2(bar.position,Vector2(bar.size.x*float(wishes())/float(WISH_LIMIT),bar.size.y)),Color(GOLD,panel_alpha))
			if elapsed>=APPROVAL_AT:
				var stamp:=smoothstep(APPROVAL_AT,APPROVAL_AT+0.28,elapsed)*panel_alpha
				var stamp_rect:=Rect2(812,543,296,64)
				canvas.draw_rect(stamp_rect,Color(JADE,stamp),false,3.0)
				_center(canvas,font,"수리 완료",Vector2(960,588),37,Color(JADE,stamp))
			else:
				_center(canvas,font,"수리 대기",Vector2(960,588),30,Color(GOLD,panel_alpha*0.65))
			_center(canvas,font,"신들은 그 소원을 외면했다. 그러나 마침내 1조 건이 쌓였다.",Vector2(960,815),34,Color(Color.WHITE,panel_alpha))
	canvas.draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)
	if elapsed>=REVEAL_AT:
		# Divine light is anchored to the real player, then dissolves in place.
		var divine:=reveal*end_fade
		var r:=scale_factor
		var top:=player_screen-Vector2(0,280*r)
		canvas.draw_colored_polygon(PackedVector2Array([top-Vector2(45*r,0),top+Vector2(45*r,0),player_screen+Vector2(80*r,30*r),player_screen-Vector2(80*r,-30*r)]),Color(GOLD,0.10*divine))
		for i in 3:
			canvas.draw_arc(player_screen,(38.0+float(i)*16.0)*r,0,TAU,64,Color(GOLD,divine*(0.56-float(i)*0.13)),2.0*r,true)
		canvas.draw_set_transform(origin,0.0,Vector2.ONE*scale_factor)
		var speech:=_fade(14.3,19.3,0.6)
		canvas.draw_rect(Rect2(400,755,1120,190),Color(0.025,0.04,0.065,0.82*speech))
		_center(canvas,font,"신",Vector2(960,798),29,Color(GOLD,speech))
		_center(canvas,font,"사령의 사신이여. 수리된 소원을 이행하라.",Vector2(960,858),38,Color(Color.WHITE,speech))
		_center(canvas,font,"대상은 인간계다.",Vector2(960,908),36,Color(JADE,speech))
		canvas.draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE)
