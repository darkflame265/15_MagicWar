extends SceneTree
const Test = preload("res://tests/group_movement_test.gd")
var test := Test.new()
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var counts := [100,200,500,1000]
	var repeats := 2
	var ticks := 240
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--counts="):
			counts.clear()
			for v in arg.get_slice("=",1).split(","):
				counts.append(int(v))
		elif arg.begins_with("--ticks="):
			ticks=maxi(60,int(arg.get_slice("=",1)))
		elif arg.begins_with("--repeats="):
			repeats=maxi(1,int(arg.get_slice("=",1)))
	var bullets := BulletField.new()
	root.add_child(bullets)
	for n in counts:
		for rep in repeats:
			for enabled in ([false,true] if rep%2==0 else [true,false]):
				var record: Dictionary=test.boss_trial(n,enabled,ticks,bullets)
				record.repeat=rep
				print("MOVE_AB "+JSON.stringify(record))
				if record.alive!=n:
					quit(1)
					return
	bullets.free()
	test.group.fixture.free()
	test.group.free()
	test.fixture.free()
	test.free()
	quit(0)
