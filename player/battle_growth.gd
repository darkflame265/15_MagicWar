class_name BattleGrowth
extends RefCounted

enum Card { LONG_BEAM, BROAD_BEAM, TIGHT_CIRCLES, SWIFT_BOLTS, LONG_FLAME, WIDE_FLAME,
	DRESSINGS, DRAUGHT, SUPPLIES, DEEP_PIERCE, TWIN_BEAMS, FOCUSED_BARRAGE, PRECISION_CIRCLES,
	SPREADING_FLAME, FOCUSED_FLAME }

const TITLES := ["Long Beam", "Broad Beam", "Tighter Circles", "Swift Bolts",
	"Long Flame", "Wide Flame", "Field Dressings", "Mana Draught", "Emergency Supplies",
	"Deep Pierce", "Twin Beams", "Focused Barrage", "Precision Circles", "Spreading Flame", "Focused Flame"]
const DETAILS := ["Laser reach 850 to 950 px.", "Laser width 12 to 16 px.",
	"Circle spawn radius 140 to 115 px.", "Bolt speed 1280 to 1450 px/s.",
	"Flame reach 200 to 230 px.", "Flame angle 90 to 105 degrees.",
	"Restore 24 health.", "Restore 30 mana.", "Restore 12 health and 15 mana.",
	"1050 px reach. Pierce up to six enemies.", "Two parallel beams. Each can hit three enemies.",
	"Successive hits on one target build to 14 damage.", "Circles within 65 px. Bolts fly at 1650 px/s.",
	"130 degree fan at 180 px. Cover a wider front.", "60 degree fan at 285 px. Deal 24 damage per target."]
const REGULAR_COUNT := 6
const FIRST_EVOLUTION := Card.DEEP_PIERCE
const FIRST_XP := 5.0

var owned := PackedByteArray([0, 0, 0, 0, 0, 0])
var offers: Array[int] = []
var evolution := -1
var next_xp := FIRST_XP
var level := 0
var _shots: Array[int] = []

func record_shot(slot: int) -> void:
	_shots.append(slot)
	if _shots.size() > 18:
		_shots.pop_front()

func offer(xp: float, current_slot: int, rng: RandomNumberGenerator) -> void:
	if not offers.is_empty() or xp < next_xp:
		return
	var candidates: Array[int] = []
	for card in REGULAR_COUNT:
		if owned[card] == 0:
			candidates.append(card)
	if candidates.is_empty():
		return
	var preferred := -1
	var highest := -1
	for slot in 3:
		if owned[slot * 2] != 0 and owned[slot * 2 + 1] != 0:
			continue
		var weight := _shots.count(slot) * 2 + int(slot == current_slot)
		if weight > highest:
			highest = weight
			preferred = slot
	var featured: Array[int] = []
	for card in candidates:
		if floori(card * 0.5) == preferred:
			featured.append(card)
	var chosen := featured[rng.randi_range(0, featured.size() - 1)]
	offers.append(chosen)
	candidates.erase(chosen)
	while offers.size() < 3 and not candidates.is_empty():
		offers.append(candidates.pop_at(rng.randi_range(0, candidates.size() - 1)))
	for supply in range(Card.DRESSINGS, FIRST_EVOLUTION):
		if offers.size() == 3:
			break
		offers.append(supply)

func choose(slot: int) -> int:
	if slot < 0 or slot >= offers.size():
		return -1
	var card := offers[slot]
	offers.clear()
	if card >= FIRST_EVOLUTION:
		evolution = card
		return card
	level += 1
	next_xp += 8.0
	if card < REGULAR_COUNT:
		owned[card] = 1
		var first := card - card % 2
		if evolution < 0 and owned[first] != 0 and owned[first + 1] != 0:
			offers.assign([FIRST_EVOLUTION + first, FIRST_EVOLUTION + first + 1])
	return card
