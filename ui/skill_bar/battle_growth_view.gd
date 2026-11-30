class_name BattleGrowthView
extends RefCounted

const GOLD := Color("#efc781")
const INK := Color("#e5edf8")

static func card_rect(size: Vector2, index: int, count: int) -> Rect2:
	var width := minf(350.0, (size.x - 100.0) / count - 12.0)
	var start := (size.x - (width + 12.0) * count + 12.0) * 0.5
	return Rect2(Vector2(start + index * (width + 12.0), size.y * 0.5 - 36.0), Vector2(width, 150))

static func draw(canvas: CanvasItem, font: Font, size: Vector2, growth: BattleGrowth, unlocks: BattleUnlocks, shop: bool) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, size), Color("#080f1be8"))
	var evolving := not shop and growth.offers[0] >= BattleGrowth.FIRST_EVOLUTION
	var title := ("Field Arsenal  /  %d gold" % unlocks.gold) if shop else ("Choose your evolution" if evolving else "Level %d  /  Choose an upgrade" % (growth.level + 1))
	canvas.draw_string(font, Vector2(0, size.y * 0.5 - 74.0), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 32, GOLD)
	var count := BattleUnlocks.TITLES.size() if shop else growth.offers.size()
	var cursor := canvas.get_viewport().get_mouse_position()
	for index in count:
		var frame := card_rect(size, index, count)
		var card := index if shop else growth.offers[index]
		var title_text: String = BattleUnlocks.TITLES[card] if shop else BattleGrowth.TITLES[card]
		var detail: String = BattleUnlocks.DETAILS[card] if shop else BattleGrowth.DETAILS[card]
		var note := str(index + 1)
		var accent := GOLD
		if shop:
			if not unlocks.unlocked(card):
				note += "  /  %d gold" % BattleUnlocks.PRICES[card]
			elif card == 3:
				note += "  /  Weapon %d" % (unlocks.starting_weapon + 1)
			else:
				note += "  /  Equipped" if unlocks.aura == card else "  /  Equip"
			if card < 3:
				accent = SupportStatus.COLORS[card]
		elif evolving or card < BattleGrowth.REGULAR_COUNT:
			var slot := floori((card - BattleGrowth.FIRST_EVOLUTION if evolving else card) * 0.5)
			accent = BattleSkillBar.COLORS[slot]
		canvas.draw_rect(frame, Color("#22334a") if frame.has_point(cursor) else Color("#152235"))
		canvas.draw_rect(frame, accent if frame.has_point(cursor) else Color("#718398"), false, 2.0)
		canvas.draw_rect(Rect2(frame.position, Vector2(frame.size.x, 3)), accent)
		canvas.draw_string(font, frame.position + Vector2(12, 34), title_text, HORIZONTAL_ALIGNMENT_LEFT, frame.size.x - 24, 21, INK)
		var paragraph := TextParagraph.new()
		paragraph.width = frame.size.x - 24.0
		paragraph.add_string(detail, font, 16)
		paragraph.draw(canvas.get_canvas_item(), frame.position + Vector2(12, 50), INK)
		canvas.draw_string(font, frame.position + Vector2(12, 128), note, HORIZONTAL_ALIGNMENT_LEFT, frame.size.x - 24, 17, accent)
	if shop:
		var hint := "Save failed. The purchase was rolled back." if unlocks.save_error else "Equip one aura for the next battle. G or Esc to close."
		canvas.draw_string(font, Vector2(0, size.y * 0.5 + 149.0), hint, HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, INK)
