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
	"wall_segment": Rect2(85,353,855,288),
	"pillar": Rect2(251,86,261,612),
	"soul_brazier": Rect2(223,51,322,616),
	"seal_crystal": Rect2(268,70,242,588),
	"east_portal_frame": Rect2(229,154,562,698),
}
const GROUND_ART = preload("res://art/environment/reaper_corridor/corridor_ground.webp")
const APPROVED_PROP_ART := {
	"wall_segment": preload("res://art/environment/reaper_corridor/wall_segment.webp"),
	"pillar": preload("res://art/environment/reaper_corridor/pillar.webp"),
	"soul_brazier": preload("res://art/environment/reaper_corridor/soul_brazier.webp"),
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
var moved := false
var hit_at := -INF
var opened_at := -INF
var exit_hold := 0.0

func setup(barriers: BarrierSystem) -> void:
	background_obstacles.field=FIELD
	background_obstacles.floor=GROUND_ART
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

func draw_floor(canvas: CanvasItem, view: Rect2) -> void:
	var painted:=background_obstacles.draw_floor(canvas)
	var left:=maxi(0,floori(view.position.x/112.0)*112)
	var right:=mini(int(FIELD.end.x),ceili(view.end.x/112.0)*112)
	if painted:
		# The entire field is painted, including the floor beneath future walls.
		# Darken only the non-walkable border, retaining the existing boundary.
		for y in [0.0,WALK.end.y]:
			canvas.draw_rect(Rect2(0,y,FIELD.size.x,WALK.position.y),Color(0.04,0.06,0.09,0.65))
	else:
		canvas.draw_rect(FIELD,Color("#171b23"))
		canvas.draw_rect(WALK,Color("#333943"))
		for x in range(left,right+1,112):
			canvas.draw_line(Vector2(x,WALK.position.y),Vector2(x,WALK.end.y),Color("#414752"),1.0)
		for y in range(84,637,92):
			canvas.draw_line(Vector2(left,y),Vector2(right,y),Color("#414752"),1.0)
	if prop_art.has("wall_segment"):
		var wall_src:Rect2=PROP_REGIONS["wall_segment"]
		var wall_height:=224.0*wall_src.size.y/wall_src.size.x
		for x in range(0,2240,224):
			if x+224<view.position.x or x>view.end.x:continue
			_draw_prop(canvas,"wall_segment",Vector2(x+112,WALK.position.y),wall_height)
			_draw_prop(canvas,"wall_segment",Vector2(x+112,FIELD.end.y),wall_height)
	else:
		for y in [WALK.position.y,WALK.end.y]:
			canvas.draw_line(Vector2(left,y),Vector2(right,y),Color("#7a828d"),4.0)
	for x in range(224,2240,448):
		if x<view.position.x-40 or x>view.end.x+40:continue
		_draw_prop(canvas,"pillar",Vector2(x,WALK.position.y),82.0)
		_draw_prop(canvas,"pillar",Vector2(x,FIELD.end.y),82.0)
	canvas.draw_arc(START,45,0,TAU,40,Color("#5c8e83"),2.0,true)
	for x in range(360,1680,240):
		if x<view.position.x-40 or x>view.end.x+40:continue
		for y in [112,608]:
			canvas.draw_circle(Vector2(x,y),32,Color(0.43,0.85,0.71,0.07))
			canvas.draw_circle(Vector2(x,y),18,Color(0.43,0.85,0.71,0.10))
			if not prop_art.has("soul_brazier"):
				canvas.draw_circle(Vector2(x,y),5,Color("#78c8b4"))
		_draw_prop(canvas,"soul_brazier",Vector2(x,WALK.position.y-4),66.0)
		_draw_prop(canvas,"soul_brazier",Vector2(x,FIELD.end.y-4),66.0)

func draw_gate(canvas: CanvasItem, clock: float, cursor: Vector2) -> void:
	var open:=seal.hp<=0.0
	var ink:=Color("#9ddfc8") if open else Color("#c6a1ed")
	if open and prop_art.has("east_portal_frame"):
		canvas.draw_circle(PORTAL,115,Color(0.24,0.85,0.65,0.10+0.025*sin(clock*4.0)))
	var painted_portal:=_draw_prop(canvas,"east_portal_frame",PORTAL+Vector2(0,115),230.0,Color.WHITE if open else Color(0.55,0.48,0.65))
	if not painted_portal:
		canvas.draw_rect(Rect2(PORTAL-Vector2(24,102),Vector2(48,204)),Color("#243d3d") if open else Color("#222730"))
		canvas.draw_rect(Rect2(PORTAL-Vector2(24,102),Vector2(48,204)),ink,false,3.0)
	if open:
		if not painted_portal:canvas.draw_rect(Rect2(PORTAL-Vector2(14,91),Vector2(28,182)),Color(ink,0.35+0.10*sin(clock*4.0)))
		var age:=maxf(0.0,clock-opened_at)
		if age<0.8:
			var t:=age/0.8
			var opacity:=pow(1.0-t,2.0)
			canvas.draw_arc(SEAL,18.0+125.0*t,0,TAU,48,Color(0.81,0.65,1.0,opacity*0.8),2.5,true)
			# Dissolving barrier and bounded crystal fragments, purely visual.
			canvas.draw_line(Vector2(SEAL.x,WALK.position.y),Vector2(SEAL.x,WALK.end.y),Color(0.72,0.54,0.95,opacity*0.45),lerpf(10.0,1.0,t),true)
			for i in 12:
				var angle:=float(i)*TAU/12.0
				var axis:=Vector2.from_angle(angle)
				var point:=SEAL+axis*(20.0+95.0*t)
				canvas.draw_line(point,point+axis*lerpf(12.0,2.0,t),Color(0.91,0.79,1.0,opacity),3.0,true)
		var glow:=0.14+0.06*sin(clock*2.5)
		canvas.draw_arc(PORTAL,106.0,0,TAU,64,Color(ink,glow),2.0,true)
		return
	canvas.draw_rect(Rect2(SEAL-Vector2(8,276),Vector2(16,552)),Color("#705888"))
	canvas.draw_circle(SEAL,SEAL_RADIUS+8,Color(0.65,0.42,0.9,0.18))
	var hot:=cursor.distance_to(SEAL)<=SEAL_RADIUS+14
	var flash:=maxf(0.0,1.0-(clock-hit_at)/0.2)
	var gem:=PackedVector2Array([SEAL+Vector2(0,-46),SEAL+Vector2(38,0),SEAL+Vector2(0,46),SEAL+Vector2(-38,0)])
	var painted_seal:=_draw_prop(canvas,"seal_crystal",SEAL+Vector2(0,50),100.0,Color.WHITE.lerp(Color(1.6,1.6,1.6),maxf(flash,0.28 if hot else 0.0)))
	if not painted_seal:
		canvas.draw_colored_polygon(gem,Color("#8366ab").lerp(Color.WHITE,maxf(flash,0.28 if hot else 0.0)))
		canvas.draw_polyline(PackedVector2Array([gem[0],gem[1],gem[2],gem[3],gem[0]]),ink,3.0,true)
	var hits:=roundi((HP-seal.hp)/BattleWeapons.VOLLEY_BOLT_DAMAGE)
	var crack_width:=17.0 if painted_seal else 38.0
	if hits>=1:canvas.draw_polyline(PackedVector2Array([SEAL+Vector2(0,-36),SEAL+Vector2(-8,-8),SEAL+Vector2(8,5),SEAL+Vector2(-3,34)]),Color("#efe0ff"),2.0,true)
	if hits>=2:canvas.draw_polyline(PackedVector2Array([SEAL+Vector2(-crack_width,0),SEAL+Vector2(-8,-8),SEAL+Vector2(8,5),SEAL+Vector2(crack_width,0)]),Color("#efe0ff"),2.0,true)
	for i in 3:
		canvas.draw_circle(SEAL+Vector2(-16+16*i,-65),5,ink if i<3-hits else Color("#43404d"))

func draw_hint(canvas: CanvasItem, font: Font, player: Vector2, clock: float) -> void:
	if not moved and clock>=2.0:
		for i in 4:
			var offset: Vector2=[Vector2(0,-28),Vector2(-28,0),Vector2.ZERO,Vector2(28,0)][i]
			var pos:=player+Vector2(-12,-100)+offset
			canvas.draw_rect(Rect2(pos,Vector2(25,25)),Color("#262d36"))
			canvas.draw_rect(Rect2(pos,Vector2(25,25)),Color("#a9d2c7"),false,1.5)
			canvas.draw_string(font,pos+Vector2(6,18),["W","A","S","D"][i],HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color.WHITE)
	elif seal.hp>0.0 and player.distance_to(SEAL)<420.0 and clock-hit_at>1.5:
		var p:=SEAL+Vector2(-83,-48)
		canvas.draw_rect(Rect2(p,Vector2(25,36)),Color("#252c36"))
		canvas.draw_rect(Rect2(p,Vector2(25,36)),Color("#d2d9e0"),false,2.0)
		canvas.draw_rect(Rect2(p+Vector2(2,2),Vector2(10,13)),Color("#a9e5cd"))
		canvas.draw_line(p+Vector2(0,16),p+Vector2(25,16),Color("#d2d9e0"),1.0)
		canvas.draw_line(p+Vector2(12,0),p+Vector2(12,16),Color("#d2d9e0"),1.0)
