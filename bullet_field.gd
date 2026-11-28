class_name BulletField
extends Node2D

const CAPACITY := 24000
const DISPLAY_DIAMETER := 10.5

var count := 0
var damage_by_body := PackedFloat32Array()
var absorbed := 0.0
var impacts := PackedFloat32Array()
var _simulation := BulletSimulation.new()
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
	instance.texture = _circle_texture()
	instance.multimesh = _mesh
	add_child(instance)

func clear() -> void:
	_simulation.clear()
	count = 0
	damage_by_body.clear()
	impacts.clear()
	absorbed = 0.0
	_mesh.visible_instance_count = 0

func spawn(position: Vector2, velocity: Vector2, team: int, power: float, life: float, troop_multiplier: float = 1.0, boss_multiplier: float = 1.0, kind: int = 0) -> void:
	_simulation.spawn(position, velocity, team, power, life, troop_multiplier, boss_multiplier, kind)

func incoming_direction(center: Vector2, team: int) -> Vector2:
	return _simulation.incoming_direction(center, team)

func advance(delta: float, barriers: BarrierSystem, bodies: PackedVector2Array, stress: bool, units := PackedVector4Array(), bounds := Rect2(-180, -180, 2280, 1440), visible := Rect2(0, 0, 1920, 1080), boss_body: int = -1) -> Vector2:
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
	var results := _simulation.advance(delta, bodies, endpoints, wall_data, BarrierSystem.HALF_WIDTH, visible if stress else bounds, units, boss_body, not stress)
	impacts = _simulation.get_impacts() if not stress else PackedFloat32Array()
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

func _circle_texture() -> ImageTexture:
	const SIZE := 32
	const EDGE_RADIUS := SIZE * 0.5
	const CORE_RADIUS := EDGE_RADIUS * (7.0 / DISPLAY_DIAMETER)
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var center := Vector2.ONE * ((SIZE - 1) * 0.5)
	for y in SIZE:
		for x in SIZE:
			var distance := Vector2(x, y).distance_to(center)
			var alpha := 1.0 - smoothstep(CORE_RADIUS, EDGE_RADIUS, distance)
			image.set_pixel(x, y, Color(1, 1, 1, alpha))
	return ImageTexture.create_from_image(image)