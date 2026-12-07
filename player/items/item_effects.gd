class_name ItemEffects
extends RefCounted

static func soul_rate(items: ItemInventory) -> float:
	return 1.0 + (0.2 if items.has(ItemCatalog.Id.NECKLACE) else 0.0) + (0.1 if items.count_power("탐욕") >= 2 else 0.0)

static func clear_bonus(items: ItemInventory) -> int:
	return (5 if items.has(ItemCatalog.Id.POUCH) else 0) + (10 if items.count_power("탐욕") >= 4 else 0)

static func army_damage(items: ItemInventory) -> float:
	return 1.0 + (0.15 if items.has(ItemCatalog.Id.SWORD) else 0.0) + (0.15 if items.count_power("군단") >= 2 else 0.0)

static func army_health(items: ItemInventory) -> float:
	return 1.0 + (0.20 if items.has(ItemCatalog.Id.RIB) else 0.0) + (0.15 if items.has(ItemCatalog.Id.SEAL) else 0.0)

static func army_speed(items: ItemInventory) -> float:
	return 1.2 if items.count_power("군단") >= 4 else 1.0

static func weapon_damage(items: ItemInventory) -> float:
	return 1.0 + (0.15 if items.has(ItemCatalog.Id.SHARD) else 0.0) + (0.10 if items.count_power("마력") >= 2 else 0.0)

static func weapon_speed(items: ItemInventory) -> float:
	return 1.0 + (0.15 if items.has(ItemCatalog.Id.RUBY) else 0.0) + (0.10 if items.count_power("파멸") >= 2 else 0.0)

static func cooldown(items: ItemInventory, slot: int) -> float:
	return 1.0 - (0.10 if items.has(ItemCatalog.Id.HOURGLASS) else 0.0) - (0.10 if items.count_power("순환") >= 2 else 0.0) - (0.20 if slot == 3 and items.has(ItemCatalog.Id.DIMENSION) else 0.0)

static func health(items: ItemInventory) -> float:
	return 1.0 + (0.20 if items.has(ItemCatalog.Id.HEART) else 0.0) + (0.15 if items.count_power("불멸") >= 2 else 0.0)

static func wall(items: ItemInventory) -> float:
	return 1.0 + (0.20 if items.has(ItemCatalog.Id.WARD) else 0.0) + (0.15 if items.count_power("수호") >= 2 else 0.0)

static func mana(items: ItemInventory) -> float:
	return 1.15 if items.has(ItemCatalog.Id.MANA) else 1.0

static func lightning(items: ItemInventory) -> float:
	return 1.25 if items.has(ItemCatalog.Id.LIGHTNING) else 1.0

static func resurrection_speed(items: ItemInventory) -> float:
	return 1.25 if items.count_power("강령") >= 2 else 1.0

static func has_major(items: ItemInventory, tag: String) -> bool:
	return items.count_power(tag) >= 4 and ItemCatalog.available_power(tag) >= 4
