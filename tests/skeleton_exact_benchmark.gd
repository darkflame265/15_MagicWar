extends SceneTree
const Group = preload("res://tests/group_ai_test.gd")
var group := Group.new()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var bullets := BulletField.new()
	root.add_child(bullets)
	var failed := false
	for n in [100,200,500,1000]:
		for rep in 3:
			var results := {}
			for enabled in ([false,true] if rep%2==0 else [true,false]):
				seed(20261209)
				var data := group.trial(n,true,false,60,bullets,false,true,false,128,enabled)
				data["exact"]=enabled
				data["repeat"]=rep
				results[enabled]=data
				print("SKELETON_EXACT "+JSON.stringify(data))
			for key in ["alive","shots","melee_hits","ally_damage_taken","enemy_damage_taken"]:
				if results[false][key]!=results[true][key]:
					printerr("FAIL parity ",n," ",rep," ",key)
					failed=true
	bullets.free()
	group.fixture.free()
	group.free()
	quit(int(failed))
