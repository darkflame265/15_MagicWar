class_name VillageA
extends RefCounted

const FIELD := Rect2(0, 0, 1920, 1080)
const ENTRY := Vector2(170, 610)
const EXIT_GATE := Vector2(1810, 510)
const FOREST_GATE := Vector2(1130, 580)
const REACH := 105.0
const GROUND := preload("res://art/environment/village_a/village_ground.webp")
const BUILDINGS := preload("res://art/environment/village_a/village_buildings.webp")
const PROPS := preload("res://art/environment/village_a/village_props.webp")
const ATLAS := preload("res://art/environment/forest_path/travelers.webp")
const WORK := preload("res://art/environment/forest_path/forest_work.webp")
const CELL := Vector2(128, 128)
const WORK_CELL := Vector2(160, 160)

# Positions are foot anchors; widths and footprints are in world units.
const HOUSES := [
	[Vector2(325, 270), 0, Vector2(250, 225)],
	[Vector2(665, 260), 1, Vector2(255, 230)],
	[Vector2(1270, 285), 2, Vector2(300, 245)],
	[Vector2(1580, 280), 0, Vector2(250, 225)],
	[Vector2(465, 920), 1, Vector2(250, 225)],
	[Vector2(795, 930), 0, Vector2(255, 230)],
]
const DECOR := [
	[Vector2(960, 465), 0, Vector2(88, 92)],
	[Vector2(790, 415), 1, Vector2(130, 106)],
	[Vector2(1160, 430), 1, Vector2(125, 102)],
	[Vector2(1380, 330), 2, Vector2(105, 85)],
	[Vector2(1450, 360), 3, Vector2(75, 65)],
	[Vector2(370, 320), 4, Vector2(87, 65)],
	[Vector2(675, 310), 5, Vector2(82, 60)],
	[Vector2(1520, 328), 4, Vector2(88, 66)],
	[Vector2(400, 975), 5, Vector2(83, 61)],
	[Vector2(860, 970), 4, Vector2(85, 64)],
	[Vector2(1430, 915), 6, Vector2(120, 85)],
	[Vector2(1695, 915), 6, Vector2(120, 85)],
	[Vector2(260, 780), 6, Vector2(100, 75)],
]
# Collision masks share the source atlas layout, but contain only ground contact.
const BUILDING_COLLISION := preload("res://art/environment/village_a/village_buildings_collision.png")
const PROP_COLLISION := preload("res://art/environment/village_a/village_props_collision.png")
static var _building_shapes: Array[PackedVector2Array] = []
static var _prop_shapes: Array[PackedVector2Array] = []
var prop_alpha := {}
var building_pixels: Image
var prop_pixels: Image

static func prop_rect(item: Array) -> Rect2:
	var size: Vector2 = item[2]
	return Rect2(item[0] - Vector2(size.x * 0.5, size.y * 0.88), size)

static func mask_shapes(texture: Texture2D, cell: int, columns: int, count: int) -> Array[PackedVector2Array]:
	var image := texture.get_image()
	var shapes: Array[PackedVector2Array] = []
	for index in count:
		var region := Rect2i(Vector2i(index % columns, index / columns) * cell, Vector2i(cell, cell))
		var tile := image.get_region(region)
		var bitmap := BitMap.new()
		bitmap.create_from_image_alpha(tile, 0.5)
		var contours := bitmap.opaque_to_polygons(Rect2i(0, 0, cell, cell), 2.0)
		var vertices := PackedVector2Array()
		for contour in contours:
			vertices.append_array(contour)
		var hull := Geometry2D.convex_hull(vertices)
		if hull.size() > 1 and hull[0].is_equal_approx(hull[-1]):
			hull.remove_at(hull.size() - 1)
		# Keep a compact convex shape for fast movement and projectile tests.
		# Remove the least significant vertex until the boundary is simple.
		while hull.size() > 4:
			var best := INF
			var remove := -1
			for i in hull.size():
				var a := hull[posmod(i - 1, hull.size())]
				var b := hull[(i + 1) % hull.size()]
				var distance := hull[i].distance_to(Geometry2D.get_closest_point_to_segment(hull[i], a, b))
				if distance < best:
					best = distance
					remove = i
			if hull.size() <= 10 and best > cell * 0.004:
				break
			hull.remove_at(remove)
		for i in hull.size():
			hull[i] /= float(cell)
		if hull.size() < 3:
			push_error("Empty collision mask cell %d" % index)
		shapes.append(hull)
	return shapes

