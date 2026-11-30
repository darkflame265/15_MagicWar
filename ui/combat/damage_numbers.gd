class_name DamageNumbers
extends RefCounted

const CAPACITY := 24
const MERGE_WINDOW := 0.15
const LIFETIME := 0.55
const OUTGOING_INK := Color("#ffda88")
const INCOMING_INK := Color("#ff7679")
const OUTLINE_INK := Color("#111622")

class Entry:
	var target_id := 0
	var anchor := Vector2.ZERO
	var amount := 0.0
	var label := ""
	var started := -INF
	var incoming := false

var _entries: Array[Entry] = []

func _init() -> void:
	for i in CAPACITY:
		_entries.append(Entry.new())

func clear() -> void:
	for entry in _entries:
		entry.started = -INF

func record(target_id: int, anchor: Vector2, amount: float, clock: float, incoming := false) -> void:
	if amount <= 0.0:
		return
	var available: Entry
	var oldest_outgoing: Entry
	var oldest: Entry
	var previous: Entry
	for entry in _entries:
		var age := clock - entry.started
		if age >= LIFETIME:
			available = entry
			continue
		if entry.target_id == target_id and entry.incoming == incoming:
			if age <= MERGE_WINDOW:
				entry.amount += amount
				entry.label = _format(entry.amount, incoming)
				return
			if previous == null or entry.started > previous.started:
				previous = entry
		if not entry.incoming and (oldest_outgoing == null or entry.started < oldest_outgoing.started):
			oldest_outgoing = entry
		if oldest == null or entry.started < oldest.started:
			oldest = entry
	var slot := available if available != null else oldest_outgoing
	if incoming and slot == null:
		slot = oldest
	if slot == null:
		return
	if previous != null:
		anchor.x += -13.0 if previous.anchor.x >= anchor.x else 13.0
	slot.target_id = target_id
	slot.anchor = anchor
	slot.amount = amount
	slot.label = _format(amount, incoming)
	slot.started = clock
	slot.incoming = incoming

func draw(canvas: CanvasItem, font: Font, view: Rect2, clock: float) -> void:
	for entry in _entries:
		var age := clock - entry.started
		if age >= LIFETIME or not view.has_point(entry.anchor):
			continue
		var t := age / LIFETIME
		var alpha := 1.0 - smoothstep(0.40, 1.0, t)
		var size := 29 if entry.incoming else 22
		var ink := INCOMING_INK if entry.incoming else OUTGOING_INK
		var width := font.get_string_size(entry.label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var baseline := entry.anchor - Vector2(width * 0.5, (1.0 - (1.0 - t) * (1.0 - t)) * 34.0)
		canvas.draw_string_outline(font, baseline, entry.label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(OUTLINE_INK, alpha))
		canvas.draw_string(font, baseline, entry.label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(ink, alpha))

static func _format(amount: float, incoming: bool) -> String:
	var digits := "%.1f" % maxf(0.1, amount) if amount < 1.0 else str(roundi(amount))
	return ("−" + digits) if incoming else digits
