extends RefCounted
# Canonical campaign topology. Stage IDs deliberately match the existing F10
# location enum; stage content remains authored in the original classes.
const LOC=DevelopmentMapMenu.Location
const ENTRANCE=preload("res://battlefield/village_entrance.gd")
const VILLAGE=preload("res://battlefield/village_a.gd")
const DUEL=preload("res://battlefield/lord_duel_arena.gd")
const PROTOTYPE=preload("res://battlefield/expedition_prototype.gd")
const ORDER=[LOC.FOREST_PATH,LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A,LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL,LOC.LORD_DUEL,LOC.IMPERIAL_ROAD,LOC.ADVENTURER_GUILD,LOC.IMPERIAL_BRIDGE,LOC.EXPEDITION_CAMP,LOC.DUEL_PLAIN]

# All currently authored maps belong to chapter one. Extend this explicit
# mapping when a new chapter is registered; never derive chapter from item count.
static func chapter_at(location:int) -> int:
	return 1 if ORDER.has(location) else 0

static func ordinal(location: int) -> int:
	return ORDER.find(location)

static func next(location: int) -> int:
	var i:=ordinal(location)
	return ORDER[i+1] if i>=0 and i+1<ORDER.size() else -1

static func identify(village: VillageA) -> int:
	if village is PROTOTYPE:return village.location
	if village is DUEL:return LOC.LORD_DUEL
	if village is LordGate:
		return LOC.LORD_HALL if village.hall else (LOC.LORD_COURTYARD if village.inside else LOC.LORD_GATE)
	if village is ENTRANCE:return LOC.VILLAGE_ENTRANCE
	if village is VILLAGE:return LOC.VILLAGE_A
	return -1

static func create(location: int) -> VillageA:
	match location:
		LOC.VILLAGE_ENTRANCE:return ENTRANCE.new()
		LOC.VILLAGE_A:return VILLAGE.new()
		LOC.LORD_GATE:return LordGate.new()
		LOC.LORD_COURTYARD:return LordGate.new(true)
		LOC.LORD_HALL:return LordGate.new(true,true)
		LOC.LORD_DUEL:return DUEL.new()
		LOC.IMPERIAL_ROAD,LOC.ADVENTURER_GUILD,LOC.IMPERIAL_BRIDGE,LOC.EXPEDITION_CAMP,LOC.DUEL_PLAIN:return PROTOTYPE.new(location)
	return null

static func entry(location: int) -> Vector2:
	match location:
		LOC.VILLAGE_ENTRANCE:return ENTRANCE.START
		LOC.VILLAGE_A:return VILLAGE.ENTRY
		LOC.LORD_GATE:return LordGate.APPROACH_START
		LOC.LORD_COURTYARD:return LordGate.INTERIOR_START
		LOC.LORD_HALL:return LordGate.HALL_START
		LOC.IMPERIAL_ROAD,LOC.ADVENTURER_GUILD,LOC.IMPERIAL_BRIDGE,LOC.EXPEDITION_CAMP,LOC.DUEL_PLAIN:return PROTOTYPE.START
	return Vector2.ZERO # Duel resolves its authored entry after setup.

static func reward_at(location: int) -> bool:
	return location in [LOC.VILLAGE_ENTRANCE,LOC.LORD_GATE,LOC.LORD_HALL,LOC.LORD_DUEL]

