extends RefCounted
const FX = preload("res://ui/combat/legion_arrival_fx.gd")
const FIRST_WAVE_DELAY := 0.10
const WAVE_INTERVAL := 0.06
const Castle = preload("res://battlefield/content/castle.gd")
var _first_delay := Castle.setting("first_wave", FIRST_WAVE_DELAY)
var _interval := Castle.setting("wave_interval", WAVE_INTERVAL)
const LANES := 5
const FADE := 0.28
const ARRIVAL_LIFE := 0.28
# Short-lived release records for functional inspection only. No exit FX.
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
# Ordinary pre-import battles can opt into a collision-safe straight-lane
# muster. Never run alongside the legacy/boss combat loop.
var use_portal_march:=false
# Native immediate per-wave release for ordinary combat.
var use_live_portal_release:=false
var live_next_release:=INF
const LIVE_RETRY_INTERVAL:=0.05
const LIVE_YIELD_DELAY:=0.15
const LIVE_CLEARANCE_LIMIT:=32
var live_blocked_since:=INF
var live_clearance_points:=PackedVector2Array()
var live_probes:=0
var live_blocked_probes:=0
var live_yield_requests:=0
const LIVE_POST_CLEAR_GRACE:=0.5
# Successful but slow trickle must not stall an already-won stage.
const LIVE_POST_CLEAR_MAX:=0.5
var live_post_clear_since:=INF
var live_carried_reserve:=0
# Explicit historical measurement input only. Never selected by ordinary
# gameplay or interactive Practice. Keep accepted fixed traces comparable.
var use_reference_timing:=false
func first_wave_delay()->float:
	return .24 if use_reference_timing else _first_delay
func wave_interval()->float:
	return .19 if use_reference_timing else _interval
func live_retry_interval()->float:
	return .08 if use_reference_timing else LIVE_RETRY_INTERVAL
func live_yield_delay()->float:
	return .45 if use_reference_timing else LIVE_YIELD_DELAY

var march_enabled:=false
const MARCH_SPEED:=300.0
const MARCH_DEPTH:=660.0
const MARCH_MOUTH_HALF:=66.0
var march_origins:=PackedVector2Array()
var march_sources:=PackedVector2Array()
var march_targets:=PackedVector2Array()
var march_lanes:=PackedInt32Array()
var march_spacing:=0.0
var march_moving: Array[int]=[]
var march_last_clock:=INF
var march_next_release:=INF
var march_steps:=0
var march_blocked:=0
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

const ROLE = BattalionBattle.Role
const MOUTH_HALF := 90.0
var mouth_half := MOUTH_HALF
var vanguard_end := 0
const VANGUARD := [ROLE.WARRIOR, ROLE.SHIELD, ROLE.GIANT_SKELETON, ROLE.KNIGHT]
const ROTATION := [ROLE.WARRIOR, ROLE.SKELETON, ROLE.RANGED, ROLE.SHIELD,
	ROLE.MAGE, ROLE.SKELETON, ROLE.CLERIC, ROLE.GIANT_SKELETON, ROLE.KNIGHT]

# Build once before native import. Preserve squad and formation order within each class.
func _mix_queue() -> void:
	var buckets := {}
	var rotation := ROTATION.duplicate()
	for unit in queue:
		var role := unit.field_role
		if not buckets.has(role):
			buckets[role] = []
			if not rotation.has(role):
				rotation.append(role)
		buckets[role].append(unit)
	for bucket: Array in buckets.values():
		bucket.reverse()
	var total := queue.size()
	queue.clear()
	for order in [VANGUARD, rotation]:
		var limit := mini(total, portals.size() * 2) if order == VANGUARD else total
		while queue.size() < limit:
			var before := queue.size()
			for role in order:
				if buckets.has(role) and not buckets[role].is_empty():
					queue.append(buckets[role].pop_back())
					if queue.size() == limit:
						break
			if before == queue.size():
				break
		if order == VANGUARD:
			vanguard_end = queue.size()

static func portal_count(n: int) -> int:
	for i in 5:
		if n <= [15,40,80,150,300][i]:
			return i + 1
	return 6

