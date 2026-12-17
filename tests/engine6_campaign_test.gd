extends SceneTree
const LOC=DevelopmentMapMenu.Location
const ROLE=BattalionBattle.Role
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func test_native() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3,4])
	var points:=PackedVector2Array([Vector2(120,120),Vector2(700,120),Vector2(120,300),Vector2(700,300)])
	var facings:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.RIGHT,Vector2.LEFT])
	# Current HP must not be reset on upload, and all normal roles include
	# the two newly supported melee archetypes.
	var meta:=PackedFloat64Array([0,ROLE.GIANT_SKELETON,0,0,1,80,26,37,1,1,1,ROLE.KNIGHT,1,0,0,96,20,96,1,1,0,ROLE.CLERIC,2,0,1,12,14,12,1,1,1,ROLE.RANGED,3,0,0,12,14,12,1,1])
	check(h.setup(ids,points,facings,meta,Rect2(0,0,900,600),false,false,true,true),"native mixed roster setup")
	check(h.configure_terrain(PackedVector2Array(),true,true,true),"empty terrain legal")
	h.campaign_sync()
	check(h.campaign_unit(1)[4]==37.0,"current health imported")
	check(h.campaign_player_init(Vector2(400,400),17.0,14.0),"player init")
	check(h.queue_command(1,1,6.0,Vector2.LEFT),"native hit command")
	check(h.request_tick(),"native advance")
	h.campaign_sync()
	check(h.campaign_unit(1)[4]==31.0 and h.frame_info().player_hp==17.0,"native HP authority")
	var events:=h.campaign_events()
	check(events.size()>0 and events[0][0]==1 and events[0][2]==1,"ordered damage event")
	check(h.campaign_events().is_empty(),"events drained exactly once")
	check(h.queue_command(1,2,999.0,Vector2.RIGHT),"native lethal hit")
	h.request_tick()
	h.campaign_sync()
	check(h.campaign_unit(2)[4]==0.0 and not h.campaign_unit(2)[5],"native death state")
	events=h.campaign_events()
	var deaths:=0
	for event: Array in events:
		if event[0]==2 and event[2]==2:
			deaths+=1
	check(deaths==1,"one native death event")
	check(h.campaign_roster().size()==4,"stage boundary full export")
	check(h.statistics().campaign and h.statistics().completed==2,"native ticks")
	check(h.campaign_unit_stats(1,160.0,1.2,1.1),"generic unit stat command")
	h.request_tick()
	h.campaign_sync()
	check(is_equal_approx(h.campaign_unit(1)[4],62.0),"native item health ratio preserved")
	h.shutdown()
	# The legacy host API still accepts the original seven-column format.
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(100,100)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([0,ROLE.SKELETON,0,0,1,10,14]),Rect2(0,0,600,600),false,false,true),"Engine5 compatibility")
	h.shutdown()

func tick_host(h: IndependentBattleHost,n: int) -> void:
	for i in n:
		h.request_tick()
		h.campaign_sync()

func test_knight() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(400,300),Vector2(455,300),Vector2(345,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.RIGHT])
	var meta:=PackedFloat64Array([0,ROLE.KNIGHT,0,0,1,96,20,96,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true),"knight setup")
	# Isolate blade geometry from the restored ranged retreat behavior.
	h.campaign_lightning_field(Vector2(400,300))
	tick_host(h,16)
	check(h.campaign_unit(2)[4]==100.0 and h.campaign_unit(3)[4]==100.0 and h.campaign_special_visual(1)[0]==2,"close thrust takes precedence over whirl")
	tick_host(h,29)
	check(h.campaign_unit(2)[4]<100.0 or h.campaign_unit(3)[4]<100.0,"close thrust contacts an opposing unit")
	h.shutdown()
	check(h.setup(PackedInt64Array([1,2]),PackedVector2Array([Vector2(200,300),Vector2(450,300)]),PackedVector2Array([Vector2.RIGHT,Vector2.LEFT]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1,0,ROLE.CLERIC,1,0,1,500,14,500,1,1]),Rect2(0,0,900,700),false,false,true,true),"ally-targeted thrust setup")
	h.campaign_player_init(Vector2(400,300),30.0,14.0)
	tick_host(h,30)
	check(h.frame_info().player_hp==30.0,"thrust telegraph")
	tick_host(h,24)
	check(h.frame_info().player_hp==20.0,"thrust hits once")
	check(h.campaign_unit(1)[1].x>400.0,"thrust moves knight")
	h.shutdown()

func test_player_weapons() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(250,300),Vector2(350,300),Vector2(180,440)])
	var faces:=PackedVector2Array([Vector2.LEFT,Vector2.LEFT,Vector2.LEFT])
	var meta:=PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true),"native weapon setup")
	h.campaign_player_init(Vector2(100,300),30.0,14.0)
	check(h.campaign_player_weapon(0,Vector2(100,300),Vector2.RIGHT,7,850,4,6),"laser command")
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==93.0 and h.campaign_unit(2)[4]==93.0 and h.campaign_unit(3)[4]==100.0,"laser pierce and line geometry")
	check(h.campaign_player_weapon(2,Vector2(100,300),Vector2.RIGHT,4,200,1,PI/4),"flame command")
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==89.0 and h.campaign_unit(2)[4]==93.0 and h.campaign_unit(3)[4]==100.0,"flame range and cone")
	check(h.campaign_player_weapon(1,Vector2(100,300),Vector2.RIGHT,2,1280,2,0),"volley command")
	tick_host(h,9)
	check(h.campaign_unit(1)[4]==87.0,"volley projectile hit")
	h.campaign_player_shield(96.0,20.0)
	tick_host(h,65)
	check(h.frame_info().player_hp==30.0 and h.frame_info().shield_mana<20.0,"shield blocks enemy fire and spends mana")
	var boundary := 0
	for event in h.campaign_events():
		if event[0]==15 and event[3]==0:
			boundary += 1
			check(is_equal_approx(event[4].distance_to(Vector2(100,300)),96.0) and is_equal_approx(event[5].length(),1.0),
				"boundary shield feedback uses actual contact and normal")
	check(boundary>0,"shield emits swept boundary contact")
	h.shutdown()

func test_native_weapon_terrain_and_twin() -> void:
	var h := IndependentBattleHost.new()
	var meta := PackedFloat64Array([1, ROLE.RANGED, 0, 0, 0, 100, 14, 100, 1, 1,
		1, ROLE.RANGED, 1, 0, 0, 100, 14, 100, 1, 1])
	check(h.setup(PackedInt64Array([1, 2]), PackedVector2Array([Vector2(180, 300), Vector2(260, 300)]),
		PackedVector2Array([Vector2.LEFT, Vector2.LEFT]), meta, Rect2(0, 0, 900, 700),
		false, false, true, true), "twin terrain fixture")
	check(h.configure_terrain(PackedVector2Array([Vector2(220, 180), Vector2(220, 420)]), true, true, true),
		"solid terrain between targets")
	h.campaign_player_init(Vector2(100, 300), 30.0, 14.0)
	check(h.campaign_player_weapon(4,Vector2(100, 300),Vector2.RIGHT,7,850,3,6),"twin beam command")
	tick_host(h, 1)
	check(h.campaign_unit(1)[4] == 93.0, "overlapping twin beams share damage ownership")
	check(h.campaign_unit(2)[4] == 100.0, "twin beams stop at solid terrain")
	h.campaign_player_weapon(0,Vector2(100, 300),Vector2.RIGHT,7,850,4,6)
	h.campaign_player_weapon(2,Vector2(100, 300),Vector2.RIGHT,4,200,1,PI/4)
	tick_host(h, 1)
	check(h.campaign_unit(1)[4] == 82.0 and h.campaign_unit(2)[4] == 100.0,
		"single laser and flame stop at solid terrain")
	h.shutdown()

func test_native_arcane_shell() -> void:
	var h := IndependentBattleHost.new()
	var ids := PackedInt64Array([1,2,3,4])
	var points := PackedVector2Array([Vector2(710,300),Vector2(717,350),Vector2(724,250),Vector2(725,397)])
	var faces := PackedVector2Array([Vector2.LEFT,Vector2.LEFT,Vector2.LEFT,Vector2.LEFT])
	var meta := PackedFloat64Array()
	for i in ids.size():
		meta.append_array(PackedFloat64Array([1,ROLE.RANGED,i,0,0,100,14,100,1,1]))
	var field := Rect2(0,0,1200,900)
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"shell fixture")
	h.campaign_player_init(Vector2(80,300),30,14)
	check(h.campaign_arcane_projectile(4,Vector2(650,300),Vector2(950,300),2,760,1,false,field),"rank four shell command")
	tick_host(h,5)
	check(h.campaign_unit(1)[4] == 98 and h.campaign_unit(2)[4] == 99 and h.campaign_unit(3)[4] == 99
		and h.campaign_unit(4)[4] == 100,"shell direct damage and two closest splash contacts")
	tick_host(h,13)
	check(h.campaign_unit(1)[4] == 98 and h.campaign_unit(2)[4] == 98 and h.campaign_unit(3)[4] == 98,
		"delayed echo excludes the direct target")
	h.shutdown()

func native_sigil_position(sigil: bool) -> float:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,900)
	var meta := PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1])
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(220,300)]),
		PackedVector2Array([Vector2.LEFT]),meta,field,false,false,true,true),"sigil troop fixture")
	h.campaign_player_init(Vector2(80,300),30,14)
	h.campaign_arcane_projectile(0,Vector2(180,300),Vector2(420,300),2,1280,1,false,field,sigil)
	tick_host(h,18)
	check(h.campaign_unit(1)[4]==98,"sigil preserves direct projectile damage")
	var position: Vector2 = h.campaign_unit(1)[1]
	h.shutdown()
	return position.x

func test_native_arcane_sigil() -> void:
	check(native_sigil_position(true) < native_sigil_position(false),
		"direct sigil hit slows fleeing troop without changing damage")

func test_native_arcane_relay(beam: bool, shell_rank := 0) -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,900)
	var points := PackedVector2Array([Vector2(700,300),Vector2(755,390),Vector2(850,300)])
	var meta := PackedFloat64Array()
	for i in points.size():
		meta.append_array(PackedFloat64Array([1,ROLE.RANGED,i,0,0,100,14,100,1,1]))
	check(h.setup(PackedInt64Array([1,2,3]),points,PackedVector2Array([Vector2.LEFT,Vector2.LEFT,Vector2.LEFT]),
		meta,field,false,false,true,true),"relay fixture")
	check(h.configure_terrain(PackedVector2Array([Vector2(795,190),Vector2(795,470)]),true,true,true),"relay wall")
	h.campaign_player_init(Vector2(80,300),30,14)
	if beam:
		check(h.campaign_arcane_beam(1,PackedVector2Array([Vector2(620,300)]),Vector2(950,300),2,1000,false,field,false,2),
			"relay beam command")
	else:
		var speed := ArcaneShell.SPEED if shell_rank>0 else 1280.0
		check(h.campaign_arcane_projectile(shell_rank,Vector2(620,300),Vector2(950,300),2,speed,1,false,field,false,2),
			"ricochet projectile command")
	tick_host(h,26)
	check(h.campaign_unit(1)[4]==98 and h.campaign_unit(2)[4]==98 and h.campaign_unit(3)[4]==100,
		"relay excludes the source and cannot choose a target behind a wall")
	var launches := 0
	var arrivals := 0
	var trails := 0
	for event in h.campaign_events():
		launches += int(event[0]==10)
		arrivals += int(event[0]==11)
		if event[0]==16:
			trails += 1
			check(event[4].distance_squared_to(event[5])>0.01,"relay trail reports a real flight segment")
	check(launches==1 and arrivals==1,"relay impact does not trigger another chain")
	check((trails>0)==(not beam and shell_rank==0),"only relay bolts produce legacy trail segments")
	h.shutdown()

func test_native_arcane_beam_pulses() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,900)
	var points := PackedVector2Array([Vector2(700,300),Vector2(870,300)])
	var meta := PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])
	check(h.setup(PackedInt64Array([1,2]),points,PackedVector2Array([Vector2.LEFT,Vector2.LEFT]),
		meta,field,false,false,true,true),"arcane beam fixture")
	h.campaign_player_init(Vector2(80,300),30,14)
	var portals := PackedVector2Array([Vector2(500,295),Vector2(500,305)])
	check(h.campaign_arcane_beam(4,portals,Vector2(990,300),5,1000,false,field,false),"final beam command")
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==100,"beam extends before opening damage")
	tick_host(h,3)
	check(h.campaign_unit(1)[4]==95,"overlapping portals share opening damage")
	tick_host(h,27)
	check(h.campaign_unit(1)[4]==75 and h.campaign_unit(2)[4]==100,"five timed pulses stop on first target")
	var visible_samples := 0
	for event in h.campaign_events():
		if event[0]==9 and event[6]>0.0:
			visible_samples+=1
	check(visible_samples>=10,"native beam reports geometry for the current artwork")
	h.shutdown()

