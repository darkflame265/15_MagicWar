class_name BulletField
extends Node2D

const CAPACITY := 24000
const DISPLAY_DIAMETER := 10.5
const BOSS_RAIN := 24
const BOSS_ORB := 25
const BOSS_CRYSTAL := 26
const BOSS_BLADE := 27
const BOSS_SANCTUARY := 28
const BOSS_RING := 29
const BOSS_WALL := 30
const MAGE_ORB_HUMAN := 31
const MAGE_ORB_UNDEAD := 32
const BULLET_SHADER := preload("res://combat/bullet_atlas.gdshader")

static var _bullet_atlas: Texture2D
static var _bullet_material: ShaderMaterial

var count := 0
var damage_by_body := PackedFloat32Array()
var player_damage_by_body := PackedFloat32Array()
var arcane_direct_damage := PackedFloat32Array()
var shell_hits := PackedVector4Array()
var shell_profiles := PackedVector4Array()
var army_participation := 0
var absorbed := 0.0
var impacts := PackedFloat32Array()
var chain_hits := PackedVector4Array()
var chain_velocities := PackedVector2Array()
var chain_trails := PackedVector4Array()
var chain_arrivals := PackedVector2Array()
var _simulation := BulletSimulation.new()
var _guided_targets: Dictionary[int, CombatTarget] = {}
var _guided_until: Dictionary[int, float] = {}
var _guidance_points: Dictionary = {}
var _retargets: Dictionary = {}
var _mesh: MultiMesh
var _local_material: ShaderMaterial
var _lord_phase_two := false
var _capacity := 512
# Compact capacity policy; explicit current/previous buffers
# keep interpolation independent of slot history on a resize.
var use_compact_render_capacity:=true
var _capacity_low_ticks:=0
var render_capacity_resizes:=0
const RENDER_BLOCK:=64
const RENDER_SLACK:=32
const RENDER_SHRINK_GAP:=128
const RENDER_SHRINK_TICKS:=30


static func projectile_atlas() -> Texture2D:
	if _bullet_atlas == null:
		_bullet_atlas = _make_bullet_atlas()
	return _bullet_atlas

func _ready() -> void:
	var instance := MultiMeshInstance2D.new()
	instance.name = "BulletInstances"
	instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_mesh = MultiMesh.new()
	_mesh.transform_format = MultiMesh.TRANSFORM_2D
	_mesh.use_colors = true
	var dot := QuadMesh.new()
	dot.size = Vector2.ONE * DISPLAY_DIAMETER
	_mesh.mesh = dot
	_mesh.custom_aabb = AABB(Vector3(-300, -300, -1), Vector3(3700, 2500, 2))
	_mesh.instance_count = _capacity
	_mesh.visible_instance_count = 0
	var atlas := projectile_atlas()
	if _bullet_material == null:
		_bullet_material = ShaderMaterial.new()
		_bullet_material.shader = BULLET_SHADER
		_bullet_material.set_shader_parameter("blade_texture", load("res://art/units/bosses/effects/blade_flight.webp"))
	instance.texture = atlas
	_local_material = _bullet_material.duplicate() as ShaderMaterial
	instance.material = _local_material
	instance.multimesh = _mesh
	add_child(instance)

func set_lord_phase_two(enabled: bool) -> void:
	if _lord_phase_two==enabled:
		return
	_lord_phase_two = enabled
	if _local_material!=null:
		_local_material.set_shader_parameter("lord_phase_two",enabled)

func clear() -> void:
	_capacity_low_ticks=0
	_simulation.clear()
	_guided_targets.clear()
	_guided_until.clear()
	_guidance_points.clear()
	_retargets.clear()
	count = 0
	damage_by_body.clear()
	player_damage_by_body.clear()
	arcane_direct_damage.clear()
	shell_hits.clear()
	shell_profiles.clear()
	impacts.clear()
	chain_hits.clear()
	chain_velocities.clear()
	chain_trails.clear()
	chain_arrivals.clear()
	absorbed = 0.0
	_mesh.visible_instance_count = 0

