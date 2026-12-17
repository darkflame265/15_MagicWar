extends Node2D
# Cosmetic only. All distances and timers use the arena's movement tick.
const ContactShadow := preload("res://ui/combat/contact_shadow.gd")
const SHEET := preload("res://art/environment/forest_path/woodland_life.webp")
const IDLE := preload("res://art/environment/forest_path/woodland_idle.webp")
const RUSTLE := preload("res://art/audio/forest_path/leaf_rustle.wav")
const FLUTTER := preload("res://art/audio/forest_path/wingbeats.wav")
const PILES := [Vector2(295,407),Vector2(475,287),Vector2(570,421),Vector2(846,304),Vector2(990,385)]
const WIDTHS := [76,52,112,95,65]
const GRID := 96.0
const WIND_LIMIT := 16
const LEAVES_PER_LAYER := 20
const PILE_LAYERS := 3
const LAYERS := preload("res://ui/combat/world_layers.gd")
const CELL := 128
const DUST := 15
const LIMIT := 56
const WING := [4,5,3,7,6,7,3,5]
const BIRDS := [Vector2(381,404), Vector2(414,391), Vector2(407,424),
	Vector2(930,322), Vector2(968,309), Vector2(960,345)]
const HARES := [Vector2(455,321), Vector2(786,475)]
const BURROWS := [Vector2(342,143), Vector2(904,635)]
enum Area { OFF, WOODS, ENTRANCE, MARKET, APPROACH, YARD, STONE }
enum Surface { DIRT, GRASS, PAVING }

class Mote:
	var origin: Vector2
	var travel: Vector2
	var age: float
	var lifetime: float
	var lift: float
	var size: float
	var spin: float
	var cell: int
	var tint: Color
	var leaf := -1
	var angle := 0.0

var _village_life:=preload("res://battlefield/village_life.gd").new()
var area := Area.OFF
var _air := Node2D.new()
var _rng := RandomNumberGenerator.new()
var _motes: Array[Mote] = []
var _pool: Array[Mote] = []
var _leaf_pool: Array[Mote] = []
var _birds := PackedFloat32Array()
var _hares := PackedFloat32Array()
var _leaves := PackedVector2Array()
var _angles := PackedFloat32Array()
var _resting := {} # Grid cells contain settled leaf indices only.
var _wind_count := 0
var _depth := PackedByteArray()
var _touching := PackedByteArray()
var _litter := Node2D.new()
var _rustle := AudioStreamPlayer2D.new()
var _flutter := AudioStreamPlayer2D.new()
var _bird_points := PackedVector2Array()
var _hare_points := PackedVector2Array()
var _idle_time := PackedFloat64Array()
var _startled := PackedByteArray()
var _alert := PackedByteArray()
var _flight_end := 0.0
var _clock := 0.0
var _next_leaf := 0.0
var _gap := 0.0
var _dash := false
var _view := Rect2()

func _ready() -> void:
	name = "GroundResponse"
	show_behind_parent = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_village_life)
	if "combat_fx" in get_parent() and get_parent().combat_fx is CombatEffects:
		get_parent().combat_fx.terrain_contact.connect(_village_life.impact)
	add_child(_litter)
	_litter.show_behind_parent = true
	_litter.draw.connect(_draw_litter)
	_rustle.stream = RUSTLE
	_flutter.stream = FLUTTER
	for sound in [_rustle, _flutter]:
		add_child(sound)
		sound.max_distance = 950
		sound.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_air)
	LAYERS.apply(_air, LAYERS.AIR_EFFECTS)
	_air.draw.connect(_draw_flight)
	for i in LIMIT:
		_pool.append(Mote.new())

