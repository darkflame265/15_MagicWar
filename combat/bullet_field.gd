class_name BulletField
extends Node2D

const CAPACITY := 24000
const DISPLAY_DIAMETER := 10.5
const BULLET_SHADER := preload("res://combat/bullet_atlas.gdshader")

static var _bullet_atlas: Texture2D
static var _bullet_material: ShaderMaterial

var count := 0
var damage_by_body := PackedFloat32Array()
var player_damage_by_body := PackedFloat32Array()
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
var _capacity := 512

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
	if _bullet_atlas == null:
		_bullet_atlas = _make_bullet_atlas()
		_bullet_material = ShaderMaterial.new()
		_bullet_material.shader = BULLET_SHADER
	instance.texture = _bullet_atlas
	instance.material = _bullet_material
	instance.multimesh = _mesh
	add_child(instance)

func clear() -> void:
	_simulation.clear()
	_guided_targets.clear()
	_guided_until.clear()
	_guidance_points.clear()
	_retargets.clear()
	count = 0
	damage_by_body.clear()
	player_damage_by_body.clear()
	impacts.clear()
	chain_hits.clear()
	chain_velocities.clear()
	chain_trails.clear()
	chain_arrivals.clear()
	absorbed = 0.0
	_mesh.visible_instance_count = 0

func spawn(position: Vector2, velocity: Vector2, team: int, power: float, life: float, kind: int = 0, player_owned := false) -> void:
	_simulation.spawn(position, velocity, team, power, life, kind, 0, false, 0, player_owned)

func spawn_guided(position: Vector2, velocity: Vector2, team: int, power: float, life: float,
		kind: int, target: CombatTarget, clock: float, retarget := false, excluded_body := 0, player_owned := false) -> void:
	var id := _register_guidance(target, clock + life)
	_simulation.spawn(position, velocity, team, power, life, kind, id, retarget, excluded_body, player_owned)

func add_player_hit(index: int, damage: float) -> void:
	damage_by_body[index] += damage
	if index < player_damage_by_body.size():
		player_damage_by_body[index] += damage

static func player_loss(actual_loss: float, hit_total: float, player_hit: float) -> float:
	# The shared damage batch has no hit order after support absorbs part of it.
	return actual_loss * clampf(player_hit / hit_total, 0.0, 1.0) if hit_total > 0.0 else 0.0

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
			_guidance_points[id] = target.position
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
		_guidance_points[id] = target.position
		_retargets[serial] = [id, life]


func incoming_direction(center: Vector2, team: int) -> Vector2:
	return _simulation.incoming_direction(center, team)

func advance(delta: float, barriers: BarrierSystem, bodies: PackedVector2Array, stress: bool, units := PackedVector4Array(), bounds := Rect2(-180, -180, 2280, 1440), visible := Rect2(0, 0, 1920, 1080), body_radii := PackedFloat32Array(), shield: PlayerShield = null, previous_player := Vector2.ZERO, retarget := Callable(), body_ids := PackedInt64Array()) -> Vector2:
	var active: Array[BarrierSystem.Wall] = []
	var endpoints := PackedVector4Array()
	var wall_data := PackedVector4Array()
	for wall in barriers.walls:
		if wall.hp > 0.0 and wall.deploy_at <= barriers.clock:
			active.append(wall)
			var first := endpoints.size()
			for i in range(1, wall.points.size()):
				var a := wall.points[i - 1]
				var b := wall.points[i]
				endpoints.append(Vector4(a.x, a.y, b.x, b.y))
			wall_data.append(Vector4(wall.team, wall.hp, first, endpoints.size()))
	var moving_shield := PackedVector4Array()
	if shield != null and shield.active:
		if barriers.mana[0] <= 0.0:
			shield.deplete(bodies[0])
		else:
			moving_shield.append(Vector4(previous_player.x, previous_player.y, bodies[0].x, bodies[0].y))
			moving_shield.append(Vector4(PlayerShield.RADIUS, barriers.mana[0], 0.0, 0.0))
	_update_guidance(barriers.clock, retarget)
	var results := _simulation.advance(delta, bodies, endpoints, wall_data, BarrierSystem.HALF_WIDTH, visible if stress else bounds, units, not stress, body_radii, moving_shield, _guidance_points, _retargets, body_ids)
	if not moving_shield.is_empty():
		barriers.mana[0] = results[-2]
		if barriers.mana[0] <= 0.0:
			shield.deplete(bodies[0])
	impacts = _simulation.get_impacts() if not stress else PackedFloat32Array()
	chain_hits = _simulation.get_chain_hits() if not stress else PackedVector4Array()
	if not stress:
		player_damage_by_body = _simulation.get_player_damage()
		chain_velocities = _simulation.get_chain_velocities()
		chain_trails = _simulation.get_chain_trails()
		chain_arrivals = _simulation.get_chain_arrivals()
	var hit_count := bodies.size() if not units.is_empty() else 2
	damage_by_body = results.slice(0, hit_count)
	absorbed = results[-1]
	for i in active.size():
		if active[i].squad_ward and active[i].team == 0:
			absorbed -= active[i].hp - maxf(0.0, results[hit_count + i])
		active[i].hp = results[hit_count + i]
		if not stress and not active[i].terrain and active[i].hp <= 0.0:
			barriers.record_break(active[i], impacts)
		active[i].marked_absorbed = results[hit_count + active.size() + i]
	if stress:
		_simulation.replenish_stress(visible)
	count = _simulation.get_count()
	if count > _capacity:
		_capacity = CAPACITY if count > 4096 else 4096
		_mesh.instance_count = _capacity
	if count > 0:
		var buffers := _simulation.render_buffers(_capacity)
		_mesh.set_buffer_interpolated(buffers[0], buffers[1])
	_mesh.visible_instance_count = count
	return Vector2(results[0], results[1] if hit_count > 1 else 0.0)

static func _make_bullet_atlas() -> ImageTexture:
	const SIZE := 64
	var image := Image.create_empty(SIZE * 2, SIZE, false, Image.FORMAT_RGBA8)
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
	return ImageTexture.create_from_image(image)
