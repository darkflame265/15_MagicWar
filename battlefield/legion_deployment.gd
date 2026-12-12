extends RefCounted
const FX = preload("res://ui/combat/legion_arrival_fx.gd")
const FIRST_WAVE_DELAY := 0.24
const WAVE_INTERVAL := 0.19
const LANES := 5
const FADE := 0.28
const ARRIVAL_LIFE := 0.28
# Presentation-only exit records: actual collision-safe landing and source.
# No soldier reference or delayed activation; persists across native handoff.
class Arrival:
	var portal: Vector2
	var landing: Vector2
	var clock: float
	var radius: float
	func _init(p: Vector2,l: Vector2,t: float,r: float) -> void:
		portal=p
		landing=l
		clock=t
		radius=r
var arrivals: Array[Arrival]=[]
var arrival_count:=0
var _alternate_center_index:=-1
var portals := PackedVector2Array()
var queue: Array[BattalionBattle.Soldier] = []
var index := 0
var staged := false
var started := INF
var finished := INF
var entry := Vector2.ZERO
var forward := Vector2.RIGHT
# Incremental extra samples inside the existing landing disks only.
const ALTERNATE_CHECKS_PER_TICK := 96
const ALTERNATE_RADIAL_STEP := 8.0
const ALTERNATE_ANGLES := 32
var _alternate_cursor := 0
var _alternate_budget_remaining := ALTERNATE_CHECKS_PER_TICK
var alternate_landings := 0
var use_alternate_landing := true

func stage(battle: BattalionBattle, point: Vector2, configured: PackedVector2Array) -> void:
	if staged:
		return
	staged = true
	entry = point
	for squad in battle.squads:
		if squad.team != 0:
			continue
		for unit in squad.soldiers:
			if unit.hp > 0.0 and unit.undead:
				unit.deployment_pending = true
				unit.active = false
				queue.append(unit)
	queue.sort_custom(func(a: BattalionBattle.Soldier, b: BattalionBattle.Soldier) -> bool:
		var x := rank(a.field_role)
		var y := rank(b.field_role)
		if x != y:
			return x < y
		if a.squad_index != b.squad_index:
			return a.squad_index < b.squad_index
		return a.formation_index < b.formation_index)
	if queue.is_empty():
		return
	portals = configured.duplicate()
	if not portals.is_empty():
		return
	var enemy_center := Vector2.ZERO
	var enemies := 0
	for squad in battle.squads:
		if squad.team == 1 and squad.count > 0:
			enemy_center += squad.center
			enemies += 1
	if enemies > 0:
		forward = entry.direction_to(enemy_center / enemies)
	if forward == Vector2.ZERO:
		forward = Vector2.RIGHT
	var count := 1 if queue.size() <= 20 else (2 if queue.size() <= 100 else (3 if queue.size() <= 200 else (4 if queue.size() <= 400 else 6)))
	var side := forward.orthogonal()
	var occupied := battle.blink_obstacles()
	occupied.append(Vector3(entry.x, entry.y, 30.0))
	for i in count:
		var offset := (float(i) - float(count - 1) * 0.5) * 105.0
		var desired := battle._within_field(entry - forward * 62.0 + side * offset)
		var portal_point := BattleSpells.nearby_landing(desired, occupied, battle.field, battle.cover, 24.0)
		if portal_point.is_finite():
			portals.append(portal_point)
			occupied.append(Vector3(portal_point.x, portal_point.y, 36.0))
	if portals.is_empty():
		portals.append(battle._within_field(entry))

static func rank(role: BattalionBattle.Role) -> int:
	match role:
		BattalionBattle.Role.SHIELD, BattalionBattle.Role.GIANT_SKELETON: return 0
		BattalionBattle.Role.SKELETON, BattalionBattle.Role.KNIGHT: return 1
		BattalionBattle.Role.RANGED, BattalionBattle.Role.MAGE: return 2
		BattalionBattle.Role.CLERIC: return 3
	return 2

func pending() -> int:
	return queue.size() - index

func start(clock: float) -> void:
	if pending() > 0 and started == INF:
		started = clock

