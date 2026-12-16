extends Node2D
# Visual-only. All distances and timers use the arena's movement tick.
const SHEET := preload("res://art/environment/forest_path/woodland_life.webp")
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

var area := Area.OFF
var _air := Node2D.new()
var _rng := RandomNumberGenerator.new()
var _motes: Array[Mote] = []
var _pool: Array[Mote] = []
var _birds := PackedFloat32Array()
var _hares := PackedFloat32Array()
var _leaves := PackedVector2Array()
var _clock := 0.0
var _next_leaf := 0.0
var _gap := 0.0
var _dash := false
var _view := Rect2()

func _ready() -> void:
	name = "GroundResponse"
	show_behind_parent = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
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
	# ForestScenery is a behind-parent sibling at Z 0. Other maps use floor packets.
	LAYERS.apply(self, LAYERS.ACTORS if woods else LAYERS.GROUND_DETAILS + 1)
	visible = area != Area.OFF
	_pool.append_array(_motes)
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
	_leaves.clear()
	if woods:
		for patch in [Vector2(258,421),Vector2(363,414),Vector2(511,368),Vector2(640,327),Vector2(896,351),Vector2(1043,295)]:
			for i in 5:
				_leaves.append(patch + Vector2(_rng.randf_range(-32,32), _rng.randf_range(-22,22)))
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

func _emit(pos: Vector2, travel: Vector2, cell: int, size: float, seconds: float, lift: float, tint: Color) -> void:
	if _pool.is_empty() or not _view.has_point(pos):
		return
	var m: Mote = _pool.pop_back()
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

func _wake(point: Vector2, heading: Vector2, fast: bool) -> void:
	var floor_type := surface(point)
	var side := heading.orthogonal()
	for i in (2 if fast else 1):
		var sign_x: float = (1 if i == 0 else -1) if fast else _rng.randf_range(-1,1)
		var offset := side * sign_x
		var travel := offset * _rng.randf_range(24,40) - heading * 14.0 if fast else offset * 11.0 - heading * 8.0
		var pos := point + offset * (6.0 if fast else 3.0)
		if floor_type == Surface.GRASS:
			_emit(pos,travel,14,_rng.randf_range(6,10),0.44,10 if fast else 4,Color(0.9,1,0.73,0.85))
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
	var dirty := not _motes.is_empty()
	for i in range(_motes.size()-1,-1,-1):
		var m := _motes[i]
		m.age += delta
		if m.age >= m.lifetime:
			_pool.append(m)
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
		_woodland(start if moving else end, end, fast)
		_air.queue_redraw()
		dirty = true
	if dirty or not _motes.is_empty():
		queue_redraw()

func _woodland(start: Vector2, end: Vector2, fast: bool) -> void:
	if _clock >= _next_leaf:
		_next_leaf = _clock + _rng.randf_range(0.48,1.05)
		var pos := Vector2(_rng.randf_range(105,1150),_rng.randf_range(95,258))
		_emit(pos,Vector2(62,94),_rng.randi_range(12,14),10,2.4,0,Color(1,1,1,0.8))
	for i in BIRDS.size():
		if _birds[i] != -INF:
			continue
		var p: Vector2 = BIRDS[i]
		if p.distance_to(end) < (218 if fast else 148):
			for j in 3:
				_birds[i - i % 3 + j] = _clock + 0.065 * j
	for i in HARES.size():
		if _hares[i] == -INF and HARES[i].distance_to(end) < (230 if fast else 160):
			_hares[i] = _clock
	if start == end:
		return
	var forward := (end - start).normalized()
	var side := forward.orthogonal()
	for i in range(_leaves.size()-1,-1,-1):
		var p := _leaves[i]
		if not p.is_finite():
			continue
		var near := Geometry2D.get_closest_point_to_segment(p,start+Vector2(0,13),end+Vector2(0,13))
		if p.distance_to(near) > (47 if fast else 23):
			continue
		var away := side if (p-near).dot(side) >= 0 else -side
		_emit(p, (away + forward * 0.4) * _rng.randf_range(38,64) * (1.5 if fast else 0.7),
			12 + i % 3, 11, 0.74, 29 if fast else 15, Color.WHITE)
		_leaves[i] = Vector2.INF

func _sprite(canvas: CanvasItem, cell: int, point: Vector2, size: float, angle := 0.0, tint := Color.WHITE, flip := false) -> void:
	if not _view.has_point(point):
		return
	canvas.draw_set_transform(point,angle,Vector2(-1,1) if flip else Vector2.ONE)
	canvas.draw_texture_rect_region(SHEET,Rect2(-size/2,-size/2,size,size),Rect2(cell*CELL,0,CELL,CELL),tint)
	canvas.draw_set_transform(Vector2.ZERO)

func _shadow(p: Vector2, radius: float, alpha: float) -> void:
	draw_set_transform(p,0,Vector2(1,0.36))
	draw_circle(Vector2.ZERO,radius,Color(0.05,0.04,0.03,alpha))
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	if area == Area.WOODS:
		for i in _leaves.size():
			if _leaves[i].is_finite():
				_sprite(self,12+i%3,_leaves[i],10+i%4,i*2.4,Color(0.88,0.82,0.7,0.8))
		for i in BIRDS.size():
			var t := _clock - _birds[i]
			if _birds[i] != -INF and t >= 0.08:
				continue
			var p: Vector2 = BIRDS[i]
			var frame := 2 if t >= 0 and _birds[i] != -INF else int(fposmod(_clock+i*0.51,1.7)<0.33)
			_shadow(p,7,0.38)
			_sprite(self,frame,p-Vector2(0,6),24,0,Color.WHITE,i%2==1)
		for i in HARES.size():
			var t := _clock - _hares[i] if _hares[i] != -INF else -1.0
			if t >= 1.14:
				continue
			var u := clampf((t-0.23)/0.91,0,1)
			var p: Vector2 = HARES[i].lerp(BURROWS[i],u*u*(2-u))
			var jump := fposmod(u*3.0,1.0)
			var alpha := 1.0-smoothstep(0.77,1.0,u)
			var cell := 8 if t < 0 else 9 if t < 0.23 else 8 if jump < 0.12 else 10 if jump < 0.42 or jump > 0.78 else 11
			_shadow(p,10,0.36*alpha)
			_sprite(self,cell,p-Vector2(0,11+sin(jump*PI)*12),32,0,Color(1,1,1,alpha),i==0)
	for m in _motes:
		var t := m.age / m.lifetime
		var dust := m.cell == DUST
		var fall := m.lifetime > 2
		var p := m.origin + m.travel * (t if fall else t*(2.0-t))
		p.y -= sin(t*PI)*m.lift
		if fall:
			p.x += sin(t*TAU*2)*14
		var color := m.tint
		color.a *= 1.0-smoothstep(0.34,1.0,t)
		if fall or dust:
			color.a *= smoothstep(0,0.16,t)
		_sprite(self,m.cell,p,m.size*(0.54+t if dust else 1.0),m.spin*(0.7 if dust else 1+t*6),color)

func _draw_flight() -> void:
	for i in BIRDS.size():
		var t := _clock - _birds[i] - 0.08
		if t < 0 or t >= 1.6:
			continue
		var left := i%3 == 0
		var p: Vector2 = BIRDS[i] + Vector2((-1 if left else 1)*(132+i*14)*t,-t*(155+51*t+i*9))
		_sprite(_air,WING[int(t*28+i)%WING.size()],p-Vector2(0,6),26,0,Color(1,1,1,1-smoothstep(1.05,1.6,t)),left)
