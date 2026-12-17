extends SceneTree
const Items=preload("res://player/run_items.gd")
var checks:=0
var failures:=0
var a
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok
func key(code: Key) -> InputEventKey:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=true
	return e
func catalog_test() -> void:
	var items:=Items.new()
	items.reset(123,3)
	check(items.candidates().size()==Items.SERIES.size()+Items.SINGLE.size(),"one initial choice per catalog family")
	for family in Items.SERIES:
		check(items.eligible(family+"_1") and not items.eligible(family+"_2"),"next rank only "+family)
	for n in range(1,5):
		check(items.acquire("beam_"+str(n)),"beam acquire "+str(n))
		check(not items.eligible("beam_"+str(n)) and not items.eligible("shell_1"),"duplicate and mutually exclusive "+str(n))
		if n<4:check(items.eligible("beam_"+str(n+1)),"unlock next "+str(n))
	check(not items.eligible("beam_5"),"rank cap")
	for family in ["circles","speed"]:
		for n in range(1,5):check(items.acquire(family+"_"+str(n)),"independent "+family+str(n))
	check(items.rank_of("beam")==4 and items.rank_of("speed")==4 and items.rank_of("circles")==4,"independent rank families")
	items.reset(1)
	check(items.acquire("shell_1") and not items.eligible("beam_1"),"shell excludes beam")
	for i in 100:
		var choices:=items.draw(3,true)
		check(choices.size()==3 and choices.has("shell_2"),"guaranteed compatible next rank")
		check(choices[0]!=choices[1] and choices[1]!=choices[2] and choices[2]!=choices[0],"distinct cards")
	items.reset(777)
	var visit:=items.visit(10,true,true)
	var cards: Array=visit.reward.duplicate()
	check(items.visit(10,true,true).reward==cards,"reopen same reward")
	check(not items.choose(visit,"beam_4"),"unoffered invalid reward")
	var first: String=cards[0]
	check(items.choose(visit,first) and not items.choose(visit,cards[1]),"one reward only")
	items.prepare_shop(visit)
	var stock: Array=visit.stock.duplicate()
	items.prepare_shop(visit)
	check(visit.stock==stock and stock.size()==4,"fixed shop stock")
	var wallet:=SoulEconomy.new()
	var product: String=stock[0]
	check(not items.buy(visit,product,wallet) and not items.owned.has(product),"insufficient funds safe")
	wallet.grant(1000)
	var price: int=items.definition(product).price
	check(items.buy(visit,product,wallet) and wallet.balance==1000-price and visit.sold.has(product),"atomic buy")
	check(not items.buy(visit,product,wallet) and wallet.balance==1000-price,"no repeat purchase")
	check(items.refresh(visit,wallet) and wallet.balance==990-price and not visit.stock.has(product),"paid refresh excludes owned")
	for id in visit.stock:check(items.eligible(id),"refresh eligible only")
	items.reset(777)
	check(items.owned.is_empty() and items.ranks.is_empty() and items.visits.is_empty(),"reset clears run")
func guest_catalog_test() -> void:
	var items:=Items.new()
	var counts:Dictionary={}
	for n in 64:
		items.reset(n)
		var v:=items.visit(n,false,true)
		items.prepare_room(v)
		var snapshot:Array=v.guests.duplicate()
		var rng_state:int=items.random.state
		items.prepare_room(v)
		check(v.guests==snapshot and items.random.state==rng_state and snapshot.size()>=1 and snapshot.size()<=2,"fixed random guest membership")
		for id in snapshot:counts[id]=int(counts.get(id,0))+1
	check(counts.has("librarian") and counts.has("gambler"),"both guest types appear")
	items.reset(100)
	var v:=items.visit(1,false,true)
	items.prepare_room(v)
	v.guests=["librarian","gambler"]
	items.prepare_library(v)
	check(v.library_stock.is_empty(),"library no owned magic next tier")
	check(items.acquire("beam_1"),"library fixture starter")
	var other:=items.visit(2,false,true)
	other.guests=["librarian","gambler"]
	items.prepare_library(other)
	check(other.library_stock==["beam_2"],"library filters unopened series")
	var wallet:=SoulEconomy.new()
	check(not items.buy_library(other,"beam_2",wallet) and wallet.balance==0,"library insufficient funds")
	check(items.gamble(other,wallet).is_empty() and not other.gambled,"gamble insufficient funds")
	wallet.grant(100)
	check(items.buy_library(other,"beam_2",wallet) and wallet.balance==70,"library uses normal tier price")
	check(not items.buy_library(other,"beam_2",wallet) and wallet.balance==70,"library cannot duplicate")
	var id:=items.gamble(other,wallet)
	check(not id.is_empty() and items.owned.has(id) and wallet.balance==40 and other.gambled,"gamble acquires only once")
	var rng_state:int=items.random.state
	check(items.gamble(other,wallet).is_empty() and wallet.balance==40 and items.random.state==rng_state,"gamble cannot reroll")