func test_native_arcane_lock() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,900)
	var points := PackedVector2Array([Vector2(710,300),Vector2(710,390)])
	var meta := PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])
	check(h.setup(PackedInt64Array([1,2]),points,PackedVector2Array([Vector2.LEFT,Vector2.LEFT]),
		meta,field,false,false,true,true),"guided fixture")
	h.campaign_player_init(Vector2(80,300),30,14)
	check(h.campaign_arcane_projectile(0,Vector2(640,300),points[1],2,1280,1,true,field),"guided bolt command")
	tick_host(h,10)
	check(h.campaign_unit(1)[4]==100 and h.campaign_unit(2)[4]==98,"guided bolt selects the cursor target")
	h.shutdown()

func test_native_arcane_live_view() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,800)
	var ids := PackedInt64Array([1,2,3])
	var points := PackedVector2Array([Vector2(600,300),Vector2(600,360),Vector2(600,240)])
	var faces := PackedVector2Array([Vector2.LEFT,Vector2.LEFT,Vector2.LEFT])
	var meta := PackedFloat64Array()
	for i in ids.size():
		meta.append_array(PackedFloat64Array([1,ROLE.RANGED,i,0,0,100,14,100,1,1]))
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"current-view retarget fixture")
	h.campaign_player_init(Vector2(100,300),30,14)
	h.campaign_lightning_field(points[0])
	tick_host(h,1)
	var old_view := Rect2(0,0,1000,330)
	var new_view := Rect2(0,280,1000,300)
	var lock: Array = h.campaign_arcane_lock(points[0],Vector2(100,300),old_view)
	check(not lock.is_empty() and lock[0]==1 and lock[1]==points[0] and lock[2]==14,"native lock matches visible target and radius")
	check(h.campaign_arcane_projectile(0,Vector2(350,300),points[0],2,1280,1,true,old_view,false,0,1),"guided cast accepts shared lock ID")
	tick_host(h,2)
	h.queue_command(1,1,1000,Vector2.RIGHT)
	check(h.campaign_set_view(new_view),"camera movement updates native retarget window")
	tick_host(h,25)
	check(h.campaign_unit(2)[4]==98 and h.campaign_unit(3)[4]==100,"lost target reacquires newly visible target, not stale viewport")
	h.shutdown()

func test_native_arcane_guidance_budget() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1400,800)
	var points := PackedVector2Array([Vector2(170,300),Vector2(1090,300)])
	var meta := PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])
	check(h.setup(PackedInt64Array([1,2]),points,PackedVector2Array([Vector2.LEFT,Vector2.LEFT]),meta,field,false,false,true,true),"guided lifetime fixture")
	h.campaign_player_init(Vector2(100,300),30,14)
	h.campaign_lightning_field(points[0])
	h.campaign_lightning_field(points[1])
	tick_host(h,1)
	h.campaign_arcane_projectile(0,Vector2(100,300),points[0],2,1280,2,true,field)
	tick_host(h,1)
	h.queue_command(1,1,1000,Vector2.RIGHT)
	tick_host(h,50)
	check(h.campaign_unit(2)[4]==98,"primary guided bolt retains map-sized remaining travel after loss of a close target")
	h.shutdown()
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(136,300)]),PackedVector2Array([Vector2.LEFT]),
		PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1]),field,false,false,true,true),"final partial tick fixture")
	h.campaign_player_init(Vector2(80,300),30,14)
	h.campaign_lightning_field(Vector2(136,300))
	h.campaign_arcane_projectile(0,Vector2(100,300),Vector2(300,300),2,1280,0.01,false,field)
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==100 and h.frame_info().bullets==0,"unguided projectile cannot hit beyond its final fractional lifetime")
	h.shutdown()

func test_native_arcane_lock_reference() -> void:
	var h := IndependentBattleHost.new()
	var points := PackedVector2Array([Vector2(520,300),Vector2(530,300),Vector2(1250,300)])
	var ids := PackedInt64Array([1,2,3])
	var faces := PackedVector2Array([Vector2.LEFT,Vector2.LEFT,Vector2.LEFT])
	var meta := PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,1,ROLE.GIANT_SKELETON,1,0,0,100,26,100,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1])
	var field := Rect2(0,0,1500,800)
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"lock reference fixture")
	h.campaign_sync()
	var candidates: Array[CombatTarget] = []
	for i in 2:
		var target := CombatTarget.new()
		target.team=1
		target.hp=100
		target.max_hp=100
		target.position=points[i]
		target.hit_radius=14.0 if i==0 else 26.0
		candidates.append(target)
	var cursor := Vector2(500,300)
	var expected := ArcaneTargeting.pick(cursor,candidates)
	var chosen: Array = h.campaign_arcane_lock(cursor,Vector2(100,300),field)
	check(expected==candidates[1] and not chosen.is_empty() and chosen[0]==2,"native acquisition uses current radius-edge preference")
	var restricted: Array = h.campaign_arcane_lock(Vector2(1250,300),Vector2(100,300),Rect2(1100,0,400,800))
	check(restricted.is_empty(),"acquisition still enforces current 1000px player range")
	h.shutdown()

func test_native_guarded_beam_relay() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,800)
	var points := PackedVector2Array([Vector2(700,300),Vector2(755,390)])
	var meta := PackedFloat64Array([1,ROLE.SHIELD,0,0,0,100,17,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])
	check(h.setup(PackedInt64Array([1,2]),points,PackedVector2Array([Vector2.LEFT,Vector2.LEFT]),meta,field,false,false,true,true),"guarded beam relay fixture")
	h.campaign_player_init(Vector2(80,300),30,14)
	h.campaign_lightning_field(points[0])
	h.campaign_arcane_beam(1,PackedVector2Array([Vector2(620,300)]),Vector2(950,300),2,1000,false,field,false,2)
	tick_host(h,26)
	check(h.campaign_unit(1)[4]==99 and h.campaign_unit(2)[4]==98,"front guard reduces damage but does not suppress valid beam relay")
	var relay := 0
	for event in h.campaign_events():
		if event[0]==10:
			relay+=1
	check(relay==1,"guarded original ray chains exactly once")
	h.shutdown()

func test_native_shell_echo_preview() -> void:
	var shell := ArcaneShell.new()
	shell.present_native_flash(Vector2(300,300),ArcaneShell.FINAL,1.0,false)
	check(shell._native_echoes.size()==1 and shell.echoes.is_empty(),"native final shell schedules visual-only echo warning")
	check(is_equal_approx(shell._native_echoes[0].due,1.0+ArcaneShell.ECHO_DELAY),"echo warning uses current .18 second delay")
	shell.expire_native_echoes(1.1)
	check(shell._native_echoes.size()==1,"warning stays until echo")
	shell.expire_native_echoes(1.19)
	shell.present_native_flash(Vector2(300,300),ArcaneShell.FINAL,1.19,true)
	check(shell._native_echoes.is_empty() and shell.echoes.is_empty(),"echo effect does not reschedule native or legacy damage")
	shell.present_native_flash(Vector2(300,300),ArcaneShell.FINAL,2.0,false)
	shell.clear()
	check(shell._native_echoes.is_empty(),"map reset clears native echo warning")

func test_native_skills() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2])
	var points:=PackedVector2Array([Vector2(200,300),Vector2(500,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.SKELETON,0,0,1,10,14,10,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true),"skills setup")
	h.campaign_player_init(Vector2(100,300),30.0,14.0)
	h.queue_command(1,1,100.0,Vector2.RIGHT)
	tick_host(h,1)
	check(not h.campaign_raise(Vector2.INF),"no raise during fall")
	check(h.campaign_occupants().size()==1,"blink snapshot excludes corpses")
	tick_host(h,28)
	h.campaign_player_body(points[0],14.0,false)
	check(h.campaign_raise(Vector2.INF),"eligible allied grave")
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==10.0 and not h.campaign_unit(1)[5],"native raise starts rise phase")
	check(h.campaign_unit(1)[1].distance_to(points[0])>=31.0, "player resurrection lands outside the current player body")
	tick_host(h,25)
	check(h.campaign_unit(1)[5],"native raise completes")
	check(h.campaign_blink(Vector2(100,500)),"native blink command")
	tick_host(h,1)
	var before: Vector2=h.campaign_unit(2)[1]
	check(h.campaign_lightning_field(before),"native lightning field")
	tick_host(h,1)
	check(h.campaign_unit(2)[2]==Vector2.ZERO,"lightning field interrupts movement")
	tick_host(h,30)
	check(h.campaign_unit(2)[1].distance_to(before)<1.0,"lightning stun holds")
	h.shutdown()

func test_native_dash_projectile_parity() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,800)
	var ids := PackedInt64Array([1,2])
	var points := PackedVector2Array([Vector2(600,300),Vector2(300,300)])
	var faces := PackedVector2Array([Vector2.LEFT,Vector2.RIGHT])
	var meta := PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,0,ROLE.SHIELD,1,0,0,100,17,100,1,1])
	var dt := 1.0/60.0
	for mode in range(6):
		check(h.setup(ids,points,faces,meta,field,false,false,true,true),"dash projectile fixture "+str(mode))
		h.campaign_player_init(Vector2(100,100),30,14)
		tick_host(h,21)
		check(h.frame_info().bullets==1,"hostile bolt in flight before dash")
		var shot := Vector2.INF
		for event in h.campaign_events():
			if event[0]==5:
				shot=event[4]
		check(shot.is_finite(),"shot origin available")
		# Compare this same straight segment against the original BulletSimulation.
		var axis := Vector2.LEFT
		var origin := shot+axis*710.0*dt
		var center := origin-axis*16.0 if mode==5 else origin+axis*4.0
		var protected_time := dt if mode in [0,3] else (dt*0.5 if mode in [1,5] else 0.0)
		var durable := mode==4
		var shield := mode==3
		h.campaign_player_init(center,30,14)
		h.campaign_player_body(center,14,durable,protected_time)
		if shield:
			h.campaign_player_shield(96,20)
		tick_host(h,1)
		var old := BulletSimulation.new()
		old.spawn(origin,axis*710.0,1,1,1.0,0)
		var body := PackedVector2Array([center])
		# Legacy uses mixed-team units and body radius; body zero is the player.
		var units := PackedVector4Array([Vector4(0,0,0,0)])
		var shield_data := PackedVector4Array([Vector4(center.x,center.y,center.x,center.y),Vector4(96,20,0,0)]) if shield else PackedVector4Array()
		old.advance(dt,body,PackedVector4Array(),PackedVector4Array(),3.5,field,units,true,PackedFloat32Array([14]),shield_data,{}, {},PackedInt64Array([0]),PackedInt32Array([0]),protected_time)
		check(h.frame_info().bullets==old.get_count(),"dash collision matches original projectile lifetime "+str(mode))
		var expected_hp := 29.0 if mode==2 else 30.0
		check(h.frame_info().player_hp==expected_hp,"dash or durable HP protection preserves current behavior "+str(mode))
		if shield:
			check(h.frame_info().shield_mana==19.0,"active shield still absorbs during full dash")
		if mode==0:
			h.campaign_player_body(Vector2(100,100),14,false)
			tick_host(h,35)
			check(h.campaign_unit(2)[4]<100,"passed projectile still hits allied unit behind player")
		if mode==5:
			check(h.frame_info().bullets==1,"contact ends before protected tail, so projectile survives")
		if mode==1:
			check(h.frame_info().bullets==0,"final partial dash consumes tail contact but ignores HP damage")
		h.shutdown()

func test_native_blink_mobile() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1000,700)
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(200,300)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1]),field,false,false,true,true),"blink individual ranged fixture")
	h.campaign_player_init(Vector2(500,300),30,14)
	tick_host(h,12)
	var fire_at: float=h.campaign_ranged_state(1)[3]
	check(is_finite(fire_at),"ranged shot preparing before blink")
	h.campaign_blink(Vector2(500,450))
	tick_host(h,1)
	var state: Array=h.campaign_ranged_state(1)
	check(state[3]==fire_at and state[4].is_equal_approx(Vector2(500,450)),"blink retains valid mobile windup and recomputes aim without teleport velocity")
	tick_host(h,65)
	check(h.statistics().event_counts[5]==1 and h.frame_info().player_hp==29.0,"retargeted mobile shot releases at original deadline")
	h.shutdown()

