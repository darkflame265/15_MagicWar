extends SceneTree
const Group = preload("res://tests/group_ai_test.gd")
var group := Group.new()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var counts: Array[int]=[100,200,500,1000]
	var ticks:=60
	var repeats:=3
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--counts="):
			counts.clear()
			for value in arg.get_slice("=",1).split(","):
				counts.append(int(value))
		elif arg.begins_with("--ticks="):
			ticks=maxi(60,int(arg.get_slice("=",1)))
		elif arg.begins_with("--repeats="):
			repeats=maxi(1,int(arg.get_slice("=",1)))
	var bullets:=BulletField.new()
	root.add_child(bullets)
	var failed:=false
	for n in counts:
		for rep in repeats:
			var pair: Dictionary={}
			for enabled in ([false,true] if rep%2==0 else [true,false]):
				seed(20261209)
				var result: Dictionary=group.trial(n,enabled,false,ticks,bullets,false,enabled,false)
				result["repeat"]=rep
				pair[enabled]=result
				print("AI_COMBINED_AB "+JSON.stringify(result))
			for key in ["alive","shots","melee_hits","ally_damage_taken","enemy_damage_taken"]:
				if pair[false][key]!=pair[true][key]:
					printerr("FAIL parity ",n," ",rep," ",key)
					failed=true
	bullets.free()
	group.fixture.free()
	group.free()
	quit(int(failed))
