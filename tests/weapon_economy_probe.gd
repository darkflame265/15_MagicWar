extends SceneTree
# Counterfactual future chapters reuse the current reward/shop topology.
# This is a purchasing policy simulation, not measured campaign income.
const Items=preload("res://player/run_items.gd")
const Route=preload("res://battlefield/campaign_route.gd")
const LOC=DevelopmentMapMenu.Location
var rows:Array=[]
func _initialize()->void:run.call_deferred()

func priority(items,id:String,policy:String)->float:
	var d:Dictionary=items.definition(id)
	if not Items.SERIES.has(d.series):return -10.0
	if policy=="focus":return 100.0 if d.series in ["beam","shell"] else (70.0 if d.series=="circles" else 40.0)
	return 100.0-float(d.rank)*10.0+(2.0 if d.series=="circles" else 0.0)

func pick(items,ids:Array,policy:String,wallet: SoulEconomy=null,core_only:=false)->String:
	var best:=""
	var score:=-INF
	for id:String in ids:
		if not items.eligible(id):continue
		if wallet!=null and int(items.definition(id).price)>wallet.balance:continue
		var value:=priority(items,id,policy)
		if core_only and value<0:continue
		if value>score:best=id;score=value
	return best

func shop(items,v:Dictionary,wallet:SoulEconomy,policy:String)->void:
	items.prepare_room(v)
	items.prepare_shop(v)
	# Two paid refreshes at most. Buy all affordable core offers, not optional singles.
	for round in 3:
		while true:
			var id:=pick(items,v.stock,policy,wallet,true)
			if id.is_empty() or not items.buy(v,id,wallet):break
		if round==2 or wallet.balance<Items.REFRESH_COST+25 or not items.refresh(v,wallet):break
	if v.guests.has("librarian"):
		items.prepare_library(v)
		var id:=pick(items,v.library_stock,policy,wallet,true)
		if not id.is_empty():items.buy_library(v,id,wallet)
	if v.guests.has("gambler") and wallet.balance>=Items.GAMBLE_COST:items.gamble(v,wallet)

func run()->void:
	if DisplayServer.get_name()!="headless" or OS.get_environment("MAGICWAR_TEST_USER_DIR").is_empty():quit(2);return
	var args:=OS.get_cmdline_user_args()
	var samples:=int(args[0]) if not args.is_empty() else 1000
	if samples<1 or samples>10000:quit(2);return
	for gated:bool in [false,true]:
		for policy:String in ["focus","balanced"]:
			for income:int in [90,150,210]:
				var aggregates:Array=[]
				for chapter in 4:aggregates.append({"core_sum":0,"any_iv":0,"all_iv":0,"weapon_iv":0,"at_cap":0,"spent":0})
				for seed in samples:
					var items:=Items.new()
					items.reset(1731+seed,1 if gated else 3)
					var wallet:=SoulEconomy.new()
					for chapter in range(1,5):
						if gated:items.advance_chapter(chapter)
						for location in Route.ORDER:
							var is_boss:bool=location==LOC.LORD_DUEL
							var is_shop:bool=Route.next(location)==LOC.LORD_DUEL
							if is_shop:wallet.grant(income)
							if is_boss:wallet.grant(SoulEconomy.BOSS_REWARD)
							if not Route.reward_at(location) and not is_shop:continue
							var visit:Dictionary=items.visit(chapter*100+location,Route.reward_at(location),is_shop)
							var choice:=pick(items,visit.reward,policy)
							if not choice.is_empty():items.choose(visit,choice)
							if is_shop:shop(items,visit,wallet,policy)
						var weapon:=maxi(items.rank_of("beam"),items.rank_of("shell"))
						var c:=items.rank_of("circles")
						var s:=items.rank_of("speed")
						var ag:Dictionary=aggregates[chapter-1]
						ag.core_sum+=weapon+c+s
						ag.any_iv+=int(maxi(weapon,maxi(c,s))==4)
						ag.all_iv+=int(weapon==4 and c==4 and s==4)
						ag.weapon_iv+=int(weapon==4)
						ag.at_cap+=int(weapon>=items.rank_limit() and c>=items.rank_limit() and s>=items.rank_limit())
						ag.spent+=wallet.spent
				for chapter in range(1,5):
					var ag:Dictionary=aggregates[chapter-1]
					rows.append({"gated":gated,"policy":policy,"preboss_income_per_chapter":income,"chapter":chapter,"samples":samples,"mean_core_ranks":float(ag.core_sum)/samples,"any_iv_rate":float(ag.any_iv)/samples,"all_iv_rate":float(ag.all_iv)/samples,"weapon_iv_rate":float(ag.weapon_iv)/samples,"all_at_cap_rate":float(ag.at_cap)/samples,"mean_cumulative_spent":float(ag.spent)/samples})
	var out:=FileAccess.open("user://weapon_economy.json",FileAccess.WRITE)
	out.store_string(JSON.stringify({"schema":1,"rows":rows,"failures":0,"assumptions":"Each future chapter repeats current route reward and shop topology; fixed assumed preboss income plus 50 boss reward; two paid refreshes maximum; weapon-focused purchase policy; no user data."}))
	out.close()
	print("WEAPON_ECONOMY rows=",rows.size()," path=",ProjectSettings.globalize_path("user://weapon_economy.json"))
	quit()
