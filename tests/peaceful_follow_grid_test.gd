extends SceneTree
# The candidate executes the production sequential follow loop, changing only
# its broadphase. Compare every position/velocity/route state against full scan.
const DT:=1.0/60.0
const FIELD:=Rect2(0,0,2400,1600)
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)
func fixture(n:int,wall:bool)->VillageA:
	var v:=VillageA.new()
	v.area=BattleStage.new()
	v.area.battle=BattalionBattle.new()
	v.area.barriers=BarrierSystem.new()
	v.area.spells=BattleSpells.new()
	v.map_field=FIELD
	var b:=v.area.battle
	b.setup_gate_room(FIELD,v.area.barriers,v.area.spells)
	if wall:b.cover.add_footprint(PackedVector2Array([Vector2(950,500),Vector2(1000,500),Vector2(1000,740),Vector2(950,740)]),true)
	b._add_squad(0,BattalionBattle.Role.SKELETON,Vector2(500,500),Vector2.ZERO,n,true)
	for i in n:
		var u:BattalionBattle.Soldier=b.squads[0].soldiers[i]
		# Include coincident pairs, cell boundaries and distant rows.
		u.position=Vector2(300+(i%12)*62,300+floori(i/12.0)*75)
		if i%13==1:u.position=b.squads[0].soldiers[i-1].position
		u.previous=u.position
	return v
func exercise(n:int,wall:bool)->void:
	var old:=fixture(n,wall)
	var fresh:=fixture(n,wall)
	var a:=old._living_allies()
	var b:=fresh._living_allies()
	var work_old:=0
	var work_new:=0
	var goals_old:=0
	var goals_new:=0
	var exact:=true
	for tick in 60:
		var player:=Vector2(1100+tick*2,650+sin(tick*.1)*65)
		old.area.battle.clock+=DT
		fresh.area.battle.clock+=DT
		old._follow_party(a,player,DT,false)
		fresh._follow_party(b,player,DT,true)
		work_old+=old.follow_pair_checks
		work_new+=fresh.follow_pair_checks
		goals_old+=old.follow_goal_checks
		goals_new+=fresh.follow_goal_checks
		if old._follow_goals!=fresh._follow_goals:exact=false
		for i in n:
			if a[i].position!=b[i].position or a[i].previous!=b[i].previous or a[i].velocity!=b[i].velocity or a[i].attack_direction!=b[i].attack_direction or a[i].travel.route_state!=b[i].travel.route_state:
				exact=false
				break
		if not exact:break
	check(exact,"exact sequential follow n="+str(n)+" wall="+str(wall))
	check(work_new<=work_old and (n<16 or work_new<work_old),"candidate work reduced")
	check(goals_new<=goals_old and (n<16 or goals_new<goals_old),"goal reservation work reduced")
	print("FOLLOW_GRID n=",n," wall=",wall," exact=",exact," pairs=",work_old,"/",work_new," goals=",goals_old,"/",goals_new)
func run()->void:
	exercise(5,false)
	exercise(16,false)
	exercise(64,false)
	exercise(64,true)
	print("PEACEFUL_FOLLOW_GRID checks=",checks," failures=",failures)
	quit(int(failures>0))
