extends "res://tests/engine6_default_route_test.gd"
const FX=preload("res://ui/combat/legion_arrival_fx.gd")
var observed: Dictionary={}
var wave_checks:=0
var phase_rows: Dictionary={}
var _last_phase: String=""
var _last_stage:=0

class Sink:
	var polygons: Array=[]
	var lines: Array=[]
	func draw_colored_polygon(points: PackedVector2Array,color: Color) -> void:
		polygons.append([points,color])
	func draw_polyline(points: PackedVector2Array,color: Color,width: float,aa: bool) -> void:
		lines.append([points,color,width,aa])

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
	check(pending==map.deployment.pending(),"phase pending matches roster")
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
		var pending: int=dep.pending()
		a._physics_process(1.0/60.0)
		if a._entry_map()!=map:continue
		var released: int=dep.arrival_count-before
		check(released==pending-dep.pending(),"release count equals portal records")
		if released>0:
			var label:=stage_label(a)
			var row: Dictionary=observed.get(label,{"releases":0,"waves":0,"max_distance":0.0})
			row.releases+=released
			row.waves+=1
			for j in range(dep.arrivals.size()-released,dep.arrivals.size()):
				var event=dep.arrivals[j]
				check(dep.portals.has(event.portal),"actual selected portal")
				check(event.landing.is_finite() and a.battle.field.has_point(event.landing),"valid actual exit")
				check(dep.has_live_arrivals(event.clock),"exit live on release")
				row.max_distance=maxf(row.max_distance,event.portal.distance_to(event.landing))
				wave_checks+=1
			observed[label]=row
			if dep.pending()==0:
				# Final wave must keep drawing after source-rift fade starts
				# and after ownership is transferred; no soldier references.
				var last=dep.arrivals[-1]
				var visible: Rect2=a.battle.field.grow(100.0)
				var live:=Sink.new()
				dep.draw_arrivals(live,last.clock+dep.ARRIVAL_LIFE*0.5,visible)
				check(not live.polygons.is_empty(),"final wave survives handoff")
				var expired:=Sink.new()
				dep.draw_arrivals(expired,last.clock+dep.ARRIVAL_LIFE+0.01,visible)
				check(expired.polygons.is_empty() and expired.lines.is_empty(),"final wave expires")
				var hidden:=Sink.new()
				dep.draw_arrivals(hidden,last.clock,Rect2(-10000,-10000,1,1))
				check(hidden.polygons.is_empty(),"offscreen exits culled")
		capture_phase(a)

func run() -> void:
	# Logical draw-command coverage; no rendered window or timing.
	var sink:=Sink.new()
	FX.draw_exit(sink,Vector2.ZERO,Vector2(200,30),14.0,0.0)
	check(sink.polygons.size()==1 and sink.lines.size()==2,"distant exit connected to source")
	check(sink.lines[0][0][0]==Vector2(0,-14),"source anchor")
	var shape: PackedVector2Array=sink.polygons[0][0]
	check(shape.size()==6 and sink.lines[1][0][0]==sink.lines[1][0][-1],"closed local rift")
	var expired:=Sink.new()
	FX.draw_exit(expired,Vector2.ZERO,Vector2(200,30),14.0,1.0)
	check(expired.polygons.is_empty() and expired.lines.is_empty(),"expired exit no commands")
	var near:=Sink.new()
	FX.draw_exit(near,Vector2.ZERO,Vector2(10,0),14.0,0.5)
	check(near.polygons.size()==1 and near.lines.size()==1,"near exit no extra connecting trace")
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
	for label in ["forest","entrance","village","gate","courtyard","hall"]:
		check(phase_rows.has(label) and phase_rows[label].has("preparation") and phase_rows[label].has("native"),"preparation/native phase coverage "+label)
	check(phase_rows.has("boss") and phase_rows.boss.has("deployment") and phase_rows.boss.has("native"),"boss direct deployment and native")
	print("ENTRY_PHASES ",JSON.stringify(phase_rows))
	print("PORTAL_ARRIVAL ",JSON.stringify(observed)," wave_checks=",wave_checks)
