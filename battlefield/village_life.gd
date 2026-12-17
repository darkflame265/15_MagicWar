extends Node2D

const ART:=preload("res://art/environment/village_entrance/wayside_flora.webp")
const DUST:=preload("res://art/environment/forest_path/woodland_life.webp")
const LAYERS:=preload("res://ui/combat/world_layers.gd")
const CHIMNEYS:=[Vector2(774,134),Vector2(943,443)]
const HAY:=[Vector2(936,624),Vector2(1125,551)]
# Cluster feet, sprite family start, number of clumps, nominal size.
const GROUPS:=[
	[80,242,1,4,23],[177,245,13,3,20],[306,269,5,4,29],[416,272,0,3,22],
	[66,494,15,4,38],[250,477,2,4,21],[364,475,5,4,26],[470,450,1,4,20],
	[496,93,15,4,42],[552,157,12,3,29],[504,265,5,4,32],[557,280,1,3,19],
	[504,472,12,4,28],[558,518,5,4,31],[503,634,15,5,41],[559,659,2,4,24],
	[650,212,6,3,23],[697,248,16,3,38],[755,272,8,3,21],[885,211,15,4,38],
	[940,257,7,3,24],[982,310,0,2,16],[1082,301,9,3,23],[1174,209,15,5,36],
	[612,461,3,4,22],[675,527,15,4,39],[700,551,8,3,18],[797,549,18,4,25],
	[886,529,12,3,26],[911,563,9,3,21],[1032,566,10,2,23],[1090,526,15,3,29],
	[1125,578,19,4,17],[1175,491,5,3,30],[1211,562,16,4,33],[950,678,18,4,24],
	[1012,685,11,4,23],[1138,681,4,5,21],[810,628,19,3,20],[629,659,6,3,26]
]
var audio:=preload("res://battlefield/village_audio.gd").new()
var props:Array=[]
var next_hit:=0.0
const MARKET:=preload("res://battlefield/market_life.gd")
var market:MARKET
var laundry:=Node2D.new()
var crops:=Sprite2D.new()
var village:VillageA
var hay:=HAY
var chimneys:=CHIMNEYS
var wind
var layer:=Node2D.new()
var smoke:=Node2D.new()
var rng:=RandomNumberGenerator.new()
var clock:=0.0
var view:=Rect2()
var contacts:=[0,0]
var touching:=[false,false]
var last_gust:=[-1,-1]
var last_dash:=[-1.0,-1.0]
var next_drift:=1.0
var next_update:=0.0
var emit:Callable
const FLOCK:=preload("res://battlefield/farm_flock.gd")
var flock:FLOCK

func _draw() -> void:
	if flock:flock.draw(self,view)
	if market:market.draw_ground(self,clock)

func _ready() -> void:
	add_child(audio)
	add_child(layer)
	layer.draw.connect(_plants)
	layer.show_behind_parent=true
	add_child(laundry)
	laundry.draw.connect(_laundry)
	add_child(crops)
	crops.texture=VillageA.VEGETABLE_PLOT
	crops.position=VillageA.CROP_RECT.get_center()
	crops.scale=VillageA.CROP_RECT.size/crops.texture.get_size()
	add_child(smoke)
	LAYERS.apply(smoke,LAYERS.AIR_EFFECTS)
	smoke.draw.connect(_smoke)

func _laundry() -> void:
	if market:market.draw_laundry(laundry)

func setup(stage:VillageA, spawn:Callable) -> void:
	village=stage
	market=MARKET.new(stage,audio) if stage!=null and not stage is VillageEntrance else null
	flock=FLOCK.new(market!=null) if stage else null
	laundry.visible=market!=null
	crops.visible=market!=null
	laundry.material=null
	crops.material=null
	queue_redraw()
	visible=stage!=null
	audio.reset(visible)
	props.clear()
	next_hit=0
	if not visible:
		layer.material=null
		wind=null
		emit=Callable()
		return
	emit=spawn
	if market:
		stage.wind=VillageA.WIND.new(true)
		stage.wind.extent=stage.map_field.size.x
		flock.nearby.connect(market.nearby)
		laundry.material=stage.wind.materials[3]
		laundry.queue_redraw()
		crops.material=stage.wind.materials[4]
	wind=stage.wind
	hay=MARKET.HAY if market else HAY
	chimneys=MARKET.CHIMNEYS if market else CHIMNEYS
	contacts.resize(stage.workstations.size())
	for a in [last_dash,last_gust,touching]:a.resize(hay.size())
	flock.alarm.connect(audio.alarm)
	for item in stage.scenery:
		var poly:=stage.scenery_footprint(item)
		if poly.size()<3:continue
		var bounds:=Rect2(poly[0],Vector2.ZERO)
		for pos in poly:bounds=bounds.expand(pos)
		props.append([bounds.grow(18),poly,item[1],item[3],item[0]])
	for m in wind.materials:m.set_shader_parameter("struck_at",-10.0)
	layer.material=wind.materials[0]
	clock=0
	next_update=0
	next_drift=1
	rng.seed=1913
	contacts.fill(0)
	touching.fill(false)
	last_gust.fill(-1)
	last_dash.fill(-1.0)
	layer.queue_redraw()
	smoke.queue_redraw()

func _plants() -> void:
	var layout:=RandomNumberGenerator.new()
	layout.seed=798
	for group in (MARKET.GROUPS if market else GROUPS):
		for j in group[3]:
			var foot:=Vector2(group[0]+j*10,group[1]+layout.randf_range(-6,6))
			var size:float=group[4]*layout.randf_range(0.69,1.18)
			var index:int=group[2] if j==0 else (18+layout.randi_range(0,3) if group[2]>=18 else layout.randi_range(0,4))
			var color:=Color(0.82,0.91,0.78)
			layer.draw_texture_rect_region(ART,Rect2(foot-Vector2(0.5,0.93)*size,Vector2.ONE*size),Rect2(index*128,0,128,128),color)