# Entry texture manifests describe authored content, not optimization policy.
# Missing optional files retain the existing map setup fallback behavior.
static func entry_resource_paths(location: int) -> PackedStringArray:
	match location:
		LOC.CAMPAIGN, LOC.FOREST_PATH:
			return PackedStringArray(["res://art/environment/forest_path/forest_floor.webp", "res://art/environment/forest_path/forest_obstacles.webp"])
		LOC.VILLAGE_ENTRANCE:
			var paths := PackedStringArray([VILLAGE.BUILDINGS_PATH, VILLAGE.PROPS_PATH, ENTRANCE.ENTRANCE_GROUND_PATH, ENTRANCE.STRUCTURES_PATH, ENTRANCE.ROADSIDE_STALL_PATH, ENTRANCE.STABLE_ART_PATH, ENTRANCE.STRUCTURE_MASK_PATH, ENTRANCE.ROADSIDE_STALL_MASK_PATH, ENTRANCE.STABLE_MASK_PATH])
			for asset in ENTRANCE.ENTRANCE_REPLACEMENTS.values():
				paths.append(asset[0])
				paths.append(asset[1])
			return paths
		LOC.VILLAGE_A:
			var paths := PackedStringArray([VILLAGE.BUILDINGS_PATH, VILLAGE.PROPS_PATH, VILLAGE.GROUND_PATH, VILLAGE.EXTRA_BUILDINGS_PATH, VILLAGE.BUILDING_COLLISION_PATH, VILLAGE.EXTRA_BUILDING_COLLISION_PATH, VILLAGE.PROP_COLLISION_PATH, VILLAGE.FIREWOOD_ART_PATH, VILLAGE.FIREWOOD_MASK_PATH])
			for asset in VILLAGE.VILLAGE_SHARED_PROPS.values():
				paths.append(asset[0])
				paths.append(asset[1])
			return paths
		LOC.LORD_GATE:
			var paths := PackedStringArray([LordGate.APPROACH_GROUND_PATH, LordGate.GATEHOUSE_PATH, LordGate.OAK_DOOR_PATH, LordGate.WORN_GROUND_PATH, LordGate.LOW_WALL_MASK_PATH, LordGate.GUARD_POST_MASK_PATH])
			paths.append_array(PackedStringArray(LordGate.SCENERY_TEXTURE_PATHS))
			return paths
		LOC.LORD_COURTYARD:
			return PackedStringArray([LordGate.LOW_WALL_PATH, LordGate.LOW_WALL_MASK_PATH, "res://art/environment/lord_gate/courtyard_floor.webp", "res://art/environment/lord_gate/courtyard_obstacles.webp", LordGate.COURTYARD_PATH])
		LOC.LORD_HALL:
			return PackedStringArray([LordGate.HALL_BACKGROUND_PATH])
		LOC.LORD_DUEL:
			var paths := PackedStringArray()
			if ResourceLoader.exists(DUEL.BACKGROUND_PATH):
				if ResourceLoader.exists(DUEL.FLOOR_PATH) and ResourceLoader.exists(DUEL.UPPER_PATH) and ResourceLoader.exists(DUEL.LOWER_PATH):
					paths.append_array(PackedStringArray([DUEL.FLOOR_PATH, DUEL.UPPER_PATH, DUEL.LOWER_PATH]))
				else:
					paths.append(DUEL.BACKGROUND_PATH)
			else:
				paths.append(DUEL.PORTRAIT_PATH)
			const BOOK = preload("res://battlefield/encounters/lord_mage_grimoire.gd")
			const LIBRARY = preload("res://battlefield/encounters/lord_grimoire_library.gd")
			const MAGE = preload("res://battlefield/encounters/lord_mage.gd")
			const MINIATURE = "res://art/units/bosses/lord_mage_miniature.webp"
			paths.append(MINIATURE if ResourceLoader.exists(MINIATURE) else MAGE.ART)
			paths.append(MAGE.PHASE2_ART)
			paths.append_array(PackedStringArray(MAGE.BodyAnimation.PATHS))
			paths.append_array(PackedStringArray(MAGE.BodyAnimation.EXTRA_PATHS.values()))
			paths.append(BOOK.PATH)
			for name in LIBRARY.NAMES:
				paths.append(LIBRARY.ROOT+"lord_grimoire_aura_"+name+".webp")
			return paths
		LOC.ADVENTURER_GUILD:
			return PackedStringArray(["res://art/environment/adventurer_guild/plaza_dressed.webp", "res://art/environment/adventurer_guild/guild_parts.webp"])
		LOC.IMPERIAL_ROAD:
			return PackedStringArray(["res://art/environment/imperial_road/road_floor_dressed.webp", "res://art/environment/imperial_road/road_defenses.webp"])
	return PackedStringArray()