func _spread_portals(battle: BattalionBattle, center: Vector2) -> void:
	var side := forward.orthogonal()
	var obstacles := battle.blink_obstacles()
	obstacles.append(Vector3(entry.x,entry.y,CombatTarget.DEFAULT_HIT_RADIUS))
	var grid := BattleSpells.LandingGrid.new(obstacles)
	var playable := battle.field.grow(-30.0)
	# Search across the entry line only. Narrow rooms can fit shorter rifts.
	for count in range(portal_count(queue.size()), portals.size(), -1):
		for half: float in [MOUTH_HALF,72.0]:
			for shift: float in [0.0,28.0,-28.0,56.0,-56.0,84.0,-84.0,112.0,-112.0]:
				var candidates := PackedVector2Array()
				for i in count:
					var point := center + side * (shift + (i - (count-1)*0.5) * (half*2+28.0))
					var clear := true
					for lane in range(-2,3):
						var slot := point + forward*8.0 + side*(lane*half*0.5)
						if not BattleSpells._grid_landing_free(slot, grid, playable, battle.cover, 18.0):
							clear = false
							break
					if not clear:
						break
					candidates.append(point)
				if candidates.size() == count:
					portals = candidates
					mouth_half = half
					return

func exit_spread(portal: Vector2, point: Vector2) -> float:
	if use_reference_timing:
		return 0.0
	return clampf((point-portal).dot(forward.orthogonal()) / 80.0, -1.0, 1.0)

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
	var mixed := not use_reference_timing and not use_portal_march and (use_live_portal_release or battle.boss_army_combat)
	portals = configured.duplicate()
	if mixed and not portals.is_empty():
		if portals.size() == 2:
			_spread_portals(battle, (portals[0]+portals[1])*0.5)
		_mix_queue()
		return
	if not portals.is_empty():
		if use_portal_march:_plan_march(battle)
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
	if mixed:
		_spread_portals(battle, entry-forward*62.0)
		if portals.is_empty():
			var fallback := BattleSpells.nearby_landing(battle._within_field(entry-forward*62.0), battle.blink_obstacles(), battle.field, battle.cover, 26.0)
			portals.append(fallback if fallback.is_finite() else battle._within_field(entry))
		_mix_queue()
		return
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
		BattalionBattle.Role.WARRIOR, BattalionBattle.Role.SHIELD, BattalionBattle.Role.GIANT_SKELETON: return 0
		BattalionBattle.Role.SKELETON, BattalionBattle.Role.KNIGHT: return 1
		BattalionBattle.Role.RANGED, BattalionBattle.Role.MAGE: return 2
		BattalionBattle.Role.CLERIC: return 3
	return 2

func pending() -> int:
	return queue.size() - index + march_moving.size()

func start(clock: float) -> void:
	if pending() > 0 and started == INF:
		started = clock

func advance(battle: BattalionBattle, player: Vector2, clock: float) -> void:
	# Prune only at simulation ticks, not in each render callback. After
	# native import the final short-lived records expire in draw().
	while not arrivals.is_empty() and clock-arrivals[0].clock>=ARRIVAL_LIFE:
		arrivals.pop_front()
	if march_enabled:
		_advance_march(battle,player,clock)
		return
	var age := clock - started
	if pending() <= 0 or age < first_wave_delay() or portals.is_empty():
		return
	if battle.boss_army_combat and not use_reference_timing:
		if clock < live_next_release and live_next_release != INF:
			return
		var bodies := battle.blink_obstacles()
		if battle.boss_target != null:
			var boss := battle.boss_target
			bodies.append(Vector3(boss.position.x,boss.position.y,boss.hit_radius))
		var wave := _mouth_wave(battle,player,bodies)
		if wave.is_empty():
			live_next_release = clock + live_retry_interval()
			return
		for row in wave:
			var fighter: BattalionBattle.Soldier = row[0]
			fighter.personal_plan_at = clock
			fighter.velocity = Vector2.ZERO
			var spread := exit_spread(row[1],row[2])
			fighter.exit_axis = (forward + forward.orthogonal()*spread*0.55).normalized()
			fighter.exit_until = clock + 0.32 if spread != 0.0 else -INF
		commit_live_wave(wave,wave.size(),clock,battle)
		return
	var capacity := portals.size() * LANES
	var due := mini(queue.size(), (1 + floori((age - first_wave_delay()) / wave_interval())) * capacity)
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
	return smoothstep(0.0,first_wave_delay(),age)*(1.0-smoothstep(0.0,FADE,clock-finished))

func draw(canvas: CanvasItem, clock: float, view: Rect2) -> void:
	if started == INF:return
	var opacity:=visual_opacity(clock)
	if opacity<=0.01:return
	var age:=clock-started
	var visible_view:=view.grow(130.0)
	for i in portals.size():
		if visible_view.has_point(portals[i]):
			FX.draw_rift(canvas,portals[i],age,opacity,i,forward,mouth_half)

