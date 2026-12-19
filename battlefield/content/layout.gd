@tool
extends RefCounted

const Castle=preload("res://battlefield/content/castle.gd")
const FIELDS={"forest":Vector2(1280,720),"entrance":Vector2(1280,720),"village":Vector2(1920,1080),"duel":Vector2(2400,1350),"reaper":Vector2(2240,720)}
const EXPEDITION=["road","guild","bridge","camp","plain"]
const SIZE := Vector2(2600,1440)
# File, default floor, default atlas. Optional layouts replace only the visual blockout.
const MAPS := {
	"forest":["res://battlefield/content/forest.json","res://art/environment/forest_path/forest_floor.webp",""],
	"entrance":["res://battlefield/content/entrance.json","res://art/environment/village_entrance/ground.webp",""],
	"village":["res://battlefield/content/village.json","res://art/environment/village_a/village_ground_districts.webp",""],
	"approach":[Castle.PATH,"res://art/environment/lord_gate/approach_road_wide.webp",""],
	"courtyard":[Castle.PATH,"res://art/environment/lord_gate/courtyard_floor.webp",""],
	"hall":[Castle.PATH,"res://art/environment/lord_hall/hall_corridor.webp",""],
	"duel":["res://battlefield/content/duel.json","res://art/environment/lord_duel/floor.webp",""],
	"reaper":["res://battlefield/content/reaper.json","res://art/environment/reaper_corridor/astral_hall.webp",""],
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


static func size_for(key:String)->Vector2:
	return Castle.BOUNDS.get(key,FIELDS.get(key,SIZE))

static func polygon(part:Dictionary)->PackedVector2Array:
	var box:=rect(part.footprint)
	var points:=PackedVector2Array()
	for uv in part.get("shape",[[0,0],[1,0],[1,1],[0,1]]):
		points.append(box.position+Vector2(uv[0],uv[1])*box.size)
	return points

static func resize(part:Dictionary,world:Array):
	var old:=rect(part.world)
	var now:=rect(world)
	var f:=rect(part.footprint)
	var pos:=now.position+(f.position-old.position)*now.size/old.size
	var extent:=f.size*now.size/old.size
	part.world=world
	part.footprint=[pos.x,pos.y,extent.x,extent.y]

static func empty(key:String)->Dictionary:
	var result:={"parts":[]}
	if key in EXPEDITION:
		result=JSON.parse_string(FileAccess.get_file_as_string("res://battlefield/content/blockouts.json"))[key]
	return result

static func seed(key:String)->Dictionary:
	if key in EXPEDITION:return empty(key)
	return JSON.parse_string(FileAccess.get_file_as_string("res://battlefield/content/originals.json")).get(key,{"parts":[]})

static func foundations(data:Dictionary,original:Array)->Array:
	var result:=original.duplicate()
	for part in data.get("parts",[]):
		if part.has("terrain") and part.terrain>=0 and part.terrain<result.size():
			result[int(part.terrain)]=Array(polygon(part))
	return result

# Upgrade the original four packed rectangles without overwriting a user's file.
static func expand(key:String,data:Variant)->void:
	if not data is Dictionary or not data.get("parts") is Array:return
	if key=="road":
		for part in data.parts:
			if not part is Dictionary or part.has("shape") or part.has("texture"):continue
			var inset:=0.12
			match part.get("name",""):
				"palisade","stone_wall","north_woodland","south_woodland","supply_yard_rail","road_barricade":continue
				"woodland_oak":inset=0.25
				"imperial_standard","wanted_notice","checkpoint_notice":inset=0.32
				"guard_post":inset=0.06
			part.shape=[[inset,0],[1.0-inset,0],[1,1],[0,1]]
			part.contact="profile"
	if key!="guild":return
	var old:=[[0,0,2400,820],[0,824,810,616],[820,824,810,616],[1640,824,420,440]]
	var boxes:=[[700,0,1200,410],[375,1018,405,308],[1815,1018,405,308],[375,225,210,220]]
	var next:=[]
	var library:Array=[]
	for item in data.parts:
		if not item is Dictionary:return
		if not valid_rect(item.get("source")):return
		var group:=old.find(item.source.map(func(n):return int(n)))
		if group<0 or item.has("texture") or item.has("shape") or not valid_rect(item.get("world")):
			next.append(item)
			continue
		if library.is_empty():
			library=JSON.parse_string(FileAccess.get_file_as_string("res://battlefield/content/guild_split.json"))
		var src:=rect(boxes[group])
		var dst:=rect(item.world)
		for raw in library:
			if raw.group!=group:continue
			var part:Dictionary=raw.duplicate(true)
			var frame:=rect(part.world)
			var xy:=dst.position+(frame.position-src.position)*dst.size/src.size
			var wh:=frame.size*dst.size/src.size
			part.world=[xy.x,xy.y,wh.x,wh.y]
			part.footprint=part.world.duplicate()
			part.erase("group")
			next.append(part)
	if library.is_empty():return
	for i in next.size():next[i].foundation_index=i
	data.parts=next

static func valid_shape(points:Variant)->bool:
	if not points is Array or points.size()<3 or points.size()>64:return false
	var poly:=PackedVector2Array()
	for v in points:
		if not v is Array or v.size()!=2 or not Castle.number(v[0],0,1) or not Castle.number(v[1],0,1):return false
		poly.append(Vector2(v[0],v[1]))
	var indices:=Geometry2D.triangulate_polygon(poly)
	return indices.size()==3*(poly.size()-2)

static func validate(key:String,data:Variant,cache:Dictionary,units:Dictionary={})->String:
	if not data is Dictionary or not data.get("parts") is Array:return "배치 형식 오류"
	var floor_path:Variant=data.get("floor",MAPS[key][1] if key in ["road","guild","reaper"] else "")
	if data.has("combat") and not data.combat is bool:return "전투 설정 오류"
	if data.has("floor") and floor_path=="":return "지면 경로 오류"
	if floor_path!="" and not art(floor_path,cache):return "사용 가능한 지면을 선택하세요"
	if key=="reaper" and (floor_path=="" or cache[floor_path].get_size()!=Vector2(2240,720)):return "회랑 지면은 2240 × 720입니다"
	var bounds:=Rect2(Vector2.ZERO,size_for(key))
	for i in data.parts.size():
		var part:Variant=data.parts[i]
		var label:="구조물 %d · "%(i+1)
		if not part is Dictionary or part.get("foundation_index")!=i:return label+"순번 오류"
		for k in ["world","footprint"]:
			if not valid_rect(part.get(k)):return label+k+" 좌표·크기 확인"
		if part.has("shape") and not valid_shape(part.shape):return label+"교차하거나 잘못된 꼭짓점"
		for flag in ["solid","fade","locked"]:
			if part.has(flag) and not part[flag] is bool:return label+"설정 형식 오류"
		if part.has("terrain") and not Castle.number(part.terrain,0,63,true):return label+"지형 순번 오류"
		if part.has("anchor"):
			if not valid_rect(part.get("initial")) or not valid_rect(part.get("source")):return label+"원본 연결 오류"
			if part.world==part.initial:continue
		if part.get("solid",true):
			for pt in polygon(part):
				if not bounds.grow(0.01).has_point(pt):return label+"충돌이 맵 밖입니다"
		if not bounds.intersects(rect(part.world)) or not rect(part.world).intersects(rect(part.footprint)):
			return label+"이미지와 충돌이 떨어져 있습니다"
		if part.has("block") or part.has("terrain"):continue
		if not valid_rect(part.get("source")):return label+"이미지 좌표 확인"
		var tex:=art(part.get("texture",MAPS[key][2]),cache)
		if not tex:return label+"이미지가 없습니다"
		if not Rect2(Vector2.ZERO,tex.get_size()).encloses(rect(part.source)):return label+"이미지 범위 초과"
	if data.has("squads"):
		if not key in EXPEDITION:return "특수 스테이지의 전투 편성은 전용 경로를 사용합니다"
		if units.is_empty():units=Castle.current().get("units",{})
		return Castle.validate_groups(data.squads,units,bounds.size,key)
	return ""

static func fetch(key:String)->Dictionary:
	var path:String=MAPS[key][0]
	var data:Variant
	if Castle.BOUNDS.has(key):
		var layouts:Variant=Castle.current().get("layouts",{})
		if not layouts is Dictionary:
			push_error("Invalid castle layouts")
			return {}
		data=layouts.get(key,{"parts":[]})
	elif FileAccess.file_exists(path):
		data=JSON.parse_string(FileAccess.get_file_as_string(path))
	elif key in ["road","guild"]:
		push_error("Missing layout "+path)
		return {}
	else:data=empty(key)
	expand(key,data)
	var cache:={}
	var error:=validate(key,data,cache)
	if error!="":
		push_error(path+" · "+error)
		return {}
	data=data.duplicate(false)
	data._textures=cache
	return data

static func install(key:String,data:Dictionary,obstacles,cover,block_player_projectiles:=false)->void:
	obstacles.field=Rect2(Vector2.ZERO,size_for(key))
	var cache:Dictionary=data.get("_textures",{})
	if data.has("floor") or (key in ["road","guild"] and not data.has("fallback")):
		obstacles.floor=art(data.get("floor",MAPS[key][1]),cache)
	for part in data.get("parts",[]):
		if part.has("terrain") or part.has("anchor"):continue
		var poly:=polygon(part)
		if part.get("solid",true):
			# Background terrain lets player-owned shots through in BulletSimulation.
			cover.add_footprint(poly,not block_player_projectiles)
			obstacles.register_footprint(poly)
		if part.has("block"):continue
		var tex:=art(part.get("texture",MAPS[key][2]),cache)
		obstacles.reveal.add_region(poly,tex,rect(part.source),rect(part.world))
		obstacles.reveal.parts.back().fade_enabled=part.get("fade",true)