func test_native_shield_chronological() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,800)
	var ids := PackedInt64Array([1,2])
	var points := PackedVector2Array([Vector2(600,300),Vector2(570,360)])
	var faces := PackedVector2Array([Vector2.LEFT,Vector2.LEFT])
	var meta := PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])
	var dt := 1.0/60.0
	for mode in 3:
		check(h.setup(ids,points,faces,meta,field,false,false,true,true),"chronological shield fixture "+str(mode))
		h.campaign_player_init(Vector2(100,330),30,14)
		tick_host(h,21)
		var origins := PackedVector2Array([Vector2.INF,Vector2.INF])
		var axes := PackedVector2Array([Vector2.ZERO,Vector2.ZERO])
		for event in h.campaign_events():
			if event[0]==5:
				var index: int=event[1]-1
				var target: Vector2=h.campaign_ranged_state(event[1])[4]
				axes[index]=event[4].direction_to(target)
				origins[index]=event[4]+axes[index]*710.0*dt
		check(h.frame_info().bullets==2 and origins[0].is_finite() and origins[1].is_finite(),"two ordered hostile shots exist")
		if not origins[0].is_finite() or not origins[1].is_finite():
			h.shutdown()
			continue
		var center := origins[0]+axes[0]*105.0
		if mode==1:
			# Both contacts occur strictly after time zero. Place the circle so
			# source 2 crosses before source 1, despite source 1 spawning first.
			var d := origins[1]-origins[0]
			var along := (105.0*105.0-101.0*101.0+d.length_squared())/(2.0*d.length())
			var side := d.normalized().orthogonal()
			if side.dot(axes[0])<0:
				side=-side
			center=origins[0]+d.normalized()*along+side*sqrt(maxf(0.0,105.0*105.0-along*along))
		elif mode==2:
			center=(origins[0]+origins[1])*0.5
		var times := PackedFloat32Array()
		for i in 2:
			var t := 0.0 if origins[i].distance_to(center)<=99.5 else Geometry2D.segment_intersects_circle(origins[i],origins[i]+axes[i]*710.0*dt,center,99.5)
			times.append(t)
		check(times[0]>=0 and times[1]>=0 and (times[1]<times[0] if mode!=2 else times[0]==times[1]),"fixture proves contact order or exact-time tie "+str(mode))
		var legacy := BulletField.new()
		root.add_child(legacy)
		var old_barriers := BarrierSystem.new()
		old_barriers.mana[0]=1.5
		var old_shield := PlayerShield.new()
		old_shield.press(100.0)
		for i in 2:
			legacy.spawn(origins[i],axes[i]*710.0,1,1.0,1.0)
		legacy.advance(dt,old_barriers,PackedVector2Array([center]),false,PackedVector4Array([Vector4.ZERO]),field,Rect2(),PackedFloat32Array([14]),old_shield,center)
		h.campaign_player_init(center,30,14)
		h.campaign_player_shield(96,1.5)
		tick_host(h,1)
		var absorbed := 0
		for event in h.campaign_events():
			if event[0]==15:
				absorbed+=1
				check(event[1]==(1 if mode==2 else 2),"earliest shield contact wins; stable spawn order breaks ties")
				var matched := false
				for i in range(0,legacy.impacts.size(),6):
					if int(legacy.impacts[i+4])==CombatEffects.PLAYER_SHIELD:
						matched=matched or Vector2(legacy.impacts[i],legacy.impacts[i+1]).distance_to(event[4])<0.1
				check(matched,"native impact location agrees with original chronological resolution")
		check(absorbed==1 and h.frame_info().shield_mana==0.0 and h.frame_info().bullets==legacy.count and old_barriers.mana[0]==0.0,"scarce mana absorbs exactly one and collapses")
		legacy.free()
		h.shutdown()

func test_native_shield_interior() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,800)
	var ids := PackedInt64Array([1,2])
	var points := PackedVector2Array([Vector2(600,300),Vector2(300,300)])
	var faces := PackedVector2Array([Vector2.LEFT,Vector2.RIGHT])
	var meta := PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,0,ROLE.SHIELD,1,0,0,100,17,100,1,1])
	for sufficient in [true,false]:
		check(h.setup(ids,points,faces,meta,field,false,false,true,true),"shield interior fixture")
		h.campaign_player_init(Vector2(100,100),30,14)
		tick_host(h,21)
		check(h.frame_info().bullets==1,"incoming hostile bolt exists before shield")
		var center := Vector2(560,300)
		h.campaign_player_init(center,30,14)
		h.campaign_player_shield(96,20.0 if sufficient else 0.5)
		tick_host(h,1)
		var contacts := 0
		for event in h.campaign_events():
			if event[0]==15:
				contacts += 1
				check(event[3]==1 and event[4].distance_to(center)<96 and is_equal_approx(event[5].length(),1.0),
					"interior purge stores exact world position rather than radius projection")
		if sufficient:
			check(contacts==1 and h.frame_info().shield_mana==19.0 and h.frame_info().bullets==0,"interior shot purged at ordinary mana cost")
		else:
			check(contacts==0 and h.frame_info().shield_mana==0.0,"insufficient mana collapses without a false absorption effect")
		h.shutdown()

func test_native_raise_queue_completion() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1800,1000)
	var ids := PackedInt64Array()
	var points := PackedVector2Array()
	var faces := PackedVector2Array()
	var meta := PackedFloat64Array()
	for i in 25:
		ids.append(i+1)
		points.append(Vector2(250+(i%5)*100,200+floori(i/5.0)*100))
		faces.append(Vector2.RIGHT)
		meta.append_array(PackedFloat64Array([0,ROLE.SKELETON,i,0,1,10,14,10,1,1]))
	# A priest may start a cast, but must release queued player graves.
	ids.append(26)
	points.append(Vector2(730,620))
	faces.append(Vector2.LEFT)
	meta.append_array(PackedFloat64Array([0,ROLE.CLERIC,25,0,1,100,14,100,1,1]))
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"staged E with 25 graves")
	h.campaign_player_init(Vector2(450,400),30,14)
	for i in range(1,26):
		h.queue_command(1,i,100,Vector2.RIGHT)
	tick_host(h,29)
	check(h.campaign_raise(Vector2.INF),"start staged raise")
	check(not h.campaign_raise(Vector2.INF),"duplicate queued request rejected")
	tick_host(h,1)
	var first: int=h.statistics().event_counts[4]
	check(h.frame_info().raising and first>0 and first<=20,"first tick raises only graves reached by the wave and respects the batch cap")
	check(not h.campaign_raise(Vector2.INF),"second cast rejected while first is running")
	for i in 46:
		if not h.frame_info().raising:
			break
		var before: int=h.statistics().event_counts[4]
		tick_host(h,1)
		check(h.statistics().event_counts[4]-before<=20,"each subsequent tick respects maximum batch")
	check(not h.frame_info().raising and h.statistics().event_counts[4]==25,"all 25 graves restored once")
	var completed := 0
	for event in h.campaign_events():
		if event[0]==12:
			completed += 1
			check(event[3]==25,"completion reports accepted landings")
		elif event[0]==4:
			check(event[1]==0,"player queue owns each revival, not grave priest")
	check(completed==1,"one completion event for the entire cast")
	h.shutdown()

func test_native_raise_failed_and_edge() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,600,600)
	var meta := PackedFloat64Array([0,ROLE.SKELETON,0,0,1,10,14,10,1,1])
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(300,300)]),PackedVector2Array([Vector2.RIGHT]),meta,field,false,false,true,true),"blocked E fixture")
	var walls := PackedVector2Array()
	for x in range(210,391,20):
		walls.append(Vector2(x,190))
		walls.append(Vector2(x,410))
	check(h.configure_terrain(walls,true,true,true),"no free landing inside four search rings")
	h.campaign_player_init(Vector2(100,100),30,14)
	h.queue_command(1,1,100,Vector2.RIGHT)
	tick_host(h,29)
	check(h.campaign_raise(Vector2.INF),"blocked grave can begin search")
	tick_host(h,33)
	check(not h.frame_info().raising and h.campaign_unit(1)[4]==0 and h.campaign_visual_state(1)==3,"failed landing leaves grave intact and visible")
	var failed := false
	for event in h.campaign_events():
		if event[0]==12:
			failed = event[3]==0
	check(failed,"zero-landings completion allows cooldown refund")
	check(h.campaign_raise(Vector2.INF),"failed grave reservation released")
	h.shutdown()
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(1,40)]),PackedVector2Array([Vector2.RIGHT]),meta,field,false,false,true,true),"edge E fixture")
	h.campaign_player_init(Vector2(300,240),30,14)
	h.queue_command(1,1,100,Vector2.RIGHT)
	tick_host(h,29)
	check(h.campaign_raise(Vector2.INF),"edge grave accepted")
	tick_host(h,42)
	var cover := FormationCover.new(BarrierSystem.new(),false,false,false,true)
	var expected := BattleSpells.nearby_landing(Vector2(1,40),PackedVector3Array([Vector3(300,240,14)]),field,cover,14)
	check(h.campaign_unit(1)[1].is_equal_approx(expected),"edge landing matches current BattleSpells search")
	h.shutdown()

func test_native_raise_footprints() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,800,800)
	var polygon := PackedVector2Array([Vector2(200,200),Vector2(600,200),Vector2(600,600),Vector2(200,600)])
	var edges := PackedVector2Array()
	for i in polygon.size():
		edges.append(polygon[i])
		edges.append(polygon[(i+1)%polygon.size()])
	var cover := FormationCover.new(BarrierSystem.new(),false,false,false,true)
	cover.add_footprint(polygon)
	var meta := PackedFloat64Array([0,ROLE.SKELETON,0,0,1,10,14,10,1,1])
	var player := Vector2(100,400)
	for point in [Vector2(400,400),Vector2(210,400),Vector2(182,400)]:
		check(h.setup(PackedInt64Array([1]),PackedVector2Array([point]),PackedVector2Array([Vector2.RIGHT]),meta,field,false,false,true,true),"footprint resurrection fixture")
		check(h.configure_terrain(edges,true,true,true) and h.campaign_landing_footprints([polygon]),"solid footprint import")
		h.campaign_player_init(player,30,14)
		h.queue_command(1,1,100,Vector2.RIGHT)
		tick_host(h,29)
		check(not h.campaign_landing_footprints([polygon]),"footprint geometry cannot mutate during active ownership")
		check(h.campaign_raise(Vector2.INF),"footprint grave accepted")
		tick_host(h,42)
		var expected := BattleSpells.nearby_landing(point,PackedVector3Array([Vector3(player.x,player.y,14)]),field,cover,14)
		if expected.is_finite():
			check(h.campaign_unit(1)[4]==10 and h.campaign_unit(1)[1].is_equal_approx(expected),"native landing matches legacy near footprint and tangent")
		else:
			check(h.campaign_unit(1)[4]==0,"deep solid interior rejected like original")
		h.shutdown()
	# Same point in a new empty map must not inherit the old obstacle.
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(400,400)]),PackedVector2Array([Vector2.RIGHT]),meta,field,false,false,true,true),"new map resets footprint geometry")
	h.campaign_player_init(player,30,14)
	h.queue_command(1,1,100,Vector2.RIGHT)
	tick_host(h,29)
	h.campaign_raise(Vector2.INF)
	tick_host(h,42)
	check(h.campaign_unit(1)[4]==10,"old footprint does not block new map")
	h.shutdown()

func test_native_lightning_contacts() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,800)
	var points := PackedVector2Array([Vector2(500,300),Vector2(900,300)])
	var meta := PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])
	check(h.setup(PackedInt64Array([1,2]),points,PackedVector2Array([Vector2.LEFT,Vector2.LEFT]),meta,field,false,false,true,true),"lightning presentation fixture")
	h.campaign_player_init(Vector2(200,300),30,14)
	h.campaign_lightning_field(points[0])
	tick_host(h,1)
	var contacts := 0
	for event in h.campaign_events():
		if event[0]==13:
			contacts += 1
			check(event[2]==1 and event[4]==points[0],"Q field contact reports actual stunned target")
	check(contacts==1,"Q field emits only in-range contact")
	h.campaign_player_weapon(3,Vector2(450,300),Vector2.RIGHT,2,1920,0.5,0)
	tick_host(h,3)
	var impact := false
	for event in h.campaign_events():
		if event[0]==14:
			impact = event[2]==1 and event[5]==Vector2.RIGHT
	check(impact and h.campaign_unit(1)[4]==98,"Q projectile delivers native damage and impact axis")
	h.shutdown()

