extends SceneTree
const ROLE=BattalionBattle.Role
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func tick(h: IndependentBattleHost) -> void:
	h.request_tick()
	h.campaign_sync()

func run() -> void:
	var b:=BattalionBattle.new()
	b.setup_gate_room(Rect2(0,0,1600,960),BarrierSystem.new(),BattleSpells.new())
	b._add_squad(1,ROLE.WARRIOR,Vector2(800,480),Vector2.ZERO,1)
	b._add_squad(0,ROLE.WARRIOR,Vector2(300,480),Vector2.ZERO,1,true)
	b._add_squad(0,ROLE.SKELETON,Vector2(200,480),Vector2.ZERO,1,true)
	var human:=b.squads[0].soldiers[0]
	var warrior:=b.squads[1].soldiers[0]
	var weak:=b.squads[2].soldiers[0]
	check(human.max_hp==12 and not human.undead,"human sword infantry")
	check(warrior.max_hp==6 and warrior.undead and weak.max_hp==1,"separate undead warrior stats")
	check(warrior.skeleton.speed==180 and warrior.skeleton.attack_interval==1 and is_equal_approx(warrior.skeleton.windup_time,.30),"warrior melee timing")
	check(BattalionBattle.recruited_role(ROLE.WARRIOR)==ROLE.WARRIOR and BattalionBattle.recruited_role(ROLE.TRAVELER)==ROLE.SKELETON,"recruitment preserves role")
	var h:=IndependentBattleHost.new()
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(300,400)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.MAGE,0,0,0,100,14,100,1,1]),Rect2(0,0,1600,1000),false,false,true,true),"mage host")
	h.configure_terrain(PackedVector2Array(),true,true,true)
	h.campaign_player_init(Vector2(700,400),100,14)
	h.campaign_set_mage_projectiles(true)
	var locked_aim:=Vector2.INF
	var locked_pos:=Vector2.INF
	var shot_origins:=PackedVector2Array()
	var fire_ticks:=0
	var previous_fire: float=-INF
	var barrage_seen:=false
	for i in 900:
		tick(h)
		var state:=h.campaign_ranged_state(1)
		if state.is_empty():break
		var fire: float=state[3]
		if is_finite(fire) and not is_finite(previous_fire):
			fire_ticks=0
			# Ordinary mage windup .60; special .80. Allow one tick of clock rounding.
			barrage_seen=fire-float(i+1)/60.0>.70
		if is_finite(fire) and barrage_seen:
			fire_ticks+=1
			if fire_ticks==36:
				locked_aim=state[4]
				locked_pos=h.campaign_unit(1)[1]
				h.campaign_player_body(Vector2(700,640),14,false)
			elif fire_ticks>36 and shot_origins.size()<3:
				check(state[4].distance_to(locked_aim)<0.01,"committed aim unchanged")
				check(h.campaign_unit(1)[1].distance_to(locked_pos)<0.01,"committed caster stationary")
		for event: Array in h.campaign_events():
			if event[0]==5 and barrage_seen:shot_origins.append(event[4])
		previous_fire=fire
		if shot_origins.size()>=3:break
	check(locked_aim.is_finite(),"special windup reached lock")
	check(shot_origins.size()==3,"three committed waves")
	if shot_origins.size()==3:
		check(shot_origins[0].distance_to(shot_origins[1])<0.01 and shot_origins[0].distance_to(shot_origins[2])<0.01,"three identical launch origins")
	h.shutdown()
	print("WARRIOR_BARRAGE checks=",checks," failures=",failures)
	quit(int(failures>0))
