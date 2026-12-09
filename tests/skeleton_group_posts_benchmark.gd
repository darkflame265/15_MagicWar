extends SceneTree
const Group = preload("res://tests/group_ai_test.gd")
var group := Group.new()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var bullets := BulletField.new()
	root.add_child(bullets)
	for n in [200,500]:
		for rep in 3:
			for enabled in ([false,true] if rep%2==0 else [true,false]):
				seed(20261209)
				var data := group.trial(n,true,false,180,bullets,false,true,false,128,false,enabled)
				data["repeat"]=rep
				print("SKELETON_POSTS "+JSON.stringify(data))
	bullets.free()
	group.fixture.free()
	group.free()
	quit(0)
