extends RefCounted
## Each sword is summoned individually at the current player position's safe distance.
## There is no precomputed target-centered formation or recurring wave.
const EDGE_MARGIN := 40.0
const TERRAIN_CLEARANCE := 30.0
const BLADE_SPACING := 68.0
const ATTEMPTS := 48
const RETRY_INTERVAL := 0.10
const MAX_RETRIES := 12
var remaining := 0
var next_spawn := INF
var failed_attempts := 0
var config: Dictionary = {}
var rng := RandomNumberGenerator.new()
var queue: Array[Dictionary] = []
var releases: Array[Dictionary] = []

func begin(now: float, profile: Dictionary) -> void:
	clear()
	config = profile
	remaining = int(config.count)
	next_spawn = now

func busy() -> bool:
	return remaining>0 or not queue.is_empty()

func clear() -> void:
	remaining = 0
	next_spawn = INF
	failed_attempts = 0
	queue.clear()
	releases.clear()

func valid_origin(point: Vector2, player: Vector2, area: Rect2, cover: FormationCover) -> bool:
	if not area.has_point(point) or point.distance_squared_to(player)<float(config.min_distance)**2:
		return false
	for blade in queue:
		var other: Vector2 = blade.origin
		if other.distance_squared_to(point)<BLADE_SPACING**2:
			return false
	if cover!=null and not cover.clear_travel(point,point,TERRAIN_CLEARANCE):
		return false
	return true

func pick_origin(player: Vector2, field: Rect2, cover: FormationCover) -> Vector2:
	var area := field.grow(-EDGE_MARGIN)
	if not area.has_area():
		return Vector2.INF
	for i in ATTEMPTS:
		var point := Vector2(rng.randf_range(area.position.x,area.end.x),rng.randf_range(area.position.y,area.end.y))
		if valid_origin(point,player,area,cover):
			return point
	return Vector2.INF

func summon_due(now: float, player: Vector2, field: Rect2, cover: FormationCover) -> bool:
	if remaining<=0 or now<next_spawn:
		return false
	var origin := pick_origin(player,field,cover)
	if not origin.is_finite():
		failed_attempts += 1
		if failed_attempts>=MAX_RETRIES:
			# An invalid or extremely constrained field must never deadlock the spell bag.
			remaining = 0
			next_spawn = INF
		else:
			next_spawn = now+RETRY_INTERVAL
		return false
	failed_attempts = 0
	queue.append({"origin":origin,"direction":origin.direction_to(player),"start":now,"fire":now+float(config.windup),"locked":false})
	remaining -= 1
	next_spawn = now+rng.randf_range(float(config.min_interval),float(config.max_interval)) if remaining>0 else INF
	return true

# Returns only swords actually released this tick. The caller owns the native bullet pool.
func advance(now: float, player: Vector2, field: Rect2, cover: FormationCover) -> Array[Dictionary]:
	var fired: Array[Dictionary] = []
	for i in range(queue.size()-1,-1,-1):
		var blade: Dictionary = queue[i]
		if not blade.locked:
			var origin: Vector2 = blade.origin
			var direction := origin.direction_to(player)
			if direction!=Vector2.ZERO:
				blade.direction = direction
			blade.locked = now>=float(blade.fire)-float(config.lock)
		if now>=float(blade.fire):
			fired.append(blade)
			releases.append({"origin":blade.origin,"direction":blade.direction,"start":now})
			queue.remove_at(i)
	for i in range(releases.size()-1,-1,-1):
		if now-float(releases[i].start)>0.22:
			releases.remove_at(i)
	summon_due(now,player,field,cover)
	return fired
