extends RefCounted
# Run-local item catalog. No persistent upgrades or frame-time item scans.
const TITLES = ["기초","이해","심화","극의"]
const SERIES = {
	"beam": ["광선 마법","섬광 빔","맥동 빔","회전 빔","초과 빔"],
	"shell": ["포격 마법","응집 포탄","파열 포탄","성운 포탄","쌍성 파열"],
	"circles": ["다중 영창","이중 마법진","사중 마법진","전방위 마법진","성좌 개방"],
	"speed": ["신속 영창","발사 속도 +10%","발사 속도 +20%","발사 속도 +30%","발사 속도 +40%"],
}
const SINGLE = {
	"tracking": ["자동 추적의 서","마법진 자동 조준",25,6,"마법서"],
	"ricochet": ["반향 마법의 서","공격이 다른 적에게 이어짐",25,6,"마법서"],
	"slow": ["감속 각인의 서","직격 대상 이동속도 감소",25,6,"마법서"],
	"health": ["생명의 반지","최대 체력 +5, 현재 체력 +5",20,8,"보물"],
	"flight": ["바람의 깃털","즉응 이동 해금",25,6,"보물"],
	"lightning": ["뇌전의 인장","Q 범위 마비 해금",35,5,"보물"],
	"auto_shield": ["수호자의 반지","피격 위험 투사체에 자동 방벽 (기존 마나 소모)",35,5,"보물"],
	"crown": ["망자의 왕관","아군 편입 확률 100%",180,1,"유물"],
}
const PRICES = [25,30,45,60]
const REFRESH_COST = 10
# Chapter progression gates every acquisition path, not just displayed stock.
const CHAPTER_RANK_LIMITS := [2,3,4,4]
var chapter := 1
var ranks: Dictionary = {}
var owned: Array[String] = []
var random := RandomNumberGenerator.new()
var visits: Dictionary = {}

func reset(seed_value: int, starting_chapter:=1) -> void:
	chapter=clampi(starting_chapter,1,CHAPTER_RANK_LIMITS.size())
	ranks.clear()
	owned.clear()
	visits.clear()
	random.seed=seed_value

func advance_chapter(next_chapter:int) -> void:
	chapter=maxi(chapter,clampi(next_chapter,1,CHAPTER_RANK_LIMITS.size()))

func rank_limit() -> int:
	return CHAPTER_RANK_LIMITS[chapter-1]

func rank_of(series: String) -> int:
	return int(ranks.get(series,0))

func definition(id: String) -> Dictionary:
	if SINGLE.has(id):
		var s: Array=SINGLE[id]
		return {"id":id,"name":s[0],"effect":s[1],"price":s[2],"weight":s[3],"kind":s[4],"series":id,"rank":1}
	var parts:=id.split("_")
	if parts.size()!=2 or not SERIES.has(parts[0]) or not parts[1].is_valid_int():
		return {}
	var level:=int(parts[1])
	if level<1 or level>4:return {}
	var family: Array=SERIES[parts[0]]
	return {"id":id,"name":"%s의 %s (%s)" % [family[0],TITLES[level-1],["I","II","III","IV"][level-1]],"effect":family[level],"price":PRICES[level-1],"weight":10 if level==1 else 7,"kind":"마법서","series":parts[0],"rank":level}

func eligible(id: String) -> bool:
	return _eligible(id,false)

func _eligible(id:String,practice_override:bool) -> bool:
	var d:=definition(id)
	if d.is_empty() or owned.has(id):return false
	var series: String=d.series
	if SERIES.has(series) and int(d.rank)>rank_limit() and not practice_override:return false
	if series=="beam" and rank_of("shell")>0:return false
	if series=="shell" and rank_of("beam")>0:return false
	return int(d.rank)==rank_of(series)+1

func candidates() -> Array[String]:
	var result: Array[String]=[]
	for family in SERIES:
		var id: String="%s_%d" % [family,rank_of(family)+1]
		if eligible(id):result.append(id)
	for id in SINGLE:
		if eligible(id):result.append(id)
	return result

func _weighted(pool: Array[String]) -> String:
	var total:=0
	for id in pool:total+=int(definition(id).weight)
	var roll:=random.randi_range(1,total)
	for id in pool:
		roll-=int(definition(id).weight)
		if roll<=0:return id
	return pool[-1]

func draw(count: int, guarantee_next: bool, allow_crown := true) -> Array[String]:
	var pool:=candidates()
	if not allow_crown:pool.erase("crown")
	var result: Array[String]=[]
	if guarantee_next:
		var upgrades: Array[String]=[]
		for id in pool:
			if int(definition(id).rank)>1:upgrades.append(id)
		if not upgrades.is_empty():
			var pick:=_weighted(upgrades)
			result.append(pick)
			pool.erase(pick)
	while result.size()<count and not pool.is_empty():
		var pick:=_weighted(pool)
		result.append(pick)
		pool.erase(pick)
	return result