func reset(woods: bool, village: VillageA) -> void:
	area = Area.OFF
	if woods:
		area = Area.WOODS
	elif village is VillageEntrance:
		area = Area.ENTRANCE
	elif village is LordGate:
		area = Area.STONE if village.hall else Area.YARD if village.inside else Area.APPROACH
	elif village != null:
		area = Area.MARKET if village.map_field == VillageA.FIELD else Area.STONE
	_village_life.setup(village if area in [Area.ENTRANCE,Area.MARKET] else null,_emit)
	# ForestScenery is a behind-parent sibling at Z 0. Other maps use floor packets.
	LAYERS.apply(self, LAYERS.ACTORS if woods else LAYERS.GROUND_DETAILS + 1)
	visible = area != Area.OFF
	for m in _motes:
		_recycle(m)
	_motes.clear()
	_clock = 0.0
	_gap = 0.0
	_dash = false
	_next_leaf = 0.24
	_rng.seed = 61439
	_birds.resize(BIRDS.size())
	_birds.fill(-INF)
	_hares.resize(HARES.size())
	_hares.fill(-INF)
	_rustle.stop()
	_flutter.stop()
	_flight_end = 0.0
	_bird_points = PackedVector2Array(BIRDS)
	_hare_points = PackedVector2Array(HARES)
	_idle_time.resize(HARES.size())
	_idle_time.fill(0.0)
	_startled.resize(HARES.size())
	_startled.fill(0)
	_alert.resize(HARES.size())
	_alert.fill(0)
	_depth.resize(PILES.size())
	_depth.fill(0)
	_touching.resize(PILES.size())
	_touching.fill(0)
	_leaves.clear()
	_angles.clear()
	_resting.clear()
	_wind_count = 0
	if woods:
		for patch in [Vector2(258,421),Vector2(363,414),Vector2(511,368),Vector2(640,327),Vector2(896,351),Vector2(1043,295)]:
			for i in 5:
				_settle(_leaves.size(),patch + Vector2(_rng.randf_range(-32,32), _rng.randf_range(-22,22)),_rng.randf_range(-PI,PI))
		# Reserve one slot per possible leaf, independent of dust and grass.
		var capacity := _leaves.size() + WIND_LIMIT + PILES.size()*PILE_LAYERS*LEAVES_PER_LAYER
		while _leaf_pool.size() < capacity:
			_leaf_pool.append(Mote.new())
	_litter.queue_redraw()
	queue_redraw()
	_air.queue_redraw()

# Approximate the painted paths in world coordinates. No texture reads during play.
func surface(p: Vector2) -> int:
	match area:
		Area.WOODS:
			var path_y := 469.0 - p.x * 0.17
			var width := 47.0 + 84.0 * maxf(0.0, 1.0 - absf(p.x - 686.0) / 267.0)
			return Surface.DIRT if absf(p.y - path_y) < width else Surface.GRASS
		Area.ENTRANCE:
			if absf(p.y - (425.0 - p.x * 0.063)) < 61.0 or (p.x > 720 and p.y > 265 and p.x < 1110 and p.y < 590):
				return Surface.DIRT if p.x < 530 else Surface.PAVING
			return Surface.GRASS
		Area.MARKET:
			if absf(p.x - 925) < 92 or (absf(p.y - (610 - p.x * 0.09)) < 109 and p.x > 670):
				return Surface.PAVING
			return Surface.DIRT if absf(p.y - 560) < 108 or absf(p.x - 462) < 62 else Surface.GRASS
		Area.APPROACH:
			if p.x > 1150:
				return Surface.PAVING
			return Surface.DIRT if absf(p.y - 480) < 112 or p.x > 976 else Surface.GRASS
		Area.YARD:
			return Surface.DIRT
	return Surface.PAVING

func _recycle(m: Mote) -> void:
	if m.leaf >= 0:
		_leaf_pool.append(m)
	else:
		_pool.append(m)

func _emit(pos: Vector2, travel: Vector2, cell: int, size: float, seconds: float, lift: float, tint: Color, leaf := -1, angle := 0.0) -> bool:
	var pool := _leaf_pool if leaf >= 0 else _pool
	if pool.is_empty() or not _view.has_point(pos):
		return false
	var m: Mote = pool.pop_back()
	m.leaf = leaf
	m.angle = angle
	m.origin = pos
	m.travel = travel
	m.age = 0
	m.lifetime = seconds
	m.cell = cell
	m.size = size
	m.lift = lift
	m.spin = _rng.randf_range(-1.0,1.0)
	m.tint = tint
	_motes.append(m)
	return true

