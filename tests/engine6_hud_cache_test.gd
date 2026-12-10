extends SceneTree
var checks:=0
var failures:=0

func _initialize() -> void:
	for size in [Vector2(1920,1080),Vector2(1280,720),Vector2(2560,1440)]:
		var row := Vector2((size.x-BattleSkillBar.WIDTH)*.5,size.y-112.0)
		for i in BattleSkillBar.KEY_LABELS.size():
			var slot := row+Vector2(i*(BattleSkillBar.SLOT+BattleSkillBar.GAP),0)
			check(BattleSkillBar.hovered_slot(size,slot)==i,"slot left/top")
			check(BattleSkillBar.hovered_slot(size,slot+Vector2(42,103))==i,"slot label")
			check(BattleSkillBar.hovered_slot(size,slot+Vector2(85.99,103.99))==i,"slot bottom/right interior")
			check(BattleSkillBar.hovered_slot(size,slot+Vector2(86,42))==-1,"slot gap/right boundary")
			check(BattleSkillBar.hovered_slot(size,slot+Vector2(42,104))==-1,"slot bottom boundary")
		check(BattleSkillBar.hovered_slot(size,row+Vector2(-1,40))==-1,"outside left")
		check(BattleSkillBar.hovered_slot(size,row+Vector2(40,-1))==-1,"outside top")
		check(BattleSkillBar.hovered_slot(size,Vector2.ZERO)==-1,"world cursor")
	print("HUD_CACHE_TEST checks=",checks," failures=",failures)
	quit(int(failures>0))

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