# Immutable draw arguments; the same simulation clock and visible portal
# set produce identical geometry, even across multiple rendered frames.
func rift_render_key(clock: float,view: Rect2) -> Array:
	var opacity:=visual_opacity(clock)
	if opacity<=0.01:return []
	var visible_view:=view.grow(130.0)
	var key: Array=[clock-started,opacity]
	for i in portals.size():
		if visible_view.has_point(portals[i]):key.append([portals[i],i,forward,mouth_half])
	return key if key.size()>2 else []

static func draw_rift_key(canvas: CanvasItem,key: Array) -> void:
	for i in range(2,key.size()):
		FX.draw_rift(canvas,key[i][0],key[0],key[1],key[i][1],key[i][2],key[i][3])

# Allocate straight parallel lanes entirely within the original portal height.
# Far-to-near parking means an earlier parked unit cannot block a later one.
# The maximum roster radius sets spacing for every lane and slot.
func _plan_march(battle: BattalionBattle) -> void:
	var radius:=0.0
	for u in queue:radius=maxf(radius,maxf(u.hit_radius,u.movement_clearance))
	march_spacing=2.0*radius+4.0
	var playable:=battle.field.grow(-(radius+3.0))
	var obstacles:=battle.blink_obstacles()
	obstacles.append(Vector3(entry.x,entry.y,CombatTarget.DEFAULT_HIT_RADIUS))
	var side:=forward.orthogonal()
	var origins:=PackedVector2Array()
	var sources:=PackedVector2Array()
	var capacities:=PackedInt32Array()
	for portal in portals:
		var offsets: Array[float]=[0.0]
		for k in range(1,1+floori(MARCH_MOUTH_HALF/march_spacing)):
			offsets.append(-k*march_spacing)
			offsets.append(k*march_spacing)
		for offset in offsets:
			var origin:=portal+side*offset+forward*8.0
			if not playable.has_point(origin):continue
			var clear:=true
			for old in origins:
				if absf((origin-old).dot(side))<march_spacing-0.01:
					clear=false
					break
			if not clear:continue
			var capacity:=0
			for depth in range(1,1+floori(MARCH_DEPTH/march_spacing)):
				var target:=origin+forward*(depth*march_spacing)
				if not playable.has_point(target) or not battle.cover.clear_travel(origin,target,radius):break
				var free:=true
				for body in obstacles:
					var closest:=Geometry2D.get_closest_point_to_segment(Vector2(body.x,body.y),origin,target)
					if closest.distance_squared_to(Vector2(body.x,body.y))<pow(radius+body.z,2):
						free=false
						break
				if not free:break
				capacity+=1
			if capacity>0:
				origins.append(origin)
				sources.append(portal)
				capacities.append(capacity)
	if origins.is_empty():return
	var counts:=PackedInt32Array()
	counts.resize(origins.size())
	var lanes:=PackedInt32Array()
	var cursor:=0
	for i in queue.size():
		var selected:=-1
		for j in origins.size():
			var lane:=(cursor+j)%origins.size()
			if counts[lane]<capacities[lane]:
				selected=lane
				break
		if selected<0:return # Unsupported geometry/roster keeps safe legacy placement.
		counts[selected]+=1
		lanes.append(selected)
		cursor=(selected+1)%origins.size()
	march_origins=origins
	march_sources=sources
	march_lanes=lanes
	for lane in lanes:
		march_targets.append(origins[lane]+forward*(counts[lane]*march_spacing))
		counts[lane]-=1
	march_enabled=true

