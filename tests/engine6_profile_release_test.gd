extends SceneTree
const Profile=preload("res://battlefield/army/battle_performance.gd")
var checks:=0
var failures:=0
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var p=Profile.new()
	p.begin(20)
	p.report_directory="user://profile_release"
	p.start_usec=Time.get_ticks_usec()-3000000
	p.last_frame_usec=p.start_usec+2500000
	p.record("physics_total",p.start_usec+2500000)
	p.frame(7,3,4,3,1.0)
	p.ai_tick_samples["test"]=PackedFloat64Array([1.0])
	check(p.frame_rows.size()==1 and p.samples.has("frame_interval"),"fixture has detailed trace")
	check(p.report(),"complete report saved")
	check(not p.enabled and p.saved and not p.output_path.is_empty(),"success metadata retained")
	var f:=FileAccess.open(p.output_path,FileAccess.READ)
	check(f!=null,"saved file readable")
	if f!=null:
		var data: Variant=JSON.parse_string(f.get_as_text())
		f.close()
		check(data is Dictionary and data.frame_rows.size()==1 and data.metrics.frame_interval.samples==1,"persisted complete trace")
	check(p.frame_rows.is_empty() and p.samples.is_empty() and p.ai_tick_samples.is_empty(),"successful report releases history")
	p.begin(20)
	check(p.enabled and not p.saved and p.samples.is_empty(),"next report fresh")
	p.start_usec=Time.get_ticks_usec()-3000000
	p.last_frame_usec=p.start_usec+2500000
	p.frame(7,3,4,3,1.0)
	check(p.report(),"second report saved")
	check(p.frame_rows.is_empty() and p.samples.is_empty(),"second report releases history")
	print("PROFILE_RELEASE checks=",checks," failures=",failures)
	quit(int(failures>0))
