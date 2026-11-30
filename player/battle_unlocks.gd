class_name BattleUnlocks
extends RefCounted

const SAVE_PATH := "user://battle_unlocks.cfg"
const TITLES := ["Shield Aura", "Healing Aura", "Power Aura", "Starting Weapon"]
const DETAILS := ["Refresh 8 shield every 4 s within 230 px.",
	"Restore 2 HP/s to you and allies within 230 px.",
	"Grant you and allies within 230 px 10% more damage.",
	"Choose which weapon is selected at the start."]
const PRICES := [15, 15, 15, 10]

var gold := 0
var owned := 0
var aura := -1
var starting_weapon := 1
var save_error := false
var path := SAVE_PATH

func load_profile() -> void:
	var config := ConfigFile.new()
	var result := config.load(path)
	if result != OK:
		save_error = result != ERR_FILE_NOT_FOUND
		return
	gold = maxi(0, int(config.get_value("battle", "gold", 0)))
	owned = int(config.get_value("battle", "owned", 0)) & 15
	aura = clampi(int(config.get_value("battle", "aura", -1)), -1, 2)
	if aura >= 0 and not unlocked(aura):
		aura = -1
	if unlocked(3):
		starting_weapon = clampi(int(config.get_value("battle", "starting_weapon", 1)), 0, 2)

func save_profile() -> bool:
	var config := ConfigFile.new()
	config.set_value("battle", "gold", gold)
	config.set_value("battle", "owned", owned)
	config.set_value("battle", "aura", aura)
	config.set_value("battle", "starting_weapon", starting_weapon)
	var pending := path + ".tmp"
	var result := config.save(pending)
	if result == OK:
		result = DirAccess.rename_absolute(pending, path)
	save_error = result != OK
	return not save_error

func unlocked(item: int) -> bool:
	return (owned & (1 << item)) != 0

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
