extends SceneTree
const B=preload("res://battlefield/army/battalion_battle.gd")
const ROLE=B.Role
var checks:=0
var failures:=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func make_battle() -> BattalionBattle:
	var b:=B.new()
	b.setup_prologue(Rect2(0,0,3200,2000),BarrierSystem.new(),BattleSpells.new())
	return b
func spawn(b: BattalionBattle,role: int,n: int,dead: bool,eligible:=true) -> Array:
	var result: Array=[]
	var group_size:=1 if role==ROLE.KNIGHT else (3 if role==ROLE.CLERIC else n)
	for first in range(0,n,group_size):
		var size:=mini(group_size,n-first)
		b._add_squad(1,role,Vector2(1200,900),Vector2.ZERO,size)
		var squad=b.squads[-1]
		for u in squad.soldiers:
			u.recruitable_after_defeat=eligible
			if dead:u.hp=0
			result.append(u)
		if dead:
			squad.count=0
			b.counts.y-=size
	return result
func role_counts(b: BattalionBattle) -> Dictionary:
	var counts: Dictionary={}
	for squad in b.squads:
		if squad.team==0:
			counts[squad.role]=int(counts.get(squad.role,0))+squad.count
	return counts
func independent_trials() -> void:
	var random:=RandomNumberGenerator.new()
	random.seed=123456
	for p in [0,15,20,25,35,40,100]:
		for n in [0,1,2,7,28,500]:
			var total:=0.0
			var squared:=0.0
			var min_count: int=n
			var max_count:=0
			for i in 1000:
				var selected:=B.recruitment_rolls(n,p,false,random)
				var q:=selected.size()
				check(q>=0 and q<=n and (selected.is_empty() or (selected[0]>=0 and selected[-1]<n)),"valid independent selection")
				total+=q
				squared+=q*q
				min_count=mini(min_count,q)
				max_count=maxi(max_count,q)
			var mean: float=n*p/100.0
			var variance: float=mean*(1.0-p/100.0)
			check(absf(total/1000.0-mean)<=maxf(.01,5.0*sqrt(variance/1000.0)),"binomial mean")
			var actual_variance:=squared/1000.0-pow(total/1000.0,2)
			check(absf(actual_variance-variance)<=maxf(.08,variance*.35),"binomial variance")
			check(B.recruitment_rolls(n,p,true,random).size()>=mini(1,n),"first guarantee")
			if n==28 and p==40:
				check(min_count<11 and max_count>12,"not quota rounding")
				print("INDEPENDENT_SAMPLE count=28 p=40 mean=",total/1000.0," variance=",actual_variance," min=",min_count," max=",max_count)
	# Compare selected indices to a separately replayed per-corpse stream.
	for i in 200:
		var a:=RandomNumberGenerator.new()
		var b:=RandomNumberGenerator.new()
		a.seed=i;b.seed=i
		var expected:=PackedInt32Array()
		for j in 28:
			if b.randi_range(0,99)<40:expected.append(j)
		check(B.recruitment_rolls(28,40,false,a)==expected,"exact individual trials")
	check(B.recruitment_percent()==40 and B.recruitment_percent(100)==100,"future absolute rate resolver")
	check(B.recruitment_percent(110)==100 and B.recruitment_percent(0)==0,"rate bounds")
func settlement() -> void:
	var b:=make_battle()
	var history: Dictionary={ROLE.SKELETON:true,ROLE.RANGED:true}
	var eligible:Array=[]
	for role in [ROLE.TRAVELER,ROLE.RANGED,ROLE.SHIELD,ROLE.MAGE,ROLE.CLERIC,ROLE.KNIGHT,ROLE.GIANT_SKELETON]:
		eligible.append_array(spawn(b,role,8,true))
	var living:=spawn(b,ROLE.TRAVELER,1,false)
	var escaped:=spawn(b,ROLE.TRAVELER,1,true,false)
	var claimed:=spawn(b,ROLE.TRAVELER,1,true)
	claimed[0].recruitment_claimed=true
	var plan:=b.victory_recruitment_plan(991,history,false)
	var repeated:=b.victory_recruitment_plan(991,history,false)
	check(plan.selected==repeated.selected and plan.roles==repeated.roles,"same seed/pool exact")
	var different:=b.victory_recruitment_plan(992,history,false)
	check(plan.selected!=different.selected,"seed affects corpse selection")

	check(plan.eligible.size()==56,"eligible only")
	for u in living+escaped+claimed:check(not plan.selected.has(u),"ineligible excluded")
	var map:=BattleStage.new()
	map.battle=b
	map.recruitment_seed=991
	map.recruitment_history=history
	map.recruit_fallen_enemies(Vector2(500,500))
	check(b.counts.x==0,"not before clear")
	map.cleared=true
	map.recruit_fallen_enemies(Vector2(500,500))
	check(map.victory_eligible==56 and map.victory_recruits==plan.selected.size(),"settlement exact rolls")
	check(role_counts(b)==plan.roles,"actual role mapping")
	for u in eligible:check(u.recruitment_claimed,"all opportunities consumed")
	for u in living+escaped:check(not u.recruitment_claimed,"ineligible not mutated")
	for role in plan.roles:check(history.has(role),"role acquisition shared")
	var count:=b.counts.x
	map.recruit_fallen_enemies(Vector2(500,500))
	check(b.counts.x==count and b.raise_fallen_enemies(Vector2(500,500)).is_empty(),"no repeat claim even direct helper")
	var next:=make_battle()
	next.deploy_survivors(b.send_survivors(Vector2(500,500)),PackedInt32Array([0,0,0,0,0]))
	check(next.counts.x==count and role_counts(next)==plan.roles,"carry exact recruited composition")
	print("RECRUIT_MIXED eligible=",map.victory_eligible," recruited=",count," roles=",plan.roles)
