extends SceneTree
const ROLE=BattalionBattle.Role
const FIELD=Rect2(0,0,2400,1200)
var checks:=0
var failures:=0
var canvas: Node2D
var atlases: Array[RID]=[]

func _initialize() -> void:run.call_deferred()

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok

func tick(h: IndependentBattleHost) -> void:
	h.request_tick()
	h.campaign_sync()

func setup(undead:=false,wall:=false,army:=false) -> IndependentBattleHost:
	var h:=IndependentBattleHost.new()
	var points:=PackedVector2Array([Vector2(200,500)])
	var ids:=PackedInt64Array([1])
	var faces:=PackedVector2Array([Vector2.RIGHT])
	var meta:=PackedFloat64Array([1,ROLE.WARRIOR,0,0,int(undead),12,14,12,1,1])
	if army:
		for i in 2:
			points.append(Vector2(320+i*28,500))
			ids.append(i+2)
			faces.append(Vector2.LEFT)
			meta.append_array(PackedFloat64Array([0,ROLE.SKELETON,i+1,0,1,100,14,100,1,1]))
	check(h.setup(ids,points,faces,meta,FIELD,false,false,true,true),"sword fixture setup")
	check(h.configure_terrain(PackedVector2Array([Vector2(470,0),Vector2(470,1200)]) if wall else PackedVector2Array(),true,true,true),"sword terrain")
	check(h.configure_render(canvas.get_canvas_item(),atlases),"sword render")
	check(h.campaign_player_init(Vector2(1800,900) if army else Vector2(320,500),100,14),"sword player")
	return h

func retreat(full_speed: bool) -> void:
	var h:=setup()
	var player:=Vector2(320,500)
	var started:=-1
	var warning_locked:=-1
	var lock_pos:=Vector2.ZERO
	var locked:=-1
	var finished:=-1
	var origin:=Vector2.ZERO
	for i in 90:
		player.x+=(380.0 if full_speed else 180.0)/60.0
		h.campaign_player_body(player,14,false)
		tick(h)
		var pose:=h.campaign_special_visual(1)
		if pose[0]==6 and started<0:
			started=i
			check(pose[2].is_equal_approx(Vector2.RIGHT),"windup direction")
			check(is_equal_approx(pose[1].distance_to(pose[3]),280.0),"warning actual maximum reach")
			var checksum: String=h.statistics().checksum
			h.present(1.0,true,FIELD)
			check(h.statistics().special_visuals==1 and h.statistics().checksum==checksum,"windup renders authoritative state")
		if pose[0]==6 and pose[5]:
			if warning_locked<0:
				warning_locked=i
				lock_pos=h.campaign_unit(1)[1]
			check(h.campaign_unit(1)[1]==lock_pos,"locked warning stationary")
			check(pose[2].is_equal_approx(Vector2.RIGHT),"locked warning axis")
			check(h.frame_info().player_hp==100.0,"warning does not deal damage")
		if pose[0]==7:
			if locked<0:
				locked=i
				origin=pose[1]
			check(pose[5] and pose[2].is_equal_approx(Vector2.RIGHT),"locked retreat axis")
		elif locked>=0:
			finished=i
			break
	check(started>=0 and warning_locked-started>=17 and warning_locked-started<=19,"0.30 second aim")
	check(locked-warning_locked>=11 and locked-warning_locked<=13,"0.20 second locked warning")
	check(locked-started>=29 and locked-started<=31,"0.50 second total windup")
	check(finished>locked and h.frame_info().player_hp==(100.0 if full_speed else 97.0),"full speed retreat escapes; slower retreat hit once")
	check(is_equal_approx(h.campaign_unit(1)[1].distance_to(origin),280.0),"charge continues after player hit to range cap")
	for i in 90:
		var at:Vector2=h.campaign_unit(1)[1]
		h.campaign_player_body(at+Vector2(120,0),14,false)
		tick(h)
		check(h.campaign_special_visual(1)[0]==0,"cooldown prevents immediate repeat")
	h.shutdown()