func test_native_lightning_terrain() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,800)
	var player := Vector2(100,300)
	var enemy := Vector2(500,300)
	var wall := PackedVector2Array([Vector2(300,150),Vector2(300,450)])
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([enemy]),PackedVector2Array([Vector2.LEFT]),PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1]),field,false,false,true,true),"Q terrain setup")
	check(h.configure_terrain(wall,true,true,true),"Q wall import")
	h.campaign_player_init(player,30,14)
	h.campaign_player_weapon(3,player+Vector2.RIGHT*24,Vector2.RIGHT,1.6,1920,0.5,0)
	var legacy := BulletField.new()
	root.add_child(legacy)
	var barriers := BarrierSystem.new()
	barriers.add_ruin(wall[0],wall[1])
	var spells := BattleSpells.new()
	spells.shoot(player,enemy,0.0,legacy)
	var old_point := Vector2.INF
	var native_point := Vector2.INF
	var old_axis := Vector2.ZERO
	var native_axis := Vector2.ZERO
	for i in 12:
		tick_host(h,1)
		for event in h.campaign_events():
			if event[0]==14:
				check(event[2]==-1,"wall Q impact has no victim")
				native_point=event[4]
				native_axis=event[5]
		legacy.advance(1.0/60.0,barriers,PackedVector2Array([player,enemy]),false,PackedVector4Array([Vector4.ZERO,Vector4(1,0,0,0)]),field,Rect2(),PackedFloat32Array([14,14]))
		for j in range(0,legacy.impacts.size(),6):
			if int(legacy.impacts[j+4])==BattleSpells.LIGHTNING_IMPACT:
				old_point=Vector2(legacy.impacts[j],legacy.impacts[j+1])
				old_axis=Vector2(legacy.impacts[j+2],legacy.impacts[j+3])
	check(native_point.is_finite() and old_point.is_finite() and native_point.distance_to(old_point)<0.1 and native_axis.is_equal_approx(old_axis),"Q terrain contact position and segment direction match legacy")
	check(h.campaign_unit(1)[4]==100 and h.frame_info().bullets==0 and legacy.count==0,"terrain consumes Q without damaging target behind wall")
	legacy.free()
	h.shutdown()

func test_native_player_damage_batch() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,800)
	var ids := PackedInt64Array([1,2])
	var points := PackedVector2Array([Vector2(600,280),Vector2(600,320)])
	var faces := PackedVector2Array([Vector2.LEFT,Vector2.LEFT])
	var meta := PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,3])
	var dt := 1.0/60.0
	for mode in 5:
		check(h.setup(ids,points,faces,meta,field,false,false,true,true),"player damage batch fixture "+str(mode))
		h.campaign_player_init(Vector2(100,300),30,14)
		tick_host(h,21)
		var origins := PackedVector2Array([Vector2.INF,Vector2.INF])
		var axes := PackedVector2Array([Vector2.ZERO,Vector2.ZERO])
		for event in h.campaign_events():
			if event[0]==5:
				var index: int=event[1]-1
				var target: Vector2=h.campaign_ranged_state(event[1])[4]
				axes[index]=event[4].direction_to(target)
				origins[index]=event[4]+axes[index]*710.0*dt
		check(h.frame_info().bullets==2 and origins[0].is_finite() and origins[1].is_finite(),"two unequal hits are in flight")
		if not origins[0].is_finite() or not origins[1].is_finite():
			h.shutdown()
			continue
		var center := (origins[0]+origins[1])*0.5
		var legacy := BulletField.new()
		root.add_child(legacy)
		var barriers := BarrierSystem.new()
		for i in 2:
			legacy.spawn(origins[i],axes[i]*710.0,1,1.0 if i==0 else 3.0,1.0)
		legacy.advance(dt,barriers,PackedVector2Array([center]),false,PackedVector4Array([Vector4.ZERO]),field,Rect2(),PackedFloat32Array([40]))
		check(legacy.largest_player_hit==3.0 and legacy.count==0,"original picks largest rather than sum or first")
		var support := SupportStatus.new()
		var capacity := 4.0 if mode==1 else 1.5 if mode==2 else 0.0
		support.shield=capacity
		support.shield_until=2.5
		var hp := 30.0
		if mode!=3 and mode!=4:
			var remaining := support.remaining_damage(legacy.largest_player_hit,0.0)
			if remaining>0:
				hp=CombatTarget.health_after_hit(hp,remaining)
		h.campaign_player_init(center,30,40)
		h.campaign_player_support(capacity,0,30,0.4 if mode==4 else 0.0)
		h.campaign_player_body(center,40,false,dt*0.5 if mode==3 else 0.0)
		tick_host(h,1)
		var damage_events := 0
		var absorbed := 0.0
		for event in h.campaign_events():
			if event[0]==1 and event[2]==0:
				damage_events+=1
				check(event[1]==2 and event[3]==30-hp,"one damage event attributes strongest hit")
			elif event[0]==17:
				absorbed+=float(event[3])
				check(event[2]==int(mode==1),"full versus partial support block")
		check(h.frame_info().player_hp==hp and h.frame_info().bullets==0,"native HP agrees with original max hit and immunity")
		check(damage_events==int(hp<30) and is_equal_approx(absorbed,capacity-support.shield),"support consumed once and HP event only on loss")
		legacy.free()
		h.shutdown()

func test_native_lightning_knight_threshold() -> void:
	var h := IndependentBattleHost.new()
	var point := Vector2(500,300)
	var field := Rect2(0,0,1800,800)
	for threshold in [false,true]:
		check(h.setup(PackedInt64Array([1,2]),PackedVector2Array([point,Vector2(1500,300)]),PackedVector2Array([Vector2.RIGHT,Vector2.LEFT]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1,0,ROLE.CLERIC,1,0,1,500,14,500,1,1]),field,false,false,true,true),"direct Q knight fixture with allied target")
		h.campaign_player_init(Vector2(1500,300),100,14)
		if threshold:
			h.queue_command(1,1,46,Vector2.RIGHT)
		h.campaign_player_weapon(3,point-Vector2(25,0),Vector2.RIGHT,1.6,1920,0.5,0)
		tick_host(h,1)
		check(h.campaign_unit(1)[4]==(48.0 if threshold else 94.0),"Q damage unchanged across half health")
		var hit_pos: Vector2=h.campaign_unit(1)[1]
		var impact := false
		for event in h.campaign_events():
			if event[0]==14:
				impact=event[2]==1 and absf(event[4].distance_to(hit_pos)-20.0)<0.1
		check(impact,"Q contact projected onto knight body")
		tick_host(h,30)
		var moved: float=h.campaign_unit(1)[1].distance_to(hit_pos)
		check(moved<0.01,"Q stuns knight at either health")
		tick_host(h,53)
		check(h.campaign_unit(1)[1].distance_to(hit_pos)<0.01,"direct Q holds knight for 1.4 seconds")
		tick_host(h,5)
		check(h.campaign_unit(1)[1].distance_to(hit_pos)>0.01,"direct Q stun expires")
		h.shutdown()

func test_native_mixed_player_damage() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,800)
	# The priority thrust and archer both connect on tick 37 in this fixture.
	# Check both orders of damage magnitude, with the melee processed first.
	var player := Vector2(500,300)
	for damage in [1.0,12.0]:
		var meta := PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,damage,0,ROLE.SKELETON,2,0,1,500,14,500,1,1])
		check(h.setup(PackedInt64Array([1,2,3]),PackedVector2Array([Vector2(440,300),Vector2(730,300),Vector2(460,295)]),PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.RIGHT]),meta,field,false,false,true,true),"mixed priority thrust and ranged fixture")
		h.campaign_player_init(player,30,14)
		tick_host(h,36)
		check(h.frame_info().player_hp==30.0 and h.frame_info().bullets==1,"one hostile shot in flight, no early damage")
		tick_host(h,1)
		var expected := maxf(10.0,damage)
		var count := 0
		for event in h.campaign_events():
			if event[0]==1 and event[2]==0:
				count+=1
				check(event[3]==expected and event[1]==(1 if damage<10.0 else 2),"mixed contacts retain strongest damage and source")
		check(h.frame_info().player_hp==30.0-expected and count==1 and h.frame_info().bullets==0,"mixed same-tick damage resolves once")
		h.shutdown()

func test_retired_aura_profile() -> void:
	var profile := BattleUnlocks.new()
	profile.path="user://retired_aura_test_%d.cfg" % Time.get_ticks_usec()
	var config := ConfigFile.new()
	config.set_value("battle","owned",15)
	config.set_value("battle","aura",2)
	config.set_value("battle","gold",23)
	config.set_value("battle","starting_weapon",2)
	check(config.save(profile.path)==OK,"old profile fixture")
	profile.load_profile()
	check(profile.owned==8 and profile.gold==23 and profile.starting_weapon==2,"ignore retired bits, preserve gold and starting weapon")
	profile.select(1)
	profile.select(2)
	profile.select(3)
	check(profile.owned==8 and profile.gold==23,"retired shop slots cannot purchase")
	check(profile.save_profile(),"save migrated profile")
	config.clear()
	check(config.load(profile.path)==OK and not config.has_section_key("battle","aura"),"new save omits aura")
	DirAccess.remove_absolute(profile.path)

func test_native_unit_damage_batch() -> void:
	var h := IndependentBattleHost.new()
	var field := Rect2(0,0,1200,800)
	var ids := PackedInt64Array([1,2])
	var points := PackedVector2Array([Vector2(500,300),Vector2(550,300)])
	var faces := PackedVector2Array([Vector2.LEFT,Vector2.LEFT])
	var meta := PackedFloat64Array([1,ROLE.RANGED,0,0,0,20,14,1,1,1,1,ROLE.RANGED,1,0,0,20,14,20,1,1])
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"unit contact snapshot fixture")
	h.campaign_player_init(Vector2(100,300),30,14)
	for i in 2:
		h.campaign_player_weapon(1,Vector2(475,300),Vector2.RIGHT,2,3000,0.5,0)
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==0.0 and h.campaign_unit(2)[4]==20.0 and h.frame_info().bullets==0,"both same-tick shots meet front body even when first would kill")
	var legacy := BulletField.new()
	root.add_child(legacy)
	var barriers := BarrierSystem.new()
	for i in 2:
		legacy.spawn(Vector2(475,300),Vector2.RIGHT*3000,0,2,0.5)
	legacy.advance(1.0/60.0,barriers,PackedVector2Array([Vector2(100,300),points[0],points[1]]),false,PackedVector4Array([Vector4.ZERO,Vector4(1,0,0,0),Vector4(1,0,0,0)]),field,Rect2(),PackedFloat32Array([14,14,14]))
	check(legacy.damage_by_body[1]==4.0 and legacy.damage_by_body[2]==0.0 and legacy.count==0,"legacy collision snapshot collects both shots on front body")
	legacy.free()
	var deaths := 0
	var hits := 0
	for event in h.campaign_events():
		if event[0]==2:
			deaths+=1
		if event[0]==1 and event[2]==1:
			hits+=1
			check(event[3]==1.0 and event[5]==1.0,"damage number reports actual capped HP loss")
	check(deaths==1 and hits==1,"one unit damage and death event per batch")
	h.shutdown()
	# Compare direct weapon + rounded Q/projectile contact against existing
	# SupportStatus and CombatTarget; the 3.5 shield exposes double rounding.
	meta=PackedFloat64Array([1,ROLE.RANGED,0,0,0,20,14,20,1,1,1,ROLE.RANGED,1,0,0,20,14,20,1,1])
	points[1]=Vector2(900,600)
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"mixed weapon batch fixture")
	h.campaign_player_init(Vector2(100,300),30,14)
	check(h.campaign_unit_support(1,3.5,4.0,0.0),"import support capacity")
	h.campaign_player_weapon(1,Vector2(475,300),Vector2.RIGHT,1.6,3000,0.5,0)
	h.campaign_player_weapon(0,Vector2(450,300),Vector2.RIGHT,7,100,4,6)
	tick_host(h,1)
	var status := SupportStatus.new()
	status.shield=3.5
	status.shield_until=4.0
	var expected := CombatTarget.health_after_hit(20,status.remaining_damage(2+7,1.0/60.0))
	check(h.campaign_unit(1)[4]==expected and expected==14.0 and h.campaign_unit(1)[6]==0.0,"projectile and laser sum before support and one HP rounding")
	h.shutdown()
	# Two small guarded impacts consume their per-contact guard reduction
	# before the support capacity and the final integer HP operation.
	meta=PackedFloat64Array([1,ROLE.SHIELD,0,0,0,20,17,20,1,1,1,ROLE.RANGED,1,0,0,20,14,20,1,1])
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"guard batch fixture")
	h.campaign_player_init(Vector2(100,300),30,14)
	h.campaign_unit_support(1,1.5,4.0,0.0)
	for i in 2:
		h.campaign_player_weapon(1,Vector2(460,300),Vector2.RIGHT,7,3000,0.5,0)
	tick_host(h,1)
	status.reset()
	status.shield=1.5
	status.shield_until=4.0
	expected=CombatTarget.health_after_hit(20,status.remaining_damage(2*maxf(1.0,roundf(7*(1.0-BattalionBattle.SHIELD_REDUCTION))),1.0/60.0))
	check(h.campaign_unit(1)[4]==expected and expected==19.0,"guard reduction per projectile, support once per target")
	h.shutdown()

