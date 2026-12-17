extends SceneTree
# Offline diagnostic: production attack scheduler + native projectile/beam owner.
# Stationary/moving unarmored Traveler targets, no AI attacks, allies or terrain.
const Engine6 = preload("res://battlefield/army/engine6_campaign.gd")
const FIELD := Rect2(0,0,1600,1000)
const PLAYER := Vector2(430,500)
const TARGET := Vector2(980,500)
const HP := 100000.0
const DT := 1.0/60.0
var a: Node2D
var owner: Node2D
var failures:=0

func _initialize()->void:run.call_deferred()

func measure(kind:int, circles:int, speed:int, scenario:String, seed:int, ticks:int)->Dictionary:
	var h=owner.host
	var points:=PackedVector2Array([TARGET])
	if scenario=="crowd":
		for offset in [Vector2(42,0),Vector2(0,42),Vector2(0,-42),Vector2(42,42),Vector2(42,-42),Vector2(84,0),Vector2(84,42),Vector2(84,-42),Vector2(126,0)]:points.append(TARGET+offset)
	var ids:=PackedInt64Array()
	var faces:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in points.size():
		ids.append(i+1)
		faces.append(Vector2.LEFT)
		meta.append_array(PackedFloat64Array([1,BattalionBattle.Role.TRAVELER,i,0,0,HP,14,HP,1,1]))
	if not h.setup(ids,points,faces,meta,FIELD,false,false,false,true) or not h.configure_terrain(PackedVector2Array(),true,true,true) or not h.campaign_player_init(PLAYER,HP,14):
		failures+=1
		return {}
	h.campaign_sync()
	a.weapons=BattleWeapons.new()
	a.weapons.volley.rank=circles
	a.weapons.volley.cast_speed=1.0+speed*0.1
	a.weapons.volley.beam_rank=kind if kind<=4 else 0
	a.weapons.volley.shell_rank=kind-4 if kind>4 else 0
	a.rng.seed=seed
	a.fire_at=0.0
	a.barriers.clock=0.0
	a.player_support.reset()
	var begin_hp:=0.0
	var begin_primary:=0.0
	var warm:=120
	for i in range(warm+ticks):
		var time:float=(i+1)*DT
		a.barriers.clock=time
		# Each manual tick has the production per-physics-frame portal cache scope.
		a._portal_cache.clear()
		var aim:=TARGET
		if scenario=="moving":
			aim.y+=sin(time*2.0)*130.0
			if not h.campaign_external_pose(1,aim,Vector2(0,cos(time*2.0)*260.0),Vector2.LEFT):failures+=1
		a._advance_arcane_attack(true,aim)
		if not h.request_tick():failures+=1;break
		h.campaign_sync()
		h.campaign_events()
		if i==warm-1:
			for id in ids:begin_hp+=float(h.campaign_unit(id)[4])
			begin_primary=float(h.campaign_unit(1)[4])
	var end_hp:=0.0
	for id in ids:end_hp+=float(h.campaign_unit(id)[4])
	var primary:=begin_primary-float(h.campaign_unit(1)[4])
	var damage:=begin_hp-end_hp
	h.shutdown()
	return {"weapon":kind,"circles":circles,"speed":speed,"scenario":scenario,"seed":seed,"ticks":ticks,"damage":damage,"primary_damage":primary,"dps":damage/(ticks*DT),"primary_dps":primary/(ticks*DT)}

func run()->void:
	if DisplayServer.get_name()!="headless" or OS.get_environment("MAGICWAR_TEST_USER_DIR").is_empty():quit(2);return
	var args:=OS.get_cmdline_user_args()
	var scenario:=args[0] if not args.is_empty() else "single"
	var seed:=int(args[1]) if args.size()>1 else 1731
	var ticks:=int(args[2]) if args.size()>2 else 360
	var subset:=args[3] if args.size()>3 else "all"
	if scenario not in ["single","moving","crowd"] or ticks<120 or ticks>3600 or subset not in ["all","smoke"]:quit(2);return
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a._reaper_opening.clear()
	a._reaper_presentation.clear()
	a._reaper_corridor=null
	a.battle=BattalionBattle.new()
	a.battle.setup_prologue(FIELD,a.barriers,a.spells)
	a.bodies[0]=PLAYER
	owner=Engine6.new()
	a._engine6=owner
	var build_id:String=owner.host.native_build_id()
	var rows:Array=[]
	for kind in range(9):
		for circles in range(5):
			for speed in range(5):
				if subset=="smoke" and not (circles in [0,4] and speed in [0,4] and kind in [0,4,8]):continue
				var row:=measure(kind,circles,speed,scenario,seed,ticks)
				if row.is_empty():break
				rows.append(row)
		if failures>0:break
	a._engine6=null
	owner.free()
	a.free()
	var out:=FileAccess.open("user://weapon_dps.json",FileAccess.WRITE)
	out.store_string(JSON.stringify({"schema":1,"scenario":scenario,"rows":rows,"failures":failures,"tick_rate":60,"warmup_ticks":120,"native_build_id":build_id,"fixture":"unarmored externally posed Traveler; production arena scheduler and native host","hp_per_target":HP}))
	out.close()
	print("WEAPON_DPS rows=",rows.size()," failures=",failures," path=",ProjectSettings.globalize_path("user://weapon_dps.json"))
	quit(1 if failures else 0)