func defeat_current() -> bool:
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:break
		a._physics_process(1.0/60)
	if not check(is_instance_valid(a._engine6),"native actual battle owner"):return false
	# Force-clear fixture only: the first real hit can trigger priest escape.
	# A second distinct hit must still kill; do not bypass the combat skill.
	for u in a._engine6.records:
		if u.team==1:
			a._engine6.host.queue_command(1,a._engine6.ids_by_unit[u],100000,Vector2.RIGHT)
			if u.field_role==BattalionBattle.Role.CLERIC:
				a._engine6.host.queue_command(1,a._engine6.ids_by_unit[u],100000,Vector2.RIGHT)
	for i in 720:
		a._physics_process(1.0/60)
		if not is_instance_valid(a._engine6):break
	if not check(a._entry_map().cleared and not is_instance_valid(a._engine6),"native defeat and settlement"):return false
	for i in 180:a._physics_process(1.0/60)
	return true
# Seed all player-owned transient combat state immediately before an actual exit.
# No combat tick may erase the fixture before the transition is verified.
func dirty_player_state() -> Dictionary:
	var clock: float=a.barriers.clock
	a.player_hp=2.0
	a.barriers.mana[0]=3.0
	a.barriers.ready_at[0]=clock+40.0
	a.spells.ready.fill(clock+40.0)
	a.dash.ready_at=clock+5.0
	a.dash.remaining=.1
	a.dash.grace_remaining=.08
	a.dash.protected_time=.1
	a.dash.buffered_direction=Vector2.RIGHT
	a.dash.buffered_until=clock+1.0
	a.player_shield.press(a.barriers.mana[0])
	a.player_shield.release(true)
	a.player_support.shield=4.0
	a.player_support.shield_until=clock+20.0
	a.player_support.power_until=clock+20.0
	a.player_support.heal_until=clock+20.0
	a.player_support.absorb_flash_until=clock+20.0
	a.support_ready_at.fill(clock+20.0)
	a.support_cast_at.fill(clock)
	a.fire_at=clock+20.0
	a.focus_ready_at=CombatEffects.ticks_usec()+10000000
	a.weapons.volley.next_fire_at=clock+20.0
	a.weapons.volley.regular_at=clock+20.0
	a.weapons.beam._target_ready[99]=clock+20.0
	a._player_hit_immune_until=clock+20.0
	a._ignored_player_hit=true
	a._blocked_player_hit=true
	a._player_damaged_targets[99]=true
	a.player_target.last_damage_at=clock
	a.player_target.slowed_until=clock+20.0
	a.player_target.danger_until=clock+20.0
	a._arcane_lock_until=clock+20.0
	a._native_arcane_lock_id=99
	a._arcane_charge_aim=Vector2.ONE
	return {"max_hp":a.player_target.max_hp,"weapons":a.weapons,"items":a.run_items.owned.duplicate(),"souls":a._souls.balance,"unlocks":a.unlocks}