func dodge_and_wall(wall: bool) -> void:
	var h:=setup(false,wall)
	var player:=Vector2(320,500)
	player.x+=380.0/60.0
	h.campaign_player_body(player,14,false)
	tick(h)
	check(h.campaign_special_visual(1)[0]==6,"dodge windup")
	if wall:check(h.campaign_special_visual(1)[3].x<470.0,"warning clipped by wall")
	var locked:=false
	var origin:=Vector2.ZERO
	var fixed_end:=Vector2.ZERO
	for i in 36:
		player.x+=380.0/60.0
		h.campaign_player_body(player,14,false)
		tick(h)
		var pose:=h.campaign_special_visual(1)
		if pose[0]==6 and pose[5]:
			locked=true
			origin=pose[1]
			fixed_end=pose[3]
			break
	check(locked,"direction lock visible before dash")
	var dashed:=false
	for i in 36:
		player.y+=380.0/60.0
		h.campaign_player_body(player,14,false)
		tick(h)
		var pose:=h.campaign_special_visual(1)
		if pose[0]==0:break
		check(pose[5] and pose[2].is_equal_approx(Vector2.RIGHT),"no homing after lock")
		if pose[0]==6:
			check(pose[1]==origin and pose[3]==fixed_end,"fixed warning position and endpoint")
		if pose[0]==7:dashed=true
	check(dashed,"dodge dash starts after warning")
	var end:Vector2=h.campaign_unit(1)[1]
	check(h.frame_info().player_hp==100.0,"lateral dodge avoids damage")
	check(end.distance_to(origin)<=280.01 and is_equal_approx(end.y,origin.y),"straight bounded dash")
	if wall:check(end.x<=456.01 and end.x>=454.0,"wall stops dash")
	else:check(is_equal_approx(end.distance_to(origin),280.0),"unobstructed full distance")
	h.shutdown()

func interruptions() -> void:
	for phase in [0,1,2]:
		var h:=setup()
		tick(h)
		if phase>0:
			for i in 36:
				tick(h)
				var pose:=h.campaign_special_visual(1)
				if (phase==1 and pose[0]==6 and pose[5]) or (phase==2 and pose[0]==7):break
		var current:=h.campaign_special_visual(1)
		check(current[0]==(7 if phase==2 else 6) and current[5]==(phase>0),"interruptible action phase")
		var at:Vector2=h.campaign_unit(1)[1]
		check(h.campaign_lightning_field(at),"stun accepted")
		tick(h)
		check(h.campaign_special_visual(1)[0]==0 and h.campaign_unit(1)[9]>h.frame_info().clock,"stun cancels charge")
		check(h.campaign_unit(1)[1]==at and h.frame_info().player_hp==100.0,"stun stops movement and contact")
		h.shutdown()

func army_contact() -> void:
	var h:=setup(false,false,true)
	var began:=false
	for i in 60:
		tick(h)
		var pose:=h.campaign_special_visual(1)
		if pose[0]==6 or pose[0]==7:began=true
		elif began:break
	check(began,"royal swordsman charges army target")
	check(h.campaign_unit(2)[4]==97.0 and h.campaign_unit(3)[4]==97.0,"both victims hit exactly once")
	h.shutdown()
	h=setup(true)
	for i in 25:
		tick(h)
		check(h.campaign_special_visual(1)[0]==0,"unsupported enemy undead fixture cannot charge")
	h.shutdown()

func allied_charge(boss:=false,wall:=false) -> void:
	var h:=IndependentBattleHost.new()
	var points:=PackedVector2Array([Vector2(200,500),Vector2(320,500),Vector2(348,500),Vector2(280,518)])
	var ids:=PackedInt64Array([1,2,3,4])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT,Vector2.RIGHT])
	var meta:=PackedFloat64Array([0,ROLE.WARRIOR,0,0,1,6,14,6,1,1,
		1,9 if boss else ROLE.TRAVELER,1,0,0,100,14,100,1,1,
		1,ROLE.TRAVELER,2,0,0,100,14,100,1,1,
		0,ROLE.TRAVELER,3,0,1,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,FIELD,false,false,true,true),"allied fixture setup")
	check(h.configure_terrain(PackedVector2Array([Vector2(470,0),Vector2(470,1200)]) if wall else PackedVector2Array(),true,true,true),"allied terrain")
	check(h.configure_render(canvas.get_canvas_item(),atlases),"allied render")
	check(h.campaign_player_init(Vector2(350,500),100,14),"player in allied charge lane")
	var began:=false
	var dashed:=false
	var finished:=false
	var boss_hits:=0
	var origin:=Vector2.ZERO
	for i in 100:
		tick(h)
		for event in h.campaign_events():
			if int(event[0])==18 and int(event[1])==1 and int(event[2])==2:
				boss_hits+=1
				check(float(event[3])==2.0,"boss hit uses ally sword damage")
		var pose:=h.campaign_special_visual(1)
		if pose[0]==6 and not began:
			began=true
			h.present(1.0,true,FIELD)
			check(h.statistics().special_visuals==1 and h.statistics().fx_cooldown_rings==1,"allied warning and ring render")
		if pose[0]==7 and not dashed:
			dashed=true
			origin=pose[1]
			h.present(1.0,true,FIELD)
			check(h.statistics().special_visuals==1,"allied dash visual")
		elif pose[0]==0 and dashed:
			finished=true
			break
	check(began and dashed and finished,"allied charge complete")
	check(h.frame_info().player_hp==100.0 and h.campaign_unit(4)[4]==100.0,"player and friendly body unharmed")
	check(h.campaign_unit(3)[4]==98.0,"second enemy hit exactly once")
	if boss:check(boss_hits==1,"one boss event per charge")
	else:check(h.campaign_unit(2)[4]==98.0,"first enemy hit exactly once")
	if wall:check(h.campaign_unit(1)[1].x<=456.01,"ally stops at wall")
	else:check(h.campaign_unit(1)[1].distance_to(origin)<=280.01,"ally bounded charge")
	h.shutdown()