func straw(p:Vector2,count:int,force:float) -> void:
	if not view.has_point(p):return
	if count>=6:audio.play_at("straw",p,-22)
	var drift:float=wind.at(p.x)
	for i in count:
		var travel:=Vector2(rng.randf_range(-16,16)+22*drift,rng.randf_range(-8,10))*force
		if not emit.call(p,travel,-1,rng.randf_range(3,8),rng.randf_range(0.64,1.3),rng.randf_range(6,23)*force,Color("#e8ba65")):break

func advance(delta:float,player:Vector2,dash:bool,visible_area:Rect2) -> void:
	clock+=delta
	view=visible_area
	wind.advance(clock,player,dash,delta)
	if clock<next_update:return
	next_update=clock+0.032
	smoke.queue_redraw()
	var battle:=village.area!=null and village.area.combat_started and not village.area.cleared
	if market:
		market.update(clock,view)
		if market.square_visible:queue_redraw()
	var trading:=market!=null and village.area!=null and not village.area.combat_started and not village.area.cleared
	audio.advance(clock,battle,wind,flock,view,market!=null,trading)
	if flock.advance(clock,player,dash,village.area,view):queue_redraw()
	for i in village.workstations.size():
		var station:Workstation=village.workstations[i]
		if contacts[i]!=station.impact_count:
			contacts[i]=station.impact_count
			if not market:straw(station.contact_point,6,0.85)
			elif view.has_point(station.contact_point):
				match station.kind:
					Workstation.Kind.TILL_SOIL:
						emit.call(station.contact_point,Vector2(6,1),15,24,0.49,7,Color(0.8,0.61,0.43,0.55))
					Workstation.Kind.CHOP_FIREWOOD:
						_chips(station.contact_point,Vector2.DOWN,Color("#d4995a"),3)
					Workstation.Kind.ANVIL:
						_chips(station.contact_point,Vector2.DOWN,Color("#ffca6c"),3)
	for i in hay.size():
		var point:Vector2=hay[i]
		var close:=player.distance_squared_to(point)<(84.0 if dash else 61.0)**2
		if close and dash and clock-last_dash[i]>0.6:
			last_dash[i]=clock
			straw(point,18,1.7)
		elif close and not touching[i]:straw(point,4,1.0)
		touching[i]=close
		if wind.weather.y>=point.x and last_gust[i]!=wind.gust:
			last_gust[i]=wind.gust
			straw(point,8 if wind.weather.z>1 else 3,1.1)
	if clock>=next_drift:
		next_drift=clock+rng.randf_range(1.5,3.7)
		straw(hay[rng.randi_range(0,hay.size()-1)],2,0.7)

func _smoke() -> void:
	if not visible:return
	if market:market.draw_air(smoke,clock)
	for chimney in chimneys:
		if not view.grow(95).has_point(chimney):continue
		var drift:float=wind.at(chimney.x)
		for j in 9:
			var t:=fposmod(clock*0.36+j/9.0+chimney.x,1.0)
			var p:Vector2=chimney+Vector2(t*(9+13*drift+6*sin(clock*1.8-t*6)), -77*t)
			var size:=15.0+52*t
			var alpha:=0.36*(1.0-t)*smoothstep(0,0.12,t)
			smoke.draw_texture_rect_region(DUST,Rect2(p-Vector2.ONE*size*0.5,Vector2.ONE*size),Rect2(15*128,0,128,128),Color(1,1.18,1.38,alpha))

func impact(point:Vector2,axis:Vector2) -> void:
	if not village or clock<next_hit or not view.has_point(point):return
	var nearest:=18.0
	var kind:=-1
	var building:=false
	var foot:=Vector2.ZERO
	for prop in props:
		if not prop[0].has_point(point):continue
		var gap:=FormationCover.footprint_distance(point,prop[1])
		if gap<nearest:
			nearest=gap
			kind=prop[2]
			building=prop[3]
			foot=prop[4]
	if kind<0:return
	next_hit=clock+0.08
	flock.approach(clock,point,70.0)
	if market and not building and kind==2:
		audio.play_at("metal",point,-17)
		_chips(point,axis,Color("#ffda81"),4)
		return
	if not building and (kind in [6,VillageA.VILLAGE_HAYBALE] if market else kind in [VillageEntrance.HAYSTACK_INDEX,VillageEntrance.HAYBALE_INDEX]):
		straw(point,12,1.3)
		return
	if not building and kind==(1 if market else VillageEntrance.ROADSIDE_STALL_INDEX):
		wind.canopy(foot.x).set_shader_parameter("struck_at",clock)
		audio.play_at("linen",point,-18)
	if not market and kind==VillageEntrance.END_POST:
		wind.materials[2].set_shader_parameter("struck_at",clock)
	var stone:bool=(kind in [0,2] if building else kind in [0,3,VillageA.COOK_HEARTH_INDEX]) if market else kind in [VillageEntrance.COTTAGE,VillageEntrance.THATCHED_HOUSE_INDEX]
	audio.play_at("stone" if stone else "wood",point,-17)
	var tint:=Color("#beb3a4") if stone else Color("#d99851")
	_chips(point,axis,tint,2 if stone else 5)

func _chips(point:Vector2,axis:Vector2,tint:Color,length:int) -> void:
	for i in 5:
		var offset:=-axis.normalized().rotated(rng.randf_range(-1.1,1.1))*rng.randf_range(7,24)
		if not emit.call(point,offset,-1,length,0.38,rng.randf_range(4,14),tint):break
