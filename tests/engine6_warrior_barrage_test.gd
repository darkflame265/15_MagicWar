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

func warrior_art(unit: BattalionBattle.Soldier) -> void:
	var atlases := preload("res://battlefield/army/engine6_campaign.gd").ATLASES
	check(atlases[11] == SkeletonPose.WARRIOR_ATLAS and atlases[11].get_size() == Vector2(960,1920), "warrior atlas slot and dimensions")
	var directions := [2,1,0,1,2,3,4,3]
	for i in 8:
		unit.skeleton.facing = Vector2.from_angle(i * PI / 4.0)
		var frame := SkeletonPose.live_frame(unit,Vector2.ZERO,0.0,0.0)
		check(frame[1] == Rect2(directions[i]*192,0,192,192) and (frame[0].x.x < 0) == (i in [3,4,5]), "warrior facing "+str(i))
	var start := unit.position
	var rows := [1,8,2,9]
	for tick_index in range(1, 81):
		unit.previous = unit.position
		unit.position += Vector2.RIGHT
		var frame := SkeletonPose.live_frame(unit,Vector2.ZERO,tick_index,0.0)
		var step := tick_index / 20.0 + (unit.formation_index & 7) * 0.5
		check(frame[1].position.y == 192 * rows[int(step) % 4], "distance-based walk")
		check(absf(frame[0].origin.y) <= 1.0, "restrained bob")
		check(frame == SkeletonPose.live_frame(unit,Vector2.ZERO,tick_index,0.0), "same tick redraw")
	unit.position = start
	unit.previous = start
	unit.velocity = Vector2.RIGHT * 180.0
	check(SkeletonPose.live_frame(unit,Vector2.ZERO,81.0,0.0)[1].position.y == 0, "blocked warrior stands still")
	unit.skeleton.swing_at = 0.3
	check(SkeletonPose.live_frame(unit,Vector2.ZERO,0.0,0.0)[1].position.y == 576, "sword raised")
	unit.skeleton.swing_at = -INF
	unit.skeleton.strike_until = 0.18
	check(SkeletonPose.live_frame(unit,Vector2.ZERO,0.03,0.0)[1].position.y == 768, "sword slash")
	check(SkeletonPose.live_frame(unit,Vector2.ZERO,0.15,0.0)[1].position.y == 960, "sword follow through")
	var canvas := Node2D.new()
	root.add_child(canvas)
	var h := IndependentBattleHost.new()
	var textures: Array[RID] = []
	var sizes := PackedVector2Array()
	for atlas: Texture2D in atlases:
		textures.append(atlas.get_rid())
		sizes.append(atlas.get_size())
	textures.append(BulletField.projectile_atlas().get_rid())
	var bounds := Rect2(0,0,1600,960)
	var meta := PackedFloat64Array([0,ROLE.SKELETON,0,0,1,1,14,1,1,1,0,ROLE.WARRIOR,1,0,1,6,14,6,1,1])
	check(h.setup(PackedInt64Array([1,2]),PackedVector2Array([Vector2(200,300),Vector2(300,300)]),PackedVector2Array([Vector2.RIGHT,Vector2.RIGHT]),meta,bounds,false,false,true,true),"mixed melee roster")
	check(h.configure_render(canvas.get_canvas_item(),textures) and h.configure_body_batch(sizes),"warrior renderer")
	tick(h)
	h.present(1.0,true,bounds,true)
	check(h.statistics().batch_sprites==2 and h.statistics().body_batches==2,"native warrior and bare skeleton use separate textures")
	h.shutdown()
	canvas.free()

func check_sword_contact() -> void:
	var host := IndependentBattleHost.new()
	var meta := PackedFloat64Array([0,ROLE.WARRIOR,0,0,1,6,16,6,1,1, 1,ROLE.WARRIOR,1,0,0,12,16,12,1,1])
	check(host.setup(PackedInt64Array([1,2]),PackedVector2Array([Vector2(400,400),Vector2(435,400)]),PackedVector2Array([Vector2.RIGHT,Vector2.LEFT]),meta,Rect2(0,0,1600,960),false,false,true,true),"warrior duel setup")
	host.configure_terrain(PackedVector2Array(),true,true,true)
	host.campaign_player_init(Vector2(100,100),20,14)
	for i in 40:
		tick(host)
	check(host.campaign_unit(1)[4]==3 and host.campaign_unit(2)[4]==10,"native first contact: kingdom 3, undead 2")
	host.shutdown()

func run() -> void:
	check_sword_contact()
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
	check(BattleMelee.attack_power(b,human,3)==3 and BattleMelee.attack_power(b,warrior,3)==2 and BattleMelee.attack_power(b,weak,2)==1,"script kingdom, undead and weak power")
	warrior_art(warrior)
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
