extends RefCounted
const FX = preload("res://ui/combat/legion_arrival_fx.gd")
const FIRST_WAVE_DELAY := 0.24
const WAVE_INTERVAL := 0.19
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
# Diagnostic until the new native ABI is built and verified.
var use_live_portal_release:=false
# Temporary, stage-long compatibility owner for older native DLLs.
var script_live_portal:=false
var live_next_release:=INF
const LIVE_RETRY_INTERVAL:=0.08
const LIVE_YIELD_DELAY:=0.45
const LIVE_CLEARANCE_LIMIT:=32
var live_blocked_since:=INF
var live_clearance_points:=PackedVector2Array()
var live_probes:=0
var live_blocked_probes:=0
var live_yield_requests:=0
const LIVE_POST_CLEAR_GRACE:=3.0
var live_post_clear_since:=INF
var live_carried_reserve:=0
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

func draw(canvas: CanvasItem, clock: float, view: Rect2) -> void:
	if started == INF:return
	var opacity:=visual_opacity(clock)
	if opacity<=0.01:return
	var age:=clock-started
	var visible_view:=view.grow(100.0)
	for i in portals.size():
		if visible_view.has_point(portals[i]):
			FX.draw_rift(canvas,portals[i],age,opacity,i)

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
	if march_next_release==INF:march_next_release=started+FIRST_WAVE_DELAY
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
		if released>0:march_next_release=clock+maxf(WAVE_INTERVAL,march_spacing/MARCH_SPEED)
	if index==queue.size() and march_moving.is_empty():
		queue.clear()
		index=0
		finished=clock

# Only query a native occupant snapshot when a release attempt is due.
func live_wave_due(clock: float) -> bool:
	if not use_live_portal_release or started==INF or index>=queue.size() or portals.is_empty():return false
	if live_next_release==INF:live_next_release=started+FIRST_WAVE_DELAY
	return clock+0.000001>=live_next_release

func _live_mouth_points(unit: BattalionBattle.Soldier, dense: bool=false,queue_index: int=-1) -> Array:
	var result: Array=[]
	var r:=maxf(unit.hit_radius,unit.movement_clearance)
	var spacing:=12.0 if dense else 2.0*r+4.0
	var offsets: Array[float]=[0.0]
	for k in range(1,1+floori(MARCH_MOUTH_HALF/spacing)):
		offsets.append(-k*spacing)
		offsets.append(k*spacing)
	for attempt in portals.size():
		var portal:=portals[((index if queue_index<0 else queue_index)+attempt)%portals.size()]
		for offset in offsets:
			result.append([portal,portal+forward*8.0+forward.orthogonal()*offset])
	return result

func _record_live_block(battle: BattalionBattle,clock: float) -> void:
	if live_blocked_since==INF:live_blocked_since=clock
	live_next_release=clock+LIVE_RETRY_INTERVAL
	live_blocked_probes+=1
	live_clearance_points.clear()
	if index>=queue.size():return
	# The native side revalidates dynamic blockers, so these points contain
	# only terrain-valid candidates, never a distant landing fallback.
	var unit:=queue[index]
	var r:=maxf(unit.hit_radius,unit.movement_clearance)
	var playable:=battle.field.grow(-(r+3.0))
	var empty:=BattleSpells.LandingGrid.new(PackedVector3Array())
	for row in _live_mouth_points(unit,true):
		var point: Vector2=row[1]
		if BattleSpells._grid_landing_free(point,empty,playable,battle.cover,r):
			live_clearance_points.append(point)
			if live_clearance_points.size()>=LIVE_CLEARANCE_LIMIT:break

func live_clearance_due(clock: float) -> bool:
	return use_live_portal_release and index<queue.size() and live_blocked_since!=INF and clock-live_blocked_since>=LIVE_YIELD_DELAY and not live_clearance_points.is_empty()

