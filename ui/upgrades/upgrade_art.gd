class_name UpgradeArt
extends RefCounted

const ICON_ATLAS := preload("res://ui/upgrades/upgrade_icons.webp")
const BEAM_ICON_ATLAS := preload("res://ui/upgrades/arcane_beam_icons.webp")
const ICON_CELL := 160.0
const HEADER_ICON := Vector2(0, 0)
const WEAPON_TAB_ICON := Vector2(1, 0)
const SKILL_TAB_ICON := Vector2(2, 0)
const POINTS_ICON := Vector2(0, 1)
const ARCANE_BASE_ICON := Vector2(1, 1)
const ARCANE_TIER_ICONS := [Vector2(2, 1), Vector2(0, 2), Vector2(1, 2), Vector2(2, 2)]

static var _halo_texture: GradientTexture2D

static func bevel(rect: Rect2, cut: float) -> PackedVector2Array:
	var a := rect.position
	var b := rect.end
	return PackedVector2Array([a + Vector2(cut, 0), Vector2(b.x - cut, a.y),
		Vector2(b.x, a.y + cut), b - Vector2(0, cut), b - Vector2(cut, 0),
		Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut), a + Vector2(0, cut)])

static func plate(canvas: CanvasItem, rect: Rect2, fill: Color, edge: Color, cut := 10.0, glow := false) -> void:
	canvas.draw_colored_polygon(bevel(Rect2(rect.position + Vector2(0, 5), rect.size).grow(3.0), cut + 3.0), Color("#03040b99"))
	var points := bevel(rect, cut)
	var tones := PackedColorArray()
	for point in points:
		var height := clampf((point.y - rect.position.y) / maxf(1.0, rect.size.y), 0.0, 1.0)
		tones.append(fill.lerp(Color(edge, fill.a), 0.18).lerp(fill.darkened(0.34), height))
	canvas.draw_polygon(points, tones)
	points.append(points[0])
	if glow:
		canvas.draw_polyline(points, Color(edge, 0.07), 18.0, true)
		canvas.draw_polyline(points, Color(edge, 0.24), 7.0, true)
	canvas.draw_polyline(points, edge, 1.4, true)
	var rim := bevel(rect.grow(-4.0), maxf(2.0, cut - 3.0))
	rim.append(rim[0])
	canvas.draw_polyline(rim, Color(edge, edge.a * (0.52 if glow else 0.30)), 1.0, true)
	var shine := PackedVector2Array([points[0], points[1], points[2]])
	canvas.draw_polyline(shine, Color(edge.lerp(Color.WHITE, 0.42), edge.a * 0.72), 1.3, true)

static func corners(canvas: CanvasItem, rect: Rect2, edge: Color, span := 11.0) -> void:
	for index in 4:
		var h := 1.0 if index % 2 == 0 else -1.0
		var v := 1.0 if index < 2 else -1.0
		var corner := Vector2(rect.position.x if h > 0 else rect.end.x, rect.position.y if v > 0 else rect.end.y)
		var point := corner + Vector2(h, v) * 5.0
		canvas.draw_polyline(PackedVector2Array([point + Vector2(0.0, v * span), point + Vector2(0.0, 4.0 * v),
			point + Vector2(4.0 * h, 0.0), point + Vector2(h * span, 0.0)]), edge, 1.8, true)
		gem(canvas, point + Vector2(h, v) * 3.0, 2.5, edge)

static func halo(canvas: CanvasItem, center: Vector2, radius: float, ink: Color) -> void:
	if _halo_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.35, 0.75, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.06), Color(1, 1, 1, 0)])
		_halo_texture = GradientTexture2D.new()
		_halo_texture.width = 128
		_halo_texture.height = 128
		_halo_texture.fill = GradientTexture2D.FILL_RADIAL
		_halo_texture.fill_from = Vector2(0.5, 0.5)
		_halo_texture.fill_to = Vector2(1.0, 0.5)
		_halo_texture.gradient = gradient
	canvas.draw_texture_rect(_halo_texture, Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, ink)