static func prop_footprint(item: Array) -> PackedVector2Array:
	if _building_shapes.is_empty():
		_building_shapes = mask_shapes(BUILDING_COLLISION, 640, 3, 3)
		_prop_shapes = mask_shapes(PROP_COLLISION, 256, 4, 8)
	var shape: PackedVector2Array = _building_shapes[item[1]] if item[3] else _prop_shapes[item[1]]
	var bounds := prop_rect(item)
	var points := PackedVector2Array()
	for uv in shape:
		points.append(bounds.position + uv * bounds.size)
	return points

func prop_occludes(item: Array, point: Vector2) -> bool:
	if point.y >= item[0].y:
		return false
	var bounds := prop_rect(item)
	var image := building_pixels if item[3] else prop_pixels
	if image == null:
		return false
	var cell := 640 if item[3] else 256
	var columns := 3 if item[3] else 4
	var tile := Vector2i(int(item[1]) % columns, floori(float(item[1]) / columns)) * cell
	# Test the body and head; do not react to transparent padding or ground shadows.
	for offset in [Vector2(0,-12), Vector2(0,-22), Vector2(-9,-8), Vector2(9,-8)]:
		var sample: Vector2 = point + offset
		if not bounds.has_point(sample):
			continue
		var uv := (sample - bounds.position) / bounds.size
		var pixel := tile + Vector2i(uv * cell)
		if image.get_pixelv(pixel).a > 0.55:
			return true
	return false

func desired_prop_alpha(item: Array, players: PackedVector2Array, allies: PackedVector2Array, enemies: PackedVector2Array, preparing: bool) -> float:
	for point in players:
		if prop_occludes(item, point):
			return 0.38
	# Preserve the village appearance while the player is planning.
	# In combat keep other units visible, without fading scenery as strongly as for the player.
	if not preparing:
		for point in allies:
			if prop_occludes(item, point):
				return 0.80
		for point in enemies:
			if prop_occludes(item, point):
				return 0.85
	return 1.0

func update_prop_alpha(item: Array, players: PackedVector2Array, delta: float, allies := PackedVector2Array(),
		enemies := PackedVector2Array(), preparing := false) -> float:
	var target := desired_prop_alpha(item, players, allies, enemies, preparing)
	var key: Vector2 = item[0]
	var alpha := move_toward(float(prop_alpha.get(key, 1.0)), target, delta * 4.0)
	prop_alpha[key] = alpha
	return alpha

enum Job { FARMER, RESIDENT, SMITH, CARPENTER, MERCHANT, PORTER }
enum State { WORK, STARTLED, RETREAT, EVACUATE, SHELTER, RESIST }
const NOTICE_RANGE := 250.0
const ALERT_RANGE := 200.0
const SPACING := 45.0
const SAFE_FIELD := Rect2(100, 100, 1720, 880)
const SHELTERS := [Vector2(515, 320), Vector2(1080, 290), Vector2(1770, 690)]
const HEALTH := [6.0, 4.0, 12.0, 8.0, 5.0, 7.0]
const ATTACK := [1.5, 0.0, 3.0, 2.0, 0.5, 1.0]
const INTERVAL := [1.6, 0.0, 2.0, 1.8, 2.0, 1.7]
class Civilian:
	var body: BattalionBattle.Soldier
	var job: Job
	var home: Vector2
	var offset: float
	var notice_at := INF
	var strike_at := INF
	var state := State.WORK
	var goal := Vector2.INF
	var retreat_until := INF
	var shelter_slot := -1
	var target: BattalionBattle.Soldier
	var target_player := true
	var route := PackedVector2Array()
	var route_retry := 0.0
	var route_goal := Vector2.INF