func acquire(id: String) -> bool:
	return _acquire(id,false)

func _acquire(id:String,practice_override:bool) -> bool:
	if not _eligible(id,practice_override):return false
	var d:=definition(id)
	owned.append(id)
	ranks[d.series]=d.rank
	return true

# Explicit Practice loadout only. The arena authorizes the shortcut.
# Use real catalog acquisition, preserving the mutually exclusive weapon
# family and all unrelated items, economy, visit history and RNG state.
func grant_practice_full_build() -> Array[String]:
	var changed:Array[String]=[]
	if rank_of("shell")>0:
		for level in range(1,TITLES.size()+1):
			owned.erase("shell_%d" % level)
		ranks.erase("shell")
	for family in ["beam","circles","speed"]:
		for level in range(rank_of(family)+1,TITLES.size()+1):
			var id:String="%s_%d" % [family,level]
			if _acquire(id,true):changed.append(id)
	for id: String in SINGLE:
		if acquire(id):changed.append(id)
	# Keep already rolled rewards fixed; discard only choices that are now
	# ineligible. Never reroll or reclaim a previously consumed reward.
	for v:Dictionary in visits.values():
		if not v.claimed:
			var valid:Array[String]=[]
			for id:String in v.reward:
				if eligible(id):valid.append(id)
			v.reward=valid
			if valid.is_empty():v.claimed=true
	return changed

# Each stage visit is generated once; closing a panel cannot reroll.
func visit(key: int, reward: bool, shop: bool) -> Dictionary:
	if not visits.has(key):
		visits[key]={"reward":draw(3,true) if reward else [],"claimed":not reward,"shop_due":shop,"stock":[],"sold":[],"generated":false,"visited":not shop,"room_entered":false,"guests":[],"library_generated":false,"library_stock":[],"library_sold":[],"gambled":false}
	var v: Dictionary=visits[key]
	if not v.claimed and v.reward.is_empty():v.claimed=true
	return v

func choose(v: Dictionary,id: String) -> bool:
	if v.claimed or not v.reward.has(id) or not acquire(id):return false
	v.claimed=true
	return true

func prepare_shop(v: Dictionary) -> void:
	if not v.generated:
		v.stock=draw(4,true)
		v.generated=true

func buy(v: Dictionary,id: String,souls: SoulEconomy) -> bool:
	if not v.stock.has(id) or v.sold.has(id) or not eligible(id):return false
	var price: int=definition(id).price
	if souls==null or not souls.pay(price):return false
	if not acquire(id):
		# Defensive rollback; synchronous eligibility is checked above.
		souls.balance+=price
		souls.spent-=price
		return false
	v.sold.append(id)
	return true

func refresh(v: Dictionary,souls: SoulEconomy) -> bool:
	if candidates().is_empty() or souls==null or not souls.pay(REFRESH_COST):return false
	v.stock=draw(4,true)
	v.sold=[]
	v.generated=true
	return true

# One or two special guests, fixed per visit. Merchant is always present.
func prepare_room(v: Dictionary) -> void:
	if v.room_entered:return
	v.room_entered=true
	var guests: Array[String]=["librarian","gambler"]
	if random.randi_range(0,3)!=0:guests.remove_at(random.randi_range(0,1))
	v.guests=guests

func prepare_library(v: Dictionary) -> void:
	if v.library_generated:return
	var pool: Array[String]=[]
	for id in candidates():
		var d:=definition(id)
		if SERIES.has(d.series) and int(d.rank)>1:pool.append(id)
	var stock:Array[String]=[]
	while stock.size()<3 and not pool.is_empty():
		var id:=_weighted(pool)
		stock.append(id)
		pool.erase(id)
	v.library_stock=stock
	v.library_generated=true

func buy_library(v:Dictionary,id:String,souls:SoulEconomy)->bool:
	if not v.guests.has("librarian") or not v.library_stock.has(id) or not v.library_sold.is_empty() or not eligible(id):return false
	if souls==null or not souls.pay(int(definition(id).price)):return false
	# Eligibility checked synchronously; same one-shot acquisition path.
	var acquired:=acquire(id)
	assert(acquired)
	v.library_sold.append(id)
	return acquired

const GAMBLE_COST:=30
func gamble(v:Dictionary,souls:SoulEconomy)->String:
	if not v.guests.has("gambler") or v.gambled or souls==null:return ""
	var pool:=candidates()
	if pool.is_empty() or not souls.pay(GAMBLE_COST):return ""
	var id:=_weighted(pool)
	var acquired:=acquire(id)
	assert(acquired)
	v.gambled=true
	return id if acquired else ""