func spawn(position: Vector2, velocity: Vector2, team: int, power: float, life: float, kind: int = 0,
		player_owned := false, range_circle := Vector3.ZERO, army_contribution := 0) -> void:
	_simulation.spawn(position, velocity, team, power, life, kind, 0, false, 0, player_owned, range_circle, army_contribution)

func spawn_guided(position: Vector2, velocity: Vector2, team: int, power: float, life: float,
		kind: int, target: CombatTarget, clock: float, retarget := false, excluded_body := 0, player_owned := false, range_circle := Vector3.ZERO) -> void:
	var id := _register_guidance(target, clock + life)
	_simulation.spawn(position, velocity, team, power, life, kind, id, retarget, excluded_body, player_owned, range_circle)

func add_player_hit(index: int, damage: float) -> void:
	damage = maxf(0.0,roundf(damage))
	damage_by_body[index] += damage
	if index < player_damage_by_body.size():
		player_damage_by_body[index] += damage

static func player_loss(actual_loss: float, hit_total: float, player_hit: float) -> float:
	# The shared damage batch has no hit order after support absorbs part of it.
	return roundf(actual_loss * clampf(player_hit / hit_total, 0.0, 1.0)) if hit_total > 0.0 else 0.0

func _register_guidance(target: CombatTarget, expires: float) -> int:
	var id := target.get_instance_id()
	_guided_targets[id] = target
	_guided_until[id] = maxf(_guided_until.get(id, 0.0), expires)
	return id

func _update_guidance(clock: float, retarget: Callable) -> void:
	_guidance_points.clear()
	_retargets.clear()
	if _guided_targets.is_empty():
		return
	var lost := {}
	for id in _guided_targets.keys():
		var target := _guided_targets[id]
		if not target.can_be_targeted_by(0) or clock > _guided_until[id]:
			if target.hp <= 0.0 and clock <= _guided_until[id]:
				lost[id] = true
			_guided_targets.erase(id)
			_guided_until.erase(id)
		else:
			_guidance_points[id] = target.attack_center()
	if lost.is_empty() or not retarget.is_valid():
		return
	var requests: Dictionary = _simulation.guidance_requests(lost)
	if requests.is_empty():
		return
	var replacements: Dictionary = retarget.call(requests)
	for serial in replacements:
		var replacement: Array = replacements[serial]
		var target: CombatTarget = replacement[0]
		var life: float = replacement[1]
		var id := _register_guidance(target, clock + life)
		_guidance_points[id] = target.attack_center()
		_retargets[serial] = [id, life]


func incoming_direction(center: Vector2, team: int) -> Vector2:
	return _simulation.incoming_direction(center, team)

func nearby_projectile_tracks(center: Vector2, radius: float, team: int, seconds: float, body_id: int) -> PackedFloat32Array:
	return _simulation.nearby_projectile_tracks(center, radius, team, seconds, body_id)

func count_incoming(center: Vector2, radius: float, team: int, seconds: float, body_id: int, limit: int, prioritize_player := false) -> int:
	return _simulation.count_incoming(center,radius,team,seconds,body_id,limit,prioritize_player)

# Terrain is authored first; reuse its exact ordered native packet even
# when combat wards are appended. Any geometry/state/membership edit
# invalidates the prefix. The suffix is always packed in original order.
var use_terrain_packet_cache := true # Fixed-work A/B validation.
var _terrain_members: Array[BarrierSystem.Wall] = []
var _terrain_points: Array[PackedVector2Array] = []
var _terrain_endpoints := PackedVector4Array()
var _terrain_wall_data := PackedVector4Array()
var _terrain_packet_revision := -1
var _terrain_packet_clock := INF

