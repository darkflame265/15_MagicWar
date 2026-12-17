class_name BattleUnlocks
extends RefCounted

const SAVE_PATH := "user://battle_unlocks.cfg"
const ConfigPersistence = preload("res://systems/config_persistence.gd")
const TITLES := ["Starting Weapon"]
const DETAILS := ["Choose which weapon is selected at the start."]
const PRICES := [10]
# Retain bit 3 for compatibility with existing profile files.
const STARTING_WEAPON_BIT := 8

var gold := 0
var owned := 0
var starting_weapon := 1
const ARMY_MAX_RANK := 3
const ARMY_XP_PER_POINT := 2
const ARMY_CLEAR_XP := 3
const ARMY_ROLE_MASK := (1 << (ArmyFormation.SHIELD + 1)) - 1

var army_xp := PackedInt32Array([0, 0, 0, 0, 0])
var army_ranks := PackedInt32Array([0, 0, 0, 0, 0])
var army_claims := PackedInt32Array([0, 0])
var save_error := false
var path := SAVE_PATH
var saves_enabled := true
var prologue_completed := false

func load_profile() -> void:
	prologue_completed=false
	var config := ConfigFile.new()
	var result := config.load(path)
	if result != OK:
		save_error = result != ERR_FILE_NOT_FOUND
		return
	save_error = false
	var completed: Variant=config.get_value("campaign","prologue_completed",false)
	prologue_completed=completed is bool and completed==true
	gold = maxi(0, ConfigPersistence.integer(config,"battle","gold",0))
	var saved_xp := ConfigPersistence.int_array(config,"army","xp")
	var saved_ranks := ConfigPersistence.int_array(config,"army","ranks")
	var saved_claims := ConfigPersistence.int_array(config,"army","stage_claims")
	for role in army_xp.size():
		army_xp[role] = maxi(0, saved_xp[role]) if role < saved_xp.size() else 0
		army_ranks[role] = clampi(saved_ranks[role], 0, earned_army_points(role)) if role < saved_ranks.size() else 0
	for stage in army_claims.size():
		army_claims[stage] = saved_claims[stage] & ARMY_ROLE_MASK if stage < saved_claims.size() else 0
	owned = maxi(0,ConfigPersistence.integer(config,"battle","owned",0)) & STARTING_WEAPON_BIT
	starting_weapon = clampi(ConfigPersistence.integer(config,"battle","starting_weapon",1),0,2) if unlocked(0) else 1

func save_profile() -> bool:
	if not saves_enabled:
		return true
	var config := ConfigFile.new()
	config.set_value("battle", "gold", gold)
	config.set_value("battle", "owned", owned)
	config.set_value("battle", "starting_weapon", starting_weapon)
	config.set_value("army", "xp", army_xp)
	config.set_value("army", "ranks", army_ranks)
	config.set_value("army", "stage_claims", army_claims)
	config.set_value("campaign","prologue_completed",prologue_completed)
	var result := ConfigPersistence.replace(config,path)
	save_error = result != OK
	return not save_error

# Only a real completed prefix marks the profile. Never claim a failed or disabled save.
func complete_prologue() -> bool:
	if prologue_completed:return true
	if not saves_enabled:return false
	prologue_completed=true
	if save_profile():return true
	prologue_completed=false
	return false

func unlocked(item: int) -> bool:
	return item == 0 and (owned & STARTING_WEAPON_BIT) != 0

func earned_army_points(role: int) -> int:
	return mini(ARMY_MAX_RANK, floori(float(army_xp[role]) / ARMY_XP_PER_POINT))

func army_points(role: int) -> int:
	return earned_army_points(role) - army_ranks[role]

func invest_army_role(role: int) -> bool:
	if role < 0 or role >= army_ranks.size() or army_points(role) <= 0:
		return false
	army_ranks[role] += 1
	if not save_profile():
		army_ranks[role] -= 1
		return false
	return true

func reward_army_clear(stage: int, participation: int) -> int:
	if stage < 0 or stage >= army_claims.size():
		return 0
	var rewarded := participation & ARMY_ROLE_MASK & ~army_claims[stage]
	if rewarded == 0:
		return 0
	army_claims[stage] |= rewarded
	for role in army_xp.size():
		if (rewarded & (1 << role)) != 0:
			army_xp[role] += ARMY_CLEAR_XP
	if not save_profile():
		army_claims[stage] &= ~rewarded
		for role in army_xp.size():
			if (rewarded & (1 << role)) != 0:
				army_xp[role] -= ARMY_CLEAR_XP
		return 0
	return rewarded

func select(item: int) -> void:
	if item != 0:
		return
	var previous := Vector3i(gold, owned, starting_weapon)
	if not unlocked(0):
		if gold < PRICES[0]:
			return
		gold -= PRICES[0]
		owned |= STARTING_WEAPON_BIT
	else:
		starting_weapon = posmod(starting_weapon + 1, 3)
	if not save_profile():
		gold = previous.x
		owned = previous.y
		starting_weapon = previous.z