func test_support_parity() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3,4])
	var points:=PackedVector2Array([Vector2(200,300),Vector2(300,300),Vector2(260,360),Vector2(200,420)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT,Vector2.RIGHT])
	var meta:=PackedFloat64Array([1,ROLE.CLERIC,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,40,1,1,1,ROLE.RANGED,2,0,0,100,14,70,1,1,1,ROLE.CLERIC,3,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true),"two clerics setup")
	tick_host(h,30)
	check(h.campaign_unit(2)[4]==40.0 and h.campaign_unit(3)[4]==70.0,"cleric windup no early heal")
	tick_host(h,30)
	var first: float=h.campaign_unit(2)[4]
	var second: float=h.campaign_unit(3)[4]
	check(first>41.0 and first<42.0 and second>71.0 and second<72.0,"two clerics reserve distinct patients")
	tick_host(h,60)
	check(absf(h.campaign_unit(2)[4]-first-3.6)<0.03 and absf(h.campaign_unit(3)[4]-second-3.6)<0.03,"stable treatment and rate across director replans")
	h.shutdown()
	meta=PackedFloat64Array([0,ROLE.CLERIC,0,0,1,100,14,100,1,1,0,ROLE.SKELETON,1,0,1,10,14,10,1,1,0,ROLE.SHIELD,2,0,0,10,14,10,1,1,0,ROLE.SKELETON,3,0,1,10,14,0,0,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true),"grave priest setup")
	h.campaign_player_init(points[1],30,14)
	h.queue_command(1,2,100,Vector2.RIGHT)
	h.queue_command(1,3,100,Vector2.RIGHT)
	tick_host(h,45)
	check(h.campaign_unit(2)[4]==0.0,"grave fall and priest windup")
	tick_host(h,25)
	var raised:=h.campaign_unit(2)
	check(raised[4]==10.0 and not raised[5],"priest raises eligible undead")
	check(raised[1].distance_to(points[1])>=31.0,"priest finds safe landing outside player")
	tick_host(h,30)
	check(h.campaign_unit(2)[5],"raised unit finishes rising")
	check(h.campaign_unit(3)[4]==0.0 and h.campaign_unit(4)[4]==0.0,"non-undead and undeployed dead never raised")
	h.shutdown()

func test_priest_escape() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2])
	var points:=PackedVector2Array([Vector2(500,500),Vector2(740,500)])
	var faces:=PackedVector2Array([Vector2.LEFT,Vector2.LEFT])
	var field:=Rect2(0,0,1600,1000)
	var meta:=PackedFloat64Array([1,ROLE.CLERIC,0,0,0,30,14,30,1,1,1,ROLE.RANGED,1,0,0,30,14,20,1,1])
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"escape fixture")
	h.campaign_player_init(Vector2(300,500),100,14)
	h.queue_command(1,1,100,Vector2.RIGHT)
	tick_host(h,1)
	var state:=h.campaign_support_visual(1)
	var landing: Vector2=h.campaign_unit(1)[1]
	check(h.campaign_unit(1)[4]==30.0 and landing.distance_to(points[0])>=179.99 and landing.distance_to(points[0])<=360.01,"lethal contact evaded in bounded range")
	check(landing.distance_to(points[1])<=145.0 and landing.distance_to(Vector2(300,500))>110.0,"wounded ally rear preferred")
	check(absf(state[6]-state[5]-10.0)<.001 and absf(state[9]-state[5]-.35)<.001 and state[8]==points[0],"escape cooldown and recovery from actual contact")
	h.queue_command(1,1,5,Vector2.RIGHT)
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==25.0 and h.campaign_unit(1)[1]==landing,"no invulnerability after escape")
	tick_host(h,600)
	h.queue_command(1,1,5,Vector2.RIGHT)
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==25.0 and h.campaign_support_visual(1)[6]>state[6],"escape reusable after ten seconds")
	h.shutdown()
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"batch escape fixture")
	h.campaign_player_init(Vector2(300,500),100,14)
	h.campaign_player_weapon(0,Vector2(300,500),Vector2.RIGHT,6,260,1,6)
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==30.0 and h.campaign_support_visual(1)[6]>0.0,"player laser batch evaded")
	h.shutdown()
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"stun fixture")
	h.campaign_player_init(Vector2(300,500),100,14)
	h.campaign_lightning_field(points[0])
	tick_host(h,1)
	h.queue_command(1,1,5,Vector2.RIGHT)
	tick_host(h,1)
	check(h.campaign_unit(1)[4]<30.0 and not is_finite(h.campaign_support_visual(1)[6]),"stun prevents escape")
	h.shutdown()
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"last priest fixture")
	h.campaign_player_init(Vector2(300,500),100,14)
	h.queue_command(1,2,100,Vector2.RIGHT)
	h.queue_command(1,1,5,Vector2.RIGHT)
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==25.0 and not is_finite(h.campaign_support_visual(1)[6]),"last living priest cannot flee")
	h.shutdown()
	check(h.setup(ids,PackedVector2Array([Vector2(100,100),Vector2(150,100)]),faces,meta,Rect2(0,0,200,200),false,false,true,true),"no landing fixture")
	h.campaign_player_init(Vector2(60,100),100,14)
	h.queue_command(1,1,5,Vector2.RIGHT)
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==25.0 and not is_finite(h.campaign_support_visual(1)[6]),"no valid landing takes damage without consuming cooldown")
	h.shutdown()
	meta[0]=0
	meta[4]=1
	meta[10]=0
	meta[14]=1
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"undead priest escape fixture")
	h.campaign_player_init(Vector2(300,500),100,14)
	h.queue_command(1,1,5,Vector2.RIGHT)
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==25.0 and not is_finite(h.campaign_support_visual(1)[6]),"undead priest takes hit without escape")
	for cycle in 3:
		h.queue_command(1,1,100,Vector2.RIGHT)
		tick_host(h,1)
		var grave: Vector2=h.campaign_unit(1)[1]
		check(h.campaign_unit(1)[4]==0.0,"self revive actual death %d"%cycle)
		tick_host(h,179)
		check(h.campaign_unit(1)[4]==0.0,"self revive not before 3 seconds %d"%cycle)
		tick_host(h,1)
		check(h.campaign_unit(1)[4]==30.0 and h.campaign_unit(1)[1].distance_to(grave)<0.01,"same grave full HP at 3 seconds %d"%cycle)
		var revived:=false
		for event: Array in h.campaign_events():
			if event[0]==4 and event[1]==1 and event[2]==1:revived=true
		check(revived,"one self-owned revival event %d"%cycle)
		tick_host(h,25)
		check(h.campaign_unit(1)[5],"normal rise completes %d"%cycle)
	h.queue_command(1,1,100,Vector2.RIGHT)
	tick_host(h,1)
	tick_host(h,30)
	check(h.campaign_raise(h.campaign_unit(1)[1]),"player E reserves priest grave")
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==30.0,"player E wins before self revival deadline")
	var total: int=h.statistics().event_counts[4]
	tick_host(h,190)
	check(h.statistics().event_counts[4]==total,"no duplicate revival after earlier restore")
	h.shutdown()
	# The public init API deliberately rejects zero HP; kill the actual player
	# with the ordinary native enemy attack instead of injecting an invalid init.
	meta[10]=1
	meta[11]=ROLE.KNIGHT
	meta[14]=0
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"player defeat fixture")
	check(h.campaign_player_init(Vector2(700,500),1,14),"one HP player")
	h.queue_command(1,1,100,Vector2.RIGHT)
	tick_host(h,170)
	check(h.frame_info().player_hp==0.0,"enemy actually defeats player before revival deadline")
	tick_host(h,30)
	check(h.campaign_unit(1)[4]==0.0,"no self revival after player death")
	h.shutdown()

func test_duel_priest_escape() -> void:
	# The authored duel owns projectile/area damage, not the native army.
	var battle := BattalionBattle.new()
	var field := Rect2(0,0,1600,1000)
	battle.setup_gate_room(field,BarrierSystem.new(),BattleSpells.new())
	battle.squads.clear()
	battle._add_squad(0,ROLE.CLERIC,Vector2(500,500),Vector2.ZERO,1,true)
	battle._add_squad(0,ROLE.SKELETON,Vector2(740,500),Vector2.ZERO,1,true)
	var priest: BattalionBattle.Soldier=battle.squads[0].soldiers[0]
	var ally: BattalionBattle.Soldier=battle.squads[1].soldiers[0]
	priest.position=Vector2(500,500)
	ally.position=Vector2(740,500)
	ally.hp=ally.max_hp*.5
	var boss=load("res://battlefield/encounters/lord_mage.gd").new(Vector2(300,500),0.0)
	boss.active=true
	battle.boss_target=boss
	battle.priest_escape_duel=true
	var player:=CombatTarget.new()
	player.hp=100.0
	player.position=Vector2(150,200)
	battle.player_target=player
	battle.collect_bodies(player.position,boss,3.0)
	var before: float=priest.hp
	var hits:=PackedFloat32Array()
	hits.resize(battle.collision_positions.size())
	var index:=battle._body_owners.find(priest)+1
	hits[index]=2.0
	battle.apply_damage(hits,0.0,player.position)
	check(priest.hp==before-2.0 and priest.position==Vector2(500,500),"undead duel priest takes damage without escape")
	check(battle.collision_positions[index]==priest.position,"duel body does not teleport")
	var landing:=priest.position
	battle.apply_damage(hits,0.0,player.position)
	check(priest.hp==before-4.0 and priest.position==landing,"duel follow-up damage not immune")
	# Native duel state consumes the same cooldown and cancels its cast.
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(500,500),ally.position,boss.position])
	var faces:=PackedVector2Array([Vector2.LEFT,Vector2.LEFT,Vector2.RIGHT])
	var meta:=PackedFloat64Array([0,ROLE.CLERIC,0,0,1,30,14,30,1,1,0,ROLE.SKELETON,1,0,1,30,14,30,1,1,1,9,2,0,0,600,20,600,1,1])
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"duel bridge fixture")
	h.campaign_player_init(Vector2(150,200),100,14)
	check(h.campaign_duel_state(1,landing,Vector2.ZERO,Vector2.LEFT,0,false,Vector3(0,0,1),Vector3.ZERO,Vector2.ZERO),"duel bridge accepts actual death")
	tick_host(h,179)
	check(h.campaign_unit(1)[4]==0.0,"duel waits 3 seconds")
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==30.0 and h.campaign_unit(1)[1]==landing,"duel native restores same priest at 3 seconds")
	var revived:=false
	for event: Array in h.campaign_events():
		if event[0]==4 and event[1]==1 and event[2]==1:revived=true
	check(revived,"duel revival event self-owned")
	h.shutdown()

func test_knight_no_retired_passive() -> void:
	var h:=IndependentBattleHost.new()
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(180,300)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1]),Rect2(0,0,1600,700),false,false,true,true),"knight without retired passive")
	h.campaign_player_init(Vector2(1400,300),100,14)
	h.queue_command(1,1,48,Vector2.RIGHT)
	tick_host(h,1)
	h.queue_command(1,1,10,Vector2.RIGHT)
	h.campaign_lightning_field(h.campaign_unit(1)[1])
	tick_host(h,1)
	var pos: Vector2=h.campaign_unit(1)[1]
	check(h.campaign_unit(1)[4]==38.0,"full damage below half HP")
	tick_host(h,30)
	check(h.campaign_unit(1)[1].distance_to(pos)<0.01,"no stun immunity")
	check(h.statistics().event_counts[20]==0,"retired event slot unused")
	h.shutdown()
	for team in [0,1]:
		var battle:=BattalionBattle.new()
		battle.setup_gate_room(Rect2(0,0,1600,960),BarrierSystem.new(),BattleSpells.new())
		battle._add_squad(team,ROLE.KNIGHT,Vector2(800,480),Vector2.ZERO,1)
		var unit: BattalionBattle.Soldier=battle.squads[0].soldiers[0]
		unit.take_damage(48.0,1.0)
		unit.take_damage(10.0,1.1)
		check(unit.hp==38.0,"script/specialist knight also receives full damage")
		if team==1:
			battle.stun_lightning(unit,1.2)
			check(unit.stun_until>1.2,"script/specialist knight also vulnerable to stun")

func test_ranged_mobile_aim() -> void:
	var h:=IndependentBattleHost.new()
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(200,300)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1]),Rect2(0,0,1000,700),false,false,true,true),"mobile aim setup")
	h.campaign_player_init(Vector2(500,300),30,14)
	tick_host(h,12)
	var initial: Vector2=h.campaign_ranged_state(1)[4]
	h.campaign_player_body(Vector2(500,450),14,false)
	tick_host(h,2)
	check(h.campaign_ranged_state(1)[4].distance_to(initial)>100,"mobile aim updates inside final 0.20 seconds")
	tick_host(h,65)
	check(h.statistics().event_counts[5]==1,"independent shot releases once after windup")
	check(h.frame_info().player_hp==29.0,"updated aim hits relocated stationary player")
	h.shutdown()