var area: BattleStage
var civilians: Array[Civilian] = []
var bodies_to_raise: Array[BattalionBattle.Soldier] = []
var alerted := false
var raised := false
var cleared_at := -INF
var scenery: Array = []
var shelter_owners: Array[int] = [-1, -1, -1, -1, -1, -1]

func setup(map: BattleStage) -> void:
	area = map
	var battle := map.battle
	battle.setup_gate_room(FIELD, map.barriers, map.spells)
	battle._prologue = true
	building_pixels = BUILDINGS.get_image()
	prop_pixels = PROPS.get_image()
	for h in HOUSES:
		var item := [h[0], h[1], h[2], true]
		battle.cover.add_footprint(prop_footprint(item))
		scenery.append(item)
	for prop in DECOR:
		var item := [prop[0], prop[1], prop[2], false]
		battle.cover.add_footprint(prop_footprint(item))
		scenery.append(item)
	scenery.sort_custom(func(a, b): return a[0].y < b[0].y)
	for p in [Vector2(230, 365), Vector2(285, 440), Vector2(345, 385), Vector2(1370, 795), Vector2(1490, 825), Vector2(1650, 840)]:
		_spawn(p, Job.FARMER)
	for p in [Vector2(530, 395), Vector2(710, 550), Vector2(1000, 590), Vector2(1160, 650), Vector2(540, 760), Vector2(1570, 450)]:
		_spawn(p, Job.RESIDENT)
	_spawn(Vector2(1330, 348), Job.SMITH)
	for p in [Vector2(600, 990), Vector2(705, 810)]:
		_spawn(p, Job.CARPENTER)
	for p in [Vector2(790, 455), Vector2(1160, 480)]:
		_spawn(p, Job.MERCHANT)
	for p in [Vector2(1020, 765), Vector2(1550, 680), Vector2(880, 340)]:
		_spawn(p, Job.PORTER)

func _spawn(point: Vector2, job: Job) -> void:
	var person := Civilian.new()
	point = area.battle.cover.outside_ruins(point, point, 18.0)
	person.body = area.battle.spawn_traveler(point)
	person.job = job
	person.home = point
	person.offset = civilians.size() * 0.69
	person.body.attack_direction = Vector2.RIGHT
	person.body.max_hp = HEALTH[job]
	person.body.hp = person.body.max_hp
	civilians.append(person)
	bodies_to_raise.append(person.body)

func can_raise() -> bool:
	return not raised and area.battle.counts.y == 0

func ready_to_leave() -> bool:
	return raised and area.battle.clock >= cleared_at + SkeletonInfantry.RISE_TIME

func advance_preparation(delta: float) -> void:
	var battle := area.battle
	for person in civilians:
		var unit := person.body
		if unit.hp <= 0.0:
			continue
		unit.previous = unit.position
		if person.job == Job.RESIDENT:
			_move(unit, person.home + Vector2(48, 22) * sin(battle.clock * 0.55 + person.offset), 55.0, delta)
		else:
			unit.velocity = Vector2.ZERO