func _wall_packet(barriers: BarrierSystem) -> Array:
	if not use_terrain_packet_cache:
		return _pack_wall_suffix(barriers, 0, [], PackedVector4Array(), PackedVector4Array())
	var prefix := _terrain_members.size()
	var reusable := prefix > 0 and _terrain_packet_revision == BarrierSystem.Wall.projectile_revision and barriers.clock >= _terrain_packet_clock and barriers.walls.size() >= prefix
	if reusable:
		if barriers.walls.size() == prefix:
			reusable = barriers.walls == _terrain_members
		else:
			reusable = barriers.walls.slice(0, prefix) == _terrain_members
	# PackedVector2Array supports in-place edits which bypass a property
	# setter in Godot. Verify the small original point arrays before reuse.
	if reusable:
		for i in prefix:
			if _terrain_members[i].points != _terrain_points[i]:
				reusable = false
				break
	if reusable and prefix == barriers.walls.size():
		return [_terrain_members, _terrain_endpoints, _terrain_wall_data]
	if not reusable:
		_terrain_members = []
		_terrain_points = []
		_terrain_endpoints = PackedVector4Array()
		_terrain_wall_data = PackedVector4Array()
		_terrain_packet_revision = BarrierSystem.Wall.projectile_revision
		_terrain_packet_clock = -INF
		# Only the initial contiguous eligible terrain run is immutable.
		# Never sort or separate later walls: contact tie order is observable.
		for wall in barriers.walls:
			if not wall.terrain or wall.hp <= 0.0 or wall.deploy_at > barriers.clock:
				break
			_terrain_members.append(wall)
			_terrain_points.append(wall.points.duplicate())
			var first := _terrain_endpoints.size()
			for i in range(1, wall.points.size()):
				var a := wall.points[i - 1]
				var b := wall.points[i]
				_terrain_endpoints.append(Vector4(a.x, a.y, b.x, b.y))
			_terrain_wall_data.append(Vector4(-2 if wall.background_terrain else wall.team, wall.hp, first, _terrain_endpoints.size()))
			_terrain_packet_clock = maxf(_terrain_packet_clock, wall.deploy_at)
		prefix = _terrain_members.size()
		if prefix == barriers.walls.size():
			return [_terrain_members, _terrain_endpoints, _terrain_wall_data]
	return _pack_wall_suffix(barriers, prefix, _terrain_members.duplicate(), _terrain_endpoints.duplicate(), _terrain_wall_data.duplicate())

func _pack_wall_suffix(barriers: BarrierSystem, prefix: int, active: Array[BarrierSystem.Wall], endpoints: PackedVector4Array, wall_data: PackedVector4Array) -> Array:
	for wi in range(prefix, barriers.walls.size()):
		var wall := barriers.walls[wi]
		if wall.hp > 0.0 and wall.deploy_at <= barriers.clock:
			active.append(wall)
			var first := endpoints.size()
			for i in range(1, wall.points.size()):
				var a := wall.points[i - 1]
				var b := wall.points[i]
				endpoints.append(Vector4(a.x, a.y, b.x, b.y))
			wall_data.append(Vector4(-2 if wall.background_terrain else wall.team, wall.hp, first, endpoints.size()))
	return [active, endpoints, wall_data]

var player_dash_time := 0.0
var largest_player_hit := 0.0

