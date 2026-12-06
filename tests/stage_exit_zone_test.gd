extends SceneTree

const Zone = preload("res://battlefield/stage_exit_zone.gd")

func _initialize() -> void:
	var state := Zone.new()
	var regions: Array[Rect2] = [Rect2(1490,290,110,545),Rect2(100,100,100,100)]
	var ok := true
	ok = ok and state.advance(0.15,Vector2(1545,500),regions) == -1
	ok = ok and state.advance(0.15,Vector2(800,500),regions) == -1
	ok = ok and state.advance(0.15,Vector2(1545,500),regions) == -1
	ok = ok and state.advance(0.10,Vector2(1545,500),regions) == 0
	ok = ok and state.advance(0.15,Vector2(1545,500),regions) == -1
	ok = ok and state.advance(0.15,Vector2(150,150),regions) == -1
	ok = ok and state.advance(0.11,Vector2(150,150),regions) == 1
	ok = ok and state.advance(1.0,Vector2(1545,500),[]) == -1
	ok = ok and Zone.east(Rect2(0,0,1600,960),480,200,110) == Rect2(1490,380,110,200)
	print("PASS stage exit dwell and route selection" if ok else "FAIL stage exit dwell and route selection")
	quit(0 if ok else 1)
