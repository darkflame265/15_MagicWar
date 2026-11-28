class_name BattleSkillBar
extends RefCounted

const KEY_LABELS := ["1", "2", "3", "RMB", "Q", "E", "F"]
const SPELL_NAMES := ["Shield", "Heal", "Power", "Draw Wall", "Lightning", "Summon Golem", "Blink"]
const DESCRIPTIONS := [
	"Shield yourself and nearby allies.",
	"Restore health to yourself and nearby allies.",
	"Boost your damage and that of nearby allies.",
	"Hold and drag to draw a barrier. Longer walls cost more mana.",
	"Fire a bolt that interrupts enemy casts.",
	"Summon a stone guardian that draws nearby enemy fire.",
	"Hold to aim, release to blink with nearby allies."
]
const COLORS := [Color("#75c8ff"), Color("#ffda85"), Color("#d7adff"), Color("#83fff2"), Color("#ffe17c"), Color("#91e7d4"), Color("#be9afa")]
const SLOT := 86.0
const GAP := 9.0
const WIDTH := SLOT * 7.0 + GAP * 6.0
const FOOTPRINT := 150.0
const WALL := 3
const BRASS := Color("#ae9162")
const ALERT := Color("#ff777b")
const MANA_INK := Color("#72ccff")

const ICONS := preload("res://ui/skill_bar/spell_icon_atlas.png")

static func screen_rect(size: Vector2) -> Rect2:
	return Rect2(Vector2((size.x - WIDTH) * 0.5 - 8.0, size.y - FOOTPRINT), Vector2(WIDTH + 16.0, FOOTPRINT))

func draw(canvas: CanvasItem, font: Font, size: Vector2, cursor: Vector2, support: PackedFloat32Array, spells: BattleSpells, barriers: BarrierSystem, stroke: BarrierStroke, focus_paid: bool, playing: bool) -> void:
	var row := Vector2((size.x - WIDTH) * 0.5, size.y - 112.0)
	var reserve := BarrierSystem.FOCUS_COST if stroke != null and not focus_paid else 0.0
	var wall_cost := barriers.cost(BarrierSystem.MIN_LENGTH if stroke == null else stroke.length)
	var short := barriers.mana[0] < wall_cost + reserve
	_draw_mana(canvas, font, row, barriers.mana[0], wall_cost + reserve if stroke != null else 0.0, reserve > 0.0, short)
	var hovered := -1
	for i in KEY_LABELS.size():
		var frame := Rect2(row + Vector2(i * (SLOT + GAP), 0), Vector2.ONE * SLOT)
		var pointer_over := frame.grow_individual(0, 0, 0, 18).has_point(cursor)
		if pointer_over:
			hovered = i
		var remaining := 0.0
		var duration := 1.0
		var available := playing
		if i == WALL:
			remaining = maxf(0.0, barriers.ready_at[0] - barriers.clock)
			duration = BarrierSystem.COOLDOWN
			available = available and barriers._can_commit(0, wall_cost + reserve)
		elif i < WALL:
			duration = SupportStatus.COOLDOWNS[i]
			remaining = maxf(0.0, support[i] - barriers.clock)
		else:
			duration = BattleSpells.COOLDOWNS[i - WALL]
			remaining = maxf(0.0, spells.ready[i - WALL] - barriers.clock)
		var warn := i == WALL and short
		_draw_slot(canvas, font, frame, i, remaining, duration, available, warn, pointer_over)
	if hovered >= 0 and stroke == null:
		_draw_tooltip(canvas, font, size, row + Vector2(hovered * (SLOT + GAP) + SLOT * 0.5, 0), hovered, barriers)

func _draw_slot(canvas: CanvasItem, font: Font, frame: Rect2, index: int, remaining: float, duration: float, available: bool, shortage: bool, hovered: bool) -> void:
	var border: Color = COLORS[index] if hovered else BRASS
	if shortage:
		border = ALERT
	elif remaining > 0.0 or not available:
		border = border.darkened(0.28)
	var outer := _bevel(frame, 9.0)
	canvas.draw_colored_polygon(_bevel(Rect2(frame.position + Vector2(0, 4), frame.size), 10.0).slice(0, -1), Color("#080a11d9"))
	canvas.draw_colored_polygon(outer.slice(0, -1), Color("#18151b"))
	canvas.draw_polyline(outer, border, 2.5, true)
	var inner := frame.grow(-5.0)
	var cell := ICONS.get_size() / 3.0
	var source := Rect2(Vector2(index % 3, floori(index / 3.0)) * cell, cell).grow(-3.0)
	var dim := 1.0 if available and remaining <= 0.0 else 0.58
	canvas.draw_texture_rect_region(ICONS, inner, source, Color(dim, dim, dim))
	canvas.draw_rect(inner, Color(border, 0.63), false, 1.0)
	if remaining > 0.0:
		_draw_cooldown(canvas, font, frame.get_center(), remaining, duration)
	var key_label: String = KEY_LABELS[index]
	var key_width := 41.0 if index == WALL else 28.0
	var key := Rect2(frame.get_center().x - key_width * 0.5, frame.end.y - 9, key_width, 24.0)
	var key_plate := _bevel(key, 4.0)
	canvas.draw_colored_polygon(key_plate.slice(0, -1), Color("#0d1019"))
	canvas.draw_polyline(key_plate, border, 1.4, true)
	canvas.draw_string(font, key.position + Vector2(0, 17), key_label, HORIZONTAL_ALIGNMENT_CENTER, key_width, 15, Color("#f4ead4"))