func advance(battle: BattalionBattle, player: Vector2, clock: float) -> void:
	# Prune only at simulation ticks, not in each render callback. After
	# native import the final short-lived records expire in draw().
	while not arrivals.is_empty() and clock-arrivals[0].clock>=ARRIVAL_LIFE:
		arrivals.pop_front()
	var age := clock - started
	if pending() <= 0 or age < FIRST_WAVE_DELAY or portals.is_empty():
		return
	var capacity := portals.size() * LANES
	var due := mini(queue.size(), (1 + floori((age - FIRST_WAVE_DELAY) / WAVE_INTERVAL)) * capacity)
	# Never release more than one wave per tick, even after congestion.
	due = mini(due, index + capacity)
	if due <= index:
		return
	var occupied := battle.blink_obstacles()
	occupied.append(Vector3(player.x, player.y, CombatTarget.DEFAULT_HIT_RADIUS))
	for body in [battle.boss_target, battle.spells.golem_target if battle.spells != null else null]:
		if body != null and body.active and body.hp > 0.0:
			occupied.append(Vector3(body.position.x, body.position.y, body.hit_radius))
	var grid := BattleSpells.LandingGrid.new(occupied)
	_alternate_budget_remaining = ALTERNATE_CHECKS_PER_TICK
	while index < due:
		var unit := queue[index]
		var lane := floori(float(index) / portals.size()) % LANES
		var landing := Vector2.INF
		var centers := PackedVector2Array()
		var center_sources := PackedVector2Array()
		var source_portal:=Vector2.INF
		for attempt in portals.size():
			var portal := portals[(index + attempt) % portals.size()]
			var offset := forward * (26.0 + 12.0 * (lane % 2)) + forward.orthogonal() * ((lane - 2) * 37.0)
			for depth: float in [0.0, 100.0, 200.0]:
				var desired := battle._within_field(portal + offset + forward * depth)
				centers.append(desired)
				center_sources.append(portal)
				landing = BattleSpells.nearby_landing_grid(desired, grid, battle.field, battle.cover, maxf(unit.hit_radius, unit.movement_clearance))
				if landing.is_finite():
					source_portal=portal
					break
			if landing.is_finite():
				break
		if not landing.is_finite():
			if not use_alternate_landing:
				return
			# A blocked lane must not strand the entire queue while other
			# already-authored lanes at the same portals remain available.
			for shift in range(1,LANES):
				var other_lane := (lane+shift)%LANES
				var other_offset := forward*(26.0+12.0*(other_lane%2))+forward.orthogonal()*((other_lane-2)*37.0)
				for attempt in portals.size():
					var portal := portals[(index+attempt)%portals.size()]
					for depth: float in [0.0,100.0,200.0]:
						centers.append(battle._within_field(portal+other_offset+forward*depth))
						center_sources.append(portal)
			landing = _alternate_landing(centers, grid, battle.field, battle.cover, maxf(unit.hit_radius,unit.movement_clearance))
			if not landing.is_finite():
				return
			alternate_landings += 1
			source_portal=center_sources[_alternate_center_index]
		_alternate_cursor = 0
		unit.position = landing
		unit.previous = landing
		unit.velocity = Vector2.ZERO
		unit.deployment_pending = false
		unit.active = true
		unit.personal_plan_at = clock
		grid.add(landing, unit.hit_radius)
		arrivals.append(Arrival.new(source_portal,landing,clock,unit.hit_radius))
		arrival_count+=1
		index += 1
	if pending() == 0:
		queue.clear()
		index = 0
		finished = clock

# Only deployment uses the additional samples. Blink, E and priest
# resurrection keep their exact original range and search order.
func _alternate_landing(centers: PackedVector2Array, grid: BattleSpells.LandingGrid, bounds: Rect2, cover: FormationCover, radius: float) -> Vector2:
	_alternate_center_index=-1
	var playable := bounds.grow(-(radius+3.0))
	if centers.is_empty() or playable.size.x<=2.0 or playable.size.y<=2.0:
		return Vector2.INF
	var rings := int(BattleSpells.BLINK_LANDING_RINGS*BattleSpells.BLINK_LANDING_STEP/ALTERNATE_RADIAL_STEP)
	var per_center := 1+rings*ALTERNATE_ANGLES
	var total := centers.size()*per_center
	for attempt in mini(_alternate_budget_remaining,total):
		_alternate_budget_remaining -= 1
		var sample := _alternate_cursor % total
		_alternate_cursor = (sample+1)%total
		var center := centers[sample%centers.size()]
		if not bounds.has_point(center):
			continue
		center=center.clamp(playable.position+Vector2.ONE,playable.end-Vector2.ONE)
		# Interleave centers so each authored lane is considered early.
		var offset_index := sample/centers.size()-1
		var point := center
		if offset_index>=0:
			var ring := offset_index/ALTERNATE_ANGLES+1
			var angle := (float(offset_index%ALTERNATE_ANGLES)+0.5)*TAU/ALTERNATE_ANGLES
			point += Vector2.from_angle(angle)*(ring*ALTERNATE_RADIAL_STEP)
		if BattleSpells._grid_landing_free(point,grid,playable,cover,radius):
			_alternate_center_index=sample%centers.size()
			return point
	return Vector2.INF

# Shared exact visibility predicate for retained background owners.
func visual_opacity(clock: float) -> float:
	if started==INF:return 0.0
	var age:=clock-started
	return smoothstep(0.0,FIRST_WAVE_DELAY,age)*(1.0-smoothstep(0.0,FADE,clock-finished))

func has_live_arrivals(clock: float) -> bool:
	return not arrivals.is_empty() and clock>=arrivals[-1].clock and clock-arrivals[-1].clock<ARRIVAL_LIFE

# Both the inline and retained background owners call this. Exit marks
# remain visible when the final source rift has faded or native import starts.
func draw(canvas: CanvasItem, clock: float, view: Rect2) -> void:
	if started == INF:
		return
	var age := clock - started
	var opacity := visual_opacity(clock)
	var exits_live:=has_live_arrivals(clock)
	if opacity<=0.01 and not exits_live:return
	var visible_view:=view.grow(100.0)
	if opacity > 0.01:
		for i in portals.size():
			if visible_view.has_point(portals[i]):
				FX.draw_rift(canvas, portals[i], age, opacity, i)
	if exits_live:
		draw_arrivals(canvas,clock,visible_view)

func draw_arrivals(canvas,clock: float,visible_view: Rect2) -> void:
	if not has_live_arrivals(clock):return
	for arrival in arrivals:
		var elapsed:=clock-arrival.clock
		if elapsed>=0.0 and elapsed<ARRIVAL_LIFE and visible_view.has_point(arrival.landing):
			FX.draw_exit(canvas,arrival.portal,arrival.landing,arrival.radius,elapsed/ARRIVAL_LIFE)
