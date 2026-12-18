extends SceneTree
const CACHE = preload("res://battlefield/stage_resource_cache.gd")
const ROUTE = preload("res://battlefield/campaign_route.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func reference_packet(barriers: BarrierSystem) -> Array:
	var active: Array[BarrierSystem.Wall] = []
	var edges := PackedVector4Array()
	var data := PackedVector4Array()
	for wall in barriers.walls:
		if wall.hp > 0.0 and wall.deploy_at <= barriers.clock:
			active.append(wall)
			var first := edges.size()
			for i in range(1, wall.points.size()):
				var a := wall.points[i - 1]
				var b := wall.points[i]
				edges.append(Vector4(a.x, a.y, b.x, b.y))
			data.append(Vector4(-2 if wall.background_terrain else wall.team, wall.hp, first, edges.size()))
	return [active, edges, data]

func run() -> void:
	var cache := CACHE.new()
	var paths := ROUTE.entry_resource_paths(DevelopmentMapMenu.Location.IMPERIAL_ROAD)
	check(paths.size() == 2, "road manifest")
	for location in ROUTE.ORDER:
		for path in ROUTE.entry_resource_paths(location):
			check(ResourceLoader.exists(path), "authored resource " + path)
	cache.prepare(paths)
	var start := Time.get_ticks_msec()
	while not cache.ready() and Time.get_ticks_msec() - start < 10000:
		await process_frame
		cache.poll()
	check(cache.ready(), "async road ready")
	for path in paths:
		check(ResourceLoader.has_cached(path) and cache._retained.has(path), "strong reference " + path)
	check(cache._in_flight.size() <= CACHE.MAX_IN_FLIGHT, "bounded requests")
	cache.prepare(ROUTE.entry_resource_paths(DevelopmentMapMenu.Location.VILLAGE_A))
	cache.prepare(PackedStringArray())
	start = Time.get_ticks_msec()
	while not cache._in_flight.is_empty() and Time.get_ticks_msec() - start < 10000:
		await process_frame
		cache.poll()
	check(cache._retained.is_empty() and cache._in_flight.is_empty() and cache.ready(), "canceled requests drained")

	var cover := FormationCover.new(BarrierSystem.new(), false, false, false, true)
	cover.campaign_fast_geometry = true
	cover.use_shared_navigation = true
	for i in 40:
		var p := Vector2(50 + (i % 8) * 140, 50 + (i / 8) * 140)
		cover.add_footprint(PackedVector2Array([p, p+Vector2(30,0), p+Vector2(30,40), p+Vector2(0,40)]))
	var gate := cover.barriers.add_ruin(Vector2(750,100), Vector2(750,500))
	cover.ruins.append(gate)
	var queries: Array = []
	var expected := PackedByteArray()
	for i in 150:
		var a := Vector2((i*47)%1200, (i*59)%800)
		var b := a+Vector2(120,90)
		queries.append([a,b])
		expected.append(int(cover.clear_travel(a,b,18.0)))
	check(cover.begin_navigation_queries(), "owns new scope")
	check(not cover.begin_navigation_queries(), "nested scope cannot own")
	for i in queries.size():
		check(int(cover.clear_travel(queries[i][0], queries[i][1],18.0))==expected[i], "navigation parity " + str(i))
	cover.end_navigation_queries()
	check(not cover._navigation_scope, "scope closed")
	cover.ruins.erase(gate)
	var unscoped := cover.clear_travel(Vector2(700,350),Vector2(800,350),4.0)
	cover.begin_navigation_queries()
	check(cover.clear_travel(Vector2(700,350),Vector2(800,350),4.0)==unscoped, "standalone gate removal visible")
	cover.end_navigation_queries()

	var bullets := BulletField.new()
	var barriers := cover.barriers
	for i in 2:
		check(bullets._wall_packet(barriers)==reference_packet(barriers), "terrain cache parity " + str(i))
	var wall := barriers.walls[0]
	wall.points = PackedVector2Array([Vector2(20,30),Vector2(40,50)])
	check(bullets._wall_packet(barriers)==reference_packet(barriers), "changed endpoints")
	wall.points[0] += Vector2(17,23)
	check(bullets._wall_packet(barriers)==reference_packet(barriers), "in-place endpoint edit")
	wall.background_terrain = not wall.background_terrain
	check(bullets._wall_packet(barriers)==reference_packet(barriers), "changed terrain team encoding")
	wall.hp = 1.0
	check(bullets._wall_packet(barriers)==reference_packet(barriers), "changed hp")
	wall.deploy_at = barriers.clock + 1.0
	check(bullets._wall_packet(barriers)==reference_packet(barriers), "delayed wall")
	barriers.clock += 2.0
	check(bullets._wall_packet(barriers)==reference_packet(barriers), "wall becomes active")
	barriers.walls.reverse()
	check(bullets._wall_packet(barriers)==reference_packet(barriers), "wall order")
	barriers.cast_ward(0,Vector2(100,100),Vector2(200,200))
	check(bullets._wall_packet(barriers)==reference_packet(barriers), "mixed ward")
	check(bullets._wall_packet(barriers)==reference_packet(barriers), "mixed ward cached prefix")
	barriers.walls.reverse()
	check(bullets._wall_packet(barriers)==reference_packet(barriers), "dynamic wall moved before terrain")
	barriers.walls.reverse()
	barriers.walls.pop_back()
	check(bullets._wall_packet(barriers)==reference_packet(barriers), "ward removal")
	barriers.walls.clear()
	check(bullets._wall_packet(barriers)==reference_packet(barriers), "empty walls")
	bullets.free()
	print("SHARED_STAGE_PERFORMANCE ",checks-failures,"/",checks," checks; failures=",failures)
	quit(int(failures>0))
