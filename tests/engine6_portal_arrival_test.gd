extends "res://tests/engine6_default_route_test.gd"
const FX=preload("res://ui/combat/legion_arrival_fx.gd")
var observed: Dictionary={}
var wave_checks:=0
var phase_rows: Dictionary={}
var _last_phase: String=""
var _last_stage:=0
var hall_duration:=0.0
var hall_steps:=0

func stage_label(a) -> String:
	return "forest" if a.forest_start else "entrance" if a.village is VillageEntrance else "hall" if a.village is LordGate and a.village.hall else "courtyard" if a.village is LordGate and a.village.inside else "gate" if a.village is LordGate else "boss" if a.field_boss!=null else "village"

# Record real lifecycle transitions, not hypothetical FPS. No draw call,
# wall-clock sampling, extra physics work or scene resource loads.
func capture_phase(a) -> void:
	var map: BattleStage=a._entry_map()
	var native: bool=is_instance_valid(a._engine6)
	var phase: String="native" if native else "preparation" if a._entry_preparing() else "deployment" if map.combat_started and map.deployment.pending()>0 else "post_clear" if map.cleared or (a._engine6_civilian_map() and a.battle.counts.y==0) else "pre_import"
	if map.get_instance_id()==_last_stage and phase==_last_phase:return
	_last_stage=map.get_instance_id()
	_last_phase=phase
	var label:=stage_label(a)
	var row: Dictionary=phase_rows.get(label,{})
	if row.has(phase):return
	var active:=0
	var pending:=0
	var total:=0
	for squad in a.battle.squads:
		for u in squad.soldiers:
			total+=1
			active+=int(u.active and u.hp>0)
			pending+=int(u.deployment_pending)
	row[phase]={"native_owner":native,"roster":total,"active":active,"pending":pending,"combat_started":map.combat_started}
	phase_rows[label]=row
	check(pending+map.deployment.march_moving.size()==map.deployment.pending(),"phase pending matches roster plus marchers")
	if phase=="preparation":check(not native and not map.combat_started,"preparation uses pre-import path")
	if phase=="native":check(pending==0 and map.combat_started,"native import after portal releases")

func clear_special(a,label: String) -> bool:
	capture_phase(a)
	return super.clear_special(a,label)

func clear_native(a,label: String) -> bool:
	capture_phase(a)
	return super.clear_native(a,label)

func ticks(a,n: int) -> void:
	for i in n:
		capture_phase(a)
		var map: BattleStage=a._entry_map()
		var dep=map.deployment
		var before: int=dep.arrival_count
		var pending: int=dep.queue.size()-dep.index
		a._physics_process(1.0/60.0)
		if a._entry_map()!=map:continue
		if dep.march_enabled and dep.finished!=INF and hall_duration==0.0:
			hall_duration=dep.finished-dep.started
			hall_steps=dep.march_steps
		var released: int=dep.arrival_count-before
		check(released==pending-(dep.queue.size()-dep.index),"release count equals portal records")
		if released>0:
			var label:=stage_label(a)
			var row: Dictionary=observed.get(label,{"releases":0,"waves":0,"max_distance":0.0,"march":dep.march_enabled,"lanes":dep.march_origins.size()})
			row.releases+=released
			row.waves+=1
			for j in range(dep.arrivals.size()-released,dep.arrivals.size()):
				var event=dep.arrivals[j]
				check(dep.portals.has(event.portal),"actual selected portal")
				check(event.landing.is_finite() and a.battle.field.has_point(event.landing),"valid actual exit")
				if dep.march_enabled:check(event.portal.distance_to(event.landing)<=67.0,"march starts inside portal mouth")
				row.max_distance=maxf(row.max_distance,event.portal.distance_to(event.landing))
				wave_checks+=1
			observed[label]=row
		if dep.march_enabled and not dep.queue.is_empty():
			var units: Array=dep.queue.slice(0,dep.index)
			for j in units.size():
				var u: BattalionBattle.Soldier=units[j]
				check(u.position.distance_to(u.previous)<=dep.MARCH_SPEED/60.0+0.01,"continuous march step")
				for k in j:
					var v: BattalionBattle.Soldier=units[k]
					check(u.position.distance_to(v.position)+0.01>=u.hit_radius+v.hit_radius,"march body separation")
		capture_phase(a)

func run() -> void:
	# This historical fixture specifically tests the superseded muster.
	# Never mistake it for a regression test of current immediate combat.
	if not "--historical-hall-march" in OS.get_cmdline_user_args():
		printerr("FAIL historical fixture requires --historical-hall-march")
		quit(1)
		return
	# Two centers: the alternate scan must report the successful center,
	# rather than incorrectly associating the exit with the first portal.
	var dep=preload("res://battlefield/legion_deployment.gd").new()
	var cover:=FormationCover.new(BarrierSystem.new(),false,false,false,true)
	var centers:=PackedVector2Array([Vector2(90,90),Vector2(250,250)])
	var grid:=BattleSpells.LandingGrid.new(PackedVector3Array([Vector3(90,90,40)]))
	var landing: Vector2=dep._alternate_landing(centers,grid,Rect2(0,0,400,400),cover,14.0)
	check(landing==centers[1] and dep._alternate_center_index==1,"alternate exit uses selected center provenance")
	await super.run()

func finish_route_checks() -> void:
	for label in ["entrance","village","gate","courtyard","hall","boss"]:
		check(observed.has(label) and observed[label].releases>0,"portal release coverage "+label)
	check(observed.has("hall") and observed.hall.march and observed.hall.max_distance<=67.0,"hall uses actual portal march")
	for label in ["forest","entrance","village","gate","courtyard","hall"]:
		check(phase_rows.has(label) and phase_rows[label].has("preparation") and phase_rows[label].has("native"),"preparation/native phase coverage "+label)
	check(phase_rows.has("boss") and phase_rows.boss.has("deployment") and phase_rows.boss.has("native"),"boss direct deployment and native")
	print("ENTRY_PHASES ",JSON.stringify(phase_rows))
	print("PORTAL_ARRIVAL ",JSON.stringify(observed)," wave_checks=",wave_checks," hall_duration=",hall_duration," hall_steps=",hall_steps)
