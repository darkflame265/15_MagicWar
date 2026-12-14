extends "res://tests/engine6_run_progression_test.gd"
const D=preload("res://ui/upgrades/status_dashboard.gd")
const LOC=DevelopmentMapMenu.Location
const Icons=preload("res://ui/upgrades/run_item_icons.gd")

func geometry(viewport:Vector2,items)->void:
	var factor:=UpgradeMenu.layout_scale(viewport)
	var p:=Rect2(Vector2.ZERO,viewport/factor)
	var g:=D.layout(p)
	var seen:Array[Rect2]=[]
	for id in g:
		var r:Rect2=g[id]
		check(p.encloses(r),"panel inside viewport "+id)
		for old in seen:check(not old.intersects(r),"panels disjoint")
		seen.append(r)
	var groups:=D.cards(items)
	for id in groups:
		var r:Rect2=g[id]
		var rects:=D.card_rects(r,groups[id].size())
		check(rects.size()==groups[id].size(),"all cards visible "+id)
		var placed:Array[Rect2]=[]
		for card in rects:
			check(r.encloses(card) and card.position.y>=r.position.y+60,"card inside section")
			check(card.size.y>=80,"readable card height")
			for prev in placed:check(not prev.intersects(card),"cards disjoint")
			placed.append(card)

func verify_roster(s:Dictionary)->void:
	var expected:Dictionary={}
	for role in D.ROLES:expected[role]=Vector3i.ZERO
	for squad in a.battle.squads:
		if squad.team!=0:continue
		for u in squad.soldiers:
			if not u.undead or not expected.has(u.field_role):continue
			var hp:float=u.hp
			if is_instance_valid(a._engine6) and a._engine6.ids_by_unit.has(u):
				var row:Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])
				if not row.is_empty():hp=float(row[4])
			var n:Vector3i=expected[u.field_role]
			if hp<=0:n.y+=1
			elif u.deployment_pending:n.z+=1
			else:n.x+=1
			expected[u.field_role]=n
	var sum:=Vector3i.ZERO
	for i in D.ROLES.size():
		var want:Vector3i=expected[D.ROLES[i]]
		var row:Dictionary=s.army[i]
		check(Vector3i(row.live,row.dead,row.reserve)==want,"exact native/queue role "+str(i))
		check(row.owned==want.x+want.z,"owned excludes casualties "+str(i))
		sum+=want
	check(Vector3i(s.live,s.dead,s.reserve)==sum,"army aggregate exact")