func _wake(point: Vector2, heading: Vector2, fast: bool) -> void:
	var floor_type := surface(point)
	var side := heading.orthogonal()
	for i in (2 if fast else 1):
		var sign_x: float = (1 if i == 0 else -1) if fast else _rng.randf_range(-1,1)
		var offset := side * sign_x
		var travel := offset * _rng.randf_range(24,40) - heading * 14.0 if fast else offset * 11.0 - heading * 8.0
		var pos := point + offset * (6.0 if fast else 3.0)
		if floor_type == Surface.GRASS:
			_emit(pos,travel,14,_rng.randf_range(5,7),0.44,10 if fast else 4,Color(0.9,1,0.73,0.85))
		else:
			var stone := floor_type == Surface.PAVING
			var tint := Color(0.8,0.86,0.97,0.27) if stone else Color(1,0.94,0.83,0.49)
			if not fast:
				tint.a *= 0.56
			_emit(pos,travel,DUST,32 if fast else 21,0.39 if fast else 0.29,0,tint)

func advance(delta: float, start: Vector2, end: Vector2, fast: bool, view: Rect2) -> void:
	if area == Area.OFF or delta <= 0.0:
		return
	_view = view.grow(42.0)
	_clock += delta
	if _village_life.visible:_village_life.advance(delta,end,fast,_view)
	var dirty := not _motes.is_empty()
	for i in range(_motes.size()-1,-1,-1):
		var m := _motes[i]
		m.age += delta
		if m.age >= m.lifetime:
			if m.leaf >= 0:
				_settle(m.leaf,m.origin+m.travel,m.angle+m.spin*6.0)
			_recycle(m)
			_motes.remove_at(i)
	var distance := start.distance_to(end)
	# Never bridge a blink or a map relocation with a trail.
	var moving := distance > 0.01 and distance <= 8.0 + delta * (4000.0 if fast else 950.0)
	if moving:
		var heading := (end - start) / distance
		var at := 0.0 if fast and not _dash else _gap
		var step := 13.0 if fast else 26.0
		while at <= distance:
			_wake(start + heading * at + Vector2(0,13), heading, fast)
			at += step
		_gap = at - distance
	else:
		_gap = 0.0
	_dash = fast and moving
	if area == Area.WOODS:
		_woodland(delta, start if moving else end, end, fast)
		if _clock - delta <= _flight_end:
			_air.queue_redraw()
		dirty = true
	if dirty or not _motes.is_empty():
		queue_redraw()

func _sound(sound: AudioStreamPlayer2D, p: Vector2, volume: float) -> void:
	if sound.playing or not _view.has_point(p) or DisplayServer.get_name() == "headless":
		return
	sound.position = p
	sound.volume_db = volume
	sound.pitch_scale = _rng.randf_range(0.92,1.09)
	sound.play()

func _reserve_leaf() -> int:
	_leaves.append(Vector2.INF)
	_angles.append(0.0)
	return _leaves.size()-1

func _settle(id: int, p: Vector2, angle: float) -> void:
	if id == _leaves.size():
		_reserve_leaf()
	_leaves[id] = p
	_angles[id] = angle
	var key := Vector2i((p/GRID).floor())
	if not _resting.has(key):
		_resting[key] = []
	_resting[key].append(id)
	_litter.queue_redraw()

func _scatter(id: int, p: Vector2, forward: Vector2, side: Vector2, fast: bool) -> bool:
	var drift := (side + forward * _rng.randf_range(0.12,0.6)).normalized()
	var distance := _rng.randf_range(53,96) if fast else _rng.randf_range(17,34)
	var seconds := _rng.randf_range(0.9,1.44) if fast else _rng.randf_range(0.53,0.86)
	var height := _rng.randf_range(26,43) if fast else _rng.randf_range(9,17)
	var fresh := id == _leaves.size()
	var angle := _rng.randf_range(-PI,PI) if fresh else _angles[id]
	if not _emit(p,drift*distance,12+id%3,10+id%4,seconds,height,Color.WHITE,id,angle):
		return false
	if fresh:
		_reserve_leaf()
	else:
		_leaves[id] = Vector2.INF
	_litter.queue_redraw()
	return true

