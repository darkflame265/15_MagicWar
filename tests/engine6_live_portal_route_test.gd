extends "res://tests/engine6_default_route_test.gd"

# Real campaign opt-in gate, deliberately not executable on the old DLL.
func run() -> void:
	var host:=IndependentBattleHost.new()
	if not host.has_method("campaign_portal_clearance") or not host.has_method("campaign_portal_release") or not host.has_method("campaign_portal_pending") or not "--live-portal-release" in OS.get_cmdline_user_args():
		printerr("FAIL new portal DLL and --live-portal-release required")
		quit(1)
		return
	super.run()

func clear_native(a,label: String) -> bool:
	if label!="hall":return super.clear_native(a,label)
	var map: BattleStage=a._entry_map()
	var dep=map.deployment
	var staged: int=dep.pending()
	check(dep.use_live_portal_release and not dep.march_enabled and staged>0,"hall uses immediate portal scheduler")
	a.bodies[0]=Vector2(map.entry_safe_zone.end.x+32.0,map.entry_safe_zone.get_center().y)
	ticks(a,1)
	# The boundary transition runs in the common movement tick; the native
	# host is advanced at the next physics tick, before any portal release.
	ticks(a,1)
	check(map.combat_started and is_instance_valid(a._engine6) and dep.arrival_count==0 and dep.pending()==staged,"native combat starts before first release")
	for i in 120:
		ticks(a,1)
		if is_instance_valid(a._engine6) and dep.arrival_count>0:break
	if not is_instance_valid(a._engine6):
		check(false,"hall native ownership")
		return false
	check(dep.arrival_count>0 and dep.pending()>0,"first release precedes queue drain")
	check(a._engine6.statistics().legacy_ai_ticks==0 and a._engine6.import_count==1,"single native owner")
	var acted:=false
	for i in 20:
		ticks(a,1)
		for u in a._engine6.records:
			if u.team!=0 or u.deployment_pending:continue
			var row: Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])
			if row[5] and (row[1]!=u.position or row[2].length_squared()>0.0):acted=true
		if acted:break
	check(acted and dep.pending()>0,"released unit moves before reserve drain")
	for u in a._engine6.records:
		if u.team==1:a._engine6.host.queue_command(1,a._engine6.ids_by_unit[u],100000,Vector2.RIGHT)
	ticks(a,1)
	check(a.battle.counts.y==0,"early enemy defeat")
	for i in 720:
		if map.cleared:break
		ticks(a,1)
	check(map.cleared and not is_instance_valid(a._engine6),"early victory cannot deadlock")
	check(dep.arrival_count+dep.live_carried_reserve==staged and dep.pending()==0,"all reserves released or preserved")
	check(a._engine6_last_stats.get("exports",0)==1,"single export")
	ticks(a,180)
	check(a.village.ready_to_leave(),"hall exit ready")
	print("LIVE_PORTAL_HALL staged=",staged," released=",dep.arrival_count," carried=",dep.live_carried_reserve," probes=",dep.live_probes," yields=",dep.live_yield_requests)
	return map.cleared and a.village.ready_to_leave()