func close_weak_targets() -> void:
	# Real one-HP basic skeletons must be eligible, even in melee range.
	for distance in [32.0, 175.0, 199.0]:
		var h:=IndependentBattleHost.new()
		var meta:=PackedFloat64Array([1,ROLE.WARRIOR,0,0,0,12,14,12,1,1,0,ROLE.SKELETON,1,0,1,1,14,1,1,1])
		check(h.setup(PackedInt64Array([1,2]),PackedVector2Array([Vector2(500,500),Vector2(500+distance,500)]),PackedVector2Array([Vector2.RIGHT,Vector2.LEFT]),meta,FIELD,false,false,true,true),"weak skeleton setup")
		h.configure_terrain(PackedVector2Array(),true,true,true)
		h.campaign_player_init(Vector2(1800,900),100,14)
		tick(h)
		check(h.campaign_special_visual(1)[0]==6,"charge prioritizes weak skeleton at "+str(distance))
		for i in 60:tick(h)
		check(h.campaign_unit(2)[4]==0,"charge kills weak skeleton")
		h.shutdown()

func independent_specials() -> void:
	# Very slow normal attack cadence makes any accidental shared gate obvious.
	var h:=IndependentBattleHost.new()
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(300,500)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.WARRIOR,0,0,0,100,14,100,1,.1]),FIELD,false,false,true,true),"independent charge setup")
	h.configure_terrain(PackedVector2Array(),true,true,true)
	h.campaign_player_init(Vector2(332,500),1000,14)
	var starts:Array[float]=[]
	var last:=0
	for i in 330:
		if i>0 and last==0:
			var at:Vector2=h.campaign_unit(1)[1]
			h.campaign_player_body(at+Vector2(32,0),14,false)
		tick(h)
		var phase:int=h.campaign_special_visual(1)[0]
		if phase==6 and last!=6:starts.append(float(h.frame_info().clock))
		last=phase
	check(starts.size()>=2,"charge repeats despite ordinary cooldown")
	if starts.size()>=2:check(starts[1]-starts[0]>=3.999 and starts[1]-starts[0]<4.6,"charge independent four second timer")
	h.shutdown()
	for team in [0,1]:
		var meta:=PackedFloat64Array([team,ROLE.KNIGHT,0,0,1-team,96,20,96,1,1,1-team,ROLE.TRAVELER,1,0,team,100,14,100,1,1])
		check(h.setup(PackedInt64Array([1,2]),PackedVector2Array([Vector2(400,400),Vector2(450,400)]),PackedVector2Array([Vector2.RIGHT,Vector2.LEFT]),meta,FIELD,false,false,true,true),"close knight setup")
		h.configure_terrain(PackedVector2Array(),true,true,true)
		h.campaign_player_init(Vector2(1800,900),100,14)
		tick(h)
		check(h.campaign_special_visual(1)[0]==2,"close knight prioritizes thrust team "+str(team))
		for i in 60:tick(h)
		check(h.campaign_unit(2)[4]<100,"close knight damages opposing target")
		h.shutdown()
	# After the first thrust, a nearby opponent still gets a normal whirl
	# during the special cooldown (no waiting for another special).
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(300,400)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1]),FIELD,false,false,true,true),"knight basic fallback setup")
	h.configure_terrain(PackedVector2Array(),true,true,true)
	h.campaign_player_init(Vector2(350,400),1000,14)
	var thrust_seen:=false
	for i in 90:
		tick(h)
		var mode:int=h.campaign_special_visual(1)[0]
		if mode==4:thrust_seen=true
		if thrust_seen and mode==0:break
	var whirl_seen:=false
	var after_thrust:float=h.frame_info().player_hp
	for i in 90:
		var at:Vector2=h.campaign_unit(1)[1]
		h.campaign_player_body(at+Vector2(55,0),14,false)
		tick(h)
		if h.campaign_special_visual(1)[0]==1:whirl_seen=true
		if whirl_seen and h.frame_info().player_hp<after_thrust:break
	check(thrust_seen and whirl_seen and h.frame_info().player_hp<after_thrust,"knight uses normal whirl during thrust cooldown")
	h.shutdown()
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(300,400)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.MAGE,0,0,0,100,14,100,1,.1]),FIELD,false,false,true,true),"independent mage setup")
	h.configure_terrain(PackedVector2Array(),true,true,true)
	h.campaign_player_init(Vector2(700,400),1000,14)
	h.campaign_set_mage_projectiles(true)
	var casts:Array[float]=[]
	var was_firing:=false
	var bypassed_basic:=false
	for i in 1320:
		tick(h)
		var state:=h.campaign_ranged_state(1)
		var fire:float=state[3]
		if is_finite(fire) and not was_firing and fire-float(h.frame_info().clock)>.70:
			casts.append(float(h.frame_info().clock))
			bypassed_basic=bypassed_basic or float(state[5])>float(h.frame_info().clock)
		was_firing=is_finite(fire)
	check(casts.size()>=2 and bypassed_basic,"mage barrage independent from slow basic cooldown")
	h.shutdown()