func check_player_reset(saved: Dictionary,label: String) -> void:
	check(a.player_hp==saved.max_hp and a.player_target.max_hp==saved.max_hp and a.barriers.mana[0]==BarrierSystem.MAX_MANA,label+" full HP/MP and max HP retained")
	check(a.barriers.ready_at[0]==0.0 and a.spells.ready==PackedFloat32Array([0,0,0,0]) and a.dash.ready_at==0.0 and a.fire_at==0.0 and a.focus_ready_at==0,label+" all player cooldowns")
	check(a.support_ready_at==PackedFloat32Array([0,0,0]) and a.support_cast_at==PackedFloat32Array([-10,-10,-10]) and a.player_support.shield==0.0 and a.player_support.attack_bonus(a.barriers.clock)==0.0 and a.player_support.heal_until==0.0,label+" support reset")
	check(not a.player_shield.is_protecting() and a.dash.remaining==0.0 and a.dash.grace_remaining==0.0 and a.dash.protected_time==0.0 and a.dash.buffered_direction==Vector2.ZERO and not a._player_hit_immune(),label+" dash and shield protection reset")
	check(not a._ignored_player_hit and not a._blocked_player_hit and a._player_damaged_targets.is_empty() and a.player_target.last_damage_at==-INF and a.player_target.slowed_until==-INF and a.player_target.danger_until==-INF,label+" hit and debuff history reset")
	check(a.weapons.volley.next_fire_at==0.0 and a.weapons.volley.regular_at==INF and a.weapons.volley.pending.is_empty() and a.weapons.beam._target_ready.is_empty() and a._native_arcane_lock_id==0 and a._arcane_lock_until==-INF and a._arcane_charge_aim==Vector2.INF,label+" queued attack and lock reset")
	check(a._health_feedback.hp==saved.max_hp and a._health_feedback.trail==saved.max_hp,label+" health HUD reset")
	check(a.weapons==saved.weapons and a.run_items.owned==saved.items and a._souls.balance==saved.souls and a.unlocks==saved.unlocks,label+" earned progression retained")

func exit_current(expect_exchange: bool) -> bool:
	var zones: Array[Rect2]=a._stage_exit_regions()
	if not check(zones.size()==1,"real exit"):return false
	a.bodies[0]=zones[0].get_center()
	a.old_player=a.bodies[0]
	var previous: BattleStage=a._entry_map()
	var saved:=dirty_player_state()
	var advanced: bool=a._advance_stage_exit(.26)
	check(a.run_exchange.visible==expect_exchange,"exchange scheduled correctly")
	if expect_exchange:
		check(a._entry_map()==previous and a.player_hp==2.0 and a.barriers.mana[0]==3.0,"reward modal does not reset player")
		return check(not advanced and paused,"exit waits for modal")
	if advanced and a._entry_map()!=previous:check_player_reset(saved,"forward "+str(a._campaign_location()))
	return check(advanced and a._entry_map()!=previous,"actual transition")
func pick_seed_for(item_id: String,count: int) -> int:
	var probe:=Items.new()
	probe.owned.assign(a.run_items.owned)
	probe.ranks=a.run_items.ranks.duplicate()
	for seed_value in 1000:
		probe.random.seed=seed_value
		if probe.draw(count,true).has(item_id):return seed_value
	return -1
