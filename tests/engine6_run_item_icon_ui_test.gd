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
		for mode in ["reward","shop"]:
			var ids: Array=["beam_1","health","crown"] if mode=="reward" else ["beam_1","shell_1","health","crown"]
			exchange.display(mode,ids,[],items,wallet)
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
			check(bounds.encloses(exchange._close),"close bounds")
			exchange.hide()
	menu.free()
	exchange.free()
	await process_frame
	print("RUN_ITEM_ICON_UI checks=",checks," failures=",failures)
	quit(int(failures>0))
