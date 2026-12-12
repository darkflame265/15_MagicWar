extends SceneTree
const Deployment=preload("res://battlefield/legion_deployment.gd")
var checks:=0
var failures:=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=8:printerr("FAIL ",label)

func run() -> void:
	var b:=BattalionBattle.new()
	b.setup_gate_room(Rect2(0,0,1600,960),BarrierSystem.new(),BattleSpells.new())
	b.squads.clear()
	b.counts=Vector2i.ZERO
	for role in [BattalionBattle.Role.CLERIC,BattalionBattle.Role.MAGE,BattalionBattle.Role.RANGED,BattalionBattle.Role.KNIGHT,BattalionBattle.Role.SKELETON,BattalionBattle.Role.GIANT_SKELETON,BattalionBattle.Role.SHIELD]:
		b._add_squad(0,role,Vector2(200,480),Vector2.ZERO,2,true)
	var d:=Deployment.new()
	d.use_portal_march=true
	var entry:=Vector2(200,480)
	d.stage(b,entry,PackedVector2Array([Vector2(225,340),Vector2(225,620)]))
	check(d.march_enabled and d.pending()==14,"mixed class lane plan")
	var ordered:=d.queue.duplicate()
	var last_rank:=-1
	for u in ordered:
		var rank:=d.rank(u.field_role)
		check(rank>=last_rank,"class priority monotonic")
		last_rank=rank
	var first:=d.march_origins[d.march_lanes[0]]
	d.start(0.0)
	for tick in 15:d.advance(b,first,tick/60.0)
	d.advance(b,first,0.25)
	check(d.arrival_count>0,"blocked first lane still releases from another lane")
	check(ordered[0].active and ordered[0].position!=first,"first class uses alternate lane")
	check(d.pending()==14,"walking units prevent premature import")
	for tick in range(16,360):
		d.advance(b,entry,tick/60.0)
		if d.pending()==0:break
	check(d.pending()==0 and d.arrival_count==14,"all mixed units complete")
	check(d.finished<6.0,"bounded clear entry duration")
	for i in ordered.size():
		var u: BattalionBattle.Soldier=ordered[i]
		check(u.active and not u.deployment_pending and u.position==d.march_targets[i],"actual parking position")
		check(u.previous==u.position and u.velocity==Vector2.ZERO,"settled interpolation")
		for j in i:
			var v: BattalionBattle.Soldier=ordered[j]
			check(u.position.distance_to(v.position)>=u.hit_radius+v.hit_radius,"final body spacing")
	print("PORTAL_MARCH_UNIT checks=",checks," failures=",failures," lanes=",d.march_origins.size()," finish_clock=",d.finished)
	quit(int(failures>0))
