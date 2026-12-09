class_name ItemCatalog
extends RefCounted

enum Id { COIN, NECKLACE, POUCH, SEAL, SWORD, RIB, COFFIN, SHARD, RUBY, PRISM, MANA, LIGHTNING, HOURGLASS, DIMENSION, WARD, SHIELD, HEART, RING }
const NAMES := ["망자의 금화","영혼 수집가의 목걸이","탐욕의 주머니","뼈의 인장","망자의 검","망자의 갈비뼈","작은 영혼함","마력의 파편","붉은 마석","불완전한 프리즘","마나석","번개의 결정","낡은 모래시계","차원의 파편","수호자의 인장","깨진 방패","검은 심장","재생의 반지"]
const DETAILS := ["골드 보상 +25%","처치 영혼 및 상한 +20%","클리어 영혼 +5","아군 최대 체력 +15%","아군 공격력 +15%","아군 최대 체력 +20%","소생 후 5초간 공격속도 +30%","무기 피해 +15%","무기 공격속도 +15%","명중 시 15% 확률로 추가탄","최대 마나 +15%","번개 피해 +25%","스킬 쿨타임 -10%","순간이동 쿨타임 -20%","방어벽 내구도 +20%","받는 피해 -10%","최대 체력 +20%","클리어 시 체력 10% 회복"]
const TAGS := [["탐욕"],["탐욕","강령"],["탐욕"],["군단"],["군단","파멸"],["군단","불멸"],["군단","강령"],["마력"],["파멸","마력"],["마력","파멸"],["마력","순환"],["파멸"],["순환"],["순환"],["수호"],["수호","불멸"],["불멸"],["불멸","순환"]]
const RARITY := [0,1,0,1,0,0,1,0,0,2,0,0,1,0,0,1,0,1]
const RARITY_NAMES := ["일반","희귀","영웅"]
const COLORS := [Color("#aab7c3"),Color("#79b8ed"),Color("#c29af3")]
const POWERS := ["탐욕","군단","강령","마력","파멸","순환","수호","불멸"]
const SLUGS := ["coin","necklace","pouch","seal","sword","rib","coffin","shard","ruby","prism","mana","lightning","hourglass","dimension","ward","shield","heart","ring"]
const POWER_TWO := ["처치 영혼 및 상한 +10%","아군 공격력 +15%","소생 속도 +25%","무기 피해 +10%","무기 공격속도 +10%","스킬 쿨타임 -10%","방어벽 내구도 +15%","최대 체력 +15%"]
const POWER_FOUR := ["클리어 영혼 +10","아군 공격속도 +20%","소생 공격 파동","공격 중 0.8초마다 추가 마법탄","적 처치 시 주변 적에게 피해 3","스킬 사용 시 다른 스킬 남은 쿨타임 -15%","탄막 차단 시 마나 회복","스테이지 최초 치명상 방어"]

static func available_power(tag: String) -> int:
	var count := 0
	for tags in TAGS:
		if tags.has(tag):
			count += 1
	return count

static var _icons: Dictionary[int,Texture2D] = {}

static func icon(id: int) -> Texture2D:
	if id < 0 or id >= SLUGS.size():
		return null
	if not _icons.has(id):
		var path := "res://art/items/equipment/%s.webp" % SLUGS[id]
		if ResourceLoader.exists(path):
			_icons[id] = load(path) as Texture2D
	return _icons.get(id) as Texture2D