static func gem(canvas: CanvasItem, center: Vector2, radius: float, ink: Color) -> void:
	var points := PackedVector2Array([center + Vector2.UP * radius, center + Vector2.RIGHT * radius * 0.68,
		center + Vector2.DOWN * radius, center + Vector2.LEFT * radius * 0.68])
	var tones := PackedColorArray([ink.lightened(0.72), ink, ink.darkened(0.43), ink.lightened(0.29)])
	canvas.draw_polygon(points, tones)

static func _atlas_icon(canvas: CanvasItem, cell: Vector2, center: Vector2, size: float, tint := Color.WHITE, atlas: Texture2D = ICON_ATLAS) -> void:
	var extent := Vector2.ONE * size
	var destination := Rect2(center - extent * 0.5, extent)
	var region := Rect2(cell * ICON_CELL, Vector2.ONE * ICON_CELL)
	canvas.draw_texture_rect_region(atlas, destination, region, tint)

static func header_icon(canvas: CanvasItem, center: Vector2) -> void:
	_atlas_icon(canvas, HEADER_ICON, center, 75.0)

static func tab_icon(canvas: CanvasItem, center: Vector2, tab: int, active: bool) -> void:
	if active:
		halo(canvas, center, 32.0, Color("#8968ff65"))
	var ink := Color.WHITE if active else Color("#c3bdd8")
	if tab == 3:
		for offset in [Vector2(-11, 1), Vector2(11, 1), Vector2(0, -4)]:
			var person: Vector2 = center + offset
			canvas.draw_circle(person - Vector2(0, 4), 4.0, ink, true, -1.0, true)
			canvas.draw_line(person + Vector2(-4, 4), person + Vector2(4, 4), ink, 4.0, true)
	elif tab == 2:
		canvas.draw_circle(center + Vector2(0, -7.0), 6.5, ink, true, -1.0, true)
		canvas.draw_colored_polygon(PackedVector2Array([
			center + Vector2(-13, 12), center + Vector2(-11, 5), center + Vector2(-6, 1),
			center + Vector2(6, 1), center + Vector2(11, 5), center + Vector2(13, 12)]), ink)
	else:
		var cell := WEAPON_TAB_ICON if tab == 0 else SKILL_TAB_ICON
		_atlas_icon(canvas, cell, center, 41.0, ink)

static func points_crystal(canvas: CanvasItem, center: Vector2) -> void:
	_atlas_icon(canvas, POINTS_ICON, center, 52.0)

static func bolt(canvas: CanvasItem, from: Vector2, to: Vector2, ink: Color, width: float = 5.0) -> void:
	var axis := from.direction_to(to)
	var side := axis.orthogonal() * width
	var root := from.lerp(to, 0.65)
	var spear := PackedVector2Array([from, root - side, to, root + side])
	canvas.draw_polygon(spear, PackedColorArray([Color(ink, 0.03), ink, Color("#faf3ff"), ink]))
	canvas.draw_line(root, to, Color("#fbf0ff"), maxf(1.0, width * 0.42), true)

static func sigil(canvas: CanvasItem, center: Vector2, radius: float, ink: Color, detailed := true) -> void:
	var rings := [1.0, 0.92, 0.76, 0.40] if detailed else [1.0, 0.78]
	for ratio: float in rings:
		canvas.draw_arc(center, radius * ratio, 0.0, TAU, 120 if detailed else 48, ink, 1.5, true)
	for shift in [0.0, PI / 3.0]:
		var triangle := PackedVector2Array()
		for i in 4:
			triangle.append(center + Vector2.from_angle(shift - PI * 0.5 + TAU * i / 3.0) * radius * 0.76)
		canvas.draw_polyline(triangle, ink, 1.4, true)
	if not detailed:
		return
	var marks := PackedVector2Array()
	for i in 36:
		var axis := Vector2.from_angle(TAU * i / 36.0)
		var side := axis.orthogonal()
		marks.append(center + axis * radius * 0.94)
		marks.append(center + axis * radius * 0.98)
		if i % 3 == 0:
			marks.append(center + (axis * 0.965 - side * 0.013) * radius)
			marks.append(center + (axis * 0.965 + side * 0.013) * radius)
	canvas.draw_multiline(marks, ink, 1.4, true)
	for i in 12:
		var angle := i * TAU / 12.0
		var axis := Vector2.from_angle(angle)
		var inner := center + axis * radius * 0.81
		canvas.draw_arc(center, radius * 0.86, angle - 0.15, angle + 0.15, 14, ink, 2.2, true)
		gem(canvas, inner, radius * 0.013, ink)

