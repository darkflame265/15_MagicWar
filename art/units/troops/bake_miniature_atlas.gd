extends SceneTree

# Run in graphical mode, then convert the staging PNG as described in art/style_guide.md.
const STAGING_PNG := "res://.godot/miniature_atlas.png"
const CELL := Vector2i(56, 40)
const ANCHOR := Vector2i(23, 20)
const COLUMNS := 6
const ROWS := 16
const SCALE := 2
const SHIELD_BODY := Vector2(28, 19)
const ARCHER_BODY := Vector2(27, 18)
const MAGE_BODY := Vector2(28, 19)
const CLERIC_BODY := Vector2(28, 18)
const SHIELD_SCALE := Vector2(36, 24) / SHIELD_BODY
const ARCHER_SCALE := Vector2(32, 21) / ARCHER_BODY
const MAGE_SCALE := Vector2(33, 22) / MAGE_BODY
const CLERIC_SCALE := Vector2(32, 22) / CLERIC_BODY
const OUTLINE := Color("#101923")
const HELMET := Color("#aebfc4")
const LEATHER := Color("#5b4438")
const SHIELD_RIM := Color("#d4b883")

class AtlasCanvas extends Node2D:
	func _draw() -> void:
		for row in ROWS:
			for column in COLUMNS:
				var anchor := Vector2(Vector2i(column, row) * CELL + ANCHOR)
				var ink := BattalionBattle.ALLY_COLOR if column < 3 else BattalionBattle.ENEMY_COLOR
				var stride := float(column % 3 - 1) * 2.7
				var body_scale := ARCHER_SCALE
				if row < 2:
					body_scale = SHIELD_SCALE
				elif row >= 14:
					body_scale = MAGE_SCALE if row == 14 else CLERIC_SCALE
				draw_set_transform(anchor, 0.0, body_scale)
				if row >= 14:
					_draw_robe(ink, stride, row == 15)
				else:
					_draw_body(ink, stride, row < 2)
					if row < 2:
						_draw_shield(ink, row == 1)
					else:
						_draw_bow(ink, (row - 2) % 6, row >= 8)
		draw_set_transform(Vector2.ZERO)

	func _draw_body(ink: Color, stride: float, shield_bearer: bool) -> void:
		var half := (SHIELD_BODY if shield_bearer else ARCHER_BODY) * 0.5
		draw_circle(Vector2(-1, 2), 10.5, Color("#090e186e"), true, -1.0, true)
		for side in [-1.0, 1.0]:
			var foot := Vector2(-half.x + 2.0 + stride * side, side * 5.0)
			draw_line(Vector2(-6, side * 4.0), foot, OUTLINE, 4.0, true)
			draw_circle(foot, 2.0, LEATHER, true, -1.0, true)
		draw_colored_polygon(PackedVector2Array([Vector2(-11, -half.y + 2), Vector2(1, -half.y),
			Vector2(8, -6), Vector2(8, 6), Vector2(1, half.y), Vector2(-11, half.y - 2)]), OUTLINE)
		draw_colored_polygon(PackedVector2Array([Vector2(-10, -half.y + 3), Vector2(1, -half.y + 1.5),
			Vector2(6, -4), Vector2(7, 4), Vector2(1, half.y - 1.5), Vector2(-10, half.y - 3)]), ink.darkened(0.15))
		draw_line(Vector2(-9, 0), Vector2(0, 1.5), ink.darkened(0.36), 1.7, true)
		var head := Vector2(half.x - 5.5, 0)
		if shield_bearer:
			draw_line(Vector2(1, -half.y + 1.5), Vector2(1, half.y - 1.5), HELMET.darkened(0.26), 3.0, true)
			for side in [-1.0, 1.0]:
				draw_line(Vector2(-2, side * 6.5), Vector2(2, side * 7.0), HELMET, 2.4, true)
			draw_circle(head, 5.5, OUTLINE, true, -1.0, true)
			draw_circle(head + Vector2(-0.7, 0), 4.4, HELMET, true, -1.0, true)
			draw_line(head + Vector2(-2, -2.5), head + Vector2(-2, 2.5), HELMET.lightened(0.28), 1.0, true)
		else:
			draw_circle(head, 5.5, OUTLINE, true, -1.0, true)
			draw_circle(head - Vector2(0.9, 0.5), 4.5, ink.darkened(0.40), true, -1.0, true)
			draw_line(head + Vector2(-2.5, -3.0), head + Vector2(1.0, -2.5), ink.lightened(0.22), 1.5, true)
			draw_circle(head + Vector2(2, 0), 2.1, Color("#e0ba93"), true, -1.0, true)

	func _draw_shield(ink: Color, braced: bool) -> void:
		var shield := Vector2(14.0 - (4.0 if braced else 0.0), 0.0)
		var rim := SHIELD_RIM.lerp(Color.WHITE, 0.7) if braced else SHIELD_RIM
		draw_colored_polygon(PackedVector2Array([shield + Vector2(-4, -11), shield + Vector2(5, -10),
			shield + Vector2(7, 0), shield + Vector2(5, 10), shield + Vector2(-4, 11)]), OUTLINE)
		draw_colored_polygon(PackedVector2Array([shield + Vector2(-2, -9), shield + Vector2(4, -8),
			shield + Vector2(5.5, 0), shield + Vector2(4, 8), shield + Vector2(-2, 9)]), ink.darkened(0.12))
		draw_line(shield + Vector2(4, -8), shield + Vector2(4, 8), rim, 1.8, true)
		draw_circle(shield + Vector2(1, 0), 1.5, rim, true, -1.0, true)

	func _draw_robe(ink: Color, stride: float, cleric: bool) -> void:
		var half := (CLERIC_BODY if cleric else MAGE_BODY) * 0.5
		var vestment := Color("#dfc89a").lerp(ink, 0.28) if cleric else ink.darkened(0.15)
		var trim := Color("#f9e6ad") if cleric else Color("#d9a9ff")
		draw_circle(Vector2(-1, 2), 10.5, Color("#090e186e"), true, -1.0, true)
		draw_colored_polygon(PackedVector2Array([Vector2(-half.x + stride * 0.6, -half.y),
			Vector2(3, -half.y + 2.0), Vector2(8, -4), Vector2(8, 4), Vector2(3, half.y - 2.0),
			Vector2(-half.x - stride * 0.6, half.y), Vector2(-half.x + 2.0, 0)]), OUTLINE)
		draw_colored_polygon(PackedVector2Array([Vector2(-half.x + 1.5 + stride * 0.6, -half.y + 1.5),
			Vector2(3, -half.y + 3.5), Vector2(6, 0), Vector2(3, half.y - 3.5),
			Vector2(-half.x + 1.5 - stride * 0.6, half.y - 1.5), Vector2(-half.x + 3.5, 0)]), vestment)
		draw_line(Vector2(-10, -3), Vector2(5, -2), ink.darkened(0.22), 2.2, true)
		draw_line(Vector2(-9, 4), Vector2(4, 3), trim, 1.2, true)
		var head := Vector2(half.x - 5.5, 0)
		draw_circle(head, 5.5, OUTLINE, true, -1.0, true)
		if cleric:
			draw_circle(head + Vector2(-0.4, 0), 4.4, vestment, true, -1.0, true)
			draw_line(head + Vector2(-1.6, -3.1), head + Vector2(-1.6, 3.1), trim, 1.4, true)
		else:
			draw_colored_polygon(PackedVector2Array([head + Vector2(-7, 0), head + Vector2(0, -4.3),
				head + Vector2(4.5, -1), head + Vector2(4.5, 1), head + Vector2(0, 4.3)]), ink.darkened(0.35))
			draw_line(head + Vector2(-4, 0), head + Vector2(1, -2.5), trim, 1.2, true)

	func _draw_bow(ink: Color, pose: int, powered: bool) -> void:
		var pull := float(pose) / 3.0 if pose <= 3 else 0.0
		var recoil := float(pose - 3) * 0.5 if pose >= 4 else 0.0
		var bow := Vector2(8.0 - recoil * 4.0, 0.0)
		var shoulder := Vector2(4, 4)
		draw_line(shoulder, bow + Vector2.RIGHT * 10.0, OUTLINE, 3.6, true)
		draw_line(shoulder, bow + Vector2.RIGHT * 9.0, ink.darkened(0.16), 1.8, true)
		var bow_ink: Color = SupportStatus.COLORS[SupportStatus.Skill.POWER] if powered else Color("#e2bb82")
		draw_arc(bow, 11.0, -1.0, 1.0, 12, bow_ink, 2.6, true)
		var string := bow + Vector2.RIGHT * (6.0 - pull * 11.0)
		draw_polyline(PackedVector2Array([bow + Vector2.from_angle(-1.0) * 11, string,
			bow + Vector2.from_angle(1.0) * 11]), Color("#f7edcf"), 1.2, true)
		if pose >= 1 and pose <= 3:
			draw_line(string, bow + Vector2.RIGHT * 17.0, Color.WHITE, 1.6, true)

func _initialize() -> void:
	call_deferred("_bake")

func _bake() -> void:
	var viewport := SubViewport.new()
	viewport.size = CELL * Vector2i(COLUMNS, ROWS) * SCALE
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	root.add_child(viewport)
	var canvas := AtlasCanvas.new()
	canvas.scale = Vector2.ONE * SCALE
	viewport.add_child(canvas)
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.0 and pixel.a < 1.0:
				image.set_pixel(x, y, Color(pixel.r / pixel.a, pixel.g / pixel.a, pixel.b / pixel.a, pixel.a))
	var path := OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else STAGING_PNG
	if path.get_extension().to_lower() != "png":
		push_error("The baker writes a staging PNG. Use the WebP converter for the game atlas.")
		quit(ERR_INVALID_PARAMETER)
		return
	var result := image.save_png(path)
	print("Miniature atlas saved to ", path, " (", image.get_size(), ")")
	quit(result)