func _advance_march(battle: BattalionBattle,player: Vector2,clock: float) -> void:
	if started==INF or finished!=INF:return
	var delta:=0.0 if march_last_clock==INF else maxf(0.0,clock-march_last_clock)
	march_last_clock=clock
	# Only units in flight need motion. All lanes have disjoint swept
	# corridors and one shared speed; the release interval enforces spacing.
	var next_moving: Array[int]=[]
	for i in march_moving:
		var unit:=queue[i]
		var target:=march_targets[i]
		unit.previous=unit.position
		unit.position=unit.position.move_toward(target,MARCH_SPEED*delta)
		march_steps+=1
		if unit.position==target:
			unit.previous=target
			unit.velocity=Vector2.ZERO
		else:
			unit.velocity=forward*MARCH_SPEED
			next_moving.append(i)
	march_moving=next_moving
	if march_next_release==INF:march_next_release=started+first_wave_delay()
	if clock>=march_next_release and index<queue.size():
		var released:=0
		var used:=PackedByteArray()
		used.resize(march_origins.size())
		while index<queue.size():
			var unit:=queue[index]
			var chosen:=-1
			var considered:=PackedByteArray()
			considered.resize(march_origins.size())
			for j in range(index,queue.size()):
				var candidate_lane:=march_lanes[j]
				if considered[candidate_lane]!=0:continue
				considered[candidate_lane]=1
				if used[candidate_lane]!=0:continue
				var candidate_origin:=march_origins[candidate_lane]
				# Player flight ignores bodies normally, but do not create a
				# new unit on the player. Try the next unissued lane instead.
				if candidate_origin.distance_squared_to(player)<pow(maxf(unit.hit_radius,unit.movement_clearance)+CombatTarget.DEFAULT_HIT_RADIUS,2):continue
				var clear:=true
				for other in march_moving:
					if march_lanes[other]==candidate_lane and queue[other].position.distance_to(candidate_origin)<march_spacing-0.01:
						clear=false
						break
				if clear:
					chosen=j
					break
			if chosen<0:
				march_blocked+=1
				break
			if chosen!=index:
				var chosen_lane:=march_lanes[chosen]
				var chosen_target:=march_targets[chosen]
				for j in range(chosen,index,-1):
					march_lanes[j]=march_lanes[j-1]
					march_targets[j]=march_targets[j-1]
				march_lanes[index]=chosen_lane
				march_targets[index]=chosen_target
			var lane:=march_lanes[index]
			var origin:=march_origins[lane]
			unit.position=origin
			unit.previous=origin
			unit.velocity=forward*MARCH_SPEED
			unit.attack_direction=forward
			if unit.skeleton!=null:unit.skeleton.facing=forward
			unit.deployment_pending=false
			unit.active=true
			unit.personal_plan_at=clock
			march_moving.append(index)
			arrivals.append(Arrival.new(march_sources[lane],origin,clock,unit.hit_radius))
			arrival_count+=1
			used[lane]=1
			index+=1
			released+=1
		if released>0:march_next_release=clock+maxf(wave_interval(),march_spacing/MARCH_SPEED)
	if index==queue.size() and march_moving.is_empty():
		queue.clear()
		index=0
		finished=clock

# Only query a native occupant snapshot when a release attempt is due.
func live_wave_due(clock: float) -> bool:
	if not use_live_portal_release or started==INF or index>=queue.size() or portals.is_empty():return false
	if live_next_release==INF:live_next_release=started+first_wave_delay()
	return clock+0.000001>=live_next_release

func _live_radius(unit:BattalionBattle.Soldier)->float:
	var r:=maxf(unit.hit_radius,unit.movement_clearance)
	return r if use_reference_timing else maxf(r,18.0)

func _live_mouth_points(unit: BattalionBattle.Soldier, dense: bool=false,queue_index: int=-1) -> Array:
	var result: Array=[]
	var r:=_live_radius(unit)
	var spacing:=12.0 if dense else 2.0*r+4.0
	if not dense and not use_reference_timing and mouth_half < MOUTH_HALF:
		spacing = 2.0*r
	var offsets: Array[float]=[0.0]
	for k in range(1,1+floori((MARCH_MOUTH_HALF if use_reference_timing else mouth_half)/spacing)):
		offsets.append(-k*spacing)
		offsets.append(k*spacing)
	for attempt in portals.size():
		var portal:=portals[((index if queue_index<0 else queue_index)+attempt)%portals.size()]
		for offset in offsets:
			result.append([portal,portal+forward*8.0+forward.orthogonal()*offset])
	return result

func _record_live_block(battle: BattalionBattle,clock: float) -> void:
	if live_blocked_since==INF:live_blocked_since=clock
	live_next_release=clock+live_retry_interval()
	live_blocked_probes+=1
	live_clearance_points.clear()
	if index>=queue.size():return
	# The native side revalidates dynamic blockers, so these points contain
	# only terrain-valid candidates, never a distant landing fallback.
	var unit:=queue[index]
	var r:=_live_radius(unit)
	var playable:=battle.field.grow(-(r+3.0))
	var empty:=BattleSpells.LandingGrid.new(PackedVector3Array())
	for row in _live_mouth_points(unit,true):
		var point: Vector2=row[1]
		if BattleSpells._grid_landing_free(point,empty,playable,battle.cover,r):
			live_clearance_points.append(point)
			if live_clearance_points.size()>=LIVE_CLEARANCE_LIMIT:break

func live_clearance_due(clock: float) -> bool:
	return use_live_portal_release and index<queue.size() and live_blocked_since!=INF and clock-live_blocked_since>=live_yield_delay() and not live_clearance_points.is_empty()