static func tier_icon(canvas: CanvasItem, center: Vector2, size: float, rank: int, locked: bool) -> void:
	var tint := Color(0.66, 0.68, 0.84, 0.79) if locked else Color.WHITE
	_atlas_icon(canvas, ARCANE_TIER_ICONS[rank - 1], center, size * 1.17, tint)

static func ricochet_icon(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	var first := center + Vector2(-0.55, 0.47) * radius
	var bend := center + Vector2(-0.07, -0.15) * radius
	var last := center + Vector2(0.65, -0.52) * radius
	var tail := center + Vector2(-0.87, -0.30) * radius
	canvas.draw_polyline(PackedVector2Array([tail, first, bend, last]), Color("#965cff78"), 7.0, true)
	canvas.draw_polyline(PackedVector2Array([tail, first, bend, last]), Color("#f7dbff"), 2.0, true)
	gem(canvas, first, radius * 0.25, Color("#f3c4ff"))
	gem(canvas, last, radius * 0.23, Color("#dfb1ff"))

static func tracking_icon(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	var ink := Color("#a4ddff")
	halo(canvas, center, radius * 1.7, Color("#75a6ff62"))
	for i in 4:
		var angle := i * PI * 0.5
		canvas.draw_arc(center, radius * 0.83, angle + 0.16, angle + 1.40, 12, ink, 2.0, true)
		var axis := Vector2.from_angle(angle)
		canvas.draw_line(center + axis * radius * 0.63, center + axis * radius * 1.12, Color("#d9f4ff"), 2.0, true)
	gem(canvas, center, radius * 0.26, Color("#e7f5ff"))

static func shell_icon(canvas: CanvasItem, center: Vector2, radius: float, rank: int, locked: bool) -> void:
	var ink := Color("#ffbc72") if not locked else Color("#9f827b")
	var edge := Color("#b874ed") if rank == ArcaneShell.FINAL else ink
	halo(canvas, center, radius * 1.75, Color(edge, 0.25))
	canvas.draw_arc(center, radius * 0.88, -0.82, 0.82, 14, edge, 2.2, true)
	if rank >= 2:
		canvas.draw_arc(center, radius * 0.78, 2.2, 4.1, 14, Color(edge, 0.83), 1.8, true)
	if rank >= 3:
		canvas.draw_arc(center, radius * 1.04, -0.94, 0.94, 16, Color(edge, 0.76), 1.5, true)
	gem(canvas, center, radius * 0.49, ink)
	if rank == ArcaneShell.FINAL:
		gem(canvas, center + Vector2(-radius * 0.63, radius * 0.56), radius * 0.19, edge)

static func slow_icon(canvas: CanvasItem, center: Vector2, radius: float) -> void:
	var ink := Color("#a8dcff")
	halo(canvas, center, radius * 1.6, Color(ink, 0.23))
	canvas.draw_arc(center, radius * 0.72, -PI * 0.83, PI * 0.83, 20, ink, 2.1, true)
	canvas.draw_polyline(PackedVector2Array([center - Vector2(0, radius * 0.47), center,
		center + Vector2(radius * 0.37, radius * 0.13)]), ink, 2.6, true)
	canvas.draw_line(center - Vector2(radius * 0.73, 0), center - Vector2(radius * 0.98, 0), ink, 2.0, true)

static func projectile_type_icon(canvas: CanvasItem, center: Vector2, size: float, rank: int, locked: bool) -> void:
	var index := rank - 1 if rank > 0 else 4
	var cell := Vector2(index % 3, floori(index / 3.0))
	var tint := Color(0.68, 0.69, 0.81, 0.75) if locked else Color.WHITE
	_atlas_icon(canvas, cell, center, size, tint, BEAM_ICON_ATLAS)

static func ability_icon(canvas: CanvasItem, frame: Rect2, slot: int, ink: Color) -> void:
	var center := frame.get_center()
	var radius := frame.size.x * 0.46
	halo(canvas, center, radius * 1.65, Color(ink, 0.44))
	match slot:
		BattleWeapons.Weapon.LASER:
			var axis := Vector2(0.85, -0.53)
			var along := axis * radius
			portal(canvas, center - along * 0.23, axis, radius * 0.43, Color(ink, 0.80))
			canvas.draw_line(center - along, center + along, Color(ink, 0.31), radius * 0.30, true)
			bolt(canvas, center - along * 1.07, center + along * 1.21, ink, radius * 0.15)
			gem(canvas, center + along * 0.38, radius * 0.13, Color("#dbffff"))
		BattleWeapons.Weapon.VOLLEY:
			_atlas_icon(canvas, ARCANE_BASE_ICON, center, frame.size.x * 1.07)

		BattleWeapons.Weapon.FLAME:
			var origin := center + Vector2(-0.58, 0.53) * radius
			for i in 3:
				var direction := Vector2.from_angle(-0.91 + i * 0.39)
				var reach := radius * (1.72 if i == 1 else 1.42)
				_flame(canvas, origin, direction, reach, ink)
			gem(canvas, origin, radius * 0.12, Color("#ffe8a0"))
		BattleSkillBar.WALL:
			canvas.draw_arc(center, radius * 0.90, 0.0, TAU, 48, Color(ink, 0.54), 3.6, true)
			canvas.draw_arc(center, radius * 0.90, 0.0, TAU, 48, Color("#baffed"), 1.4, true)
			for offset in [Vector2(-0.27, -0.16), Vector2(0.05, -0.33), Vector2(0.37, -0.16), Vector2(0.05, 0.14)]:
				var hex := PackedVector2Array()
				var point: Vector2 = center + offset * radius
				for i in 7:
					hex.append(point + Vector2.from_angle(i * TAU / 6.0 + PI / 6.0) * radius * 0.19)
				canvas.draw_polyline(hex, Color(ink, 0.8), 1.15, true)
			gem(canvas, center, radius * 0.14, Color("#e3fff9"))
		_:
			canvas.draw_set_transform(center, 0.0, Vector2.ONE * frame.size.x / 76.0)
			BattleSkillBar.draw_icon(canvas, Rect2(-38.0, -38.0, 76.0, 76.0), slot)
			canvas.draw_set_transform(Vector2.ZERO)

static func player_stat_icon(canvas: CanvasItem, frame: Rect2, stat: StringName, ink: Color) -> void:
	var center := frame.get_center()
	var radius := minf(frame.size.x, frame.size.y) * 0.45
	halo(canvas, center, radius * 1.45, Color(ink, 0.46))
	if stat == &"mana":
		gem(canvas, center, radius * 0.92, ink)
		var edge := PackedVector2Array([center + Vector2.UP * radius * 0.89,
			center + Vector2(0.59, 0.0) * radius, center + Vector2.DOWN * radius * 0.87,
			center + Vector2(-0.59, 0.0) * radius, center + Vector2.UP * radius * 0.89])
		canvas.draw_polyline(edge, Color(ink.lightened(0.62), 0.78), 1.45, true)
		return

	var outline := PackedVector2Array()
	var shade := PackedColorArray()
	var shape: PackedVector2Array
	if stat == &"health":
		shape = PackedVector2Array([Vector2(0, -0.36), Vector2(-0.25, -0.64), Vector2(-0.55, -0.68),
			Vector2(-0.80, -0.48), Vector2(-0.88, -0.18), Vector2(-0.76, 0.17), Vector2(-0.45, 0.52),
			Vector2(0, 0.91), Vector2(0.45, 0.52), Vector2(0.76, 0.17), Vector2(0.88, -0.18),
			Vector2(0.80, -0.48), Vector2(0.55, -0.68), Vector2(0.25, -0.64)])
	else:
		shape = PackedVector2Array([Vector2(-0.90, -0.57), Vector2(-0.43, -0.41), Vector2(-0.42, -0.70),
			Vector2(0.25, -0.60), Vector2(0.17, 0.07), Vector2(0.33, 0.27), Vector2(0.75, 0.35),
			Vector2(0.91, 0.55), Vector2(0.87, 0.72), Vector2(-0.55, 0.72), Vector2(-0.63, 0.52),
			Vector2(-0.50, 0.03), Vector2(-0.78, -0.12), Vector2(-0.68, -0.17)])
	for point in shape:
		outline.append(center + point * radius)
		shade.append(ink.lerp(ink.lightened(0.72), clampf(0.36 - point.y * 0.72, 0.0, 1.0)))
	canvas.draw_polygon(outline, shade)
	outline.append(outline[0])
	canvas.draw_polyline(outline, Color(ink.lightened(0.63), 0.78), 1.4, true)
	if stat == &"utility":
		canvas.draw_line(center + Vector2(-0.39, 0.49) * radius, center + Vector2(0.73, 0.49) * radius,
			ink.darkened(0.38), 1.5, true)

static func responsive_flight_icon(canvas: CanvasItem, frame: Rect2, ink: Color) -> void:
	var center := frame.get_center()
	var size := frame.size.x
	var boot_size := size * 0.78
	var boot := Rect2(center + Vector2(size * 0.15 - boot_size * 0.5, -boot_size * 0.5), Vector2.ONE * boot_size)
	player_stat_icon(canvas, boot, &"utility", ink)
	for i in 3:
		var y := center.y + (i - 1) * size * 0.13
		var start := center.x - size * (0.47 - i * 0.04)
		canvas.draw_line(Vector2(start, y), Vector2(center.x - size * (0.12 + i * 0.05), y),
			Color(ink, 0.67 + i * 0.12), maxf(1.0, size * 0.031), true)

static func portal(canvas: CanvasItem, center: Vector2, direction: Vector2, radius: float, ink: Color) -> void:
	canvas.draw_set_transform(center, direction.angle(), Vector2(0.50, 1.0))
	canvas.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 28, ink, 2.0, true)
	canvas.draw_arc(Vector2.ZERO, radius * 0.72, 0.0, TAU, 20, Color(ink, 0.57), 1.1, true)
	canvas.draw_set_transform(Vector2.ZERO)

static func _flame(canvas: CanvasItem, origin: Vector2, direction: Vector2, reach: float, ink: Color) -> void:
	var side := direction.orthogonal()
	var points := PackedVector2Array([origin, origin + direction * reach * 0.38 + side * reach * 0.095,
		origin + direction * reach * 0.65 + side * reach * 0.14, origin + direction * reach,
		origin + direction * reach * 0.60 - side * reach * 0.10, origin + direction * reach * 0.23 - side * reach * 0.09])
	canvas.draw_polygon(points, PackedColorArray([Color("#ffb96e"), Color("#ffe8ad"), ink, Color("#f54d46"), Color("#ff8a4d"), ink]))
	canvas.draw_line(origin + direction * reach * 0.20, origin + direction * reach * 0.73, Color("#fff0b4"), 1.35, true)

static func preview(canvas: CanvasItem, box: Rect2, slot: int, ink: Color) -> void:
	preview_backdrop(canvas, box, ink)
	ability_icon(canvas, Rect2(box.get_center() - Vector2(43, 43), Vector2(86, 86)), slot, ink)

static func preview_backdrop(canvas: CanvasItem, box: Rect2, ink: Color) -> void:
	plate(canvas, box, Color("#070d20"), Color(ink, 0.32), 10.0)
	sigil(canvas, box.get_center(), minf(box.size.y * 0.40, 65.0), Color(ink, 0.28), false)
