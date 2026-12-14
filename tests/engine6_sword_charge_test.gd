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
			meta.append_array(PackedFloat64Array([0,ROLE.WARRIOR,i+1,0,1,100,14,100,1,1]))
	check(h.setup(ids,points,faces,meta,FIELD,false,false,true,true),"sword fixture setup")
	check(h.configure_terrain(PackedVector2Array([Vector2(470,0),Vector2(470,1200)]) if wall else PackedVector2Array(),true,true,true),"sword terrain")
	check(h.configure_render(canvas.get_canvas_item(),atlases),"sword render")
	check(h.campaign_player_init(Vector2(1800,900) if army else Vector2(320,500),100,14),"sword player")
	return h

func retreat() -> void:
	var h:=setup()
	var player:=Vector2(320,500)
	var started:=-1
	var locked:=-1
	var finished:=-1
	var origin:=Vector2.ZERO
	for i in 90:
		player.x+=380.0/60.0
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
		if pose[0]==7:
			if locked<0:
				locked=i
				origin=pose[1]
			check(pose[5] and pose[2].is_equal_approx(Vector2.RIGHT),"locked retreat axis")
		elif locked>=0:
			finished=i
			break
	check(started>=0 and locked-started>=14 and locked-started<=16,"quarter-second windup")
	check(finished>locked and h.frame_info().player_hp==97.0,"retreat at 380 caught for exactly three damage")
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
	for i in 24:
		player.x+=380.0/60.0
		h.campaign_player_body(player,14,false)
		tick(h)
		if h.campaign_special_visual(1)[0]==7:
			locked=true
			break
	check(locked,"dodge dash starts")
	var origin:Vector2=h.campaign_special_visual(1)[1]
	for i in 20:
		# Same normal movement speed, change direction after seeing lock.
		player.y+=380.0/60.0
		h.campaign_player_body(player,14,false)
		tick(h)
		var pose:=h.campaign_special_visual(1)
		if pose[0]==0:break
		check(pose[0]==7 and pose[2].is_equal_approx(Vector2.RIGHT),"no homing during dodge")
	var end:Vector2=h.campaign_unit(1)[1]
	check(h.frame_info().player_hp==100.0,"lateral dodge avoids damage")
	check(end.distance_to(origin)<=280.01 and is_equal_approx(end.y,origin.y),"straight bounded dash")
	if wall:check(end.x<=456.01 and end.x>=454.0,"wall stops dash")
	else:check(is_equal_approx(end.distance_to(origin),280.0),"unobstructed full distance")
	h.shutdown()

func interruptions() -> void:
	for during_dash in [false,true]:
		var h:=setup()
		tick(h)
		if during_dash:
			for i in 20:
				tick(h)
				if h.campaign_special_visual(1)[0]==7:break
		check(h.campaign_special_visual(1)[0]==(7 if during_dash else 6),"interruptible action phase")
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
		check(h.campaign_special_visual(1)[0]==0,"undead warrior unchanged")
	h.shutdown()

func run() -> void:
	canvas=Node2D.new()
	root.add_child(canvas)
	for atlas: Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:
		atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	retreat()
	dodge_and_wall(false)
	dodge_and_wall(true)
	interruptions()
	army_contact()
	canvas.free()
	print("SWORD_CHARGE_TEST checks=",checks," failures=",failures)
	quit(int(failures>0))
