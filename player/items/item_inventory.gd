class_name ItemInventory
extends RefCounted

const CAPACITY := 6
var owned: Array[int] = []
var pending: Array[int] = []
var rewarded: Dictionary[String,bool] = {}

func has(id: int) -> bool:
	return owned.has(id)

func count_power(tag: String) -> int:
	var count := 0
	for id in owned:
		if ItemCatalog.TAGS[id].has(tag):
			count += 1
	return count

func offer(key: String, rng: RandomNumberGenerator, tier := 0) -> bool:
	if rewarded.has(key) or not pending.is_empty():
		return false
	var pool: Array[int] = []
	for id in ItemCatalog.NAMES.size():
		if not owned.has(id):
			pool.append(id)
	var weights: Array = [[70,25,5],[50,40,10],[20,60,20]][clampi(tier,0,2)]
	for i in mini(3,pool.size()):
		var groups: Array = [[],[],[]]
		for id in pool:
			groups[ItemCatalog.RARITY[id]].append(id)
		var total := 0.0
		for rarity in 3:
			if not groups[rarity].is_empty():
				total += float(weights[rarity])
		var roll := rng.randf()*total
		var selected := pool[-1]
		for rarity in 3:
			if groups[rarity].is_empty():
				continue
			roll -= float(weights[rarity])
			if roll <= 0:
				selected = groups[rarity][rng.randi_range(0,groups[rarity].size()-1)]
				break
		pending.append(selected)
		pool.erase(selected)
	if pending.is_empty():
		return false
	rewarded[key] = true
	return true

func choose(id: int, replace_slot := -1) -> bool:
	if not pending.has(id) or owned.has(id):
		return false
	if owned.size() >= CAPACITY:
		if replace_slot < 0 or replace_slot >= owned.size():
			return false
		owned[replace_slot] = id
	else:
		owned.append(id)
	pending.clear()
	return true

func preview(id: int, replace_slot := -1) -> ItemInventory:
	var result := ItemInventory.new()
	result.owned = owned.duplicate()
	if id < 0 or id >= ItemCatalog.NAMES.size() or owned.has(id):
		return result
	if replace_slot >= 0 and replace_slot < owned.size():
		result.owned[replace_slot] = id
	elif owned.size() < CAPACITY:
		result.owned.append(id)
	return result

func power_changes(after: ItemInventory) -> PackedStringArray:
	var changes := PackedStringArray()
	for tag in ItemCatalog.POWERS:
		var before := count_power(tag)
		var next := after.count_power(tag)
		if before == next:
			continue
		var suffix := ""
		for threshold in [2,4]:
			if ItemCatalog.available_power(tag) < threshold:
				continue
			if before < threshold and next >= threshold:
				suffix += " %d 활성" % threshold
			elif before >= threshold and next < threshold:
				suffix += " %d 해제" % threshold
		changes.append("%s %d → %d%s" % [tag,before,next,suffix])
	return changes

func newly_active(after: ItemInventory) -> PackedStringArray:
	var result := PackedStringArray()
	for tag in ItemCatalog.POWERS:
		for threshold in [2,4]:
			if ItemCatalog.available_power(tag) >= threshold and count_power(tag) < threshold and after.count_power(tag) >= threshold:
				result.append("%s %d" % [tag,threshold])
	return result
