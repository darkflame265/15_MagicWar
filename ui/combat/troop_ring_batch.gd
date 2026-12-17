extends RefCounted

const ContactShadow := preload("res://ui/combat/contact_shadow.gd")
const TEXTURE_SIZE := 128
const REFERENCE_RADIUS := 18.0
const PAD := 3.0

var _layers: Dictionary[int, MultiMesh] = {}
var _textures: Array[Texture2D] = []
var _quad: QuadMesh

func prepare() -> void:
	if not _textures.is_empty():
		return
	_textures = [_make_texture(true), _make_texture(false)]
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE * 2.0 * (REFERENCE_RADIUS + PAD)

func native_assets() -> Array[RID]:
	prepare()
	return [_quad.get_rid(),_textures[0].get_rid(),_textures[1].get_rid()]

func draw(canvas: CanvasItem, layer: int, soldiers: Array[BattalionBattle.Soldier], points: PackedVector2Array) -> void:
	for team in 2:
		var buffer := PackedFloat32Array()
		buffer.resize(soldiers.size() * 8)
		var count := 0
		for index in soldiers.size():
			var unit := soldiers[index]
			if unit.team != team or unit.hp <= 0.0 or (not unit.active and unit.undead):
				continue
			var point := points[index] + Vector2.DOWN * TroopPose.team_ring_foot_offset(unit, unit.field_role)
			var scale := (unit.hit_radius + 1.5) / REFERENCE_RADIUS
			var base := count * 8
			buffer[base] = scale
			buffer[base + 3] = point.x
			buffer[base + 5] = scale * TroopPose.RING_FLATTEN
			buffer[base + 7] = point.y
			count += 1
		if count == 0:
			continue
		var key := layer * 2 + team
		if not _layers.has(key):
			var mesh := MultiMesh.new()
			mesh.transform_format = MultiMesh.TRANSFORM_2D
			mesh.mesh = _quad
			_layers[key] = mesh
		var mesh := _layers[key]
		if mesh.instance_count < count:
			var capacity := maxi(16, mesh.instance_count)
			while capacity < count:
				capacity *= 2
			mesh.instance_count = capacity
		buffer.resize(mesh.instance_count * 8)
		mesh.buffer = buffer
		mesh.visible_instance_count = count
		canvas.draw_multimesh(mesh, _textures[team])

func _make_texture(allied: bool) -> Texture2D:
	return ImageTexture.create_from_image(_ring_image(allied))

static func _ring_image(allied: bool) -> Image:
	var pixels := Image.create_empty(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	var color := TroopPose.ALLY_FOOT_RING if allied else TroopPose.ENEMY_FOOT_RING
	var pixel_size := 2.0 * (REFERENCE_RADIUS + PAD) / TEXTURE_SIZE
	for y in TEXTURE_SIZE:
		for x in TEXTURE_SIZE:
			var sample := (Vector2(x, y) + Vector2.ONE * (0.5 - TEXTURE_SIZE * 0.5)) * pixel_size
			var local := sample / (ContactShadow.TROOP_SCALE * REFERENCE_RADIUS)
			var shade := ContactShadow.coverage(local.length_squared())
			if shade > 0.0:
				pixels.set_pixel(x,y,Color(ContactShadow.INK,shade*ContactShadow.TROOP_ALPHA))
				continue
			var radial := absf(sample.length() - REFERENCE_RADIUS)
			var edge := radial - 1.3
			if not allied:
				edge = maxf(edge, absf(sample.x) * sin(TroopPose.ENEMY_RING_GAP) - absf(sample.y) * cos(TroopPose.ENEMY_RING_GAP))
			var opacity := 1.0 - smoothstep(-pixel_size, pixel_size, edge)
			pixels.set_pixel(x, y, Color(color, color.a * opacity))
	return pixels
