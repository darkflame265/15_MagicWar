extends RefCounted

const ART:=preload("res://art/environment/village_entrance/farm_flock.webp")
const SHADOW:=preload("res://ui/combat/contact_shadow.gd")
var yard:=Rect2(650,490,600,220)
var home:=[Vector2(775,595),Vector2(1010,610),Vector2(1165,610)]
var cover:=[Vector2(749,533),Vector2(1014,548),Vector2(1221,698)]
const OFFSETS:=[Vector2(-16,-9),Vector2(-32,5),Vector2(-44,-11),Vector2(-57,3)]
var feet:=PackedVector2Array()
var goals:=PackedVector2Array()
var faces:=[1,1,-1,1,1,1,1]
var frames:=[0,0,0,0,0,0,0]
var steps:=[0.,0.,0.,0.,0.,0.,0.]
var next:=[1.5,2.8,4.2,0.3,0.5,0.7,0.9]
var rng:=RandomNumberGenerator.new()
# Mother and chicks share one alarm. The two other adults forage independently.
const GROUP:=[0,1,2,0,0,0,0]
var startled:=[-INF,-INF,-INF]
var safe_at:=[-INF,-INF,-INF]
var next_scan:=0.0
var last:=0.0
var hidden:=[false,false,false]
var in_view:=false
signal alarm(foot:Vector2)

signal nearby(t:float,point:Vector2,radius:float)

func _init(market:=false) -> void:
	if market:
		yard=Rect2(1190,824,555,240)
		home=[Vector2(1430,956),Vector2(1570,934),Vector2(1695,858)]
		cover=[Vector2(1328,877),Vector2(1647,925),Vector2(1660,919)]
	rng.seed=1709
	for p in home:feet.append(p)
	for offset in OFFSETS:feet.append(home[0]+offset)
	goals=feet.duplicate()

func approach(t:float, point:Vector2, radius:float) -> void:
	nearby.emit(t,point,radius)
	if not yard.grow(radius).has_point(point):return
	for i in feet.size():
		var group:int=GROUP[i]
		var retreating:=is_finite(startled[group])
		var origin:Vector2=home[group] if i<3 else home[0]+OFFSETS[i-3]
		if point.distance_squared_to(feet[i])>radius*radius:
			if not retreating or point.distance_squared_to(origin)>(radius+24)**2:continue
		if not retreating:
			startled[group]=t
			if in_view:alarm.emit(feet[i])
		safe_at[group]=t+4.0

func _check_units(t:float,stage:BattleStage) -> void:
	if stage==null or stage.battle==null or not stage.combat_started or t<next_scan:return
	next_scan=t+0.12
	# The civilian stage already mirrors active Engine 6 bodies into these squads.
	for squad in stage.battle.squads:
		for unit in squad.soldiers:
			if not unit.active or unit.hp<=0 or unit.deployment_pending or unit.resurrection_pending:continue
			if unit.field_role==BattalionBattle.Role.TRAVELER:
				if unit.velocity.length_squared()<16 and unit.position.distance_squared_to(unit.previous)<0.01:continue
				approach(t,unit.position,52.0)
			else:
				approach(t,unit.position,85.0)

func advance(t:float, player:Vector2, dash:bool, stage:BattleStage, view:Rect2) -> bool:
	var dt:=minf(0.08,t-last)
	last=t
	in_view=view.intersects(yard)
	if not in_view and (not nearby.has_connections() or not view.intersects(Rect2(375,210,755,465))):return false
	approach(t,player,145.0 if dash else 90.0)
	_check_units(t,stage)
	if not in_view:return false
	for group in home.size():
		if is_finite(startled[group]) and t>=safe_at[group]:
			startled[group]=-INF
			hidden[group]=false
			goals[group]=home[group]
			next[group]=t+4
	if hidden[0] and hidden[1] and hidden[2]:return false
	var moving_mask:=0
	for i in feet.size():
		var group:int=GROUP[i]
		if hidden[group]:continue
		var fleeing:=is_finite(startled[group])
		var target:=goals[i]
		if fleeing:
			if t-startled[group]<0.17+i*0.034:
				frames[i]=4
				moving_mask|=1<<group
				continue
			target=cover[GROUP[i]]
		elif i<3 and t>=next[i]:
			goals[i]=home[i]+Vector2(rng.randf_range(-22,32),rng.randf_range(-10,11))
			target=goals[i]
			next[i]=t+rng.randf_range(3.5,6.0)
		elif i>=3:
			if t>=next[i]:
				goals[i]=feet[0]+OFFSETS[i-3]
				next[i]=t+0.17+(i-3)*0.085
			target=goals[i]
		var travel:=target-feet[i]
		if travel.length_squared()<1:
			var phase:=fposmod(t+i*0.81,3.3+0.16*i)
			frames[i]=1 if phase<0.27 or (phase>0.44 and phase<0.63) else 4 if phase>2.8 else 0
			continue
		moving_mask|=1<<group
		if absf(travel.x)>1:faces[i]=signi(roundi(travel.x))
		var speed:=116.0 if fleeing else 28.0 if i>=3 else 20.0
		var previous:=feet[i]
		feet[i]=previous.move_toward(target,speed*dt)
		steps[i]+=previous.distance_to(feet[i])
		var stride:=int(steps[i]/(9.0 if fleeing else 3.0 if i>=3 else 4.0))
		frames[i]=5 if fleeing and stride%2==0 else 2+stride%2
	for group in home.size():
		hidden[group]=is_finite(startled[group]) and (moving_mask & (1<<group))==0
	return true

func draw(canvas:CanvasItem,view:Rect2) -> void:
	for i in feet.size():
		if hidden[GROUP[i]]:continue
		var p:=feet[i]
		if not view.has_point(p):continue
		var opacity:=smoothstep(1,20,p.distance_to(cover[GROUP[i]]))
		if opacity<=0:continue
		var size:=16.0 if i>=3 else 36.0 if i==2 else 31.0
		var cell:int=frames[i]+(12 if i>=3 else 6 if i==2 else 0)
		SHADOW.draw(canvas,p,Vector2(0.22,0.065)*size,0.34*opacity)
		canvas.draw_set_transform(p,0,Vector2(faces[i],1))
		canvas.draw_texture_rect_region(ART,Rect2(-0.5*size,-0.93*size,size,size),Rect2(cell*128,0,128,128),Color(1,1,1,opacity))
		canvas.draw_set_transform(Vector2.ZERO)
