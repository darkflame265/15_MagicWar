extends SceneTree
const Icons=preload("res://ui/upgrades/run_item_icons.gd")
const Items=preload("res://player/run_items.gd")
const Exchange=preload("res://ui/upgrades/run_exchange.gd")
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func check(ok: bool,label: String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func run():
	var items:=Items.new()
	items.reset(21)
	var wallet:=SoulEconomy.new()
	wallet.grant(1000)
	for series in Icons.PATHS:
		var tex:=Icons.texture(series)
		check(tex!=null and tex.get_width()==96 and tex.get_height()==96,"icon texture "+series)
		check(tex==Icons.texture(series),"cached icon "+series)
	var menu:=UpgradeMenu.new()
	menu.read_only=true
	root.add_child(menu)
	menu.run_items=items
	menu.souls=wallet
	for family in ["beam","circles","speed"]:
		for rank in range(1,5):items.acquire(family+"_"+str(rank))
	for id in Items.SINGLE:items.acquire(id)
	var exchange:=Exchange.new()
	root.add_child(exchange)
	var build:=Items.new()
	build.reset(21)
	build.acquire("beam_1")
	exchange.display("shop",["beam_2","shell_1","health"],[],build,wallet)
	check(exchange._recommended("beam_2") and not exchange._recommended("shell_1") and not exchange._recommended("health"),"only affordable eligible next rank recommended")
	exchange.sold=["beam_2"]
	check(not exchange._recommended("beam_2"),"sold upgrade never recommended")
	exchange.sold=[]
	var poor:=SoulEconomy.new()
	exchange.display("shop",["beam_2"],[],build,poor)
	check(not exchange._recommended("beam_2"),"unaffordable upgrade never recommended")
	exchange.display("reward",["beam_2"],[],build,poor)
	check(exchange._recommended("beam_2") and build.rank_of("beam")==1,"free eligible upgrade recommended without mutation")
	# Every catalog-backed family: exact owned slots, one eligible preview,
	# no preview for unaffordable/sold or nonconsecutive rank.
	for family in Items.SERIES:
		var growth:=Items.new()
		growth.reset(21)
		for rank in range(5):
			var next_id: String="%s_%d"%[family,rank+1]
			var states:=Icons.growth_states(family,growth.rank_of(family),rank+1,rank<4)
			var owned_only:=Icons.growth_states(family,growth.rank_of(family))
			check(states.size()==4 and states.count(Icons.GROWTH_OWNED)==rank and states.count(Icons.GROWTH_NEXT)==int(rank<4),"rank progression "+family+str(rank))
			check(owned_only.count(Icons.GROWTH_OWNED)==rank and owned_only.count(Icons.GROWTH_NEXT)==0,"TAB owned only "+family+str(rank))
			if rank<4:
				exchange.display("shop",[next_id],[],growth,wallet)
				var d:=growth.definition(next_id)
				check(exchange._growth_states(d,exchange._enabled(next_id))==states,"affordable choice exact preview")
				exchange.sold=[next_id]
				check(exchange._growth_states(d,exchange._enabled(next_id))==owned_only,"sold choice owned only")
				exchange.display("library",[next_id],[],growth,poor)
				check(exchange._growth_states(d,exchange._enabled(next_id))==owned_only,"unaffordable library owned only")
				exchange.display("reward",[next_id],[],growth,poor)
				check(exchange._growth_states(d,exchange._enabled(next_id))==states,"free choice exact preview")
				check(growth.rank_of(family)==rank and growth.acquire(next_id),"preview does not acquire")
				check(Icons.growth_states(family,rank,rank+2,true).count(Icons.GROWTH_NEXT)==0,"no skipped rank preview")
	for id in Items.SINGLE:
		check(Icons.growth_states(id,1,1,true).is_empty(),"single acquisition has no gauge")
	exchange.hide()
	check(Icons.role_icon(BattalionBattle.Role.CLERIC,true)=="raise" and Icons.role_icon(BattalionBattle.Role.CLERIC,false)=="heal","cleric faction action identity")
	check(Icons.role_icon(BattalionBattle.Role.RANGED,true)=="bow" and Icons.functional_accent("heal")!=Icons.functional_accent("raise"),"distinct role symbols and colors")
	for resolution in [Vector2i(1920,1080),Vector2i(1280,720),Vector2i(1024,768)]:
		root.size=resolution
		await process_frame
		menu._fit_layout()
		menu.show()
		menu.queue_redraw()
		await process_frame
		var panel:=menu._panel_rect()
		var geometry:Dictionary=menu.dashboard.layout(panel)
		var frames:Array[Rect2]=[]
		for id in geometry:
			var r:Rect2=geometry[id]
			check(panel.encloses(r),"dashboard panel bounds")
			for old in frames:check(not old.intersects(r),"dashboard sections no overlap")
			frames.append(r)
		var groups:Dictionary=menu.dashboard.cards(items)
		for id in groups:
			var cards:Array[Rect2]=menu.dashboard.card_rects(geometry[id],groups[id].size())
			check(cards.size()==groups[id].size(),"all cards visible")
			for card in cards:check(geometry[id].encloses(card),"card fits section")
		menu.hide()
		for mode in ["reward","shop","library"]:
			var ids: Array=["beam_2","health","crown"] if mode=="reward" else ["beam_2","shell_1","health","crown"] if mode=="shop" else ["beam_2"]
			exchange.display(mode,ids,[],build,wallet)
			await process_frame
			await process_frame
			# Headless CanvasItem _draw can still be deferred; this test
			# checks only generated command layout, never GPU pixels.
			var bounds:=Rect2(Vector2.ZERO,exchange.size)
			check(exchange._cards.size()==ids.size(),"cards drawn")
			for r in exchange._cards:
				check(bounds.encloses(r),"card bounds")
				check(not r.intersects(exchange._close),"card vs close")
				if mode=="shop":check(not r.intersects(exchange._refresh),"card vs refresh")
			for i in exchange._cards.size():
				var d:=build.definition(ids[i])
				if Icons.growth_states(d.series,0).is_empty():continue
				var r:Rect2=exchange._cards[i]
				var gauge:=Exchange.growth_rect(r,mode=="reward")
				var cells:=Icons.growth_cells(gauge,4)
				check(r.encloses(gauge) and gauge.end.y<r.end.y-57,"gauge fits above button")
				check(cells.size()==4,"four gauge cells")
				for j in cells.size():
					check(gauge.grow(.001).encloses(cells[j]) and cells[j].size.x>0,"cell fits gauge")
					if j>0:check(not cells[j].intersects(cells[j-1]),"cell gap")
			check(bounds.encloses(exchange._close),"close bounds")
			exchange.hide()
	menu.free()
	exchange.free()
	await process_frame
	print("RUN_ITEM_ICON_UI checks=",checks," failures=",failures)
	quit(int(failures>0))
