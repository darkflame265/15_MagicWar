class_name BattleUnlocks
extends RefCounted

const SAVE_PATH := "user://battle_unlocks.cfg"
const TITLES := ["Shield Aura", "Healing Aura", "Power Aura", "Starting Weapon"]
const DETAILS := ["Refresh 8 shield every 4 s within 230 px.",
	"Restore 2 HP/s to you and allies within 230 px.",
	"Grant you and allies within 230 px +1 attack damage.",
	"Choose which weapon is selected at the start."]
const PRICES := [15, 15, 15, 10]

var gold := 0
var owned := 0
var aura := -1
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

func load_profile() -> void:
	var config := ConfigFile.new()
	var result := config.load(path)
	if result != OK:
		save_error = result != ERR_FILE_NOT_FOUND
		return
	gold = maxi(0, int(config.get_value("battle", "gold", 0)))
	var saved_xp: PackedInt32Array = config.get_value("army", "xp", PackedInt32Array())
	var saved_ranks: PackedInt32Array = config.get_value("army", "ranks", PackedInt32Array())
	var saved_claims: PackedInt32Array = config.get_value("army", "stage_claims", PackedInt32Array())
	for role in army_xp.size():
		army_xp[role] = maxi(0, saved_xp[role]) if role < saved_xp.size() else 0
		army_ranks[role] = clampi(saved_ranks[role], 0, earned_army_points(role)) if role < saved_ranks.size() else 0
	for stage in army_claims.size():
		army_claims[stage] = saved_claims[stage] & ARMY_ROLE_MASK if stage < saved_claims.size() else 0
	owned = int(config.get_value("battle", "owned", 0)) & 15
	aura = clampi(int(config.get_value("battle", "aura", -1)), -1, 2)
	if aura >= 0 and not unlocked(aura):
		aura = -1
	if unlocked(3):
		starting_weapon = clampi(int(config.get_value("battle", "starting_weapon", 1)), 0, 2)

func save_profile() -> bool:
	if not saves_enabled:
		return true
	var config := ConfigFile.new()
	config.set_value("battle", "gold", gold)
	config.set_value("battle", "owned", owned)
	config.set_value("battle", "aura", aura)
	config.set_value("battle", "starting_weapon", starting_weapon)
	config.set_value("army", "xp", army_xp)
	config.set_value("army", "ranks", army_ranks)
	config.set_value("army", "stage_claims", army_claims)
	var pending := path + ".tmp"
	var result := config.save(pending)
	if result == OK:
		result = DirAccess.rename_absolute(pending, path)
	save_error = result != OK
	return not save_error

func unlocked(item: int) -> bool:
	return (owned & (1 << item)) != 0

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
	if item < 0 or item >= PRICES.size():
		return
	var previous := Vector4i(gold, owned, aura, starting_weapon)
	if not unlocked(item):
		if gold < PRICES[item]:
			return
		gold -= PRICES[item]
		owned |= 1 << item
		if item == 3:
			if not save_profile():
				gold = previous.x
				owned = previous.y
			return
	if item == 3:
		starting_weapon = posmod(starting_weapon + 1, 3)
	else:
		aura = -1 if aura == item else item
	if not save_profile():
		gold = previous.x
		owned = previous.y
		aura = previous.z
		starting_weapon = previous.w