func test_rank_and_dash() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2])
	var points:=PackedVector2Array([Vector2(200,300),Vector2(500,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.RANGED,0,0,1,100,14,100,1,2,-1,0,0,4,2,1,ROLE.RANGED,1,0,0,100,14,100,1,1,-1,0,0,0,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,700),false,false,true,true),"rank and initial rate metadata")
	tick_host(h,60)
	check(h.campaign_unit(2)[4]==96.0,"undead rank and item power use legacy scaling")
	check(h.campaign_unit_stats(1,100,2,2,8),"native rank update")
	tick_host(h,60)
	check(h.campaign_unit(2)[4]==88.0,"updated rank affects next native shot")
	h.shutdown()
	# Close opponents spend the independent thrust before movement.
	points[1]=Vector2(300,300)
	meta=PackedFloat64Array([0,ROLE.KNIGHT,0,0,1,96,20,96,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,900,700),false,false,true,true),"priority thrust setup")
	tick_host(h,1)
	check(h.campaign_special_visual(1)[0]==2 and h.campaign_unit(1)[1]==points[0],"close knight prioritizes thrust before pursuit")
	h.shutdown()
	# A genuine pursuit dash after spending thrust, without injecting timers.
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(200,300)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1]),Rect2(0,0,1600,1000),false,false,true,true),"pursuit dash cooldown fixture")
	h.campaign_player_init(Vector2(250,300),1000,14)
	tick_host(h,61)
	check(h.frame_info().player_hp==990 and h.campaign_special_visual(1)[0]==0,"thrust spent before pursuit")
	var dash_start:Vector2=h.campaign_unit(1)[1]
	h.campaign_player_body(dash_start+Vector2(125,0),14,false)
	var dash_seen:=false
	for i in 30:
		tick_host(h,1)
		if h.campaign_special_visual(1)[0]==5:
			dash_seen=true
			break
	check(dash_seen and h.campaign_unit(1)[1].x>dash_start.x+10.0,"knight uses pursuit dash during thrust cooldown")
	h.shutdown()

func test_campaign_wards_disabled() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(500,300),Vector2(500,500),Vector2(520,500)])
	var faces:=PackedVector2Array([Vector2.LEFT,Vector2.LEFT,Vector2.LEFT])
	var meta:=PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,1,ROLE.MAGE,1,0,0,100,14,100,1,1,1,ROLE.MAGE,2,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"campaign wards disabled fixture")
	h.campaign_player_shot(Vector2(100,300),Vector2.RIGHT,3)
	tick_host(h,9)
	check(h.campaign_wards().is_empty(),"no troop ward reservation")
	tick_host(h,33)
	check(h.campaign_wards().is_empty() and h.campaign_unit(1)[4]==97.0,"no ward intercept in current campaign")
	check(h.frame_info().ward_blocks==0 and h.frame_info().ward_breaks==0,"no ward collision activity")
	h.campaign_player_weapon(0,Vector2(100,300),Vector2.RIGHT,7,850,1,6)
	tick_host(h,1)
	check(h.campaign_unit(1)[4]==90.0,"laser hits without obsolete ward")
	h.shutdown()

func test_guard_keeps_frontline_facing() -> void:
	var h := IndependentBattleHost.new()
	var center := Vector2(500, 400)
	var source := center + Vector2(0, -220)
	var sim := BulletSimulation.new()
	var meta := PackedFloat64Array([1, ROLE.SHIELD, 0, 0, 0, 100, 17, 100, 1, 1])
	check(h.setup(PackedInt64Array([1]), PackedVector2Array([center]), PackedVector2Array([Vector2.LEFT]),
		meta, Rect2(0, 0, 1000, 800), false, false, true, true), "guard projectile facing fixture")
	h.campaign_player_init(center + Vector2(-200, 0), 100, 14)
	sim.spawn(source, Vector2.DOWN * 710.0, 0, 3.0, 1.6, 0)
	h.campaign_player_shot(source, Vector2.DOWN, 3.0)
	tick_host(h, 1)
	check(sim.incoming_direction(center, 1).length_squared() < 1.5 and h.campaign_unit(1)[3] == Vector2.LEFT,
		"one projectile keeps guard facing its combat target")
	sim.spawn(source, Vector2.DOWN * 710.0, 0, 3.0, 1.6, 0)
	h.campaign_player_shot(source, Vector2.DOWN, 3.0)
	tick_host(h, 6)
	var expected := sim.incoming_direction(center, 1).normalized()
	var actual: Vector2 = h.campaign_unit(1)[3]
	check(expected == Vector2.UP and actual.dot(Vector2.LEFT) > 0.999, "guard ignores projected side shots and faces frontline threat")
	h.shutdown()

func test_independent_guards() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3,4])
	var points:=PackedVector2Array([Vector2(500,160),Vector2(500,500),Vector2(630,160),Vector2(630,500)])
	var faces:=PackedVector2Array([Vector2.LEFT,Vector2.LEFT,Vector2.LEFT,Vector2.LEFT])
	var meta:=PackedFloat64Array()
	for i in 2:
		meta.append_array(PackedFloat64Array([1,ROLE.SHIELD,0,i,0,100,17,100,1,1,-1,0,0,0,1,-1,100]))
	for i in 2:
		meta.append_array(PackedFloat64Array([1,ROLE.RANGED,1,i,0,100,14,100,1,1,-1,0,0,0,1,0,120]))
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"independent guard fixture")
	h.campaign_player_init(Vector2(170,330),100,14)
	tick_host(h,60)
	var a: Vector2=h.campaign_unit(1)[1]
	var b: Vector2=h.campaign_unit(2)[1]
	check(a.distance_to(b)>200,"same squad guards are not forced into 31 px slots")
	check(h.campaign_unit(1)[3].y>0 and h.campaign_unit(2)[3].y<0,"guards face individual threat directions")
	h.queue_command(1,1,1000,Vector2.RIGHT)
	tick_host(h,60)
	check(h.campaign_unit(2)[1].y>380,"surviving guard does not regroup into dead slot")
	h.shutdown()

func test_native_melee_posts() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3,4,5])
	var points:=PackedVector2Array([Vector2(240,245),Vector2(240,285),Vector2(240,315),Vector2(240,355),Vector2(640,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.RIGHT,Vector2.RIGHT,Vector2.RIGHT,Vector2.LEFT])
	var meta:=PackedFloat64Array()
	for i in 4:
		meta.append_array(PackedFloat64Array([0,ROLE.SKELETON,0,i,1,100,14,100,1,1]))
	meta.append_array(PackedFloat64Array([1,ROLE.RANGED,1,0,0,100,14,100,1,1]))
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"melee post fixture")
	tick_host(h,20)
	var cells:={}
	var owned:=0
	for i in range(1,5):
		var state:=h.campaign_melee_state(i)
		check(state[0]==5,"melee retains living target "+str(i))
		if state[2]:
			var goal: Vector2=state[1]
			var key:=Vector2i(floori(goal.x/40),floori(goal.y/40))
			check(not cells.has(key),"unique approach cell "+str(i))
			cells[key]=true
			owned+=1
	check(owned>=3,"several independent surround posts")
	check(h.frame_info().melee_reuses>0,"stationary target reuses approach lease")
	h.queue_command(1,1,1000,Vector2.RIGHT)
	tick_host(h,1)
	check(not h.campaign_melee_state(1)[2],"death releases approach reservation immediately")
	h.queue_command(1,5,1000,Vector2.RIGHT)
	tick_host(h,1)
	for i in range(2,5):
		check(not h.campaign_melee_state(i)[2] and h.campaign_melee_state(i)[0]==-1,"dead target releases approach "+str(i))
	h.shutdown()

func test_native_melee_actions() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1])
	var points:=PackedVector2Array([Vector2(300,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT])
	var meta:=PackedFloat64Array([1,ROLE.SKELETON,0,0,1,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"melee timing fixture")
	h.campaign_player_init(Vector2(334,300),100,14)
	tick_host(h,1)
	var state:=h.campaign_melee_state(1)
	check(state[0]==0 and is_equal_approx(state[5]-h.frame_info().clock,.23),"weak undead skeleton commits player with 0.23s windup")
	tick_host(h,13)
	check(h.frame_info().player_hp==100,"no damage before windup")
	tick_host(h,1)
	check(h.frame_info().player_hp==98,"weak skeleton contact deals 2 damage")
	state=h.campaign_melee_state(1)
	check(is_equal_approx(state[6]-h.frame_info().clock,.18),"skeleton follow through")
	tick_host(h,30)
	check(h.frame_info().player_hp==98,"attack cooldown retained")
	h.shutdown()
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"melee retreat fixture")
	h.campaign_player_init(Vector2(334,300),100,14)
	h.campaign_player_body(Vector2(335,300),14,false)
	tick_host(h,1)
	check(h.campaign_melee_state(1)[5]==-INF and h.campaign_unit(1)[2].x>0,"flee forecast prevents out-of-reach swing")
	h.shutdown()
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"melee lunge fixture")
	h.campaign_player_init(Vector2(322.13,300),100,14)
	h.campaign_player_body(Vector2(323.05,300),14,false)
	tick_host(h,1)
	check(h.campaign_melee_state(1)[3] and h.frame_info().melee_lunges==1,"moving target starts valid lunge")
	for i in range(1,8):
		h.campaign_player_body(Vector2(323.05+i*0.92,300),14,false)
		tick_host(h,1)
	check(h.campaign_unit(1)[1].x>300,"lunge advances in windup")
	h.campaign_blink(Vector2(800,600))
	tick_host(h,1)
	var retained: Array=h.campaign_melee_state(1)
	check(is_finite(retained[5]) and h.frame_info().player_hp==100,"blink does not cancel a committed melee windup")
	tick_host(h,15)
	check(h.frame_info().player_hp==100,"committed melee misses distant blink destination")
	h.shutdown()

	# Human infantry and weak skeletons no longer share attack cadence.
	meta=PackedFloat64Array([1,ROLE.SKELETON,0,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"human infantry timing fixture")
	h.campaign_player_init(Vector2(334,300),100,14)
	tick_host(h,1)
	check(is_equal_approx(h.campaign_melee_state(1)[5]-h.frame_info().clock,.30),"human infantry 0.30s windup")
	tick_host(h,17)
	check(h.frame_info().player_hp==100,"human infantry no premature damage")
	tick_host(h,2)
	check(h.frame_info().player_hp==97,"human infantry 3 damage")
	h.shutdown()

func test_native_melee_lock_and_cover() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(300,300),Vector2(330,300),Vector2(332,303)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.SKELETON,0,0,1,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"melee lock fixture")
	h.campaign_lightning_field(Vector2(330,300))
	tick_host(h,1)
	var locked: int=h.campaign_melee_state(1)[0]
	check(locked==2 or locked==3,"windup locked onto one body")
	var other:=5-locked
	h.queue_command(1,locked,1000,Vector2.RIGHT)
	tick_host(h,14)
	check(h.campaign_unit(other)[4]==100,"dead committed target does not redirect the swing")
	check(h.campaign_melee_state(1)[6]>h.frame_info().clock,"miss retains original follow through")
	tick_host(h,60)
	check(h.campaign_melee_state(1)[0]==other,"next approach selects surviving target")
	h.shutdown()
	ids=PackedInt64Array([1])
	points=PackedVector2Array([Vector2(300,300)])
	faces=PackedVector2Array([Vector2.RIGHT])
	meta=PackedFloat64Array([1,ROLE.SKELETON,0,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"melee terrain fixture")
	check(h.configure_terrain(PackedVector2Array([Vector2(318,100),Vector2(318,700)]),true,true,true),"melee wall geometry")
	h.campaign_player_init(Vector2(334,300),100,14)
	tick_host(h,30)
	check(h.frame_info().player_hp==100 and h.campaign_melee_state(1)[5]==-INF,"melee cannot attack through a terrain wall")
	h.shutdown()

func test_native_giant_sweep() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3,4])
	var points:=PackedVector2Array([Vector2(400,300),Vector2(443,300),Vector2(444,323),Vector2(348,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT,Vector2.RIGHT])
	var meta:=PackedFloat64Array([0,ROLE.GIANT_SKELETON,0,0,1,80,26,80,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1,1,ROLE.RANGED,3,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"giant cone fixture")
	h.campaign_lightning_field(Vector2(400,300))
	tick_host(h,1)
	var state:=h.campaign_melee_state(1)
	check(is_equal_approx(state[5]-h.frame_info().clock,.43),"giant legacy windup")
	tick_host(h,26)
	check(h.campaign_unit(2)[4]==98 and h.campaign_unit(3)[4]==98 and h.campaign_unit(4)[4]==100,"giant hits two front targets and not rear")
	check(is_equal_approx(h.campaign_melee_state(1)[6]-h.frame_info().clock,.32),"giant legacy recovery")
	h.shutdown()

func test_native_melee_cutoff() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(400,300),Vector2(360,340),Vector2(480,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.RIGHT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.SKELETON,0,0,1,100,14,100,1,1,0,ROLE.SKELETON,0,1,1,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1200,800),false,false,true,true),"melee cutoff fixture")
	tick_host(h,90)
	check(h.frame_info().melee_intercepts>0,"following pursuer predicts rear target cutoff")
	h.shutdown()