func _disturb(start: Vector2, end: Vector2, fast: bool) -> void:
	var forward := (end-start).normalized()
	var side := forward.orthogonal()
	var radius := 47.0 if fast else 23.0
	var bounds := Rect2(start,Vector2.ZERO).expand(end).grow(radius)
	var first := Vector2i((bounds.position/GRID).floor())
	var last := Vector2i((bounds.end/GRID).floor())
	var rustled := false
	for x in range(first.x,last.x+1):
		for y in range(first.y,last.y+1):
			var key := Vector2i(x,y)
			if not _resting.has(key):
				continue
			var ids: Array = _resting[key]
			for k in range(ids.size()-1,-1,-1):
				var id: int = ids[k]
				var p := _leaves[id]
				var near := Geometry2D.get_closest_point_to_segment(p,start,end)
				if p.distance_squared_to(near) > radius*radius:
					continue
				if _scatter(id,p,forward,side if (p-near).dot(side)>=0 else -side,fast):
					ids.remove_at(k)
					rustled = true
			if ids.is_empty():
				_resting.erase(key)
	for i in PILES.size():
		if _depth[i] == PILE_LAYERS:
			continue
		var center: Vector2 = PILES[i]
		var near := Geometry2D.get_closest_point_to_segment(center,start,end)
		var offset := (center-near)*Vector2(1,1.5)
		var reach: float = WIDTHS[i]*0.36 + (23 if fast else 10)
		if offset.length() > reach:
			if offset.length() > reach+5:
				_touching[i] = 0
			continue
		# Once per crossing. A dash can still break through a partly disturbed pile.
		if _touching[i] != 0 and not fast:
			continue
		var stages := PILE_LAYERS-_depth[i] if fast else 1
		var released := 0
		for j in stages*LEAVES_PER_LAYER:
			var origin := center + Vector2(_rng.randf_range(-0.21,0.21),_rng.randf_range(-0.1,0.1))*float(WIDTHS[i])
			if _scatter(_leaves.size(),origin,forward,side if j%2==0 else -side,fast):
				released += 1
		if released:
			_depth[i] += ceili(float(released)/LEAVES_PER_LAYER)
			_touching[i] = 1
			rustled = true
	if rustled:
		_sound(_rustle,end,-14 if fast else -20)

func _draw_litter() -> void:
	# Persistent canvas commands are rebuilt only on pickup, landing and map reset.
	if area != Area.WOODS:
		return
	for i in PILES.size():
		_sprite(_litter,24+_depth[i],PILES[i],WIDTHS[i],0,Color(0.83,0.8,0.73),i%2==1)
	for i in _leaves.size():
		if _leaves[i].is_finite():
			_sprite(_litter,12+i%3,_leaves[i],10+i%4,_angles[i],Color(0.88,0.82,0.7,0.8))

func _bird_phase(i: int) -> float:
	return fposmod(_clock+i*1.91,6.8+i*0.39)

func _hare_phase(i: int) -> float:
	return fposmod(_idle_time[i]+i*4.34,9.6+i*0.78)

func _hop(t: float, duration: float) -> float:
	return clampf(t/duration,0,1)

# Reserve takeoff and landing for planted poses. Height and travel share this clock.
static func _stride(phase: float) -> float:
	return clampf((phase-0.14)/0.68,0.0,1.0)

static func _lift(progress: float) -> float:
	return 4.0*progress*(1.0-progress)

func _hare_step(t: float) -> float:
	return _stride(_hop(t-3,0.33))-_stride(_hop(t-7.5,0.33))

func _bird_step(t: float) -> float:
	return _stride(_hop(t-1.5,0.24))-_stride(_hop(t-5.28,0.24))