func advance(player: Vector2, delta: float) -> float:
	var battle := area.battle
	var allies: Array[BattalionBattle.Soldier] = []
	for squad in battle.squads:
		if squad.team != 0:
			continue
		for unit in squad.soldiers:
			if unit.active and unit.hp > 0.0:
				allies.append(unit)
	if raised or not alerted:
		for i in allies.size():
			var unit := allies[i]
			unit.previous = unit.position
			var offset := Vector2(-65.0 - floori(i / 4.0) * 36.0, (i % 4 - 1.5) * 36.0)
			_move(unit, player + offset, 175.0, delta)
			if unit.skeleton != null and unit.velocity.length_squared() > 4.0:
				unit.skeleton.facing = unit.attack_direction
		if raised:
			return 0.0
	_update_alerts(player, allies)
	var damage := 0.0
	for person in civilians:
		var unit := person.body
		if unit.hp <= 0.0:
			continue
		unit.previous = unit.position
		if battle.clock < unit.stun_until:
			unit.velocity = Vector2.ZERO
			person.strike_at = INF
			continue
		if person.state == State.WORK:
			if person.job == Job.RESIDENT:
				_move(unit, person.home + Vector2(48, 22) * sin(battle.clock * 0.55 + person.offset), 55.0, delta)
			else:
				unit.velocity = Vector2.ZERO
			continue
		var threat := _nearest_threat(unit.position, player, allies)
		if person.state == State.STARTLED:
			unit.velocity = Vector2.ZERO
			unit.attack_direction = unit.position.direction_to(threat)
			if battle.clock < person.notice_at + 0.35 + fposmod(person.offset, 0.45):
				continue
			if person.job == Job.RESIDENT:
				_choose_shelter(person, threat)
				person.state = State.EVACUATE
			elif person.job in [Job.MERCHANT, Job.PORTER]:
				person.goal = _retreat_goal(person, threat)
				person.retreat_until = battle.clock + 3.0
				person.state = State.RETREAT
			else:
				person.state = State.RESIST
		if person.state == State.RETREAT:
			if battle.clock >= person.retreat_until or unit.position.distance_to(person.goal) < 18.0 or unit.position.distance_to(threat) < 65.0:
				person.state = State.RESIST
				unit.velocity = Vector2.ZERO
			else:
				_move_person(person, person.goal, 103.0, delta)
				continue
		if person.state == State.EVACUATE:
			if unit.position.distance_to(person.goal) <= 12.0:
				person.state = State.SHELTER
				unit.velocity = Vector2.ZERO
			else:
				_move_person(person, person.goal, 108.0, delta)
			continue
		if person.state == State.SHELTER:
			unit.velocity = Vector2.ZERO
			unit.attack_direction = unit.position.direction_to(threat)
			if unit.position.distance_to(person.goal) > 16.0:
				_move_person(person, person.goal, 65.0, delta)
			continue
		damage += _resist(person, player, allies, delta)
	_separate_civilians(delta)
	return damage

func _update_alerts(player: Vector2, allies: Array[BattalionBattle.Soldier]) -> void:
	var battle := area.battle
	for person in civilians:
		if person.state != State.WORK:
			continue
		var unit := person.body
		# A fallen or hit villager can also alert nearby witnesses.
		var seen := unit.hp < unit.max_hp
		if unit.hp > 0.0:
			if unit.position.distance_squared_to(player) <= NOTICE_RANGE ** 2:
				seen = true
			for ally in allies:
				if ally.position.distance_squared_to(unit.position) <= NOTICE_RANGE ** 2:
					seen = true
					break
		if not seen:
			for other in civilians:
				if other.state == State.WORK or battle.clock < other.notice_at + 0.35:
					continue
				if other.body.position.distance_squared_to(unit.position) <= ALERT_RANGE ** 2:
					seen = true
					break
		if seen:
			person.notice_at = battle.clock
			person.state = State.STARTLED
			alerted = true
			battle._prologue = false

func _nearest_threat(point: Vector2, player: Vector2, allies: Array[BattalionBattle.Soldier]) -> Vector2:
	var nearest := player
	var best := point.distance_squared_to(player)
	for ally in allies:
		if ally.hp > 0.0 and ally.active:
			var gap := point.distance_squared_to(ally.position)
			if gap < best:
				best = gap
				nearest = ally.position
	return nearest

func _shelter_point(index: int) -> Vector2:
	var center: Vector2 = SHELTERS[floori(index / 2.0)]
	return center + Vector2(-28.0 if index % 2 == 0 else 28.0, 0)