func test_native_no_artificial_target_distribution() -> void:
	var h := IndependentBattleHost.new()
	var ids := PackedInt64Array()
	var points := PackedVector2Array()
	var faces := PackedVector2Array()
	var meta := PackedFloat64Array()
	for i in 6:
		ids.append(i+1)
		points.append(Vector2(200,225+i*30))
		faces.append(Vector2.RIGHT)
		meta.append_array(PackedFloat64Array([0,ROLE.RANGED,0,i,1,100,14,100,1,1]))
	for i in 2:
		ids.append(i+7)
		points.append(Vector2(500+i*35,300))
		faces.append(Vector2.LEFT)
		meta.append_array(PackedFloat64Array([1,ROLE.MAGE,1,i,0,100,14,100,1,1]))
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1200,800),false,false,true,true),"target concentration fixture")
	h.campaign_lightning_field(Vector2(517,300))
	var shots := 0
	for tick in 30:
		tick_host(h,1)
		for event in h.campaign_events():
			if event[0]==5 and event[1]>=1 and event[1]<=6:
				shots+=1
				check(event[2]==7,"nearest target not rejected by artificial attacker quota")
	check(shots==6,"all six independent archers fire")
	h.shutdown()

func test_native_clear_ranged_alternate() -> void:
	var h:=IndependentBattleHost.new()
	var field:=Rect2(0,0,1200,800)
	var points:=PackedVector2Array([Vector2(300,300),Vector2(450,300),Vector2(500,500)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.RANGED,0,0,1,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1])
	var wall:=PackedVector2Array([Vector2(375,240),Vector2(375,345)])
	check(h.setup(PackedInt64Array([1,2,3]),points,faces,meta,field,false,false,true,true),"clear alternate fixture")
	check(h.configure_terrain(wall,true,true,true),"clear alternate wall")
	tick_host(h,1)
	var state:=h.campaign_ranged_state(1)
	check(state[3]>0.0 and state[4].distance_to(points[2])<5.0,"archer immediately aims at clear alternate rather than blocked closest")
	tick_host(h,20)
	var found:=false
	for event in h.campaign_events():
		if event[0]==5 and event[1]==1:
			found=event[2]==3
	check(found,"independent shot uses visible alternate")
	h.shutdown()

func test_independent_mobile_fire() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2,3])
	var points:=PackedVector2Array([Vector2(200,170),Vector2(200,340),Vector2(200,510)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.RIGHT,Vector2.RIGHT])
	var meta:=PackedFloat64Array()
	for i in 3:
		meta.append_array(PackedFloat64Array([1,ROLE.RANGED,0,i,0,100,14,100,1,1]))
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1200,800),false,false,true,true),"independent fire setup")
	h.campaign_player_init(Vector2(560,340),100,14)
	h.campaign_lightning_field(points[0])
	tick_host(h,1)
	var first:=h.campaign_ranged_state(1)
	var second:=h.campaign_ranged_state(2)
	check(first[3]==-INF and second[2]==-1,"no shared volley; stunned member not preparing")
	check(is_equal_approx(second[3]-h.frame_info().clock,.32),"normal archer individual windup")
	tick_host(h,21)
	check(h.statistics().event_counts[5]==2,"other archers fire independently")
	tick_host(h,60)
	check(h.statistics().event_counts[5]==3,"recovered archer fires on its own clock")
	check(h.frame_info().volley_cycles==0 and h.frame_info().volley_shots==0,"no campaign group scheduler activity")
	h.shutdown()

func test_lone_player_chase_and_escort() -> void:
	var h := IndependentBattleHost.new()
	var points := PackedVector2Array([Vector2(500, 400), Vector2(300, 400)])
	var meta := PackedFloat64Array([1, ROLE.RANGED, 0, 0, 0, 100, 14, 100, 1, 1,
		1, ROLE.CLERIC, 1, 0, 0, 100, 14, 100, 1, 1])
	check(h.setup(PackedInt64Array([1, 2]), points, PackedVector2Array([Vector2.RIGHT, Vector2.RIGHT]),
		meta, Rect2(0, 0, 1500, 800), false, false, true, true), "lone player chase fixture")
	h.campaign_player_init(Vector2(1150, 400), 100, 14)
	tick_host(h, 9)
	check(h.campaign_unit(1)[1].x > 510 and h.campaign_ranged_state(1)[3] > 0,
		"archer approaches lone player during windup without promotion")
	check(h.campaign_unit(2)[1].x > 310, "cleric advances to the rear escort post")
	check(not h.campaign_ranged_state(1)[0], "lone player chase preserves normal archer ballistics")
	h.shutdown()

func test_mixed_pursuit_matches_campaign() -> void:
	var battle := BattalionBattle.new()
	var field := Rect2(0, 0, 2400, 1000)
	battle.setup_gate_room(field, BarrierSystem.new(), BattleSpells.new())
	var ids := PackedInt64Array()
	var points := PackedVector2Array()
	var faces := PackedVector2Array()
	var meta := PackedFloat64Array()
	for role in [ROLE.SHIELD, ROLE.RANGED, ROLE.MAGE, ROLE.CLERIC, ROLE.CLERIC]:
		var count: int = [14, 18, 4, 2][role]
		battle._add_squad(1, role, Vector2(300, 180 + role * 170), Vector2.ZERO, count)
		for unit in battle.squads[-1].soldiers:
			ids.append(ids.size() + 1)
			points.append(unit.position)
			faces.append(Vector2.RIGHT)
			meta.append_array(PackedFloat64Array([1, role, unit.squad_index, unit.formation_index, 0, 100, 14, 100, 1, 1]))
	battle.pursuit.sync_individual(battle)
	var h := IndependentBattleHost.new()
	check(h.setup(ids, points, faces, meta, field, false, false, true, true), "mixed pursuit setup")
	h.campaign_player_init(Vector2(1500, 500), 100, 14)
	h.campaign_set_pursuit(true)
	tick_host(h, 1)
	var matched := true
	var slot := 0
	for squad in battle.squads:
		for unit in squad.soldiers:
			slot += 1
			var state := h.campaign_ranged_state(slot)
			matched = matched and not state.is_empty() and state[0] == unit.pursuit_assigned
	check(matched and not battle.pursuit.members.is_empty(), "mixed pursuit matches default campaign membership")
	h.campaign_set_pursuit(false)
	tick_host(h, 6)
	check(h.frame_info().pursuing == 0, "mixed pursuit clears all roles")
	h.shutdown()

func test_native_pursuit_assignment() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array()
	var points:=PackedVector2Array()
	var faces:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in 16:
		ids.append(i+1)
		points.append(Vector2(200,280+i*10))
		faces.append(Vector2.RIGHT)
		meta.append_array(PackedFloat64Array([1,ROLE.RANGED,0,i,0,100,14,100,1,1]))
	check(h.setup(ids,points,faces,meta,Rect2(0,0,2200,800),false,false,true,true),"pursuit quota fixture")
	h.campaign_player_init(Vector2(1000,360),100,14)
	check(h.campaign_set_pursuit(true),"enable pursuit")
	tick_host(h,1)
	check(h.frame_info().pursuing==4,"pursuit keeps twelve main archers")
	var detached:=0
	for i in range(1,17):
		var state:=h.campaign_ranged_state(i)
		if state[0]:
			detached+=1
			check(state[3]>0 and state[2]==-1,"pursuit fires beyond normal range outside volley")
	check(detached==4,"four detached archers")
	tick_host(h,22)
	check(h.frame_info().pursuit_shots==4 and h.frame_info().volley_shots==0,"detached shots use independent mobile fire")
	h.campaign_set_pursuit(false)
	tick_host(h,6)
	check(h.frame_info().pursuing==0,"disabling pursuit returns members to main")
	h.shutdown()

func test_native_mage_pursuit() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array()
	var points:=PackedVector2Array()
	var faces:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in 8:
		ids.append(i+1)
		points.append(Vector2(240,300+i*10))
		faces.append(Vector2.RIGHT)
		meta.append_array(PackedFloat64Array([1,ROLE.MAGE,0,i,0,100,14,100,1,1]))
	check(h.setup(ids,points,faces,meta,Rect2(0,0,2200,800),false,false,true,true),"mage pursuit fixture")
	h.campaign_player_init(Vector2(1000,340),100,14)
	h.campaign_set_pursuit(true)
	tick_host(h,1)
	check(h.frame_info().pursuing==1,"mage quota respects main minimum")
	var detached:=0
	for i in range(1,9):
		var state:=h.campaign_ranged_state(i)
		if state[0]:
			detached=i
			check(is_equal_approx(state[3]-h.frame_info().clock,.60),"mage uses individual 0.60 s windup at extended range")
	check(detached>0,"mage detaches from group")
	tick_host(h,38)
	check(h.frame_info().pursuit_shots==1,"mage pursuit shot launches")
	h.shutdown()

func test_native_rear_safety() -> void:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2])
	var points:=PackedVector2Array([Vector2(300,300),Vector2(365,300)])
	var faces:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT])
	var meta:=PackedFloat64Array([0,ROLE.RANGED,0,0,1,100,14,100,1,1,1,ROLE.SKELETON,1,0,0,100,14,100,1,1])
	check(h.setup(ids,points,faces,meta,Rect2(0,0,1000,800),false,false,true,true),"rear safety fixture")
	tick_host(h,8)
	check(h.campaign_ranged_state(1)[1] and h.campaign_unit(1)[1].x<300,"near melee threat triggers retreat")
	check(h.campaign_ranged_state(1)[3]==-INF,"retreat interrupts aiming")
	h.queue_command(1,2,1000,Vector2.RIGHT)
	tick_host(h,6)
	check(h.campaign_ranged_state(1)[1],"rear unit waits before rejoin")
	tick_host(h,30)
	check(not h.campaign_ranged_state(1)[1],"rear safety rejoin after pressure ends")
	h.shutdown()

func start_map(arena,loc: int,settled_handoff_fixture:=false) -> void:
	arena._development_maps._campaign_ai.select(5)
	arena._start_development_map(loc)
	arena.set_process(false)
	arena.set_physics_process(false)
	# Handoff timer/weapon regression isolates the fully deployed battle.
	# Normal per-wave entry is checked above and in the strict default route.
	if settled_handoff_fixture:
		arena._active_map().deployment.use_live_portal_release=false
	arena._active_map().begin_combat(arena.bodies[0])
	for i in 720:
		if is_instance_valid(arena._engine6) or arena._engine6_failed:
			break
		arena._physics_process(1.0/60.0)
	check(is_instance_valid(arena._engine6) and not arena._engine6_failed,"native actual map starts "+str(loc))
	if not is_instance_valid(arena._engine6):
		return
	var deployment=arena._active_map().deployment
	if not settled_handoff_fixture and loc in [LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL]:
		check(deployment.use_live_portal_release and deployment.pending()>0 and arena._engine6.live_portal_release and deployment.arrival_count==0 and not deployment.march_enabled,"ordinary native import precedes immediate release")
		for unit in arena._engine6.records:
			if unit.deployment_pending:
				check(arena._engine6.host.campaign_portal_pending(arena._engine6.ids_by_unit[unit]),"native pending reserve is preserved")
	else:
		check(deployment.pending()==0,"ordinary deployment before import")
	var tick: int=arena.battle._tick
	for i in 60:
		if paused or not is_instance_valid(arena._engine6):
			break
		arena._physics_process(1.0/60.0)
	check(is_instance_valid(arena._engine6) and arena.battle._tick==tick,"legacy combat loop not executed "+str(loc))
	if is_instance_valid(arena._engine6):
		var s: Dictionary=arena._engine6.statistics()
		check(s.imports==1 and s.exports==0 and s.completed>0 and s.legacy_ai_ticks==0,"one import, no per-tick export")
		var expected_edges := 0
		for wall in arena.battle.cover.ruins:
			expected_edges += wall.points.size() / 2
		check(expected_edges > 0 and s.terrain_segments == expected_edges,
			"native map imports each registered terrain segment once " + str(loc))
		var frame: Dictionary=arena._engine6.host.frame_info()
		check(not arena.battle.wards.enabled and not arena.battle.individual.group_fire_stagger,"current campaign disables troop wards and group preview")
		check(frame.wards==0 and frame.ward_blocks==0 and frame.volley_cycles==0 and frame.volley_shots==0,"native actual map has no obsolete ward or volley activity")
		arena._process(1.0/60.0)
		print("ENGINE6_MAP ",loc," ",s.completed," units=",s.roster_size," legacy_ticks=",s.legacy_ai_ticks)