func _woodland(delta: float, start: Vector2, end: Vector2, fast: bool) -> void:
	if _clock >= _next_leaf and _wind_count < WIND_LIMIT:
		_next_leaf = _clock + _rng.randf_range(0.48,1.05)
		var pos := Vector2(_rng.randf_range(105,1150),_rng.randf_range(95,258))
		var id := _leaves.size()
		if _emit(pos,Vector2(62,94),12+id%3,10+id%4,2.4,0,Color.WHITE,id):
			_reserve_leaf()
			_wind_count += 1
	for i in BIRDS.size():
		if _birds[i] != -INF and _clock-delta >= _birds[i]:
			continue
		var t := _bird_phase(i)
		var shift := _bird_step(t)
		_bird_points[i] = BIRDS[i]+Vector2(13 if i%2==0 else -13,4)*shift
		if _birds[i] == -INF and _bird_points[i].distance_to(end) < (218 if fast else 148):
			var launch := _clock
			for j in 3:
				var member := i-i%3+j
				var phase := _bird_phase(member)
				# Finish a short ground hop before switching to the takeoff pose.
				if _lift(_bird_step(phase)) > 0.0:
					launch = maxf(launch,_clock+(1.74 if phase<3 else 5.52)-phase)
				_birds[member] = launch
				launch += 0.065
			_flight_end = launch+1.70
			_sound(_flutter,_bird_points[i],-16)
	for i in HARES.size():
		if _hares[i] != -INF:
			if _clock-delta < _hares[i]:
				_advance_hare_idle(i,minf(delta,_hares[i]-(_clock-delta)))
			continue
		# Complete an airborne hop before planting the feet to look up or flee.
		var airborne := _lift(_hare_step(_hare_phase(i))) > 0.0
		var distance := _hare_points[i].distance_to(end)
		if distance < (230 if fast else 160):
			var phase := _hare_phase(i)
			var remaining := (3.33 if phase < 5 else 7.83)-phase if airborne else 0.0
			_hares[i] = _clock+maxf(0.0,remaining-delta)
			_startled[i] = int(fast)
		elif distance < 240:
			_alert[i] = 1
		elif distance > 254:
			_alert[i] = 0
		if airborne or (_alert[i] == 0 and _hares[i] == -INF):
			_advance_hare_idle(i,delta)
	if start != end:
		_disturb(start+Vector2(0,13),end+Vector2(0,13),fast)
	else:
		for i in PILES.size():
			if PILES[i].distance_to(end) > 86:
				_touching[i] = 0

func _advance_hare_idle(i: int, delta: float) -> void:
	_idle_time[i] += delta
	_hare_points[i] = HARES[i]+Vector2(-22 if i==0 else 22,-6)*_hare_step(_hare_phase(i))

func _draw_bird(i: int) -> void:
	var age := _clock-_birds[i]
	var ready := _birds[i] != -INF and age>=0.0
	if ready and age >= 0.08:
		var flight := age-0.08
		if flight < 0.28:
			var fade := 1.0-smoothstep(0.0,0.28,flight)
			var ground := _bird_points[i]+Vector2((-1 if i%3==0 else 1)*(132+i*14)*flight,0)
			ContactShadow.draw(self,ground,Vector2(7,2.7)*(0.45+fade*0.55),0.31*fade)
		return
	var t := _bird_phase(i)
	var frame := 0
	var lift := 0.0
	var flip := i%2==1
	if ready:
		frame = 2
	elif t < 0.97 or (t > 4.42 and t < 5.03):
		frame = 1 if fposmod(t,0.33)<0.18 else 0
	elif (t>=1.5 and t<1.74) or (t>=5.28 and t<5.52):
		lift = 3.4*_lift(_bird_step(t))
		frame = 19 if lift>0.0 else 2
	elif t>2.41 and t<3.82:
		frame = 16 if t<2.76 else 17 if t<3.53 else 18
	elif t>5.98 and t<6.4:
		frame = 2
	if not ready and t>=5.18 and t<6.1:
		flip = not flip
	var p := _bird_points[i]
	ContactShadow.draw(self,p,Vector2(7,2.7),0.31-lift*0.045)
	# Alpha baselines at 24px, measured from the centre of each 128px cell.
	var foot := 6.0 if frame==2 else 6.1875 if frame in [16,17,18] else 6.375
	_sprite(self,frame,p-Vector2(0,foot+lift),24,0,Color.WHITE,flip)