# Proposal only: preserve class order and original mouths. On congestion
# also sample lateral offsets between the ordinary lanes, within the rift.
func propose_live_wave(battle: BattalionBattle,player: Vector2,clock: float,occupied: PackedVector3Array) -> Array:
	var wave: Array=[]
	if not live_wave_due(clock):return wave
	live_probes+=1
	occupied=occupied.duplicate()
	occupied.append(Vector3(player.x,player.y,CombatTarget.DEFAULT_HIT_RADIUS))
	var grid:=BattleSpells.LandingGrid.new(occupied)
	var max_units:=mini(queue.size(),index+portals.size()*LANES)
	for i in range(index,max_units):
		var unit:=queue[i]
		var r:=maxf(unit.hit_radius,unit.movement_clearance)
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
	if wave.is_empty():_record_live_block(battle,clock)
	return wave

# Accepted prefix only: native authority may reject a wave suffix. Do not
# remove it from the queue or retry a unit whose release was acknowledged.
func commit_live_wave(wave: Array,accepted: int,clock: float) -> bool:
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
		live_next_release=clock+WAVE_INTERVAL
		live_blocked_since=INF
		live_clearance_points.clear()
	else:
		live_next_release=clock+LIVE_RETRY_INTERVAL
		if live_blocked_since==INF:live_blocked_since=clock
	if index==queue.size():
		queue.clear()
		index=0
		finished=clock
	return true

# Only an already-won encounter can carry an unreleased reserve onward.
# Successful waves reset the blocked timer, so normal completion wins.
func should_carry_live_reserve(clock: float,enemies: int) -> bool:
	if not use_live_portal_release or pending()==0 or enemies!=0:
		live_post_clear_since=INF
		return false
	if live_post_clear_since==INF:live_post_clear_since=clock
	return live_blocked_since!=INF and clock-maxf(live_post_clear_since,live_blocked_since)>=LIVE_POST_CLEAR_GRACE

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

func advance_live_script(battle: BattalionBattle,player: Vector2,clock: float) -> void:
	if not script_live_portal or not live_wave_due(clock):return
	var wave:=propose_live_wave(battle,player,clock,battle.blink_obstacles())
	if wave.is_empty():return
	if not commit_live_wave(wave,wave.size(),clock):
		push_error("Script portal release acknowledgement rejected")
		return
	for row in wave:
		var unit: BattalionBattle.Soldier=row[0]
		unit.attack_direction=forward
		unit.velocity=Vector2.ZERO
		unit.personal_plan_at=clock
		if unit.skeleton!=null:unit.skeleton.facing=forward

# Compatibility owner uses the existing shared role AI, then applies a
# single local avoidance step only when a mouth has stayed blocked.
# No standing orders or destination slots are created.
func _script_portal_idle(u: BattalionBattle.Soldier,clock: float) -> bool:
	if u.team!=0 or not u.active or u.deployment_pending or u.hp<=0.0 or u.resurrection_pending or clock<u.rise_until or clock<u.stun_until:return false
	if u.position.distance_squared_to(u.previous)>0.000001 or u.velocity.length_squared()>0.01:return false
	if u.field_role in [BattalionBattle.Role.KNIGHT,BattalionBattle.Role.TRAVELER]:return false
	if u.skeleton!=null and (u.skeleton.swing_at!=-INF or clock<u.skeleton.strike_until):return false
	if u.mobile_warning!=null or clock<u.shot_flash_until or clock<u.aim_lock_until or clock<u.close_escape_until:return false
	if u.heal_patient!=null or u.grave_target!=null:return false
	return true

func _script_portal_swept_free(start: Vector2,end: Vector2,other: Vector2,radius: float) -> bool:
	var relative:=start-other
	var travel:=end-start
	var before:=relative.length_squared()
	if before<radius*radius:
		return relative.dot(travel)>=0.0 and end.distance_squared_to(other)>before
	return Geometry2D.get_closest_point_to_segment(other,start,end).distance_squared_to(other)>=radius*radius

