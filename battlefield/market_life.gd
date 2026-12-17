extends RefCounted

const ART:=preload("res://art/environment/village_a/market_day.webp")
const SHADOW:=preload("res://ui/combat/contact_shadow.gd")
const CHIMNEYS:=[Vector2(267,110),Vector2(565,145),Vector2(372,718),Vector2(497,716),Vector2(1379,156),Vector2(1530,105),Vector2(1122,148)]
const HAY:=[Vector2(1345,891),Vector2(1659,943),Vector2(207,993)]
const LAUNDRY:=[Vector2(175,309),Vector2(670,891)]
const GROUPS:=[
	[85,315,1,5,30],[172,255,14,3,26],[208,283,6,3,25],[379,270,15,5,31],
	[412,302,5,3,22],[553,277,10,4,25],[628,300,2,4,21],[720,293,17,4,32],
	[156,775,15,5,37],[206,850,10,4,25],[355,873,0,4,23],[434,885,6,3,24],
	[593,887,12,4,24],[695,824,15,4,23],[812,808,9,4,28],[836,900,3,4,19],
	[62,442,15,4,28],[265,449,4,5,18],[386,444,0,3,24],[508,422,17,4,27],
	[105,703,9,4,21],[295,695,13,4,25],[543,672,2,4,23],[723,698,3,4,22],
	[969,252,6,4,31],[1020,265,15,3,21],[1144,251,5,4,29],[1201,301,14,3,24],
	[1292,310,4,3,17],[1611,272,7,4,24],[1660,289,13,3,24],[1814,274,16,4,34],
	[779,456,1,3,16],[1149,475,2,3,19],[1184,419,0,3,20],[1722,388,2,5,25],
	[1058,726,9,4,22],[1186,702,15,3,26],[1324,739,6,4,25],[1463,724,1,4,22],
	[1636,812,17,3,30],[1692,712,2,5,21],[1816,685,7,5,24],[1136,998,11,3,28],
	[1285,1009,15,5,22],[1703,955,13,3,20],[288,1020,3,4,23],[669,1010,16,3,35]
]
const BOX:=Vector2(496,310)
const HIDE:=Vector2(515,266)
const SQUARE:=[Vector2(920,584),Vector2(939,599),Vector2(964,578),Vector2(981,595)]
var cat_at:=-INF
var cat_back:=-INF
var cat:=BOX
var flight:=-INF
var land:=-INF
var well:CivilianLife
var raised:=false
var drip_at:=INF
var drop_count:=0
var audio
var view:=Rect2()
var square_visible:=false

func _init(stage:VillageA,sound) -> void:
	audio=sound
	for routine in stage.daily_life:
		if routine.kind==CivilianLife.Kind.WELL:well=routine

func nearby(t:float,p:Vector2,radius:float) -> void:
	if p.distance_squared_to(BOX)<(radius+12)**2:
		if not is_finite(cat_at) or t>cat_back:cat_at=t
		cat_back=t+6.0
	if p.distance_squared_to(Vector2(950,590))<(radius+34)**2:
		if not is_finite(flight) or t>land:
			flight=t
			if view.has_point(SQUARE[0]):audio.alarm(SQUARE[0])
		land=t+8.0

func update(t:float,visible_area:Rect2) -> void:
	view=visible_area
	square_visible=view.grow(68).has_point(Vector2(950,590))
	if t>cat_back+1:cat_at=-INF
	if t>land+1.3:flight=-INF
	if not well or not well.active:return
	var full:=well.bucket_full and well.bucket_visible()
	if full and not raised:
		drip_at=t
		drop_count=4
		if view.has_point(well.bucket_point()):audio.play_at("water",well.bucket_point(),-19)
	raised=full

func draw_laundry(canvas:CanvasItem) -> void:
	for i in LAUNDRY.size():
		var p:Vector2=LAUNDRY[i]
		for x in [-38,38]:SHADOW.draw(canvas,p+Vector2(x,0),Vector2(6,2),0.38)
		canvas.draw_texture_rect_region(ART,Rect2(p-Vector2(48,89),Vector2(96,96)),Rect2((14+i)*192,0,192,192),Color(0.88,0.86,0.81))

