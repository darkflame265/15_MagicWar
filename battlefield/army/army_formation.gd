class_name ArmyFormation
extends RefCounted

const SHORT_NAMES := ["약골", "자이언트", "궁수", "마법사", "방패병"]
const ROLE_NAMES := ["약골 스켈레톤", "자이언트 스켈레톤", "스켈레톤 궁수", "스켈레톤 마법사", "스켈레톤 방패병"]
const BATTLE_ROLES := [BattalionBattle.Role.SKELETON, BattalionBattle.Role.GIANT_SKELETON, BattalionBattle.Role.RANGED, BattalionBattle.Role.MAGE, BattalionBattle.Role.SHIELD]
const WEAK := 0
const GIANT := 1
const ARCHER := 2
const MAGE := 3
const SHIELD := 4
const UPGRADE_STEP := [0.4, 8.0, 0.2, 0.3, 1.2]
const SIZES := [6, 1, 2, 1, 1]
# Positive X advances toward the enemy. Y spreads the two sides of the group.
const OFFSETS := [Vector2(0, 0), Vector2(104, 0), Vector2(-112, -39), Vector2(-116, 90), Vector2(51, 65)]

static func total_size() -> int:
	var total := 0
	for size in SIZES:
		total += size
	return total