func run()->void:
	if DisplayServer.get_name()!="headless":quit(2);return
	a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._development_maps.map_selected.emit(LOC.LORD_HALL)
	var menu:UpgradeMenu=a.upgrade_menu
	a._input(key(KEY_TAB))
	check(menu.visible and paused and menu.read_only,"plain Tab opens read-only paused dashboard")
	var dash=menu.dashboard
	var s:Dictionary=dash.snapshot
	check(s.hp==a.player_hp and s.hp_max==a.player_target.max_hp and s.mp==a.barriers.mana[0] and s.mp_max==BarrierSystem.MAX_MANA,"real vitals")
	check(s.books.is_empty() and s.items.is_empty() and s.relics.is_empty(),"empty build")
	check(s.weapon.damage.contains("2") and s.slot==2,"initial bolt damage")
	check(s.location==menu.army_location and s.souls==a._souls.balance,"real header")
	verify_roster(s)
	check(s.reserve==a._entry_map().deployment.pending(),"staged reserves separate")
	check(menu.get_node_or_null("SpellPreview")==null and not menu.is_processing(),"no preview or processing")
	var refresh:int=dash.refresh_count
	var tab:int=menu.active_tab
	for button in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		var e:=InputEventMouseButton.new()
		e.button_index=button
		e.pressed=true
		e.position=Vector2(500,200)
		menu._input(e)
		check(menu.active_tab==tab and dash.snapshot==s and dash.refresh_count==refresh,"mouse inert")
	# Click real card geometry on the scaled logical canvas.
	var chosen:=-1
	for i in D.ROLES.size():
		if s.army[i].discovered:
			chosen=i
			break
	check(chosen>=0,"discovered card exists")
	if chosen>=0:
		var point:=D.army_card_rect(menu._panel_rect(),chosen).get_center()
		var click:=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.pressed=true
		click.position=menu.get_global_transform_with_canvas()*point
		menu._input(click)
		check(dash.selected_unit==chosen and paused and menu.visible,"card opens detail without unpausing")
		check(dash.snapshot==s and dash.refresh_count==refresh,"detail does not recapture or change roster")
		check(s.army[chosen].ally.max_hp>0 and not s.army[chosen].ally.actions.is_empty(),"real class profile")
		menu.queue_redraw()
		await process_frame
		menu._input(key(KEY_ESCAPE))
		check(dash.selected_unit<0 and paused and menu.visible,"Escape returns to list")
		menu._input(click)
		var close:=D.close_rect(menu._panel_rect()).get_center()
		click.position=menu.get_global_transform_with_canvas()*close
		menu._input(click)
		check(dash.selected_unit<0 and paused,"close button returns to list")
		var priest_index:int=D.ROLES.find(BattalionBattle.Role.CLERIC)
		var priest_ally:Dictionary=D.Codex.profile(priest_index,false,a.battle)
		var priest_human:Dictionary=D.Codex.profile(priest_index,true,a.battle)
		check(priest_ally.max_hp==4 and priest_human.max_hp==8,"priest base health parity")
		check(priest_ally.attack==Vector2.ZERO and priest_human.attack==Vector2.ZERO,"support class attack parity")
		check(priest_ally.actions[0].timing==D.Codex.Data.cooldown(1.0) and priest_human.actions[1].timing==D.Codex.Data.cooldown(10.0),"priest different role and shared escape")
	var alt:=key(KEY_TAB)
	alt.alt_pressed=true
	menu._input(alt)
	check(menu.visible and paused,"Alt Tab ignored")
	var repeat:=key(KEY_TAB)
	repeat.echo=true
	menu._input(repeat)
	check(menu.visible and paused,"echo ignored")
	menu._input(key(KEY_TAB))
	check(not menu.visible and not paused,"plain Tab closes")
	a._input(key(KEY_4))
	for id in ["ricochet","slow","health","flight","lightning","crown"]:
		check(a.run_items.acquire(id),"acquire actual item "+id)
		a._apply_run_item(id)
	var owned:Array=a.run_items.owned.duplicate()
	a._input(key(KEY_TAB))
	s=dash.snapshot
	check(s.owned==19 and s.books.size()==6 and s.items.size()==3 and s.relics.size()==1,"19 items aggregate to 10 cards")
	check(s.weapon.damage.contains("5") and s.weapon.damage.contains("5\ud68c") and is_equal_approx(s.weapon.speed,40),"real max beam")
	check(s.chance.contains("100%") and s.hp_max==a.player_target.max_hp and s.flight,"applied relic/health/flight")
	check(s.tracking and s.ricochet and s.slow,"spell modifiers reflected")
	var ids:Dictionary={}
	for group in [s.books,s.items,s.relics]:
		for d in group:
			check(not ids.has(d.series),"one card per family")
			ids[d.series]=true
			check(Icons.texture(d.series)!=null,"card has real icon")
			if d.series in ["beam","circles","speed"]:check(d.rank==4,"highest grade only")
	for v in [Vector2(1920,1080),Vector2(1280,720),Vector2(960,540),Vector2(1024,768),Vector2(2560,1440),Vector2(2560,1080)]:
		geometry(v,a.run_items)
	# Retained real draw path; no refresh and no idle redraw after first draw.
	menu.queue_redraw()
	await process_frame
	await process_frame
	var before:int=dash.draw_count
	check(before>0,"dashboard actually draws")
	for i in 8:await process_frame
	check(dash.draw_count==before,"idle commands retained")
	check(dash.refresh_count==refresh+1 and a.run_items.owned==owned,"snapshot once per open, no item changes")
	menu._input(key(KEY_ESCAPE))
	check(not paused and not menu.visible,"Escape resumes")
	# Alternate weapon family and actual base weapon selection.
	var shell:=Items.new()
	for family in ["shell","circles","speed"]:
		for rank in range(1,5):shell.acquire("%s_%d"%[family,rank])
	for id in Items.SINGLE:shell.acquire(id)
	check(D.cards(shell).books.size()==6 and D.cards(shell).books[0].series=="shell","shell alternative same capacity")
	var w:=BattleWeapons.new()
	w.volley.shell_rank=4
	check(D.weapon_info(w).damage.contains("2") and D.weapon_info(w).detail.contains("84"),"shell direct blast and radius")
	w.selected=BattleWeapons.Weapon.LASER
	check(D.weapon_info(w).damage.begins_with("7"),"laser base")
	w.selected=BattleWeapons.Weapon.FLAME
	check(D.weapon_info(w).damage.begins_with("4"),"flame base")
	# Real native combat after release; force one death through authoritative core.
	a.player_hp=10000
	a.player_target.max_hp=10000
	a._begin_entry_combat()
	for i in 120:
		a._physics_process(1.0/60.0)
		if is_instance_valid(a._engine6) and a._entry_map().deployment.arrival_count>0:break
	if check(is_instance_valid(a._engine6),"native combat owner"):
		for u in a._engine6.records:
			if u.team==0 and u.undead and not u.deployment_pending and u.field_role!=BattalionBattle.Role.CLERIC:
				var live_row:Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])
				if live_row.is_empty() or float(live_row[4])<=0.0 or not bool(live_row[5]):continue
				a._engine6.host.queue_command(1,a._engine6.ids_by_unit[u],100000,Vector2.RIGHT)
				break
		a._physics_process(1.0/60.0)
		a._input(key(KEY_TAB))
		check(menu.visible and paused,"native combat Tab")
		verify_roster(dash.snapshot)
		check(dash.snapshot.dead>0 and dash.snapshot.live>=0,"native casualty visible")
		menu._input(key(KEY_ESCAPE))
	a.free()
	await process_frame
	print("STATUS_DASHBOARD checks=",checks," failures=",failures)
	quit(int(failures>0))
