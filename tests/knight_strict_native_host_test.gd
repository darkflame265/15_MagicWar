extends SceneTree
const ROLE=BattalionBattle.Role
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var h:=IndependentBattleHost.new()
	assert(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(500,400)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,1000,24,1000,1,1]),Rect2(0,0,3200,900),false,false,true,true))
	assert(h.campaign_player_init(Vector2(690,400),1000.0,16.0))
	var shifted:=false
	var rested:=false
	var first_end:=0.0
	for t in 220:
		assert(h.request_tick())
		h.campaign_sync()
		var row:=h.campaign_special_visual(1)
		assert(row.size()==11)
		assert(int(row[0])!=8 or int(row[7])==3)
		if not shifted and int(row[0])==4 and int(row[6])==1:
			assert(h.campaign_player_body(Vector2(1860,400),16.0,false,0.0,16.0))
			shifted=true
		if int(row[0])==2 and int(row[7])==1:
			first_end=h.campaign_unit(1)[1].x
		if int(row[0])==8:
			assert(int(row[7])==3)
			assert(h.campaign_unit(1)[1].x-first_end>719.0)
			rested=true
			break
	assert(shifted and rested)
	h.shutdown()
	print("KNIGHT_STRICT_NATIVE_HOST PASS remote 1000px, 3 completed before rest, diagnostic row")
	quit()