func advance(delta: float, barriers: BarrierSystem, bodies: PackedVector2Array, stress: bool, units := PackedVector4Array(), bounds := Rect2(-180, -180, 2280, 1440), visible := Rect2(0, 0, 1920, 1080), body_radii := PackedFloat32Array(), shield: PlayerShield = null, previous_player := Vector2.ZERO, retarget := Callable(), body_ids := PackedInt64Array(), defensive_contributions := PackedInt32Array(), boss_guard: RefCounted = null, boss_previous := Vector2.ZERO, boss_center := Vector2.ZERO, arrow_field := Rect2()) -> Vector2:
	var packet := _wall_packet(barriers)
	var active: Array[BarrierSystem.Wall] = packet[0]
	var endpoints: PackedVector4Array = packet[1]
	var wall_data: PackedVector4Array = packet[2]
	var moving_shield := PackedVector4Array()
	if shield != null and shield.is_protecting():
		if barriers.mana[0] <= 0.0:
			shield.deplete(bodies[0])
		else:
			moving_shield.append(Vector4(previous_player.x, previous_player.y, bodies[0].x, bodies[0].y))
			moving_shield.append(Vector4(PlayerShield.RADIUS, barriers.mana[0], 0.0, 0.0))
	var boss_sweep := PackedVector4Array()
	if boss_guard != null and boss_guard.shield.active:
		boss_sweep.append(Vector4(boss_previous.x,boss_previous.y,boss_center.x,boss_center.y))
		boss_sweep.append(Vector4(boss_guard.shield.radius,boss_guard.mana,0,0))
	_update_guidance(barriers.clock, retarget)
	_simulation.set_arrow_field(arrow_field)
	var results := _simulation.advance(delta, bodies, endpoints, wall_data, BarrierSystem.HALF_WIDTH, visible if stress else bounds, units, not stress, body_radii, moving_shield, _guidance_points, _retargets, body_ids, defensive_contributions, player_dash_time, boss_sweep)
	player_dash_time = 0.0
	largest_player_hit = _simulation.get_largest_player_hit()
	if not moving_shield.is_empty():
		barriers.mana[0] = results[-3 if not boss_sweep.is_empty() else -2]
		if barriers.mana[0] <= 0.0:
			shield.deplete(bodies[0])
	if not boss_sweep.is_empty():
		boss_guard.resolve_mana(results[-2],barriers.clock,boss_center)
	impacts = _simulation.get_impacts() if not stress else PackedFloat32Array()
	chain_hits = _simulation.get_chain_hits() if not stress else PackedVector4Array()
	if not stress:
		player_damage_by_body = _simulation.get_player_damage()
		arcane_direct_damage = _simulation.get_arcane_direct_damage()
		shell_hits = _simulation.get_shell_hits()
		shell_profiles = _simulation.get_shell_profiles()
		chain_velocities = _simulation.get_chain_velocities()
		chain_trails = _simulation.get_chain_trails()
		chain_arrivals = _simulation.get_chain_arrivals()
	army_participation = _simulation.get_army_participation() if not stress else 0
	var hit_count := bodies.size() if not units.is_empty() else 2
	damage_by_body = results.slice(0, hit_count)
	absorbed = results[-1]
	for i in active.size():
		if active[i].squad_ward and active[i].team == 0:
			absorbed -= active[i].hp - maxf(0.0, results[hit_count + i])
		if active[i].undead_ward and results[hit_count + i] < active[i].hp:
			army_participation |= 1 << ArmyFormation.MAGE
		active[i].hp = results[hit_count + i]
		if not stress and not active[i].terrain and active[i].hp <= 0.0:
			barriers.record_break(active[i], impacts)
		active[i].marked_absorbed = results[hit_count + active.size() + i]
	if absorbed <= CombatTarget.HP_EPSILON:
		absorbed = 0.0
	if stress:
		_simulation.replenish_stress(visible)
	count = _simulation.get_count()
	_sync_render_instances()
	return Vector2(results[0], results[1] if hit_count > 1 else 0.0)

func _sync_render_instances() -> void:
	# Read visibility before any capacity resize can reset the mesh property.
	if count == 0 and _mesh.visible_instance_count > 0:
		_simulation.release_render_buffer_pool()
	if use_compact_render_capacity:
		var target:=mini(CAPACITY,maxi(RENDER_BLOCK,ceili(float(count+RENDER_SLACK)/RENDER_BLOCK)*RENDER_BLOCK))
		if count>_capacity:
			_capacity=target
			_mesh.instance_count=_capacity
			render_capacity_resizes+=1
			_capacity_low_ticks=0
		elif _capacity-target>=RENDER_SHRINK_GAP:
			_capacity_low_ticks+=1
			if _capacity_low_ticks>=RENDER_SHRINK_TICKS:
				_capacity=target
				_mesh.instance_count=_capacity
				render_capacity_resizes+=1
				_capacity_low_ticks=0
		else:
			_capacity_low_ticks=0
	elif count > _capacity:
		while _capacity < count:
			_capacity = mini(CAPACITY, _capacity * 2)
			if _capacity == CAPACITY:
				break
		_mesh.instance_count = _capacity
		render_capacity_resizes+=1
	if count > 0:
		var buffers := _simulation.render_buffers(_capacity)
		_mesh.set_buffer_interpolated(buffers[0], buffers[1])
	_mesh.visible_instance_count = count

