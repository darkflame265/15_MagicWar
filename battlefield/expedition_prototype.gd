extends VillageA
# Temporary enemy-free blockouts. Geometry is authored once and retained by
# the common static ground layer; no new AI, combat or per-frame scene objects.
const LOC=DevelopmentMapMenu.Location
const START:=Vector2(230,720)
const BOUNDS:=Rect2(0,0,2600,1440)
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
	match location:
		LOC.IMPERIAL_ROAD:
			map_title="제국 가도";exit_label="모험가 길드"
			subtitle="BOUNTY ROAD"
			if not _setup_art("imperial_road","road_floor_dressed.webp","road_defenses.webp","road_obstacles.json"):
				push_error("Imperial road artwork is unavailable; retaining prototype geometry")
				ground_marks=[Rect2(0,525,2600,390)]
				block(Rect2(580,200,230,250),"#3b5140");block(Rect2(1200,955,290,225),"#405640")
				block(Rect2(1700,240,300,210),"#515b47");block(Rect2(2050,1020,180,100),"#786045")
		LOC.ADVENTURER_GUILD:
			map_title="모험가 길드";exit_label="제국 대교"
			subtitle="GUILD MUSTER"
			if not _setup_art("adventurer_guild","plaza_dressed.webp","structures.webp","obstacles.json"):
				push_error("Guild artwork is unavailable; retaining prototype geometry")
				ground_color=Color("#746951");ground_marks=[Rect2(360,420,1880,650)]
				block(Rect2(720,110,1160,280),"#684b39");block(Rect2(390,1120,370,180),"#786047")
				block(Rect2(1840,1110,360,180),"#786047");block(Rect2(400,300,160,125),"#604937")
		LOC.IMPERIAL_BRIDGE:
			map_title="제국 대교";exit_label="토벌군 주둔지"
			subtitle="RIVER CHECKPOINT"
			ground_marks=[Rect2(0,480,2600,480)]
			block(Rect2(830,0,940,465),"#406b7b");block(Rect2(830,975,940,465),"#406b7b")
			block(Rect2(1910,330,145,145),"#77776b");block(Rect2(1910,965,145,145),"#77776b")
		LOC.EXPEDITION_CAMP:
			map_title="토벌군 주둔지";exit_label="결전의 평원"
			subtitle="IMPERIAL EXPEDITION"
			ground_marks=[Rect2(0,470,2600,500)]
			for x in [430,800,1170,1540]:
				block(Rect2(x,130,230,250),"#c0ac84");block(Rect2(x,1070,230,250),"#b4a07b")
			block(Rect2(2050,110,330,310),"#8d5146")
		LOC.DUEL_PLAIN:
			map_title="결전의 평원";exit_label=""
			subtitle="SWORDMASTER ARENA / PROTOTYPE END"
			ground_color=Color("#58694c");ground_marks=[Rect2(360,300,1880,840)]
			for x in [390,1120,1850,2250]:
				block(Rect2(x,90,55,150),"#80504a");block(Rect2(x,1200,55,150),"#80504a")
	# No kill/clear rewards or recruitment for an unfinished encounter.
	map.cleared=true
	map.cleared_at=map.barriers.clock
	map.combat_started=true
	raised=true
	cleared_at=map.battle.clock

# The atlas manifest supplies both visual placement and contact rectangles.
# Validate before publishing geometry, then register each footprint exactly once.
func _setup_art(folder:String,ground:String,atlas:String,layout:String)->bool:
	var base:="res://art/environment/"+folder+"/"
	var manifest:=base+layout
	if not FileAccess.file_exists(manifest):return false
	var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(manifest))
	if not data is Dictionary:return false
	var entries:Variant=data.get("parts",[])
	if not entries is Array or entries.is_empty():return false
	var foundations:Array[PackedVector2Array]=[]
	for i in entries.size():
		var part:Variant=entries[i]
		if not part is Dictionary or int(part.get("foundation_index",-1))!=i:return false
		var f:Variant=part.get("footprint",[])
		if not f is Array or f.size()!=4:return false
		var rect:=Rect2(float(f[0]),float(f[1]),float(f[2]),float(f[3]))
		if not rect.has_area() or not map_field.encloses(rect):return false
		foundations.append(_rectangle(rect))
	if not area.background_obstacles.load_atlas(base+ground,base+atlas,manifest,map_field,foundations):return false
	for polygon in foundations:
		area.battle.cover.add_footprint(polygon,true)
		area.background_obstacles.register_footprint(polygon)
	return true

func _rectangle(rect:Rect2)->PackedVector2Array:
	return PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)])

func block(rect:Rect2,color:String)->void:
	blocks.append(rect);block_colors.append(Color(color))
	var polygon:=_rectangle(rect)
	area.battle.cover.add_footprint(polygon,true)
	area.background_obstacles.register_footprint(polygon)

func ready_to_leave()->bool:
	return location!=LOC.DUEL_PLAIN and area.cleared

func can_raise()->bool:return false
func advance(_player:Vector2,_delta:float)->float:return 0.0
func draw_ground_base(canvas:CanvasItem)->void:
	canvas.draw_rect(map_field.grow(3000),Color("#242923"))
	if area.background_obstacles.draw_floor(canvas):return
	canvas.draw_rect(map_field,ground_color)
	for rect in ground_marks:canvas.draw_rect(rect,road_color)
	for i in blocks.size():
		canvas.draw_rect(blocks[i],block_colors[i])
		canvas.draw_rect(blocks[i],Color("#394139"),false,4.0)
	if location==LOC.DUEL_PLAIN:
		canvas.draw_arc(Vector2(1900,720),90,0,TAU,48,Color("#a78c52"),4.0,true)
	var font:=ThemeDB.fallback_font
	canvas.draw_string(font,Vector2(100,65),subtitle,HORIZONTAL_ALIGNMENT_LEFT,-1,28,Color("#e8dfc9"))
func ground_detail_key()->Array:return []
func draw_ground_details(_canvas:CanvasItem)->void:pass
