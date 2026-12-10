class_name DamageNumbers
extends RefCounted

const CAPACITY := 24
const MERGE_WINDOW := 0.15
const LIFETIME := 0.65
enum Kind { NORMAL, ELITE, GIANT, PLAYER, BOSS }
const SIZES := [22, 24, 26, 29, 32]
const DURATIONS := [0.65, 0.65, 0.65, 0.80, 0.80]
const MERGE_TIMES := [0.15, 0.15, 0.15, 0.10, 0.25]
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
	var kind := Kind.NORMAL
	var lane := 0

var _entries: Array[Entry] = []
var _active_until:=-INF

func _init() -> void:
	for i in CAPACITY:
		_entries.append(Entry.new())

func clear() -> void:
	_active_until=-INF
	for entry in _entries:
		entry.started = -INF

func has_active(clock: float) -> bool:
	return clock<_active_until

static func anchor_for(point: Vector2, kind: Kind, body: Rect2) -> Vector2:
	# Body rectangles are local visual bounds, not physics hit radii.
	var offset := Vector2(0, body.position.y - 8.0)
	if kind == Kind.PLAYER or kind == Kind.BOSS:
		offset.x = body.end.x + (24.0 if kind == Kind.BOSS else 15.0)
		offset.y = body.position.y + (12.0 if kind == Kind.BOSS else 2.0)
	return point + offset

func record(target_id: int, anchor: Vector2, amount: float, clock: float, incoming := false, kind: Kind = Kind.NORMAL) -> void:
	if amount <= 0.0:
		return
	if incoming:
		kind = Kind.PLAYER
	var available: Entry
	var oldest_outgoing: Entry
	var oldest: Entry
	var previous: Entry
	for entry in _entries:
		var age := clock - entry.started
		if age >= DURATIONS[entry.kind]:
			available = entry
			continue
		if entry.target_id == target_id and entry.incoming == incoming:
			if age <= MERGE_TIMES[entry.kind] and entry.anchor.distance_to(anchor) <= 100.0:
				entry.amount += amount
				entry.label = _format(entry.amount, incoming)
				entry.anchor = entry.anchor.lerp(anchor, 0.35)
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
	slot.target_id = target_id
	slot.anchor = anchor
	slot.amount = amount
	slot.label = _format(amount, incoming)
	slot.started = clock
	slot.incoming = incoming
	slot.kind = kind
	slot.lane = (previous.lane + 1) % 3 if previous != null else 0
	_active_until=maxf(_active_until,clock+float(DURATIONS[kind]))

func _baseline(entry: Entry, font: Font, view: Rect2, clock: float) -> Vector2:
	var t: float = clampf((clock - entry.started) / float(DURATIONS[entry.kind]), 0.0, 1.0)
	var size: int = SIZES[entry.kind]
	var width := font.get_string_size(entry.label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var lane := 0.0 if entry.lane == 0 else (-1.0 if entry.lane == 1 else 1.0)
	var center := entry.anchor + Vector2(lane * (width + 8.0), -absf(lane) * 10.0 - (1.0 - (1.0 - t) * (1.0 - t)) * 34.0)
	return Vector2(clampf(center.x - width * 0.5, view.position.x + 4.0, maxf(view.position.x + 4.0, view.end.x - width - 4.0)), clampf(center.y, view.position.y + size + 4.0, view.end.y - 4.0))

func draw(canvas: CanvasItem, font: Font, view: Rect2, clock: float) -> void:
	# Incoming damage is drawn last and therefore stays readable over outgoing damage.
	for incoming in [false, true]:
		for entry in _entries:
			var age := clock - entry.started
			if entry.incoming != incoming or age >= DURATIONS[entry.kind] or not view.grow(150.0 if entry.kind == Kind.BOSS else 75.0).has_point(entry.anchor):
				continue
			var t: float = age / float(DURATIONS[entry.kind])
			var alpha: float = 1.0 - smoothstep(0.40, 1.0, t)
			var size: int = SIZES[entry.kind]
			var ink := INCOMING_INK if entry.incoming else OUTGOING_INK
			var baseline := _baseline(entry, font, view, clock)
			canvas.draw_string_outline(font, baseline, entry.label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(OUTLINE_INK, alpha))
			canvas.draw_string(font, baseline, entry.label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(ink, alpha))

static func _format(amount: float, incoming: bool) -> String:
	var digits := CombatHealthView.format_amount(amount)
	return ("−" + digits) if incoming else digits