func first_and_repeat() -> void:
	var history: Dictionary={}
	for i in 2:
		var b:=make_battle()
		spawn(b,ROLE.KNIGHT,1,true)
		var map:=BattleStage.new()
		map.battle=b
		map.recruitment_seed=0
		map.recruitment_history=history
		map.cleared=true
		map.recruit_fallen_enemies(Vector2(500,500))
		if i==0:check(map.victory_recruits==1 and history.has(ROLE.KNIGHT),"first knight guaranteed")
		else:
			var random:=RandomNumberGenerator.new()
			random.seed=hash([0,int(ROLE.KNIGHT)])
			check(map.victory_recruits==B.recruitment_rolls(1,40,false,random).size(),"no repeated first guarantee")
	var b:=make_battle()
	spawn(b,ROLE.TRAVELER,5,true)
	var opening:=BattleStage.new()
	opening.battle=b
	opening.cleared=true
	opening.recruitment_guaranteed=true
	opening.recruit_fallen_enemies(Vector2(500,500))
	check(opening.victory_recruits==5,"opening guarantee")
	var empty:=BattleStage.new()
	empty.battle=make_battle()
	empty.cleared=true
	empty.recruit_fallen_enemies(Vector2(500,500))
	check(empty.victory_recruits==0 and empty.victory_eligible==0 and empty._recruited_at_victory,"empty victory valid")
func full_override_and_display() -> void:
	var b:=make_battle()
	var eligible:=spawn(b,ROLE.TRAVELER,28,true)
	eligible.append_array(spawn(b,ROLE.KNIGHT,3,true))
	var excluded:=spawn(b,ROLE.TRAVELER,2,true,false)
	var map:=BattleStage.new()
	map.battle=b
	map.cleared=true
	map.recruitment_override_percent=100
	map.recruit_fallen_enemies(Vector2(500,500))
	check(map.victory_eligible==31 and map.victory_recruits==31 and map.victory_recruit_rate==100.0,"100 percent all eligible")
	check(map.victory_recruit_notice.contains("+31") and map.victory_recruit_notice.contains("100.0%"),"100 percent display")
	for u in excluded:check(not u.recruitment_claimed,"override does not recruit ineligible")
	var zero:=BattleStage.new()
	zero.battle=make_battle()
	spawn(zero.battle,ROLE.TRAVELER,4,true)
	zero.recruitment_history={ROLE.SKELETON:true}
	zero.recruitment_override_percent=0
	zero.cleared=true
	zero.recruit_fallen_enemies(Vector2(500,500))
	check(zero.victory_recruits==0 and zero.victory_eligible==4 and zero.victory_recruit_rate==0.0,"zero success valid")
	check(zero.victory_recruit_notice.contains("+0") and zero.victory_recruit_notice.contains("0.0%"),"zero result display")
	var menu:=UpgradeMenu.new()
	check(menu.recruitment_probability_lines()[0].contains("40%") and not menu.recruitment_probability_lines()[1].contains("%"),"base stats")
	menu.recruitment_override_percent=100
	check(menu.recruitment_probability_lines()[0].contains("100%"),"effective stats")
	menu.free()

# Replay production selection for each class with an independent RNG and
# literal threshold 40, not the implementation's probability resolver.
func common_rate_all_roles() -> void:
	var b:=make_battle()
	var groups: Dictionary={}
	var known: Dictionary={}
	for role in [ROLE.TRAVELER,ROLE.RANGED,ROLE.SHIELD,ROLE.MAGE,ROLE.CLERIC,ROLE.KNIGHT,ROLE.GIANT_SKELETON]:
		var result:=B.recruited_role(role)
		groups[result]=spawn(b,role,12,true)
		known[result]=true
	for stage_seed in 128:
		var plan:=b.victory_recruitment_plan(stage_seed,known,false)
		var expected: Dictionary={}
		var expected_roles: Dictionary={}
		for role in groups:
			var random:=RandomNumberGenerator.new()
			random.seed=hash([stage_seed,int(role)])
			for soldier in groups[role]:
				if random.randi_range(0,99)<40:
					expected[soldier]=true
					expected_roles[role]=int(expected_roles.get(role,0))+1
		check(plan.selected==expected and plan.roles==expected_roles,"all seven roles exact common 40 percent "+str(stage_seed))
	var menu:=UpgradeMenu.new()
	menu.recruitment_override_percent=60
	check(menu.recruitment_probability_lines()[0].contains("60%"),"common override display")
	menu.recruitment_opening_guarantee=true
	check(menu.recruitment_probability_lines()[0].contains("100%"),"opening guarantee display")
	menu.free()

func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	independent_trials()
	settlement()
	first_and_repeat()
	full_override_and_display()
	common_rate_all_roles()
	print("PROB_RECRUITMENT checks=",checks," failures=",failures)
	quit(int(failures>0))
