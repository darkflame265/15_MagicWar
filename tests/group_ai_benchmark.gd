extends SceneTree
const Test = preload("res://tests/group_ai_test.gd")
var fixture := Test.new()
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var counts := [100,200,500,1000]
	var repeats := 2
	var ticks := 120
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--counts="):
			counts.clear()
			for val in arg.get_slice("=",1).split(","):
				counts.append(int(val))
		elif arg.begins_with("--repeats="):
			repeats=maxi(1,int(arg.get_slice("=",1)))
		elif arg.begins_with("--ticks="):
			ticks=maxi(60,int(arg.get_slice("=",1)))
	var bullets := BulletField.new()
	root.add_child(bullets)
	for n in counts:
		for rep in repeats:
			for enabled in ([false,true] if rep%2==0 else [true,false]):
				var record: Dictionary = fixture.trial(n,enabled,false,ticks,bullets)
				record.repeat=rep
				print("GROUP_AB "+JSON.stringify(record))
				if record.alive!=n:
					printerr("INVALID ROSTER")
					quit(1)
					return
	bullets.free()
	fixture.fixture.free()
	fixture.free()
	quit(0)
