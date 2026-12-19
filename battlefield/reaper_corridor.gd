extends RefCounted
# Non-combat campaign prefix. Existing arena flight and native projectile
# solver own input and hits; this object only owns the seal and exit.
const FIELD := Rect2(0, 0, 2240, 720)
const WALK := Rect2(0, 84, 2240, 552)
const START := Vector2(180, 360)
const SEAL := Vector2(1680, 360)
const SEAL_RADIUS := 54.0
const PORTAL := Vector2(2100, 360)
const EXIT := Rect2(2040, 258, 120, 204)
const HP := 3.0 * BattleWeapons.VOLLEY_BOLT_DAMAGE
const BackgroundObstacles = preload("res://battlefield/background_obstacles.gd")
var background_obstacles := BackgroundObstacles.new()
# Source rectangles retain the approved transparent padding and authored proportions.
const PROP_REGIONS := {
	"seal_crystal": Rect2(268,70,242,588),
	"east_portal_frame": Rect2(229,154,562,698),
}
const ArrivalFx = preload("res://ui/combat/legion_arrival_fx.gd")
const LightFx = preload("res://ui/combat/reaper_light.gd")
const ControlHint = preload("res://ui/combat/world_control_hint.gd")
const MOVE_HINT := START+Vector2(0,-72)
const ATTACK_HINT := SEAL+Vector2(-64,-86)
const GROUND_ART = preload("res://art/environment/reaper_corridor/astral_hall.webp")
const APPROVED_PROP_ART := {
	"seal_crystal": preload("res://art/environment/reaper_corridor/seal_crystal.webp"),
	"east_portal_frame": preload("res://art/environment/reaper_corridor/east_portal_frame.webp"),
}
var prop_art: Dictionary = {}

func _draw_prop(canvas: CanvasItem, key: String, foot: Vector2, height: float, tint:=Color.WHITE) -> bool:
	var tex: Texture2D=prop_art.get(key)
	if tex==null:return false
	var src:Rect2=PROP_REGIONS[key]
	var size:=Vector2(height*src.size.x/src.size.y,height)
	canvas.draw_texture_rect_region(tex,Rect2(foot-Vector2(size.x*0.5,height),size),src,tint)
	return true
var seal := CombatTarget.new()
var walls: Array[BarrierSystem.Wall] = []
var hit_at := -INF
var opened_at := -INF
var exit_hold := 0.0

const Layout=preload("res://battlefield/content/layout.gd")
func setup(barriers: BarrierSystem, cover:FormationCover=null) -> void:
	background_obstacles.field=FIELD
	background_obstacles.floor=GROUND_ART
	if cover!=null:Layout.install("reaper",Layout.fetch("reaper"),background_obstacles,cover)
	prop_art=APPROVED_PROP_ART.duplicate()
	seal.position = SEAL
	seal.team = 1
	seal.max_hp = HP
	seal.hp = HP
	seal.hit_radius = SEAL_RADIUS
	# Native projectile collision also blocks misses against the gate and side walls.
	for y in [WALK.position.y, WALK.end.y]:
		barriers.add_ruin(Vector2(0,y),Vector2(FIELD.end.x,y),true)
	walls.append(barriers.add_ruin(Vector2(SEAL.x,WALK.position.y),SEAL-Vector2(0,SEAL_RADIUS),true))
	walls.append(barriers.add_ruin(SEAL+Vector2(0,SEAL_RADIUS),Vector2(SEAL.x,WALK.end.y),true))

func movement_bounds() -> Rect2:
	return WALK if seal.hp<=0.0 else Rect2(WALK.position,Vector2(SEAL.x-40.0-WALK.position.x,WALK.size.y))

func apply_hit(power: float, clock: float, barriers: BarrierSystem) -> void:
	if seal.hp<=0.0 or power<=0.0:return
	seal.hp=maxf(0.0,seal.hp-power)
	hit_at=clock
	if seal.hp<=0.0:
		seal.active=false
		opened_at=clock
		for wall in walls:barriers.walls.erase(wall)
		walls.clear()

func advance_exit(point: Vector2, delta: float) -> bool:
	if seal.hp>0.0 or not EXIT.has_point(point):
		exit_hold=0.0
		return false
	exit_hold+=delta
	return exit_hold>=0.25

func draw_floor(canvas: CanvasItem, view: Rect2, clock:=0.0) -> void:
	# Map the parapet feet to the physical rails without stretching a single tile.
	var tex:=background_obstacles.floor
	canvas.draw_texture_rect_region(tex,Rect2(0,0,2240,84),Rect2(0,0,2240,144))
	canvas.draw_texture_rect_region(tex,WALK,Rect2(0,144,2240,442))
	canvas.draw_texture_rect_region(tex,Rect2(0,636,2240,84),Rect2(0,586,2240,134))
	for x in [500.0,1120.0,1740.0]:
		if x<view.position.x-120 or x>view.end.x+120:continue
		var flicker:=0.23+0.045*sin(clock*4+x)+0.03*sin(clock*7.3+x)
		for y in [30.0,612.0]:
			LightFx.pool(canvas,Vector2(x,y),Vector2(92,106),Color(0.23,1,0.78,flicker))
	# A trail of moving glints follows the inlays to the current objective.
	var limit:=SEAL.x if seal.hp>0 else PORTAL.x
	for i in 6:
		var x:=fposmod(clock*150+i*360,2160)
		if x>limit or x<view.position.x-65 or x>view.end.x+65:continue
		for y in [209.0,494.0]:
			LightFx.pool(canvas,Vector2(x,y),Vector2(62,7),Color(1,0.86,0.51,0.66))
			LightFx.star(canvas,Vector2(x,y),6,Color("#fff3bb"))