# Proposal only: preserve class order and original mouths. On congestion
# also sample lateral offsets between the ordinary lanes, within the rift.
func propose_live_wave(battle: BattalionBattle,player: Vector2,clock: float,occupied: PackedVector3Array) -> Array:
	var wave: Array=[]
	if not live_wave_due(clock):return wave
	live_probes+=1
	wave = _mouth_wave(battle,player,occupied)
	if wave.is_empty():_record_live_block(battle,clock)
	return wave

func _mouth_wave(battle: BattalionBattle, player: Vector2, occupied: PackedVector3Array) -> Array:
	var wave: Array = []
	occupied=occupied.duplicate()
	occupied.append(Vector3(player.x,player.y,CombatTarget.DEFAULT_HIT_RADIUS))
	var grid:=BattleSpells.LandingGrid.new(occupied)
	var max_units:=mini(queue.size(),index+portals.size()*LANES)
	if index < vanguard_end:
		max_units = mini(max_units, vanguard_end)
	for i in range(index,max_units):
		var unit:=queue[i]
		var r:=_live_radius(unit)
		var playable:=battle.field.grow(-(r+3.0))
		var landing:=Vector2.INF
		var source:=Vector2.INF
		# Prefer original center/spacing; alternate dense mouth points only
		# if there is no ordinary placement. Never change the queue order.
		for dense in [false,true]:
			var rows:=_live_mouth_points(unit,dense,i)
			for row in rows:
				var point: Vector2=row[1]
				if BattleSpells._grid_landing_free(point,grid,playable,battle.cover,r):
					landing=point
					source=row[0]
					break
			if landing.is_finite():break
		if not landing.is_finite():break
		grid.add(landing,unit.hit_radius)
		wave.append([unit,source,landing])
	return wave

# Accepted prefix only: native authority may reject a wave suffix. Do not
# remove it from the queue or retry a unit whose release was acknowledged.
func commit_live_wave(wave: Array,accepted: int,clock: float,battle:BattalionBattle=null) -> bool:
	if accepted<0 or accepted>wave.size() or index+accepted>queue.size():return false
	for j in accepted:
		if wave[j][0]!=queue[index+j]:return false
	while not arrivals.is_empty() and clock-arrivals[0].clock>=ARRIVAL_LIFE:arrivals.pop_front()
	for j in accepted:
		var row: Array=wave[j]
		var unit: BattalionBattle.Soldier=row[0]
		unit.deployment_pending=false
		unit.position=row[2]
		unit.previous=row[2]
		unit.active=true
		arrivals.append(Arrival.new(row[1],row[2],clock,unit.hit_radius))
		arrival_count+=1
		index+=1
	if accepted>0:
		live_next_release=clock+wave_interval()
		live_blocked_since=INF
		live_clearance_points.clear()
	else:
		# A native-rejected prefix is congestion too. Generate safe mouth
		# candidates even if the script proposal itself was nonempty.
		if battle!=null and not use_reference_timing:_record_live_block(battle,clock)
		else:
			live_next_release=clock+live_retry_interval()
			if live_blocked_since==INF:live_blocked_since=clock
	if index==queue.size():
		queue.clear()
		index=0
		finished=clock
	return true

# Only an already-won encounter can carry an unreleased reserve onward.
# Successful waves reset the blocked timer, but a bounded post-clear
# window prevents repeated small releases from delaying progression.
func should_carry_live_reserve(clock: float,enemies: int) -> bool:
	if not use_live_portal_release or pending()==0 or enemies!=0:
		live_post_clear_since=INF
		return false
	if live_post_clear_since==INF:live_post_clear_since=clock
	var absolute_limit:=8.0 if use_reference_timing else LIVE_POST_CLEAR_MAX
	var blocked_limit:=3.0 if use_reference_timing else LIVE_POST_CLEAR_GRACE
	return clock-live_post_clear_since+0.000001>=absolute_limit or (live_blocked_since!=INF and clock-maxf(live_post_clear_since,live_blocked_since)+0.000001>=blocked_limit)

func carry_live_reserve(clock: float) -> bool:
	if not use_live_portal_release or not march_moving.is_empty():return false
	for i in range(index,queue.size()):
		if not queue[i].deployment_pending or queue[i].active or queue[i].hp<=0.0:return false
	live_carried_reserve=queue.size()-index
	queue.clear()
	index=0
	finished=clock
	live_clearance_points.clear()
	live_blocked_since=INF
	return true