func _draw_hare(i: int) -> void:
	var age := _clock-_hares[i] if _hares[i] != -INF else -1.0
	if age>=1.14:
		return
	var p := _hare_points[i]
	var t := _hare_phase(i)
	var cell := 8
	var lift := 0.0
	var alpha := 1.0
	var flip := i==0
	if age>=0:
		var pause := 0.04 if _startled[i] else 0.23
		var u := clampf((age-pause)/0.91,0,1)
		var step := mini(2,int(u*3))
		var jump := _stride(u*3-step)
		p = p.lerp(BURROWS[i],(step+jump)/3.0)
		alpha = 1.0-smoothstep(0.77,1.0,u)
		lift = _lift(jump)*10.0
		cell = 9 if age<pause else _jump_frame(jump)
	elif _alert[i] and _lift(_hare_step(t)) == 0.0:
		cell = 9
	elif (t>=3 and t<3.33) or (t>=7.5 and t<7.83):
		var jump := _stride(_hop(t-(7.5 if t>7 else 3.0),0.33))
		cell = _jump_frame(jump)
		lift = _lift(jump)*5.0
		if t>7:
			flip = not flip
	elif t<2.1:
		cell = 21 if fposmod(t,0.66)<0.47 else 8
	elif t>4.3 and t<6.1:
		cell = 23 if t<4.65 or t>5.83 else 22
	elif t<2.55 or (t>8.45 and t<8.97):
		cell = 20
	ContactShadow.draw(self,p,Vector2(12,4.5)*(1.0-lift*0.018),(0.38-lift*0.024)*alpha)
	var foot := 11.25 if cell==23 else 11.5
	_sprite(self,cell,p-Vector2(0,foot+lift),32,0,Color(1,1,1,alpha),flip)

static func _jump_frame(jump: float) -> int:
	if jump <= 0.0 or jump >= 1.0:
		return 8
	return 11 if jump>0.25 and jump<0.7 else 10

func _sprite(canvas: CanvasItem, cell: int, point: Vector2, size: float, angle := 0.0, tint := Color.WHITE, flip := false) -> void:
	if canvas != _litter and not _view.has_point(point):
		return
	canvas.draw_set_transform(point,angle,Vector2(-1,1) if flip else Vector2.ONE)
	canvas.draw_texture_rect_region(IDLE if cell >= 16 else SHEET,Rect2(-size/2,-size/2,size,size),Rect2((cell%16)*CELL,0,CELL,CELL),tint)
	canvas.draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	if area == Area.WOODS:
		for i in BIRDS.size():
			_draw_bird(i)
		for i in HARES.size():
			_draw_hare(i)
	for m in _motes:
		var t := m.age / m.lifetime
		var dust := m.cell == DUST
		var fall := m.leaf >= 0 and m.lift == 0.0
		var p := m.origin + m.travel * (t if fall else t*(2.0-t))
		var air := minf(t/0.8,1.0) if m.leaf >= 0 else t
		p.y -= sin(air*PI)*m.lift
		if fall:
			p.x += sin(t*TAU*2)*14
		if m.leaf >= 0:
			var settle := smoothstep(0.66,1.0,t)
			var tint := Color.WHITE.lerp(Color(0.88,0.82,0.7,0.8),settle)
			if fall:
				tint.a *= smoothstep(0,0.16,t)
			_sprite(self,m.cell,p,m.size,m.angle+m.spin*6.0*t*(2.0-t),tint)
			continue
		var color := m.tint
		color.a *= 1.0-smoothstep(0.34,1.0,t)
		if m.cell<0:
			var axis:=Vector2.from_angle(m.spin*(1+t*7))*m.size*0.5
			draw_line(p-axis,p+axis,color,1.35,true)
			continue
		if dust:
			color.a *= smoothstep(0,0.16,t)
		_sprite(self,m.cell,p,m.size*(0.54+t if dust else 1.0),m.spin*(0.7 if dust else 1+t*6),color)

func _draw_flight() -> void:
	for i in BIRDS.size():
		var t := _clock - _birds[i] - 0.08
		if t < 0 or t >= 1.6:
			continue
		var left := i%3 == 0
		var p: Vector2 = _bird_points[i] + Vector2((-1 if left else 1)*(132+i*14)*t,-t*(155+51*t+i*9))
		_sprite(_air,WING[int(t*28+i)%WING.size()],p-Vector2(0,6),26,0,Color(1,1,1,1-smoothstep(1.05,1.6,t)),left)
