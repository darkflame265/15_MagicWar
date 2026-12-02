class_name CampaignGates
extends RefCounted

enum Kind { ALTAR, TREASURE, ELITE, BOSS }

const CHOICES := [Kind.ALTAR, Kind.TREASURE, Kind.ELITE]
const TITLES := ["제단", "보물방", "정예병", "보스"]
const SPACING := 244.0
const REACH := 116.0
const ROOM_FIELD := Rect2(0, 0, 1600, 960)
const CHEST := Vector2(800, 480)
const TREASURE_GOLD := 4

static func choice_point(center: Vector2, kind: Kind) -> Vector2:
	return center + Vector2(0, (int(kind) - 1) * SPACING)

static func nearby_choice(center: Vector2, point: Vector2) -> int:
	for kind in CHOICES:
		if point.distance_squared_to(choice_point(center, kind)) <= REACH * REACH:
			return kind
	return -1
