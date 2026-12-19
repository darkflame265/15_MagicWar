@tool
extends RefCounted

const SIZE := Vector2(2600,1440)
# File, default floor, default atlas. Optional layouts replace only the visual blockout.
const MAPS := {
	"guild":["res://art/environment/adventurer_guild/obstacles.json", "res://art/environment/adventurer_guild/plaza_dressed.webp", "res://art/environment/adventurer_guild/structures.webp"],
	"road":["res://art/environment/imperial_road/road_obstacles.json", "res://art/environment/imperial_road/road_floor_dressed.webp", "res://art/environment/imperial_road/road_defenses.webp"],
	"bridge":["res://battlefield/content/bridge.json","",""],
	"camp":["res://battlefield/content/camp.json","",""],
	"plain":["res://battlefield/content/plain.json","",""]
}

static func rect(values:Array)->Rect2:
	return Rect2(values[0],values[1],values[2],values[3])

static func valid_rect(v:Variant)->bool:
	if not v is Array or v.size()!=4:return false
	for n in v:
		if not (n is float or n is int) or not is_finite(n):return false
	return v[2]>0 and v[3]>0

static func art(path:Variant,cache:Dictionary)->Texture2D:
	if not path is String or not path.begins_with("res://") or path.simplify_path()!=path:return null
	var relative:String=path.trim_prefix("res://")
	if not relative.begins_with("art/") or relative.get_extension().to_lower() not in ["webp","png","jpg","jpeg"]:return null
	# These authoring sources are explicitly excluded by the Windows preset.
	if relative.begins_with("art/concepts/") or relative.begins_with("art/units/civilians/source/"):return null
	if relative in ["art/environment/village_a/village_ground.webp","art/environment/village_a/village_buildings_extra_source.png"]:return null
	if not cache.has(path):
		cache[path]=load(path) as Texture2D if ResourceLoader.exists(path) else null
	return cache[path]

static func validate(key:String, data:Variant, cache:Dictionary)->String:
	if not data is Dictionary or not data.get("parts") is Array or data.parts.is_empty():
		return "구조물을 하나 이상 배치하세요"
	if not art(data.get("floor",MAPS[key][1]),cache):return "지면 이미지를 선택하세요"
	for i in data.parts.size():
		var part:Variant=data.parts[i]
		var label:="구조물 %d · "%(i+1)
		if not part is Dictionary or part.get("foundation_index")!=i:return label+"순번 오류"
		for k in ["source","world","footprint"]:
			if not valid_rect(part.get(k)):return label+k+" 좌표·크기 확인"
		var bounds:=Rect2(Vector2.ZERO,SIZE)
		if not bounds.encloses(rect(part.footprint)):return label+"충돌이 맵 밖입니다"
		if not bounds.intersects(rect(part.world)) or not rect(part.world).intersects(rect(part.footprint)):
			return label+"이미지와 충돌이 떨어져 있습니다"
		var tex:=art(part.get("texture",MAPS[key][2]),cache)
		if not tex:return label+"이미지가 없습니다"
		if not Rect2(Vector2.ZERO,tex.get_size()).encloses(rect(part.source)):return label+"이미지 범위 초과"
	return ""