func _curtain(canvas: CanvasItem, opacity: float, clock: float) -> void:
	for side in [-1.0,1.0]:
		var start:=SEAL+Vector2(0,side*44)
		var end:=SEAL+Vector2(0,side*276)
		for width in [19.0,8.0,1.6]:
			canvas.draw_line(start,end,Color(0.8,0.55,1,opacity*1.25/width),width,true)
		for i in 5:
			var t:=fposmod(clock*0.22+i*0.2,1.0)
			var point:=end.lerp(start,t)
			LightFx.star(canvas,point,8,Color(0.89,0.73,1,opacity*sin(t*PI)))

func draw_gate(canvas: CanvasItem, clock: float, cursor: Vector2) -> void:
	var open:=seal.hp<=0.0
	var age:=clock-opened_at if open else 0.0
	var power:=smoothstep(0.06,0.72,age)
	var jade:=Color("#7bf1cb")
	var tint:=Color(0.43,0.41,0.53).lerp(Color.WHITE,power)
	LightFx.pool(canvas,PORTAL+Vector2(0,87),Vector2(125,38),Color(0.01,0.03,0.08,0.89))
	_draw_prop(canvas,"east_portal_frame",PORTAL+Vector2(0,115),230.0,tint)
	if open:
		LightFx.pool(canvas,PORTAL,Vector2(85,118),Color(jade,power*(0.31+0.07*sin(clock*3))))
		LightFx.pool(canvas,PORTAL+Vector2(-32,78),Vector2(106,28),Color(jade,0.41*power))
		if power>0.001:
			ArrivalFx.draw_rift(canvas,PORTAL+Vector2(7,0),age,power,0,Vector2.LEFT,48.0,Color("#102b2e"),Color("#62cbb2"),Color("#d2ffeb"))
		for i in 12:
			var t:=fposmod(clock*0.7+i*0.381966,1.0)
			var point:=PORTAL+Vector2(-154*(1.0-t),sin(i*17.0)*52.0*(1.0-t))
			LightFx.star(canvas,point,4+i%4,Color(jade,power*sin(t*PI)))
		# Carry the broken seal's light into the exit, including off-screen reveals.
		for i in 7:
			var wave:=fposmod(age-0.15-i*0.065,3.6)
			if age<0.15+i*0.065 or wave>=1.5:continue
			var u:=wave/1.5
			var point:=SEAL.lerp(PORTAL,u)+Vector2(0,sin(PI*u)*(i-3)*7)
			var strength:=sin(PI*u)
			LightFx.pool(canvas,point,Vector2(44,13),Color(jade,strength*0.45))
			LightFx.star(canvas,point,6,Color(0.89,1,0.91,strength))
		if age>=0.8:return
		var t:=age/0.8
		var opacity:=pow(1.0-t,2.0)
		_curtain(canvas,opacity,clock)
		LightFx.pool(canvas,SEAL,Vector2(182,146),Color(0.88,0.7,1,opacity))
		for i in 18:
			var axis:=Vector2.from_angle(i*2.39996)
			var point:=SEAL+axis*(12+(78+i%5*17)*(1.0-opacity))+Vector2.DOWN*74*t*t
			LightFx.star(canvas,point,5+i%7,Color(0.91,0.79,1,1.0-t))
		return
	_curtain(canvas,1.0,clock)
	var hot:=cursor.distance_to(SEAL)<=SEAL_RADIUS+14
	var flash:=1.0-smoothstep(0.0,0.21,clock-hit_at)
	var hits:=roundi((HP-seal.hp)/BattleWeapons.VOLLEY_BOLT_DAMAGE)
	var ink:=Color("#d8afff")
	LightFx.pool(canvas,SEAL,Vector2(86,114),Color(0.69,0.35,1,0.35+0.12*hits+0.07*sin(clock*3)))
	_draw_prop(canvas,"seal_crystal",SEAL+Vector2(0,52),104.0,Color.WHITE*(1.0+0.6*flash+float(hot)*0.22))
	if hits>=1:canvas.draw_polyline(PackedVector2Array([SEAL+Vector2(0,-36),SEAL+Vector2(-8,-8),SEAL+Vector2(8,5),SEAL+Vector2(-3,34)]),Color("#efe0ff"),2.0,true)
	if hits>=2:canvas.draw_polyline(PackedVector2Array([SEAL+Vector2(-17,0),SEAL+Vector2(-8,-8),SEAL+Vector2(8,5),SEAL+Vector2(17,0)]),Color.WHITE,2.0,true)
	for i in 3:
		var point:=SEAL+Vector2(-17+17*i,-67)
		LightFx.star(canvas,point,8,ink if i<3-hits else Color("#433558"))
	if flash>0:
		LightFx.pool(canvas,SEAL,Vector2(124,54),Color(1,0.91,1,flash))
		for i in 8:
			var axis:=Vector2.from_angle(i*TAU/8)
			var start:=SEAL+axis*(68-42*flash)
			canvas.draw_line(start,start+axis*14*flash,Color(ink,flash),2,true)

func control_hint_mask(view:Rect2)->int:
	var visible:=view.grow(96.0)
	return int(visible.has_point(MOVE_HINT))| (int(visible.has_point(ATTACK_HINT))<<1)

func draw_hint(canvas:CanvasItem,font:Font,view:Rect2,clock:float)->void:
	var visible:=view.grow(96.0)
	if visible.has_point(MOVE_HINT):ControlHint.wasd(canvas,font,MOVE_HINT,clock)
	if visible.has_point(ATTACK_HINT):ControlHint.mouse(canvas,ATTACK_HINT,false,clock)
