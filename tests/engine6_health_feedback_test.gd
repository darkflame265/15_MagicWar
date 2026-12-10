extends SceneTree
const Feedback=preload("res://ui/skill_bar/health_feedback.gd")
var checks:=0
var failures:=0
func check(ok: bool,name: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",name)

func _initialize() -> void:
	var f:=Feedback.new()
	f.advance(20,20,0)
	check(f.hp==20 and f.trail==20,"initial HP exact")
	f.advance(12,20,0.016)
	check(f.hp==12 and f.trail==20,"actual HP immediate, trail retained")
	check(f.hit_light()==1.0 and f.shake_strength<=6.0,"hit flash and bounded shake")
	f.advance(12,20,0.1)
	check(f.trail==20,"hold before fade")
	f.advance(12,20,0.2)
	check(f.trail>12 and f.trail<20,"trail follows")
	f.advance(3,20,0.016)
	check(f.hp==3 and f.trail>=12,"successive hit keeps trail")
	check(f.ratio()==0.15 and f.ink()==Color("#f35b72"),"critical threshold")
	f.advance(3,20,0.2)
	check(f.shake_offset()==Vector2.ZERO and f.hit_light()==0.0,"hit effect expires")
	check(f.warning()>=0.0 and f.warning()<=1.0,"slow pulse bounded")
	f.advance(8,20,0.016)
	check(f.hp==8 and f.trail==8 and f.heal_from==3 and f.heal_light()==1.0,"healing exact")
	f.advance(8,20,0.5)
	check(f.heal_light()==0.0 and f.trail==8,"healing expires")
	f.advance(0,20,0.016)
	check(f.ratio()==0.0 and f.warning()==0.0,"death has no endless pulse")
	f.advance(20,20,0.016)
	check(f.trail==20 and f.hit_light()==0.0 and f.heal_light()==0.0,"respawn no false feedback")
	f.advance(30,30,0)
	check(f.maximum==30 and f.hp==30 and f.trail==30,"max HP reset")
	f.reset()
	f.advance(15,20,0)
	check(f.hp==15 and f.trail==15,"map reset")
	var screen:=Vector2(1920,1080)
	var rect:=BattleSkillBar.screen_rect(screen)
	check(rect.has_point(Vector2(960,screen.y-173*BattleSkillBar.HUD_SCALE)),"resource panel blocks world hover")
	print("HEALTH_FEEDBACK_TEST checks=",checks," failures=",failures)
	quit(int(failures>0))
