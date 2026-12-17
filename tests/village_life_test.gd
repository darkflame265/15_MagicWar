extends SceneTree

const VIEW:=Rect2(0,0,1280,720)
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool, label:String) -> void:
	if not ok:
		failures+=1
		push_error(label)

func run() -> void:
	var fx:=preload("res://battlefield/ground_response.gd").new()
	root.add_child(fx)
	var village:=VillageEntrance.new()
	village.area=BattleStage.new()
	fx.reset(false,village)
	var life:=fx._village_life
	var flock:=life.flock
	check(flock.feet.size()==7,"flock population")
	var origin:=flock.feet[0]
	for i in 120:fx.advance(0.033,Vector2.ZERO,Vector2.ZERO,false,VIEW)
	check(flock.feet[0]!=origin and not flock.hidden,"foraging")
	fx.advance(0.033,origin,origin,true,VIEW)
	check(flock.frames[0]==4,"alert")
	village.area.combat_started=true
	for i in 180:fx.advance(0.033,Vector2.ZERO,Vector2.ZERO,false,VIEW)
	check(flock.hidden,"sheltered during combat")
	village.area.cleared=true
	for i in 250:fx.advance(0.033,Vector2.ZERO,Vector2.ZERO,false,VIEW)
	check(not flock.hidden and flock.feet[0].distance_to(origin)<40,"calm return")
	fx.reset(false,null)
	check(life.flock==null and not life.visible,"stage release")
	fx.free()
	print("VILLAGE_LIFE failures=",failures)
	quit(int(failures>0))