func run() -> void:
	if "--priest-escape-only" in OS.get_cmdline_user_args():
		test_support_parity()
		test_priest_escape()
		test_duel_priest_escape()
		print("PRIEST_ESCAPE checks=",checks," failures=",failures)
		quit(int(failures>0))
		return
	test_native()
	test_knight()
	test_player_weapons()
	test_native_weapon_terrain_and_twin()
	test_native_arcane_shell()
	test_native_arcane_lock()
	test_native_arcane_live_view()
	test_native_arcane_guidance_budget()
	test_native_arcane_lock_reference()
	test_native_guarded_beam_relay()
	test_native_shell_echo_preview()
	test_native_arcane_beam_pulses()
	test_native_arcane_relay(false)
	test_native_arcane_relay(true)
	test_native_arcane_relay(false,1)
	test_native_arcane_sigil()
	test_native_skills()
	test_native_dash_projectile_parity()
	test_native_blink_mobile()
	test_native_raise_queue_completion()
	test_native_shield_interior()
	test_native_shield_chronological()
	test_native_raise_failed_and_edge()
	test_native_raise_footprints()
	test_native_lightning_contacts()
	test_native_lightning_terrain()
	test_native_player_damage_batch()
	test_native_lightning_knight_threshold()
	test_native_mixed_player_damage()
	test_retired_aura_profile()
	test_native_unit_damage_batch()
	test_support_parity()
	test_priest_escape()
	test_duel_priest_escape()
	test_knight_no_retired_passive()
	test_ranged_mobile_aim()
	test_rank_and_dash()
	test_campaign_wards_disabled()
	test_guard_keeps_frontline_facing()
	test_independent_guards()
	test_native_melee_posts()
	test_native_melee_actions()
	test_native_melee_lock_and_cover()
	test_native_giant_sweep()
	test_native_melee_cutoff()
	test_native_no_artificial_target_distribution()
	test_native_clear_ranged_alternate()
	test_independent_mobile_fire()
	test_lone_player_chase_and_escort()
	test_mixed_pursuit_matches_campaign()
	test_native_pursuit_assignment()
	test_native_mage_pursuit()
	test_native_rear_safety()
	var arena=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_process(false)
	arena.set_physics_process(false)
	arena.unlocks.saves_enabled=false
	check(arena.upgrade_menu.read_only and arena.upgrade_menu.dashboard!=null,"single read-only status dashboard")
	for path in ["res://player/items/item_catalog.gd","res://player/items/item_inventory.gd","res://player/items/item_effects.gd","res://player/artifacts/artifact_inventory.gd","res://ui/artifacts/artifact_reward.tscn","res://battlefield/loot_carrier.gd","res://battlefield/artifact_drop.gd"]:
		check(not FileAccess.file_exists(path),"retired item resource deleted: "+path)
	for loc in [LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL]:
		start_map(arena,loc)
	# Force a real native death through the same core that owns HP.
	start_map(arena,LOC.LORD_GATE,true)
	if not is_instance_valid(arena._engine6):
		arena.free()
		quit(1)
		return
	# Use the active arena scheduler while the native host owns projectiles.
	arena.weapons.selected = BattleWeapons.Weapon.VOLLEY
	arena.weapons.volley.rank = ArcaneVolley.CONSTELLATION
	arena.fire_at = arena.barriers.clock
	arena._advance_arcane_attack(true,arena.bodies[0]+Vector2.RIGHT*400)
	check(arena.weapons.volley.pending.size()==ArcaneVolley.PENDING_LIMIT and
		arena.weapons.volley.pending[0].fire_at>arena.barriers.clock,
		"constellation reserves its original delayed launches in native combat")
	arena._advance_arcane_attack(false,arena.bodies[0]+Vector2.RIGHT*400)
	check(arena.weapons.volley.pending.is_empty(),"constellation cancels queued launches on release")
	arena.weapons.volley.rank = 0
	arena.weapons.volley.shell_rank = ArcaneShell.FINAL
	var cast_origin: Vector2 = arena.bodies[0]
	var before_shells: int = arena._engine6.bullet_count
	arena._emit_arcane_portals(PackedVector2Array([cast_origin+Vector2.DOWN*64]),cast_origin+Vector2.DOWN*400)
	arena._physics_process(1.0/60.0)
	arena._engine6.present(1.0)
	check(arena._engine6.bullet_count>before_shells and arena.bullets.count==0,
		"active map launches and presents a shell through the native owner")
	arena.weapons.volley.shell_rank = 0
	arena.weapons.volley.beam_rank = ArcaneBeam.FINAL
	arena._emit_arcane_portals(PackedVector2Array([cast_origin+Vector2.RIGHT*64]),cast_origin+Vector2.RIGHT*400)
	for i in 4:
		arena._physics_process(1.0/60.0)
	check(not arena.weapons.beam._native_rays.is_empty() and arena.weapons.beam._active.is_empty(),
		"native beam geometry drives original presentation without legacy simulation")
	var tab := InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	arena._input(tab)
	check(arena.upgrade_menu.visible and paused,"TAB opens the original upgrade menu in native combat")
	arena._equip_arcane_projectile(ArcaneVolley.Projectile.BOLT,0)
	check(arena.weapons.beam._native_rays.is_empty(),"changing projectile clears beam presentation")
	arena._close_upgrade_menu()
	arena._physics_process(1.0/60.0)
	check(not paused and arena.weapons.beam._native_rays.is_empty(),"changing projectile cancels native beam pulses")
	var enemy_point := Vector2.INF
	for unit: BattalionBattle.Soldier in arena._engine6.records:
		if unit.team==1 and unit.hp>0.0:
			var pose: Array=arena._engine6.host.campaign_unit(arena._engine6.ids_by_unit[unit])
			if not pose.is_empty() and pose[5]:
				enemy_point=pose[1]
				break
	check(enemy_point.is_finite(),"actual map lightning contact fixture")
	if enemy_point.is_finite():
		arena.spells.lightning_fx.place_field(enemy_point,PackedVector2Array(),arena.barriers.clock)
		arena._engine6.host.campaign_lightning_field(enemy_point)
		arena._physics_process(1.0/60.0)
		check(not arena.spells.lightning_fx._field_contacts.is_empty(),"native field contacts feed original lightning artwork")
	# Retired passive aura must have no acquisition or runtime entry point.
	check(BattleUnlocks.TITLES.size()==1,"only starting weapon remains in arsenal")
	check(not arena.battle.has_method("apply_aura") and not arena.player_support.has_method("apply_aura"),"legacy passive aura removed")
	check(not arena._engine6.host.has_method("campaign_troop_aura"),"native passive aura removed")
	arena._physics_process(1.0/60.0)
	check(arena.player_support.shield==0.0,"no passive player shield")
	var map=arena._active_map()
	var old_balance: int=arena._souls.balance
	var defeated_enemy: BattalionBattle.Soldier
	for unit: BattalionBattle.Soldier in arena._engine6.records:
		if unit.team==1 and unit.hp>0.0:
			defeated_enemy=unit
			arena._engine6.host.queue_command(1,arena._engine6.ids_by_unit[unit],100000.0,Vector2.RIGHT)
			break
	arena._physics_process(1.0/60.0)
	check(defeated_enemy!=null and arena._souls.balance>old_balance,"native enemy death still awards souls")
	check(not paused and is_instance_valid(arena._engine6),"enemy death does not pause for deleted loot")
	check(arena.player_target.max_hp==CombatTarget.PLAYER_STARTING_HP,"player max HP has no item multiplier")
	check(arena.barriers.mana[0]<=BarrierSystem.MAX_MANA,"mana has no item multiplier")
	# E at the actual native/legacy boundary without item modifiers.
	var rising: BattalionBattle.Soldier
	for unit: BattalionBattle.Soldier in arena._engine6.records:
		if unit.team==0 and unit.undead and unit.hp>0.0:
			rising=unit
			arena._engine6.host.queue_command(1,arena._engine6.ids_by_unit[unit],100000.0,Vector2.RIGHT)
			break
	for i in 29:
		arena._physics_process(1.0/60.0)
	check(rising!=null and rising.hp==0.0,"actual allied grave for E")
	arena._engine6_raise()
	for i in 42:
		arena._physics_process(1.0/60.0)
		if rising!=null and rising.hp>0.0:
			break
	check(rising!=null and rising.hp>0.0 and not rising.active,"actual E starts a normal rise when the wave arrives")
	check(absf(rising.rise_until-arena.battle.clock-0.4)<0.001,"normal rise timer stays aligned without items")
	# Native death marks inactive; the legacy handoff must preserve a deployed grave.
	var fallen: BattalionBattle.Soldier
	for unit: BattalionBattle.Soldier in arena._engine6.records:
		if unit!=rising and unit.team==0 and unit.undead and unit.hp>0.0:
			fallen=unit
			arena._engine6.host.queue_command(1,arena._engine6.ids_by_unit[unit],100000.0,Vector2.RIGHT)
			break
	check(fallen!=null,"victory grave fixture")
	arena._physics_process(1.0/60.0)
	# A live support timer must transfer back on the single roster export.
	var supported: BattalionBattle.Soldier
	for unit: BattalionBattle.Soldier in arena._engine6.records:
		if unit.team==0 and unit!=rising and unit!=fallen and unit.hp>0.0 and unit.active:
			var row: Array=arena._engine6.host.campaign_unit(arena._engine6.ids_by_unit[unit])
			if row[4]>0.0 and row[5]:
				supported=unit
				check(arena._engine6.host.campaign_unit_support(row[0],0.0,0.0,3.5),"support handoff fixture")
				break
	check(supported!=null,"living ally for support handoff")
	var expected:=0
	for unit: BattalionBattle.Soldier in arena._engine6.records:
		if unit.team==1:
			if unit.recruitable_after_defeat and not unit.undead:
				expected+=1
			arena._engine6.host.queue_command(1,arena._engine6.ids_by_unit[unit],100000.0,Vector2.RIGHT)
	for i in 120:
		if map.cleared:
			break
		arena._physics_process(1.0/60.0)
	check(map.cleared and not is_instance_valid(arena._engine6),"native victory releases combat owner")
	check(supported!=null and supported.support.power_until>arena.battle.clock+2.0,"native support timer exported on stage boundary")
	check(rising!=null and rising.hp>0.0 and not rising.active and arena.battle._rising.has(rising),"handoff retains unfinished E rise for victory")
	for i in 25:
		arena._physics_process(1.0/60.0)
	check(rising.active,"legacy victory phase finishes transferred rise")
	check(map.victory_eligible==expected and map.victory_recruits>=0 and map.victory_recruits<=expected and is_equal_approx(map.victory_recruit_rate,100.0*map.victory_recruits/expected),"native defeats use independent recruitment without changing eligibility")
	check(fallen!=null and fallen.hp>0.0 and map.victory_revived>0,"native fallen ally restored at victory")
	check(arena._engine6_last_stats.imports==1 and arena._engine6_last_stats.exports==1 and arena._engine6_last_stats.legacy_ai_ticks==0,"single final export and no duplicate AI")
	var recruits: int=map.victory_recruits
	map.recruit_fallen_enemies(arena.bodies[0])
	check(map.victory_recruits==recruits,"no double recruit")
	arena._activate_village_from(map,LordGate.new(true),LordGate.INTERIOR_START)
	check(arena._engine6_selected and arena._active_map()!=map,"actual next campaign stage retains selection")
	arena._active_map().begin_combat(arena.bodies[0])
	for i in 720:
		if is_instance_valid(arena._engine6) or arena._engine6_failed:
			break
		arena._physics_process(1.0/60.0)
	check(is_instance_valid(arena._engine6),"next stage imports survivor roster")
	arena._development_maps._campaign_ai.select(5)
	arena._start_development_map(LOC.LORD_DUEL)
	arena.set_process(false)
	arena.set_physics_process(false)
	arena._begin_entry_combat()
	check(arena._engine6_wants_map(),"duel selects native army adapter")
	for i in 720:
		if is_instance_valid(arena._engine6) or arena._engine6_failed:
			break
		arena._physics_process(1.0/60.0)
	check(is_instance_valid(arena._engine6) and arena._engine6.duel_boss_id>0,"actual duel imports boss proxy and army")
	if is_instance_valid(arena._engine6):
		for i in 60:
			arena._physics_process(1.0/60.0)
		check(arena._engine6.statistics().legacy_ai_ticks==0 and arena._engine6.bullet_count==0,"duel native army, one dedicated projectile solver")
	arena._development_maps._campaign_ai.select(0)
	arena._start_development_map(LOC.LORD_COURTYARD)
	check(not arena._engine6_selected and not is_instance_valid(arena._engine6),"legacy selection restored")
	arena.free()
	print("ENGINE6_CAMPAIGN checks=",checks," failures=",failures)
	quit(int(failures>0))