static func _make_bullet_atlas() -> ImageTexture:
	const SIZE := 64
	var image := Image.create_empty(SIZE * 10, SIZE, false, Image.FORMAT_RGBA8)
	const CORE := 7.0 / DISPLAY_DIAMETER
	for y in SIZE:
		for x in SIZE:
			var uv := (Vector2(x, y) - Vector2.ONE) / float(SIZE - 2)
			var distance := (uv * 2.0 - Vector2.ONE).length()
			image.set_pixel(x, y, Color(1, 1, 1, 1.0 - smoothstep(CORE, 1.0, distance)))
			var local := uv - Vector2(0.63, 0.5)
			var glow := 1.0 - smoothstep(0.62, 1.0, (local / Vector2(0.31, 0.34)).length())
			var head := 1.0 - smoothstep(0.42, 1.0, (local / Vector2(0.22, 0.23)).length())
			var tail_width := lerpf(0.025, 0.22, smoothstep(0.03, 0.65, uv.x))
			var tail := smoothstep(0.03, 0.44, uv.x) * (1.0 - smoothstep(0.63, 0.84, uv.x))
			tail *= 1.0 - smoothstep(0.0, tail_width, absf(local.y))
			var white := maxf(head, tail * 0.35)
			var ink := Color("#9d66ff").lerp(Color.WHITE, white)
			image.set_pixel(x + SIZE, y, Color(ink, maxf(head, maxf(tail * 0.83, glow * 0.46))))
			# Boss glyphs: white core, tinted rim, dark outline. Physical radius is unchanged.
			for shape in 2:
				var q := uv * 2.0 - Vector2.ONE
				var d := q.length() if shape == 0 else absf(q.x) + absf(q.y)
				var opacity := 1.0 - smoothstep(0.90, 1.0, d)
				var band := 1.0 - smoothstep(0.72, 0.88, d)
				var core := 1.0 - smoothstep(0.28, 0.44, d)
				image.set_pixel(x + SIZE * (6 + shape), y, Color(core, band, 0.0, opacity))
			image.set_pixel(x + SIZE * 8, y, _arrow_pixel(uv, Color("#82c9ae")))
			image.set_pixel(x + SIZE * 9, y, _arrow_pixel(uv, Color("#d98278")))
			for rank in range(1, 5):
				image.set_pixel(x + SIZE * (rank + 1), y, _shell_pixel(uv, rank))
	return ImageTexture.create_from_image(image)

# Generated once with the existing atlas: no per-arrow image work.
# Tip at x=.94, the physics point; muted trail behind the physical shaft.
static func _arrow_pixel(uv: Vector2, feather: Color) -> Color:
	var x:=uv.x
	var y:=absf(uv.y-0.5)
	var wake:=smoothstep(0.02,0.27,x)*(1.0-smoothstep(0.31,0.48,x))
	var ink:=Color(feather,wake*(1.0-smoothstep(0.025,0.10,y))*0.28)
	var fletch_width:=0.28*(1.0-smoothstep(0.33,0.49,x))
	var fletch:=smoothstep(0.24,0.29,x)*(1.0-smoothstep(0.46,0.50,x))*(1.0-smoothstep(fletch_width,fletch_width+0.035,y))
	ink=ink.blend(Color(feather.darkened(0.38),fletch))
	var vane:=smoothstep(0.29,0.33,x)*(1.0-smoothstep(0.41,0.46,x))*(1.0-smoothstep(fletch_width*0.62,fletch_width*0.62+0.035,y))
	ink=ink.blend(Color(feather,vane))
	var shaft:=smoothstep(0.28,0.32,x)*(1.0-smoothstep(0.80,0.85,x))*(1.0-smoothstep(0.075,0.13,y))
	ink=ink.blend(Color("#513b2c",shaft))
	ink=ink.blend(Color("#c5a475",shaft*(1.0-smoothstep(0.025,0.067,absf(uv.y-0.465)))))
	var head_width:=0.29*clampf((0.94-x)/0.22,0.0,1.0)
	var head:=smoothstep(0.70,0.74,x)*(1.0-smoothstep(0.92,0.945,x))*(1.0-smoothstep(head_width,head_width+0.035,y))
	ink=ink.blend(Color("#35414b",head))
	var steel:=smoothstep(0.735,0.77,x)*(1.0-smoothstep(0.91,0.935,x))*(1.0-smoothstep(head_width*0.72,head_width*0.72+0.03,y))
	ink=ink.blend(Color("#e5e7e1" if uv.y<0.5 else "#9eaeb8",steel))
	return ink