func _choose_shelter(person: Civilian, threat: Vector2) -> void:
	var cover := area.battle.cover
	var best := -INF
	var chosen := -1
	for i in shelter_owners.size():
		if shelter_owners[i] >= 0:
			continue
		var point := _shelter_point(i)
		var path := cover.route_to(person.body.position, PackedVector2Array([point]), person.body.movement_clearance, SAFE_FIELD)
		if path.is_empty():
			continue
		var score := point.distance_to(threat) * 0.7 - point.distance_to(person.body.position)
		if score > best:
			best = score
			chosen = i
	if chosen < 0:
		# All six slots are unique. Never assign a shared corner.
		for i in shelter_owners.size():
			if shelter_owners[i] < 0:
				chosen = i
				break
	if chosen < 0:
		person.goal = person.body.position.clamp(SAFE_FIELD.position, SAFE_FIELD.end)
		return
	person.shelter_slot = chosen
	shelter_owners[chosen] = civilians.find(person)
	person.goal = _shelter_point(chosen)

func _retreat_goal(person: Civilian, threat: Vector2) -> Vector2:
	var unit := person.body
	var away := threat.direction_to(unit.position)
	if away == Vector2.ZERO:
		away = Vector2.RIGHT.rotated(person.offset)
	var best := -INF
	var result := unit.position
	for angle in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var point := (unit.position + away.rotated(angle) * 220.0).clamp(SAFE_FIELD.position, SAFE_FIELD.end)
		var path := area.battle.cover.route_to(unit.position, PackedVector2Array([point]), unit.movement_clearance, SAFE_FIELD)
		if path.is_empty():
			continue
		var score := point.distance_to(threat) - unit.position.distance_to(point) * 0.15
		for other in civilians:
			if other != person and other.body.hp > 0.0 and other.goal.is_finite():
				score -= maxf(0.0, 95.0 - point.distance_to(other.goal)) * 2.0
		if score > best:
			best = score
			result = point
	return result

func _resist(person: Civilian, player: Vector2, allies: Array[BattalionBattle.Soldier], delta: float) -> float:
	var battle := area.battle
	var unit := person.body
	if is_finite(person.strike_at):
		unit.velocity = Vector2.ZERO
		if battle.clock < person.strike_at:
			return 0.0
		person.strike_at = INF
		unit.shot_flash_until = battle.clock + 0.18
		unit.shot_ready_at = battle.clock + INTERVAL[person.job]
		var point := player
		if not person.target_player:
			if person.target == null or person.target.hp <= 0.0 or not person.target.active:
				return 0.0
			point = person.target.position
		if unit.position.distance_to(point) > 56.0 or battle.cover.firing_obstacle(unit.position, point) >= 0:
			return 0.0
		if unit.attack_direction.dot(unit.position.direction_to(point)) < 0.35:
			return 0.0
		if person.target_player:
			return ATTACK[person.job]
		person.target.take_damage(person.target.support.remaining_damage(ATTACK[person.job], battle.clock), battle.clock)
		if person.target.hp <= 0.0:
			battle.cover.release(person.target.cover_slot, person.target.get_instance_id())
		return 0.0
	person.target = null
	person.target_player = true
	var point := player
	var best := unit.position.distance_squared_to(player)
	for ally in allies:
		if ally.hp <= 0.0:
			continue
		var gap := unit.position.distance_squared_to(ally.position)
		if gap < best:
			best = gap
			point = ally.position
			person.target = ally
			person.target_player = false
	if best <= 49.0 ** 2 and battle.cover.firing_obstacle(unit.position, point) < 0:
		unit.velocity = Vector2.ZERO
		unit.attack_direction = unit.position.direction_to(point)
		if battle.clock >= unit.shot_ready_at:
			person.strike_at = battle.clock + 0.48
	else:
		var side := point.direction_to(unit.position)
		if side == Vector2.ZERO:
			side = Vector2.RIGHT.rotated(person.offset)
		_move_person(person, point + side * 42.0, 115.0, delta)
	return 0.0

