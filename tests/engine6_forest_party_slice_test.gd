extends SceneTree
# Functional command ordering only. No rendering or timing.
class Recorder extends ForestPath:
	var commands: Array=[]
	func _draw_traveler(_canvas: CanvasItem,_clock: float,traveler: Traveler,point: Vector2) -> void:
		commands.append([traveler.get_instance_id(),point])

var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func verify(forest: Recorder,depths: Array[float],fraction: float) -> void:
	forest.prepare_party_slices(fraction,depths)
	for i in depths.size()+1:
		var back:=depths[i-1] if i>0 else -INF
		var front:=depths[i] if i<depths.size() else INF
		forest.commands.clear()
		forest.draw_party(null,0.0,fraction,back,front)
		var expected:=forest.commands.duplicate(true)
		forest.commands.clear()
		forest.draw_party_slice(null,0.0,i)
		check(expected==forest.commands,"exact command order and position, slice "+str(i))

func run() -> void:
	var forest:=Recorder.new()
	var battle:=BattalionBattle.new()
	battle.setup_gate_room(ForestPath.FIELD,BarrierSystem.new(),null)
	forest.deploy_travelers(battle)
	var depths: Array[float]=[240.0,259.0,333.0,395.0,453.0,483.0]
	for fraction in [0.0,0.25,0.5,0.75,1.0]:
		verify(forest,depths,fraction)
	# Exactly on every boundary, moving in both directions, dead uses current
	# point rather than interpolated previous. Preserve authoring order.
	for depth in depths:
		for i in forest.travelers.size():
			var unit:=forest.travelers[i].body
			unit.hp=0.0 if i==1 else 1.0
			unit.position=Vector2(100+i,depth-ForestPath.FOOT_OFFSET)
			unit.previous=unit.position+Vector2(0,(-1.0 if i%2==0 else 1.0)*20.0)
		for fraction in [0.0,0.5,1.0]:
			verify(forest,depths,fraction)
	var duplicates: Array[float]=[333.0,333.0,453.0]
	verify(forest,duplicates,1.0)
	verify(forest,[],0.5)
	for i in 3:
		var unit:=forest.travelers[i].body
		unit.hp=0.0
		unit.position=Vector2(100+i,[-INF,INF,NAN][i])
	# NAN isn't emitted by either path, -INF belongs to first slice.
	verify(forest,depths,1.0)
	forest.travelers.clear()
	verify(forest,depths,1.0)
	var scene:=load("res://battlefield/arena.tscn") as PackedScene
	check(scene!=null and scene.can_instantiate(),"arena parses with project autoloads")
	var script:=load("res://battlefield/arena.gd") as Script
	check(script!=null and script.can_instantiate(),"arena script compiles in project context")
	print("FOREST_PARTY_SLICE checks=",checks," failures=",failures)
	quit(int(failures>0))
