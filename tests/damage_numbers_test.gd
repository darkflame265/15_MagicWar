extends SceneTree

func _initialize() -> void:
	var numbers := DamageNumbers.new()
	var point := Vector2(200,200)
	var normal := DamageNumbers.anchor_for(point,DamageNumbers.Kind.NORMAL,TroopPose.DIRECTIONAL_RECT)
	var knight := DamageNumbers.anchor_for(point,DamageNumbers.Kind.ELITE,KnightPose.BODY)
	var boss := DamageNumbers.anchor_for(point,DamageNumbers.Kind.BOSS,Rect2(-78,-129,156,156))
	var ok := normal.y < point.y and knight.y < normal.y and boss.x > point.x and boss.y < knight.y
	numbers.record(1,boss,4.0,0.0,false,DamageNumbers.Kind.BOSS)
	numbers.record(1,boss+Vector2(10,0),6.0,0.20,false,DamageNumbers.Kind.BOSS)
	var entry: DamageNumbers.Entry
	for item in numbers._entries:
		if item.target_id == 1:
			entry = item
	ok = ok and entry != null and entry.amount == 10.0 and entry.anchor.x > boss.x
	numbers.record(1,boss,3.0,0.30,false,DamageNumbers.Kind.BOSS)
	var count := 0
	for item in numbers._entries:
		if item.target_id == 1 and item.started >= 0.0:
			count += 1
	ok = ok and count == 2
	ok = ok and numbers.has_active(0.31) and not numbers.has_active(2.0)
	numbers.clear()
	ok = ok and not numbers.has_active(0.31)
	for i in 24:
		numbers.record(i+1,normal,1.0,1.0)
	numbers.record(100,point,5.0,1.01,true)
	var player_count := 0
	for item in numbers._entries:
		if item.incoming and item.kind == DamageNumbers.Kind.PLAYER:
			player_count += 1
	ok = ok and player_count == 1 and numbers._entries.size() == 24
	print("PASS damage number layout and merge rules" if ok else "FAIL damage number layout and merge rules")
	quit(0 if ok else 1)