func _move_person(person: Civilian, goal: Vector2, speed: float, delta: float) -> void:
	var unit := person.body
	var battle := area.battle
	var next := goal
	var clearance := unit.movement_clearance
	if battle.cover.clear_travel(unit.position, goal, clearance):
		person.route.clear()
	else:
		while not person.route.is_empty() and unit.position.distance_squared_to(person.route[0]) < 12.0 ** 2:
			person.route.remove_at(0)
		if battle.clock >= person.route_retry and (person.route.is_empty() or person.route_goal.distance_to(goal) > 40.0):
			person.route_retry = battle.clock + 0.4
			person.route_goal = goal
			person.route = battle.cover.route_to(unit.position, PackedVector2Array([goal]), clearance, FIELD.grow(-24.0))
		if not person.route.is_empty():
			next = person.route[0]
		else:
			next = battle.cover.travel_step(unit.travel, unit.position, goal, battle.clock, 12.0)
	var separation := Vector2.ZERO
	for other in civilians:
		if other == person or other.body.hp <= 0.0:
			continue
		var offset := unit.position - other.body.position
		var gap := offset.length()
		if gap < SPACING and gap > 0.01:
			separation += offset / gap * (SPACING - gap) * 3.0
	battle._steer_soldier(unit, next, speed, delta, separation.limit_length(85.0))
	if unit.position.distance_squared_to(unit.previous) > 0.03:
		unit.attack_direction = unit.previous.direction_to(unit.position)

func _separate_civilians(delta: float) -> void:
	var battle := area.battle
	for i in civilians.size():
		var a := civilians[i]
		if a.body.hp <= 0.0 or a.state == State.WORK:
			continue
		for j in range(i + 1, civilians.size()):
			var b := civilians[j]
			if b.body.hp <= 0.0 or b.state == State.WORK:
				continue
			var offset := a.body.position - b.body.position
			var gap := offset.length()
			if gap >= SPACING:
				continue
			var axis := offset / gap if gap > 0.01 else Vector2.RIGHT.rotated(float(i + j))
			var push := axis * minf((SPACING - gap) * 0.5, 85.0 * delta)
			if a.state == State.SHELTER:
				battle._constrain_soldier_step(b.body, b.body.position - push * 2.0)
			elif b.state == State.SHELTER:
				battle._constrain_soldier_step(a.body, a.body.position + push * 2.0)
			else:
				battle._constrain_soldier_step(a.body, a.body.position + push)
				battle._constrain_soldier_step(b.body, b.body.position - push)
func _move(unit: BattalionBattle.Soldier, goal: Vector2, speed: float, delta: float) -> void:
	var battle := area.battle
	var next := battle.cover.travel_step(unit.travel, unit.position, battle._within_field(goal), battle.clock, unit.movement_clearance)
	battle._steer_soldier(unit, next, speed, delta)
	if unit.position.distance_squared_to(unit.previous) > 0.03:
		unit.attack_direction = unit.previous.direction_to(unit.position)

func raise_party(player: Vector2) -> Vector2:
	var battle := area.battle
	var occupied := PackedVector3Array([Vector3(player.x, player.y, CombatTarget.DEFAULT_HIT_RADIUS)])
	for squad in battle.squads:
		if squad.team == 0:
			for unit in squad.soldiers:
				if unit.hp > 0.0:
					occupied.append(Vector3(unit.position.x, unit.position.y, unit.hit_radius))
	battle.revive_victory_losses(occupied)
	var landings := PackedVector2Array()
	for unit in bodies_to_raise:
		var p := BattleSpells.nearby_landing(unit.position, occupied, FIELD, battle.cover, BattalionBattle.INFANTRY_HIT_RADIUS)
		if not p.is_finite():
			p = unit.position
		landings.append(p)
		occupied.append(Vector3(p.x, p.y, BattalionBattle.INFANTRY_HIT_RADIUS))
	battle.raise_forest_party(landings)
	battle.heal_victory_survivors()
	raised = true
	battle._prologue = true
	cleared_at = battle.clock
	return player