func _animal(canvas:CanvasItem,foot:Vector2,cell:int,size:float,face:int,alpha:float,height:=0.0) -> void:
	if alpha<=0 or not view.grow(35).has_point(foot-Vector2(0,height)):return
	if height<35:SHADOW.draw(canvas,foot,Vector2(0.23,0.064)*size,0.39*alpha*(1-height/35))
	canvas.draw_set_transform(foot-Vector2(0,height),0,Vector2(face,1))
	canvas.draw_texture_rect_region(ART,Rect2(-size/2,-size*0.927,size,size),Rect2(cell*192,0,192,192),Color(0.92,0.89,0.85,alpha))
	canvas.draw_set_transform(Vector2.ZERO)

func draw_air(canvas:CanvasItem,t:float) -> void:
	if view.grow(80).has_point(BOX):
		var phase:=fposmod(t,13.0)
		var pose:=0 if phase<4 or phase>11 else 1 if phase<4.6 else 0 if phase<6 else 2 if phase<7.5 else 3 if phase<9 else 4 if phase<10 else 3
		var alpha:=1.0
		var facing:=1
		var rise:=0.0
		cat=BOX
		if is_finite(cat_at):
			var retreat:=t<cat_back
			var u:=clampf((t-cat_at-0.18)/0.52 if retreat else 1.0-(t-cat_back)/0.84,0,1)
			cat=BOX.lerp(HIDE,u)
			alpha=1.0-smoothstep(0.68,1,u)
			facing=1 if retreat else -1
			pose=3 if u<=0 else 7 if retreat else 5+int(u*8)%2
			rise=sin(PI*u)*12
		_animal(canvas,cat,pose,34,facing,alpha,rise)
	if is_finite(flight) and (t-flight<1.2 or t>=land) and view.intersects(Rect2(778,336,410,310)):
		for i in SQUARE.size():
			var age:=t-flight-i*0.06
			var flying_out:=t<land
			var u:=clampf(age/0.94 if flying_out else 1.0-(t-land-i*0.06)/1.04,0,1)
			if u>=1:continue
			var side:=1 if i>=2 else -1
			var p:Vector2=SQUARE[i]+Vector2(side*(80+i*17),-76)*u
			var pose:=11 if u<=0 else 12+int(u*12)%2
			_animal(canvas,p,pose,23,side if flying_out else -side,1-smoothstep(0.7,1,u),125*u+(6 if pose==13 else 0))
	if well and well.active and raised and t-drip_at<0.75 and view.intersects(well.well_rect):
		var age:=t-drip_at
		for i in drop_count:
			var u:float=(age-i*0.105)/0.31
			if u>=0 and u<1:
				var p:=well.bucket_point()+Vector2(3 if i%2 else -3,7+13*u*u)
				canvas.draw_line(p,p+Vector2(0,2),Color(0.74,0.91,1,0.88*(1-u)),1.5)
		if age>=0 and age<0.52:
			canvas.draw_set_transform(well.rim_point(),0,Vector2(1,0.36))
			canvas.draw_arc(Vector2.ZERO,3+age*16,0,TAU,20,Color(0.68,0.85,1,0.56-age),1.4,true)
			canvas.draw_set_transform(Vector2.ZERO)

func draw_ground(canvas:CanvasItem,t:float) -> void:
	if square_visible and not is_finite(flight):
		for i in SQUARE.size():
			var f:=fposmod(t+i*0.91,3.8+i*0.25)
			var step:=smoothstep(0.7,1.45,f)-smoothstep(2.7,3.45,f)
			var pose:=9 if f<0.4 or (f>1.6 and f<2) else 10 if step>0 and step<1 and int(f*8)%2 else 8
			var side:=1 if i%2 else -1
			_animal(canvas,SQUARE[i]+Vector2(7*step*side,3*step),pose,21,-side if f>=2.7 else side,1)
