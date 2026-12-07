class_name ArtifactInventory
extends RefCounted

enum Relic { CROWN, GRIMOIRE, MIRROR }
const NAMES := ["망자의 왕관","무한의 마도서","반역의 거울"]
const DETAILS := ["E키로 쓰러진 적을 임시 언데드로 소생. 지배력 무시, 다음 맵에는 이전되지 않음.","전투 중 0.65초마다 자동 마법탄을 발사.","방어벽 또는 원형 쉴드로 막은 탄막 일부를 반격탄으로 변환."]
const COLORS := [Color("#8ed6ae"),Color("#bda1ff"),Color("#92cef5")]
const ICONS := [
	preload("res://art/items/crown_of_the_dead.webp"),
	preload("res://art/items/infinite_grimoire.webp"),
	preload("res://art/items/mirror_of_rebellion.webp"),
]
var owned: Array[int] = []

static func icon(id: int) -> Texture2D:
	return ICONS[id] if id >= 0 and id < ICONS.size() else null

var pending: Array[int] = []
var rewarded: Dictionary[String,bool] = {}

func has_relic(id: int) -> bool:
	return owned.has(id)

func offer(key: String) -> bool:
	if rewarded.has(key) or not pending.is_empty():
		return false
	for id in NAMES.size():
		if not owned.has(id):
			pending.append(id)
	if pending.is_empty():
		return false
	rewarded[key] = true
	return true

func choose(id: int) -> bool:
	if not pending.has(id) or owned.has(id):
		return false
	owned.append(id)
	pending.clear()
	return true
