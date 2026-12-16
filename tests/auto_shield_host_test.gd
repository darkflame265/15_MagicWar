extends "res://tests/engine6_campaign_practice_parity_test.gd"
const Items=preload("res://player/run_items.gd")
const Icons=preload("res://ui/upgrades/run_item_icons.gd")
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var items:=Items.new()
	items.reset(7)
	assert(items.definition("auto_shield").price==35 and items.eligible("auto_shield"))
	assert(Icons.texture("auto_shield")==Icons.texture("shield"))
	assert(items.acquire("auto_shield") and not items.eligible("auto_shield"))
	items.reset(8)
	assert(items.rank_of("auto_shield")==0)
	var shield:=PlayerShield.new()
	shield.sync_automatic(true,20.0,Vector2.ZERO)
	assert(shield.automatic and shield.active)
	shield.press(20.0)
	assert(shield.active and not shield.automatic)
	shield.sync_automatic(false,20.0,Vector2.ZERO)
	assert(shield.active and not shield.automatic)
	shield.release(true)
	assert(shield.is_protecting())
	shield.reset()
	assert(not shield.is_protecting() and not shield.automatic)
	var h:=IndependentBattleHost.new()
	assert(h.has_method("campaign_auto_shield"))
	assert(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(300,400)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,BattalionBattle.Role.RANGED,0,0,0,1000,16,1000,1,1]),Rect2(0,0,1600,900),false,false,true,true))
	assert(h.campaign_player_init(Vector2(650,400),100.0,16.0))
	var mana:=100.0
	var raised:=false
	var lowered:=false
	var blocked:=false
	for i in 125:
		assert(h.campaign_auto_shield(0.0,mana))
		assert(h.request_tick())
		h.campaign_sync()
		var f:=h.frame_info()
		mana=float(f.shield_mana)
		if f.auto_shield_active:
			raised=true
			assert(mana<100.0)
		elif raised:
			lowered=true
		for event in h.campaign_events():
			if event[0]==15:blocked=true
		assert(float(f.player_hp)==100.0)
	assert(raised and lowered and blocked)
	h.shutdown()
	# Both real entry paths must enable the item in the authored duel.
	var arena=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_process(false)
	arena.set_physics_process(false)
	arena._campaign_unlocks=BattleUnlocks.new()
	arena._campaign_unlocks.saves_enabled=false
	if arena._development_maps==null:
		printerr("AUTO_SHIELD_HOST requires --dev-maps")
		arena.free()
		quit(1)
		return
	for practice in [false,true]:
		setup_mode(arena,LOC.LORD_DUEL,practice)
		exercise_duel(arena,str(practice))
	arena.free()
	print("AUTO_SHIELD_HOST ","PASS" if failures==0 else "FAIL"," native item, reset, manual priority, mana, auto raise/release, projectile block; duel checks=",checks," failures=",failures)
	quit(int(failures>0))

func exercise_duel(a,label: String) -> void:
	const DT:=1.0/60.0
	var p: Vector2=a.bodies[0]
	check(not a._duel_auto_shield_enabled(),label+" no item")
	check(a.run_items.acquire("auto_shield"),label+" acquire")
	check(a._duel_auto_shield_enabled(),label+" duel enabled")
	a._begin_entry_combat()
	a.bullets.clear()
	a.barriers.mana[0]=50.0
	a.bullets.spawn(p+Vector2(50,30),Vector2(-1000,0),1,2.0,1.0)
	a._update_duel_auto_shield(DT,false)
	check(not a.player_shield.active and a.barriers.mana[0]>50.0,label+" miss ignored, normal regeneration")
	a.bullets.clear()
	a.bullets.spawn(p+Vector2(50,0),Vector2(-1000,0),1,2.0,1.0)
	a._player_hit_immune_until=a.barriers.clock+1.0
	a._update_duel_auto_shield(DT,false)
	check(not a.player_shield.active,label+" immune player does not auto raise")
	a._player_hit_immune_until=-INF
	var mana: float=a.barriers.mana[0]
	a._update_duel_auto_shield(DT,false)
	check(a.player_shield.automatic and a.player_shield.active and is_equal_approx(a.barriers.mana[0],mana-0.2),label+" native threat, upkeep once")
	var hit: Vector2=a.bullets.advance(DT,a.barriers,PackedVector2Array([p,p+Vector2(500,0)]),false,PackedVector4Array(),Rect2(p-Vector2(1000,1000),Vector2(2000,2000)),Rect2(),PackedFloat32Array([3,30]),a.player_shield,p)
	check(hit.x==0.0 and a.bullets.count==0 and is_equal_approx(a.barriers.mana[0],mana-2.2),label+" actual native projectile block and impact cost")
	a.player_shield.press(a.barriers.mana[0])
	mana=a.barriers.mana[0]
	a._update_duel_auto_shield(DT,false)
	check(a.player_shield.active and not a.player_shield.automatic and a.barriers.mana[0]==mana,label+" manual takeover")
	a.player_shield.reset()
	a.bullets.clear()
	a.bullets.spawn(p+Vector2(50,0),Vector2(-1000,0),1,2.0,1.0)
	a.barriers.mana[0]=0.0
	a._update_duel_auto_shield(DT,false)
	check(not a.player_shield.active,label+" insufficient mana")
	a.barriers.mana[0]=50.0
	a._update_duel_auto_shield(DT,false)
	a.bullets.clear()
	for i in 10:a._update_duel_auto_shield(DT,false)
	check(not a.player_shield.active and not a.player_shield.automatic,label+" automatic release")
	a.player_shield.reset()
