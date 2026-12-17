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
