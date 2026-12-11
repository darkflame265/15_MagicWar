extends SceneTree
# Lightweight resource ownership and geometry checks; no rendered or timing tests.
const ENTRANCE_PATHS = [VillageEntrance.ENTRANCE_GROUND_PATH, VillageEntrance.STRUCTURES_PATH,
	VillageEntrance.STABLE_ART_PATH, VillageEntrance.ENTRANCE_REPLACEMENTS[VillageEntrance.THATCHED_HOUSE_INDEX][0]]
const ENTRANCE_MASKS = [VillageEntrance.STRUCTURE_MASK_PATH, VillageEntrance.STABLE_MASK_PATH,
	VillageEntrance.ENTRANCE_REPLACEMENTS[VillageEntrance.THATCHED_HOUSE_INDEX][1]]
const GATE_PATHS = [LordGate.APPROACH_GROUND_PATH, LordGate.GATEHOUSE_PATH, LordGate.OAK_DOOR_PATH,
	LordGate.WORN_GROUND_PATH, LordGate.SCENERY_TEXTURE_PATHS[1], LordGate.SCENERY_TEXTURE_PATHS[2]]
const GATE_MASKS = [LordGate.LOW_WALL_MASK_PATH, LordGate.GUARD_POST_MASK_PATH]
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func stage() -> BattleStage:
	var result:=BattleStage.new()
	result.battle=BattalionBattle.new()
	result.barriers=BarrierSystem.new()
	result.spells=BattleSpells.new()
	return result

func cached(paths: Array, expected: bool, label: String) -> void:
	for path in paths:
		check(ResourceLoader.has_cached(path)==expected,label+" "+path)

func entrance() -> void:
	var v:=VillageEntrance.new()
	v.setup(stage())
	cached(ENTRANCE_PATHS,true,"entrance art resident")
	cached(ENTRANCE_MASKS,false,"entrance converted masks released")
	check(v.ENTRANCE_GROUND!=null and v.STRUCTURES!=null and v.STABLE_ART!=null,"entrance draw textures assigned")
	check(v.replacement_textures.size()==3 and v.replacement_shapes.size()==3,"replacement draw and collision resources")
	check(v.structure_shapes.size()==VillageEntrance.STRUCTURE_COUNT and v.stall_shape.size()>=3 and v.stable_shape.size()>=3,"entrance compact collision shapes")
	for item in v.scenery:
		var index: int=item[1]
		if VillageEntrance.ENTRANCE_REPLACEMENTS.has(index):
			check(v.scenery_footprint(item).size()>=3 and v.replacement_pixels[index]!=null,"replacement footprint and pixels")

func approach() -> void:
	var g:=LordGate.new()
	g.setup(stage())
	cached(GATE_PATHS,true,"approach art resident")
	cached(GATE_MASKS,false,"approach masks released")
	check(g.SCENERY_TEXTURES.size()==3 and g.scenery_pixels.size()==3,"approach texture/index parity")
	check(g.door_leaves.size()==2 and g.OAK_DOOR!=null and g.closed_gate.points==g.door_hinges,"gate door geometry and texture")
	check(g.gate_layers.size()==2 and g.gate_paving!=null,"layered gate unchanged")
	check(g.COURTYARD==null,"no courtyard art in approach")

func courtyard() -> void:
	var g:=LordGate.new(true)
	g.setup(stage())
	cached(GATE_PATHS,false,"courtyard excludes approach art")
	cached(GATE_MASKS,false,"courtyard mask released")
	check(g.SCENERY_TEXTURES.size()==1 and g.SCENERY_TEXTURES[0]==g.LOW_WALL,"courtyard low wall retained")
	check(g.area.background_obstacles.floor!=null and g.COURTYARD==null,"layered floor without unused fallback")
	check(g.scenery.size()==LordGate.COURTYARD_COVER.size(),"courtyard prop count preserved")

func hall() -> void:
	var g:=LordGate.new(true,true)
	g.setup(stage())
	cached(GATE_PATHS,false,"hall excludes approach art")
	check(g.hall_background!=null and g.SCENERY_TEXTURES.is_empty(),"hall owns only hall art")
	check(g.area.battle.cover.solid_footprints.size()==LordGate.HALL_FOUNDATIONS.size(),"hall collision count")

func run() -> void:
	cached(ENTRANCE_PATHS,false,"no startup entrance art")
	cached(GATE_PATHS,false,"no startup approach art")
	entrance()
	cached(ENTRANCE_PATHS,false,"entrance released")
	approach()
	cached(GATE_PATHS,false,"approach released")
	courtyard()
	hall()
	entrance()
	cached(ENTRANCE_PATHS,false,"repeat entrance released")
	print("STAGE_ART_OWNERSHIP checks=",checks," failures=",failures)
	quit(int(failures>0))