func draw_ground(canvas: CanvasItem) -> void:
	canvas.draw_rect(FIELD.grow(3000), Color("#252d24"))
	canvas.draw_texture_rect(GROUND, FIELD, false)

func draw_prop(canvas: CanvasItem, item: Array, opacity := 1.0) -> void:
	var foot: Vector2 = item[0]
	var size: Vector2 = item[2]
	var building: bool = item[3]
	var index: int = item[1]
	var cell := Vector2(640, 640) if building else Vector2(256, 256)
	var source := Rect2(Vector2(index % (3 if building else 4), floori(float(index) / (3.0 if building else 4.0))) * cell, cell)
	canvas.draw_texture_rect_region(BUILDINGS if building else PROPS, prop_rect(item), source, Color(1.0, 1.0, 1.0, opacity))
	if building and index == 2:
		var t := area.battle.clock
		for i in 3:
			var age := fposmod(t * 0.7 + i * 0.33, 1.0)
			canvas.draw_circle(foot + Vector2(49 + age * 12.0, -size.y * 0.78 - age * 44.0), 5.0 + age * 9.0, Color(0.45, 0.45, 0.42, 0.18 * (1.0 - age) * opacity))

func draw_people(canvas: CanvasItem, fraction: float, back: float, front: float) -> void:
	var clock := area.battle.clock
	for person in civilians:
		var unit := person.body
		if unit.hp <= 0.0:
			continue
		var point := unit.previous.lerp(unit.position, fraction)
		if not ForestPath.in_depth_slice(point, back, front):
			continue
		var noticed := person.state != State.WORK
		var moving := unit.velocity.length_squared() > 144.0
		var facing := unit.attack_direction
		var row := 1 + int(sin(clock * 11.0 + person.offset) < 0.0) if moving else 0
		var kind := 0 if person.job == Job.MERCHANT else (1 if person.job in [Job.FARMER, Job.PORTER, Job.CARPENTER] else 2)
		var column := kind * 2 + int(facing.y < -0.24)
		var atlas := ATLAS
		var cell := CELL
		if not noticed and person.job in [Job.FARMER, Job.SMITH, Job.CARPENTER, Job.PORTER, Job.MERCHANT]:
			atlas = WORK
			cell = WORK_CELL
			row = 4 if person.job == Job.MERCHANT else (1 if person.job in [Job.SMITH, Job.CARPENTER] else 0)
			column = mini(2 if row == 4 else 3, int(fposmod(clock + person.offset, 2.0) * 2.0))
		var tint := Color.WHITE
		if person.job == Job.FARMER:
			tint = Color("#d3debb")
		elif person.job == Job.SMITH:
			tint = Color("#d5c2b2")
		if clock - unit.hit_at < 0.12:
			tint *= 1.25
		if noticed:
			TroopPose.draw_team_ring(canvas, point + Vector2(0, 11), unit.hit_radius, false)
		canvas.draw_set_transform(point, 0.0, Vector2(-1.0 if facing.x < 0.0 else 1.0, 0.83 if person.state == State.SHELTER else 1.0))
		canvas.draw_texture_rect_region(atlas, Rect2(-24,-30,48,48), Rect2(Vector2(column,row)*cell,cell), tint)
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
		if noticed and clock - person.notice_at < 0.55:
			ForestPath._draw_notice(canvas, point, clock - person.notice_at)
		if is_finite(person.strike_at):
			canvas.draw_arc(point, 32.0, facing.angle()-0.6, facing.angle()+0.6, 12, Color("#ffd498"), 2.0, true)

func draw_graves(canvas: CanvasItem) -> void:
	if raised:
		return
	for unit in bodies_to_raise:
		if unit.hp <= 0.0:
			SkeletonPose.draw_grave(canvas, unit.position, can_raise())