func actual_route() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a.player_hp=10000
	a.player_target.max_hp=10000
	check(a._run_progression_active() and a.upgrade_menu.read_only,"normal F5 status only")
	if not defeat_current():return
	check(a._souls.balance==15,"five normal kills plus clear")
	check(exit_current(false) and a.village is VillageEntrance,"opening no reward popup")
	if not defeat_current():return
	var wallet_before: int=a._souls.balance
	check(wallet_before==33,"entrance kill and clear souls")
	var reward_seed:=pick_seed_for("beam_1",3)
	check(reward_seed>=0,"find deterministic reward fixture")
	a.run_items.random.seed=reward_seed
	if not exit_current(true):return
	check(a.run_exchange.mode=="reward" and a.run_exchange.ids.has("beam_1"),"actual three reward choices")
	var i: int=a.run_exchange.ids.find("beam_1")
	a.run_exchange._input(key((KEY_1+i) as Key))
	check(a.weapons.volley.beam_rank==1 and a.run_items.rank_of("beam")==1 and not paused and not a.run_exchange.visible,"keyboard reward applies actual beam")
	check(a._souls.balance==wallet_before,"free reward no spend")
	check(not a._open_run_exchange(),"cannot reclaim reward")
	a._open_upgrade_menu()
	check(a.upgrade_menu.visible and paused and a.upgrade_menu.status_weapon_rows[2].contains("1 / 4"),"read-only status reflects weapon")
	var before: int=a.weapons.volley.rank
	a.upgrade_menu.active_tab=UpgradeMenu.Tab.WEAPONS
	a.upgrade_menu._select_at(a.upgrade_menu._node_rect(UpgradeMenu.NODES[&"arcane_constellation"],a.upgrade_menu._panel_rect()).get_center())
	a.upgrade_menu._cancel_at(Vector2(200,200))
	check(a.weapons.volley.rank==before and a.weapons.volley.beam_rank==1,"status cannot upgrade or downgrade")
	a.upgrade_menu._input(key(KEY_TAB))
	check(not paused and not a.upgrade_menu.visible,"tab closes status")
	check(exit_current(false) and a.village is VillageA,"reward then real transition")
	check(a.weapons.volley.beam_rank==1 and a.run_items.owned.has("beam_1"),"weapon persists across map")
	if not defeat_current():return
	check(a._souls.balance==71,"village 28 kills and clear economy")
	check(not a._exchange_portal_available() and not a._open_run_exchange(),"village A has no shop")
	check(exit_current(false) and a.village is LordGate,"village direct gate")
	# Preserve the existing item effect checks before hall.
	check(a.run_items.acquire("circles_1"),"circles item acquire")
	a._apply_run_item("circles_1")
	check(a.weapons.volley.rank==1 and a.weapons.volley.front_offsets().size()==2,"two actual portals")
	check(a.run_items.acquire("speed_1"),"speed item acquire")
	a._apply_run_item("speed_1")
	check(is_equal_approx(a.weapons.attack_interval(),.36/1.1),"actual speed interval")
	check(a.run_items.acquire("crown"),"rare item acquire")
	a._apply_run_item("crown")
	check(a._recruitment_override_percent==100,"crown common rate")
	a._sync_army_menu()
	check(a.upgrade_menu.recruitment_probability_lines()[0].contains("100%"),"status crown effective")
	var previous_army: int=a.battle.counts.x
	if not defeat_current():return
	check(a._entry_map().victory_recruit_rate==100.0 and a.battle.counts.x==previous_army+14,"crown all fourteen gate enemies")
	check(not a._exchange_portal_available(),"gate no shop")
	if not exit_current(true):return
	a._close_run_exchange()
	if not exit_current(false):return
	check(a.village is LordGate and a.village.inside and not a.village.hall,"courtyard reached")
	if not defeat_current():return
	check(not a._exchange_portal_available(),"courtyard no shop")
	if not exit_current(false):return
	check(a.village is LordGate and a.village.hall and not a._exchange_portal_available(),"hall uncleared no portal")
	if not defeat_current():return
	check(a._exchange_portal_available(),"hall cleared portal")
	var source: BattleStage=a._entry_map()
	var cash: int=a._souls.balance
	var roster: PackedInt32Array=a.battle.legion_total_counts().duplicate()
	var source_clock: float=a.barriers.clock
	var portal:Vector2=a.EXCHANGE_PORTAL_CENTER
	var exits:Array[Rect2]=a._stage_exit_regions()
	check(exits.size()==1 and not exits[0].grow(a.EXCHANGE_PORTAL_RADIUS).has_point(portal),"portal distinct from boss exit")
	check(exits[0]==Rect2(1490,290,110,500),"tall Hall exit exact authored bounds")
	check(is_equal_approx(a.EXCHANGE_PORTAL_RADIUS,67.2),"enlarged exchange trigger")
	for y in [320.0,540.0,760.0]:
		var point:=Vector2(1545,y)
		check(a.battle.cover.clear_travel(point-Vector2(100,0),point,14),"tall passage walkable approach")
		check(a._exit_zone.index_at(point,exits,portal,a.EXCHANGE_PORTAL_RADIUS)==0,"tall passage active along height")
	check(a._exit_zone.index_at(portal+Vector2(65,0),exits,portal,a.EXCHANGE_PORTAL_RADIUS)==1,"new enlarged exchange footprint active")

	check(a.battle.cover.clear_travel(portal,exits[0].get_center(),14),"portal on reachable floor")
	check(a.battle.cover.clear_travel(portal,portal+Vector2(.1,0),14),"exchange ground clear")
	var gold:Rect2=a._exit_zone.forward_geometry(exits[0]).bounds
	var violet:Rect2=a._exit_zone.portal_geometry(portal,a.EXCHANGE_PORTAL_RADIUS).bounds
	check(not gold.intersects(violet),"gold and violet art do not overlap")
	check(a.battle.field.encloses(gold) and a.battle.field.encloses(violet),"both sprites on field")
	a.bodies[0]=Vector2(1545,820)
	check(not a._advance_stage_exit(.26),"old full-height exit disabled")
	a.bodies[0]=portal+Vector2(0,40)
	check(not a._advance_stage_exit(.26),"outside projected ellipse")

	a.bodies[0]=portal-Vector2(250,0)
	check(not a._advance_stage_exit(.26),"out of range portal")
	a.bodies[0]=portal+Vector2(60,60)
	check(not a._advance_stage_exit(.26) and a._exit_zone.active_index==-1,"circle corners not portal")
	a.bodies[0]=portal
	check(not a._advance_stage_exit(.15) and not a.run_exchange.visible,"short dwell no reward or room")
	a.bodies[0]=portal-Vector2(250,0)
	check(not a._advance_stage_exit(.15) and a._exit_zone.active_index==-1,"leaving portal resets dwell")
	a.bodies[0]=portal
	check(not a._advance_stage_exit(.15),"re-entry starts fresh dwell")
	check(not a._advance_stage_exit(.11) and a.run_exchange.visible and a.run_exchange.mode=="reward" and not a.exchange_room.visible,"portal pending reward first")
	a._close_run_exchange()
	check(not paused and not a.exchange_room.visible and not a.run_exchange.visible,"reward never auto opens shop")
	a._input(key(KEY_G))
	check(not a.exchange_room.visible and not a.run_exchange.visible,"G no longer enters portal")
	check(not a._advance_stage_exit(.15),"portal requires fresh dwell after reward")
	a._open_pause_menu()
	check(not a._advance_stage_exit(1.0) and a._exit_zone.active_index==-1,"pause resets portal dwell")
	a._close_pause_menu()
	check(not a._advance_stage_exit(.15),"fresh dwell after pause")
	dirty_player_state()
	check(a._advance_stage_exit(.11) and a.exchange_room.visible and paused and not a.run_exchange.visible and a._entry_map()==source,"automatic portal enters peaceful room")
	check(a.player_hp==2.0 and a.barriers.mana[0]==3.0,"peaceful room entry does not restore player")
	check(a.exchange_room.guests.size()>=1 and a.exchange_room.guests.size()<=2,"random guests")
	check(a._souls.balance==cash and a.battle.legion_total_counts()==roster and not is_instance_valid(a._engine6),"room entry preserves wallet and army")
	for frozen_tick in 60:a._physics_process(1.0/60)
	check(a.barriers.clock==source_clock and a._entry_map()==source,"no battle ticks in room")
	check(not a._open_run_exchange(),"no direct reward/shop bypass in room")
	a.exchange_room.interact()
	check(not a.run_exchange.visible,"spawn out of NPC reach")
	a.exchange_room.move_in_room(Vector2.UP,.7)
	check(a.exchange_room.nearby()=="merchant","walk to merchant")
	# Force an eligible desired item in a deterministic test stock draw.
	var shop_seed:=pick_seed_for("beam_2",4)
	check(shop_seed>=0,"find deterministic shop fixture")
	a.run_items.random.seed=shop_seed
	a.exchange_room._input(key(KEY_G))
	check(a.run_exchange.mode=="shop" and a.run_exchange.ids.has("beam_2") and a.exchange_room.blocked,"merchant opens shop")
	var original:Array=a.run_exchange.ids.duplicate()
	a._close_run_exchange()
	check(paused and a.exchange_room.visible and not a.exchange_room.blocked,"close shop stays in peaceful room")
	a.exchange_room.interact()
	check(a.run_exchange.ids==original,"reopen fixed stock")
	a._exchange_option("beam_2")
	check(a.weapons.volley.beam_rank==2 and a._souls.balance==cash-30 and a.run_exchange.sold.has("beam_2"),"buy actual beam II")
	a._exchange_option("beam_2")
	check(a._souls.balance==cash-30,"duplicate rejected")
	a._exchange_refresh()
	check(a._souls.balance==cash-40 and not a.run_exchange.ids.has("beam_2"),"paid refresh")
	a._close_run_exchange()
	a.exchange_room._input(key(KEY_TAB))
	check(a.upgrade_menu.visible and a.exchange_room.blocked and paused,"status in room")
	a._close_upgrade_menu()
	check(paused and not a.exchange_room.blocked and a.exchange_room.visible,"status closes to room")
	# Both services are tested with a deterministic fixture guest selection.
	# Production membership is rolled once at portal entry.
	var v:Dictionary=a._room_visit
	v.guests=["librarian","gambler"]
	a.exchange_room.guests.assign(v.guests)
	a.exchange_room.point=a.exchange_room.POINTS.librarian
	a.exchange_room.interact()
	check(a.run_exchange.mode=="library" and not a.run_exchange.ids.is_empty(),"librarian offers next ranks")
	var book:String=a.run_exchange.ids[0]
	var def:Dictionary=a.run_items.definition(book)
	check(int(def.rank)==a.run_items.rank_of(def.series)+1 and int(def.rank)>1,"library eligible next tier")
	var library_cash:int=a._souls.balance
	a._exchange_option(book)
	check(a.run_items.owned.has(book) and a._souls.balance==library_cash-int(def.price) and not a.run_exchange.visible,"library actual purchase")
	a.exchange_room.interact()
	check(not a.run_exchange.visible and v.library_sold.size()==1,"library one purchase")
	a.exchange_room.point=a.exchange_room.POINTS.gambler
	var gamble_cash:int=a._souls.balance
	var owned:int=a.run_items.owned.size()
	a.exchange_room.interact()
	check(a.exchange_room.confirm_gamble and a._souls.balance==gamble_cash,"gamble confirmation free")
	a.exchange_room.interact()
	check(v.gambled and a._souls.balance==gamble_cash-30 and a.run_items.owned.size()==owned+1,"gamble grants exactly one eligible item")
	a.exchange_room.interact()
	check(not a.exchange_room.confirm_gamble and a._souls.balance==gamble_cash-30,"gamble once")
	var expected_cash:int=a._souls.balance
	var expected_items:Array=a.run_items.owned.duplicate()
	a.exchange_room.point=a.exchange_room.POINTS.exit
	var saved:=dirty_player_state()
	a.exchange_room._input(key(KEY_G))
	check_player_reset(saved,"exchange to boss")
	check(not paused and not a.exchange_room.visible and a.field_boss!=null and a._entry_map()!=source,"room exit real boss transition")
	check(a._entry_preparing() and not a.field_boss.active,"room exit enters boss preparation")
	check(a._souls.balance==expected_cash and a.run_items.owned==expected_items and a.weapons.volley.beam_rank>=2,"purchases preserved in boss")
	check(a.battle.legion_total_counts()==roster,"army preserved through optional room")
	check(not a._exchange_portal_available() and v.visited,"one visit only and no boss portal")
	a._reset_forest()
	check(a.run_items.owned.is_empty() and a.weapons.volley.beam_rank==0 and a.weapons.volley.cast_speed==1.0 and a._recruitment_override_percent==-1 and a._souls.balance==0,"new run clean")
