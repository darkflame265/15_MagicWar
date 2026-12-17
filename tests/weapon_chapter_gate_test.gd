extends SceneTree
const Items=preload("res://player/run_items.gd")
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)
func run()->void:
	var items:=Items.new()
	items.reset(1731)
	check(items.rank_limit()==2,"chapter one cap")
	for family in ["beam","circles","speed"]:
		check(items.acquire(family+"_1") and items.acquire(family+"_2"),"two ranks "+family)
		check(not items.eligible(family+"_3") and not items.acquire(family+"_3"),"chapter one acquisition blocked "+family)
	var wallet:=SoulEconomy.new()
	wallet.grant(1000)
	var v:=items.visit(1,true,true)
	items.prepare_shop(v)
	items.prepare_room(v)
	v.guests=["librarian","gambler"]
	items.prepare_library(v)
	for id in v.reward+v.stock+v.library_stock:check(int(items.definition(id).rank)<=2,"only eligible offer "+id)
	check(v.library_stock.is_empty(),"library respects cap")
	var prior:=wallet.balance
	check(not items.buy(v,"beam_3",wallet) and not items.buy_library(v,"beam_3",wallet) and wallet.balance==prior,"no spending on locked rank")
	for i in 10:
		if items.refresh(v,wallet):
			for id in v.stock:check(int(items.definition(id).rank)<=2,"refresh cap")
	var g:=items.gamble(v,wallet)
	check(g.is_empty() or int(items.definition(g).rank)<=2,"gamble cap")
	var before:=items.owned.duplicate()
	items.advance_chapter(2)
	check(items.rank_limit()==3 and items.owned==before,"chapter two retains build")
	check(items.acquire("beam_3") and not items.eligible("beam_4"),"chapter two unlocks rank III")
	items.advance_chapter(3)
	check(items.acquire("beam_4") and items.rank_limit()==4,"chapter three unlocks IV")
	items.advance_chapter(1)
	check(items.rank_limit()==4,"no downgrade on retry")
	items.reset(10)
	check(items.rank_limit()==2 and items.owned.is_empty(),"new run resets chapter")
	check(items.acquire("shell_1") and items.acquire("shell_2") and not items.eligible("shell_3"),"shell cap")
	var state:=items.random.state
	items.grant_practice_full_build()
	check(items.rank_of("beam")==4 and items.rank_of("circles")==4 and items.rank_of("speed")==4 and items.rank_of("shell")==0 and items.rank_limit()==2 and state==items.random.state,"authorized practice loadout bypass only")
	print("WEAPON_CHAPTER_GATE checks=",checks," failures=",failures)
	quit(1 if failures else 0)