static func _shell_pixel(uv: Vector2, rank: int) -> Color:
	var tail := smoothstep(0.015, 0.56, uv.x) * (1.0 - smoothstep(0.63, 0.92, uv.x))
	var tail_width := lerpf(0.016, 0.17, smoothstep(0.04, 0.66, uv.x))
	tail *= 1.0 - smoothstep(tail_width * 0.20, tail_width, absf(uv.y - 0.5))
	match rank:
		1:
			var gold := Color("#ffb853")
			return Color(gold, tail * 0.78).blend(_shell_crystal(uv, Vector2(0.64, 0.5), Vector2(0.27, 0.34), gold))
		2:
			var ember := Color("#ff682b")
			var ink := Color(ember, tail * 0.78)
			var wake := _shell_crystal(uv, Vector2(0.38, 0.24), Vector2(0.19, 0.11), Color("#ff984d"))
			var lower := _shell_crystal(uv, Vector2(0.37, 0.76), Vector2(0.22, 0.11), Color("#ff984d"))
			var crystal := _shell_crystal(uv, Vector2(0.64, 0.5), Vector2(0.30, 0.40), ember)
			if crystal.a > 0.8:
				var crack := absf(uv.x - 0.61 - (uv.y - 0.5) * 0.42 + absf(uv.y - 0.46) * 0.62)
				crystal = crystal.lerp(Color("#9f281a"), (1.0 - smoothstep(0.020, 0.043, crack)) * 0.76)
			return ink.blend(wake).blend(lower).blend(crystal)
		3:
			var origin := Vector2(0.62, 0.5)
			var orbit_uv := (uv - origin).rotated(-0.46) / Vector2(0.33, 0.41)
			var orbit := 1.0 - smoothstep(0.09, 0.25, absf(orbit_uv.length() - 0.80))
			var far := Color("#903aff", orbit * (0.60 + smoothstep(-0.35, 0.32, orbit_uv.y) * 0.36))
			var ribbon := Color("#e7a0ff", orbit * smoothstep(-0.08, 0.64, orbit_uv.x) * 0.95)
			var core_uv := (uv - origin) / Vector2(0.20, 0.24)
			var core := Color("#fff3ff", 1.0 - smoothstep(0.51, 1.0, core_uv.length()))
			return Color("#aa65f8", tail * 0.72).blend(far).blend(ribbon).blend(core)
		_:
			var main := _shell_crystal(uv, Vector2(0.71, 0.43), Vector2(0.24, 0.35), Color("#ffd485"))
			var second := _shell_crystal(uv, Vector2(0.32, 0.59), Vector2(0.18, 0.23), Color("#bc79ff"))
			var orbit_uv := (uv - Vector2(0.55, 0.50)).rotated(0.23) / Vector2(0.37, 0.36)
			var rim := 1.0 - smoothstep(0.045, 0.18, absf(orbit_uv.length() - 0.87))
			var ink := Color("#c687ff", rim * (0.24 + maxf(0.0, orbit_uv.y) * 0.63))
			var wake := Color("#e0a5ff", tail * 0.62)
			return wake.blend(ink).blend(second).blend(main)

static func _shell_crystal(uv: Vector2, center: Vector2, size: Vector2, ink: Color) -> Color:
	var local := (uv - center) / size
	var diamond := absf(local.x) * 0.83 + absf(local.y)
	var opaque := 1.0 - smoothstep(0.82, 1.04, diamond)
	var inner := (1.0 - smoothstep(0.24, 0.91, diamond)) * (0.68 + 0.32 * (1.0 - smoothstep(-0.45, 0.28, local.y)))
	return Color(ink.lerp(Color("#fff9ef"), inner), opaque)
