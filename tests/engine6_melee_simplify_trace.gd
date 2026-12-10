extends SceneTree
const ROLE := BattalionBattle.Role
const TICKS := 360

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var h := IndependentBattleHost.new()
	var results: Array = []
	for count in [8,24,64]:
		var ids := PackedInt64Array()
		var points := PackedVector2Array()
		var faces := PackedVector2Array()
		var meta := PackedFloat64Array()
		for i in count:
			ids.append(i+1)
			points.append(Vector2(300.0-float(i/8)*32.0,188.0+float(i%8)*32.0))
			faces.append(Vector2.RIGHT)
			meta.append_array(PackedFloat64Array([0,ROLE.SKELETON,0,i,1,100,14,100,1,1]))
		ids.append(count+1)
		points.append(Vector2(650,300))
		faces.append(Vector2.LEFT)
		meta.append_array(PackedFloat64Array([1,ROLE.MAGE,1,0,0,10000,14,10000,1,1]))
		if not h.setup(ids,points,faces,meta,Rect2(-300,0,1600,800),false,false,true,true):
			printerr("setup failed")
			quit(1)
			return
		var sources := {}
		var strikes := 0
		var overlap_samples := 0
		var elapsed := 0.0
		for t in TICKS:
			if t%45==0:
				h.campaign_lightning_field(points[-1])
			var started := Time.get_ticks_usec()
			if not h.request_tick():
				printerr("tick failed")
				quit(1)
				return
			h.campaign_sync()
			elapsed+=(Time.get_ticks_usec()-started)/1000.0
			for event in h.campaign_events():
				if event[0]==1 and event[2]==count+1 and event[1]>0:
					sources[event[1]]=true
					strikes+=1
			if (t+1)%30==0:
				var roster := h.campaign_roster()
				for i in count:
					for j in range(i+1,count):
						if roster[i][1].distance_squared_to(roster[j][1])<14.0**2:
							overlap_samples+=1
		var f := h.frame_info()
		results.append({"count":count,"damage":10000.0-h.campaign_unit(count+1)[4],"strikes":strikes,"attackers":sources.size(),"overlap_pairs_sampled":overlap_samples,"mean_step_ms":elapsed/TICKS,"plans":f.melee_plans,"reuses":f.melee_reuses})
		h.shutdown()
	print("MELEE_SIMPLIFY "+JSON.stringify(results))
	var f := FileAccess.open("user://engine6_melee_simplify.json",FileAccess.WRITE)
	if f==null:
		quit(1)
		return
	f.store_string(JSON.stringify(results,"  "))
	f.close()
	quit(0)
