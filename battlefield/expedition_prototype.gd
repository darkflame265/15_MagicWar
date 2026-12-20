extends VillageA
# Empty encounters retain the original pass-through behavior.
const Layout=preload("res://battlefield/content/layout.gd")
const LOC=DevelopmentMapMenu.Location
const START:=Vector2(230,720)
const BOUNDS:=Rect2(0,0,2600,1440)
const KEYS={LOC.IMPERIAL_ROAD:"road",LOC.ADVENTURER_GUILD:"guild",LOC.IMPERIAL_BRIDGE:"bridge",LOC.EXPEDITION_CAMP:"camp",LOC.DUEL_PLAIN:"plain"}
var location:int
var blocks:Array[Rect2]=[]
var block_colors:Array[Color]=[]
var ground_marks:Array[Rect2]=[]
var ground_color:=Color("#64734c")
var road_color:=Color("#b3a080")
var subtitle:=""

func _init(id:int)->void:
	location=id

func setup(map:BattleStage)->void:
	area=map
	map.native_combat_mode=BattleStage.NativeCombatMode.PROTOTYPE
	map_field=BOUNDS
	entry_point=START
	exit_point=Vector2(2470,720)
	compact_camera=false
	area.battle.setup_gate_room(map_field,area.barriers,area.spells)
	area.background_obstacles.field=map_field
	var key:String=KEYS[location]
	match location:
		LOC.IMPERIAL_ROAD:
			map_title="제국 가도";exit_label="모험가 길드";subtitle="BOUNTY ROAD"
			ground_marks=[Rect2(0,525,2600,390)]
		LOC.ADVENTURER_GUILD:
			map_title="모험가 길드";exit_label="제국 대교";subtitle="GUILD MUSTER"
			ground_color=Color("#746951");ground_marks=[Rect2(360,420,1880,650)]
		LOC.IMPERIAL_BRIDGE:
			map_title="제국 대교";exit_label="토벌군 주둔지";subtitle="RIVER CHECKPOINT"
			ground_marks=[Rect2(0,480,2600,480)]
		LOC.EXPEDITION_CAMP:
			map_title="토벌군 주둔지";exit_label="결전의 평원";subtitle="IMPERIAL EXPEDITION"
			ground_marks=[Rect2(0,470,2600,500)]
		LOC.DUEL_PLAIN:
			map_title="결전의 평원";exit_label="";subtitle="IMPERIAL LAST STAND"
			ground_color=Color("#58694c");ground_marks=[Rect2(360,300,1880,840)]
	var data:=Layout.fetch(key)
	if data.is_empty():data=Layout.empty(key)
	Layout.install(key,data,area.background_obstacles,map.battle.cover,true)
	for part in data.parts:
		# Transparent blocks mark terrain collision already painted on the floor.
		if part.has("block"):
			var tint := Color(part.block)
			if tint.a == 0.0:continue
			blocks.append(Layout.rect(part.world))
			block_colors.append(tint)
	if data.get("combat",true) and not data.get("squads",[]).is_empty():
		map.native_combat_mode=BattleStage.NativeCombatMode.STANDARD
		var units:Dictionary=Layout.Castle.current().units
		for g in data.squads:
			var unit:Dictionary=units[g.unit]
			map.battle._add_squad(1,BattalionBattle.Role[unit.role],Vector2(g.x,g.y),Vector2.ZERO,int(g.count))
			for soldier in map.battle.squads.back().soldiers:
				if Layout.Castle.SPECIALTY_ROLES.has(g.unit):
					soldier.specialty=BattalionBattle.Specialty[String(g.unit).to_upper()]
				soldier.company_name=unit.name
				soldier.max_hp=unit.hp
				soldier.hp=unit.hp
		return
	map.cleared=true
	map.cleared_at=map.barriers.clock
	map.combat_started=true
	raised=true
	cleared_at=map.battle.clock

func advance_preparation(_delta:float,_player:Vector2)->void:pass
func end_preparation()->void:alerted=true

func ready_to_leave()->bool:
	return location!=LOC.DUEL_PLAIN and area.cleared

func can_raise()->bool:return false
func advance(_player:Vector2,_delta:float)->float:return 0.0
func draw_ground_base(canvas:CanvasItem)->void:
	canvas.draw_rect(map_field.grow(3000),Color("#242923"))
	var illustrated:=area.background_obstacles.draw_floor(canvas)
	if not illustrated:
		canvas.draw_rect(map_field,ground_color)
		for rect in ground_marks:canvas.draw_rect(rect,road_color)
	for i in blocks.size():
		canvas.draw_rect(blocks[i],block_colors[i])
		canvas.draw_rect(blocks[i],Color("#394139"),false,4.0)
	if illustrated:return
	if location==LOC.DUEL_PLAIN:
		canvas.draw_arc(Vector2(1900,720),90,0,TAU,48,Color("#a78c52"),4.0,true)
	var font:=ThemeDB.fallback_font
	canvas.draw_string(font,Vector2(100,65),subtitle,HORIZONTAL_ALIGNMENT_LEFT,-1,28,Color("#e8dfc9"))
func ground_detail_key()->Array:return []
func draw_ground_details(_canvas:CanvasItem)->void:pass
