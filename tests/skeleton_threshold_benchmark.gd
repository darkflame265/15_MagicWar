extends SceneTree
const Group = preload("res://tests/group_ai_test.gd")
var group := Group.new()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var bullets:=BulletField.new()
	root.add_child(bullets)
	var failed:=false
	for n in [100,200,500,1000]:
		var thresholds := [128,32,64,96] if n<=200 else [128,64]
		for rep in 3:
			var results: Dictionary={}
			var order := thresholds.duplicate()
			if rep%2==1:
				order.reverse()
			for threshold in order:
				seed(20261209)
				var data := group.trial(n,true,false,60,bullets,false,true,false,threshold,false)
				data["threshold"]=threshold
				data["repeat"]=rep
				results[threshold]=data
				print("SKELETON_THRESHOLD "+JSON.stringify(data))
			for threshold in thresholds:
				for key in ["alive","shots","melee_hits","ally_damage_taken","enemy_damage_taken"]:
					if results[128][key]!=results[threshold][key]:
						printerr("FAIL parity ",n," ",rep," ",threshold," ",key)
						failed=true
	bullets.free()
	group.fixture.free()
	group.free()
	quit(int(failed))
