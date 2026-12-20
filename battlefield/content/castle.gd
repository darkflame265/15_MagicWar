@tool
extends RefCounted

const PATH := "res://battlefield/content/castle.json"
const BOUNDS := {"approach":Vector2(1600,960), "courtyard":Vector2(1280,720), "hall":Vector2(1600,960)}
const ROLES := ["WARRIOR","RANGED","MAGE","CLERIC","KNIGHT","SHIELD"]
const SPECIALTY_ROLES := {"tracker":"RANGED","weaver":"MAGE","lancer":"KNIGHT"}
const LIMITS := {"gate_seconds":[0.05,10.0], "first_wave":[0.01,5.0], "wave_interval":[0.01,5.0], "hp_scale":[0.1,10.0]}
static var _loaded: Dictionary

static func number(v:Variant, lo:float, hi:float, whole:=false)->bool:
	return (v is float or v is int) and is_finite(v) and v>=lo and v<=hi and (not whole or v==floor(v))

static func validate(data:Variant)->String:
	if not data is Dictionary or not data.get("units") is Dictionary or not data.get("formations") is Dictionary or not data.get("balance") is Dictionary:
		return "성 데이터 형식 오류"
	for key in LIMITS:
		if not number(data.balance.get(key),LIMITS[key][0],LIMITS[key][1]):
			return "밸런스 범위 오류 · "+key
	for key in data.units:
		var u:Variant=data.units[key]
		if not key is String or not key.is_valid_ascii_identifier() or not u is Dictionary or not u.get("name") is String or u.name.strip_edges().is_empty() or not u.get("role") in ROLES or not number(u.get("hp"),1,9999,true):
			return "유닛 이름·역할·체력 확인 · "+str(key)
	for stage in BOUNDS:
		var rows:Variant=data.formations.get(stage)
		if not rows is Array or rows.is_empty():
			return stage+" · 수비대가 필요합니다"
		var issue:=validate_groups(rows,data.units,BOUNDS[stage],stage)
		if issue!="":return issue
	return ""

static func validate_groups(rows:Variant,units:Dictionary,size:Vector2,stage:String)->String:
	if not rows is Array:return "병력 목록 형식 오류"
	var total:=0
	for g in rows:
		if not g is Dictionary or not g.get("unit") is String or not units.has(g.unit):
			return stage+" · 연결된 유닛이 없습니다"
		var role:String=units[g.unit].role
		if SPECIALTY_ROLES.has(g.unit) and (role!=SPECIALTY_ROLES[g.unit] or BOUNDS.has(stage)):
			return stage+" · 원정 전용 병종과 역할을 확인하세요: "+g.unit
		var limit:int={"CLERIC":3,"KNIGHT":1}.get(role,30)
		if not number(g.get("count"),1,limit,true):
			return stage+" · "+role+" 부대당 1~"+str(limit)+"명"
		if not number(g.get("x"),0,size.x) or not number(g.get("y"),0,size.y):
			return stage+" · 부대 중심이 맵 밖입니다"
		total+=int(g.count)
	if total>500:
		return stage+" · 편집기 한도 500명 초과"
	return ""

static func current()->Dictionary:
	if _loaded.is_empty():
		var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(PATH))
		var reason:=validate(data)
		if not reason.is_empty():
			push_error(PATH+" · "+reason)
			return {}
		_loaded=data
	return _loaded

static func setting(key:String, fallback:float)->float:
	return current().get("balance",{}).get(key,fallback)