func cooldown_display() -> void:
	for retained in [false,true]:
		var h:=setup()
		h.set_local_info_retention(retained)
		h.present(1.0,true,FIELD)
		check(h.statistics().fx_cooldown_rings==0,"ready sword has no initial ring")
		tick(h)
		var started:float=h.frame_info().clock
		h.present(1.0,true,FIELD)
		check(h.campaign_special_visual(1)[0]==6 and h.statistics().fx_cooldown_rings==1,"ring begins with windup")
		var at:Vector2=h.campaign_unit(1)[1]
		h.campaign_lightning_field(at)
		tick(h)
		h.present(1.0,true,FIELD)
		check(h.campaign_special_visual(1)[0]==0 and h.statistics().fx_cooldown_rings==1,"stun cancels charge but retains ring")
		h.campaign_player_body(Vector2(2100,900),14,false)
		for i in 118:tick(h)
		var checksum:String=h.statistics().checksum
		h.present(1.0,true,FIELD)
		check(h.statistics().fx_cooldown_rings==1 and h.statistics().checksum==checksum,"mid cooldown rendering only")
		h.present(1.0,true,Rect2(2000,800,350,300))
		check(h.statistics().fx_cooldown_rings==0,"offscreen ring culled")
		while h.frame_info().clock<started+4.25:tick(h)
		h.present(1.0,true,FIELD)
		check(h.statistics().fx_cooldown_rings==0,"ring expires after four seconds")
		h.shutdown()
	var h:=setup(true)
	tick(h)
	h.present(1.0,true,FIELD)
	check(h.statistics().fx_cooldown_rings==0,"unsupported enemy undead fixture has no charge ring")
	h.shutdown()
	h=setup()
	tick(h)
	h.queue_command(1,1,1000,Vector2.RIGHT)
	tick(h)
	h.present(1.0,true,FIELD)
	check(h.campaign_unit(1)[4]==0 and h.statistics().fx_cooldown_rings==0,"dead sword has no ring")
	h.shutdown()

func run() -> void:
	canvas=Node2D.new()
	root.add_child(canvas)
	for atlas: Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:
		atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	retreat(true)
	retreat(false)
	dodge_and_wall(false)
	dodge_and_wall(true)
	interruptions()
	army_contact()
	allied_charge()
	allied_charge(false,true)
	allied_charge(true)
	close_weak_targets()
	independent_specials()
	cooldown_display()
	canvas.free()
	print("SWORD_CHARGE_TEST checks=",checks," failures=",failures)
	quit(int(failures>0))
