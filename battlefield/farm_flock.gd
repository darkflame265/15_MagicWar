extends RefCounted

const ART:=preload("res://art/environment/village_entrance/farm_flock.webp")
const SHADOW:=preload("res://ui/combat/contact_shadow.gd")
const YARD:=Rect2(650,490,600,220)
const HOME:=[Vector2(775,595),Vector2(1010,610),Vector2(1165,610)]
const COVER:=[Vector2(749,533),Vector2(1014,548),Vector2(1221,698)]
const OFFSETS:=[Vector2(-16,-9),Vector2(-32,5),Vector2(-44,-11),Vector2(-57,3)]
var feet:=PackedVector2Array()
var goals:=PackedVector2Array()
var faces:=[1,1,-1,1,1,1,1]
var frames:=[0,0,0,0,0,0,0]
var steps:=[0.,0.,0.,0.,0.,0.,0.]
var next:=[1.5,2.8,4.2,0.3,0.5,0.7,0.9]
var rng:=RandomNumberGenerator.new()
var startled:=-INF
var safe_at:=-INF
var last:=0.0
var hidden:=false
var in_view:=false
signal alarm(foot:Vector2)

func _init() -> void:
	rng.seed=1709
	for p in HOME:feet.append(p)
	for offset in OFFSETS:feet.append(HOME[0]+offset)
	goals=feet.duplicate()

func scare(t:float) -> void:
	if not is_finite(startled):
		startled=t
		if in_view:alarm.emit(feet[0])
	safe_at=t+4.0

func advance(t:float, player:Vector2, dash:bool, battle:bool, view:Rect2) -> bool:
	var dt:=minf(0.08,t-last)
	last=t
	in_view=view.intersects(YARD)
	if battle or YARD.grow(35).has_point(player):
		if battle:scare(t)
		else:
			for p in feet:
				if player.distance_squared_to(p)<(145.0 if dash else 90.0)**2:
					scare(t)
					break
	if hidden and HOME.any(func(pos):return player.distance_squared_to(pos)<135.0**2):safe_at=t+2.0
	if t>=safe_at and is_finite(startled):
		startled=-INF
		hidden=false
		for i in 3:
			goals[i]=HOME[i]
			next[i]=t+4
	if hidden:return false
	if not in_view:
		if is_finite(startled):
			for i in feet.size():feet[i]=COVER[i if i<3 else 0]
			hidden=true
			return true
		return false
	var fleeing:=is_finite(startled)
	var settled:=0
	for i in feet.size():
		var target:=goals[i]
		if fleeing:
			if t-startled<0.17+i*0.034:
				frames[i]=4
				continue
			target=COVER[i if i<3 else 0]
		elif i<3 and t>=next[i]:
			goals[i]=HOME[i]+Vector2(rng.randf_range(-22,32),rng.randf_range(-10,11))
			target=goals[i]
			next[i]=t+rng.randf_range(3.5,6.0)
		elif i>=3:
			if t>=next[i]:
				goals[i]=feet[0]+OFFSETS[i-3]
				next[i]=t+0.17+(i-3)*0.085
			target=goals[i]
		var travel:=target-feet[i]
		if travel.length_squared()<1:
			settled+=1
			var phase:=fposmod(t+i*0.81,3.3+0.16*i)
			frames[i]=1 if phase<0.27 or (phase>0.44 and phase<0.63) else 4 if phase>2.8 else 0
			continue
		if absf(travel.x)>1:faces[i]=signi(roundi(travel.x))
		var speed:=116.0 if fleeing else 28.0 if i>=3 else 20.0
		var previous:=feet[i]
		feet[i]=previous.move_toward(target,speed*dt)
		steps[i]+=previous.distance_to(feet[i])
		var stride:=int(steps[i]/(9.0 if fleeing else 3.0 if i>=3 else 4.0))
		frames[i]=5 if fleeing and stride%2==0 else 2+stride%2
	hidden=fleeing and settled==feet.size()
	return true

func draw(canvas:CanvasItem,view:Rect2) -> void:
	if hidden:return
	for i in feet.size():
		var p:=feet[i]
		if not view.has_point(p):continue
		var opacity:=smoothstep(1,20,p.distance_to(COVER[i if i<3 else 0]))
		if opacity<=0:continue
		var size:=16.0 if i>=3 else 36.0 if i==2 else 31.0
		var cell:int=frames[i]+(12 if i>=3 else 6 if i==2 else 0)
		SHADOW.draw(canvas,p,Vector2(0.22,0.065)*size,0.34*opacity)
		canvas.draw_set_transform(p,0,Vector2(faces[i],1))
		canvas.draw_texture_rect_region(ART,Rect2(-0.5*size,-0.93*size,size,size),Rect2(cell*128,0,128,128),Color(1,1,1,opacity))
		canvas.draw_set_transform(Vector2.ZERO)