func _draw_cooldown(canvas: CanvasItem, font: Font, center: Vector2, remaining: float, duration: float) -> void:
	var share := clampf(remaining / duration, 0.0, 1.0)
	var end := -PI * 0.5 + TAU * share
	var fill := PackedVector2Array([center])
	var steps := maxi(2, ceili(share * 32.0))
	for i in range(steps + 1):
		var angle := lerpf(-PI * 0.5, end, float(i) / steps)
		fill.append(center + Vector2.from_angle(angle) * 35.0)
	if share >= 0.9999:
		canvas.draw_circle(center, 35.0, Color("#070910cb"), true, -1.0, true)
	else:
		canvas.draw_colored_polygon(fill, Color("#070910cb"))
	canvas.draw_arc(center, 35.0, -PI * 0.5, end, steps, Color("#f8deb580"), 1.1, true)
	var label := str(ceili(remaining)) if remaining >= 1.0 else "%.1f" % remaining
	var offset := center + Vector2(-38, 8)
	canvas.draw_string_outline(font, offset, label, HORIZONTAL_ALIGNMENT_CENTER, 76, 26, 5, Color("#080912"))
	canvas.draw_string(font, offset, label, HORIZONTAL_ALIGNMENT_CENTER, 76, 26, Color("#fff4e5"))

func _draw_mana(canvas: CanvasItem, font: Font, row: Vector2, mana: float, preview: float, includes_focus: bool, shortage: bool) -> void:
	var track := Rect2(row + Vector2(1, -16), Vector2(WIDTH - 2, 9))
	var fill := clampf(mana / 100.0, 0.0, 1.0)
	canvas.draw_rect(track.grow(2), Color("#080c16ea"))
	canvas.draw_rect(Rect2(track.position, Vector2(track.size.x * fill, track.size.y)), MANA_INK)
	var ink := ALERT if shortage else Color("#e4f6ff")
	if preview > 0.0:
		var end := maxf(0.0, (mana - preview) / 100.0)
		var cost := Rect2(track.position + Vector2(track.size.x * end, 0), Vector2(track.size.x * (fill - end), track.size.y))
		canvas.draw_rect(cost, ALERT if shortage else Color("#bb9df8"))
		var amount := "-%.0f MP" % preview
		if includes_focus:
			amount += " incl. focus"
		canvas.draw_string(font, row + Vector2(0, -22), amount, HORIZONTAL_ALIGNMENT_CENTER, WIDTH, 17, ink)
	canvas.draw_rect(track.grow(1), ALERT if shortage else Color("#819ebb"), false, 1.2)
	canvas.draw_string(font, row + Vector2(0, -22), "MANA", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
	canvas.draw_string(font, row + Vector2(0, -22), "%d / 100" % floori(mana), HORIZONTAL_ALIGNMENT_RIGHT, WIDTH, 15, ink)

func _draw_tooltip(canvas: CanvasItem, font: Font, viewport: Vector2, anchor: Vector2, index: int, barriers: BarrierSystem) -> void:
	var detail: String = DESCRIPTIONS[index]
	var extra := ""
	if index == WALL:
		extra = "Costs %d–%d MP. Focus adds %d MP when triggered." % [barriers.cost(BarrierSystem.MIN_LENGTH), barriers.cost(BarrierSystem.MAX_LENGTH), BarrierSystem.FOCUS_COST]
	elif index == 6:
		extra = "Holding to trigger slow motion uses %d MP." % BarrierSystem.FOCUS_COST
	var width := maxf(font.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, font.get_string_size(extra, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x) + 32.0
	var height := 68.0 if extra.is_empty() else 90.0
	var left := clampf(anchor.x - width * 0.5, 10.0, viewport.x - width - 10.0)
	var box := Rect2(Vector2(left, anchor.y - height - 51.0), Vector2(width, height))
	canvas.draw_rect(Rect2(box.position + Vector2(0, 4), box.size), Color("#080a12b8"))
	canvas.draw_rect(box, Color("#111827fa"))
	canvas.draw_rect(box, BRASS, false, 1.4)
	canvas.draw_string(font, box.position + Vector2(16, 27), SPELL_NAMES[index], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, COLORS[index])
	canvas.draw_string(font, box.position + Vector2(16, 52), detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#e7ecf4"))
	if not extra.is_empty():
		canvas.draw_string(font, box.position + Vector2(16, 74), extra, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#afc9e4"))

func _bevel(rect: Rect2, cut: float) -> PackedVector2Array:
	var a := rect.position
	var b := rect.end
	return PackedVector2Array([a + Vector2(cut, 0), Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut),
		b - Vector2(0, cut), b - Vector2(cut, 0), Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut),
		a + Vector2(0, cut), a + Vector2(cut, 0)])