# The mouth list is small and fixed for one blocked attempt. Avoid
# testing distant soldiers against every mouth. Keep exact narrow-phase
# predicate and encounter order; all bodies still participate in sweeps.
func _script_portal_candidates(occupied: Array[BattalionBattle.Soldier],player: Vector2,radius: float,clock: float,broadphase:=true,ledger: RefCounted=null) -> Array:
	var nearby: Array[BattalionBattle.Soldier]=occupied
	if broadphase and not live_clearance_points.is_empty():
		var bounds:=Rect2(live_clearance_points[0],Vector2.ZERO)
		for point in live_clearance_points:bounds=bounds.expand(point)
		nearby=[]
		for u in occupied:
			if ledger!=null:ledger.add("mouth.bounds")
			var reach:=radius+u.hit_radius+0.01
			var p:=u.position
			if p.x<bounds.position.x-reach or p.y<bounds.position.y-reach or p.x>bounds.end.x+reach or p.y>bounds.end.y+reach:continue
			nearby.append(u)
	var candidates: Array=[]
	for point in live_clearance_points:
		if point.distance_squared_to(player)<pow(radius+CombatTarget.DEFAULT_HIT_RADIUS,2):continue
		var blockers: Array[BattalionBattle.Soldier]=[]
		var blocked:=false
		for u in nearby:
			if ledger!=null:ledger.add("mouth.distance")
			if point.distance_squared_to(u.position)>=pow(radius+u.hit_radius,2):continue
			if not _script_portal_idle(u,clock):
				blocked=true
				break
			blockers.append(u)
		if blocked:continue
		if blockers.is_empty():return []
		candidates.append([point,blockers,candidates.size()])
	return candidates

func yield_live_script(battle: BattalionBattle,player: Vector2,delta: float) -> void:
	if not script_live_portal or not live_clearance_due(battle.clock) or delta<=0.0:return
	var radius:=maxf(queue[index].hit_radius,queue[index].movement_clearance)
	var occupied: Array[BattalionBattle.Soldier]=[]
	for squad in battle.squads:
		for u in squad.soldiers:
			if u.hp>0.0 and not u.deployment_pending:occupied.append(u)
	var candidates:=_script_portal_candidates(occupied,player,radius,battle.clock)
	candidates.sort_custom(func(a:Array,b:Array)->bool:
		return a[1].size()<b[1].size() if a[1].size()!=b[1].size() else a[2]<b[2])
	for row in candidates:
		var point: Vector2=row[0]
		var blockers: Array=row[1]
		var unit: BattalionBattle.Soldier=blockers[posmod(floori(battle.clock*60.0),blockers.size())]
		var start:=unit.position
		var away:=point.direction_to(start) if point!=start else forward
		var r:=maxf(unit.hit_radius,unit.movement_clearance)
		var playable:=battle.field.grow(-maxf(24.0,r+3.0))
		var speed:=132.0 if unit.field_role==BattalionBattle.Role.GIANT_SKELETON else 145.0
		for angle in [0.0,PI/4.0,-PI/4.0,PI/2.0,-PI/2.0]:
			var end:=start+away.rotated(angle)*speed*minf(delta,1.0/60.0)*unit.movement_factor(battle.clock)
			if not playable.has_point(end) or end.distance_squared_to(point)<=start.distance_squared_to(point)+0.001:continue
			if not battle.cover.clear_travel(start,end,r):continue
			if not _script_portal_swept_free(start,end,player,r+CombatTarget.DEFAULT_HIT_RADIUS):continue
			var clear:=true
			for other in occupied:
				if other!=unit and not _script_portal_swept_free(start,end,other.position,r+other.hit_radius):
					clear=false
					break
			if not clear:continue
			unit.position=end
			unit.velocity=(end-start)/delta
			live_yield_requests+=1
			return