# The retired prototype branch previously offered three gates. Exercise
# its remaining direct boss path without adding a normal campaign fallback.
func retired_rooms_test() -> void:
	a._reset(false,true,false,false,BattleStage.Stage.MAP_A)
	a._practice=true
	a._gate_campaign=true
	var source:BattleStage=a._entry_map()
	var zones:Array[Rect2]=a._stage_exit_regions(true)
	check(zones.size()==1,"legacy gate path only has the direct boss exit")
	if zones.size()!=1:return
	check(a._forward_destination(0)==StageExitZone.Destination.BOSS,"remaining gate is red boss route")
	check(a._stage_exit_regions().is_empty(),"remaining boss route locked before clear")
	check(not a._exchange_portal_present(),"no extra optional room on legacy route")
	check(not a.has_method("_enter_side_room") and not a.has_method("_new_side_room") and not a.has_method("_interact_with_gate"),"retired branch and chest handlers absent")
	var retired:=false
	for p in a.get_property_list():
		if p.name in ["_side_room","_route_choice","_chest_opened"]:retired=true
	check(not retired,"retired branch state absent")
	a.bodies[0]=zones[0].get_center()
	check(not a._advance_stage_exit(.26) and a._entry_map()==source,"cannot exit while locked")
	# Explicit cleared fixture, not an alternate combat owner.
	source.cleared=true
	source.cleared_at=a.barriers.clock
	var roster:PackedInt32Array=a.battle.legion_total_counts()
	var gold:int=a.unlocks.gold
	check(a._stage_exit_regions().is_empty(),"opening interval still locked")
	a.barriers.clock=source.cleared_at+StageExitZone.OPEN_TIME+.01
	check(a._stage_exit_regions()==zones,"one direct gate opens in place")
	check(a._advance_stage_exit(.26) and a.stage==BattleStage.Stage.MAP_B and a.field_boss!=null,"direct boss transition")
	check(a._entry_map()!=source and a._stage_exit_regions(true).is_empty(),"boss has no retired exit")
	check(a.battle.legion_total_counts()==roster,"army carries on direct boss route")
	check(a.unlocks.gold==gold,"no retired chest reward")
	a._reset_forest()

func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	catalog_test()
	guest_catalog_test()
	actual_route()
	retired_rooms_test()
	if is_instance_valid(a):a.free()
	await process_frame
	print("RUN_PROGRESSION checks=",checks," failures=",failures)
	quit(int(failures>0))
