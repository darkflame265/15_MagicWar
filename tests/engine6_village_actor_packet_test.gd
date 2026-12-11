extends SceneTree
var checks:=0
var failures:=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=10:printerr("FAIL ",label)

func run() -> void:
	var stage:=Node2D.new()
	root.add_child(stage)
	var groups: Array[Node2D]=[]
	var depths: Array[float]=[-30.0,0.0,32.0,70.5]
	for i in depths.size()+1:
		var g:=Node2D.new()
		stage.add_child(g)
		groups.append(g)
	var player:=Node2D.new()
	groups[0].add_child(player)
	var nodes: Array[Node2D]=[]
	for i in 20:
		var n:=Node2D.new()
		groups[0].add_child(n)
		nodes.append(n)
	var packet:=VillageActorPacket.new()
	check(packet.configure(nodes,groups,PackedFloat64Array(depths),player),"configure")
	var rng:=RandomNumberGenerator.new()
	rng.seed=20261212
	var previous_keys: Array=[]
	var alive_before:=PackedByteArray()
	var hit_before:=PackedByteArray()
	var dirty:=PackedByteArray()
	for i in nodes.size():
		previous_keys.append([])
		alive_before.append(0)
		hit_before.append(0)
		dirty.append(1)
	var redraws:=0
	for tick in 80:
		var rows: Array=[]
		var start:=100.0+tick*0.25
		for i in nodes.size():
			var live:=int((i+tick)%7!=0)
			var p:=Vector2(rng.randf_range(-200,200),rng.randf_range(-100,100))
			var q:=p+Vector2(rng.randf_range(-10,10),rng.randf_range(-10,10))
			if i<depths.size():
				p.y=depths[i]-10.0
				q=p
			var key: Array=[i%5,int(tick/8),Vector2.RIGHT] if live else []
			var hit_at:=start-0.05 if i%3==0 else -INF
			rows.append([bool(live),p,q,key,hit_at])
			if alive_before[i]!=live or previous_keys[i]!=key:dirty[i]=1
			alive_before[i]=live
			previous_keys[i]=key
		check(packet.snapshot(rows),"snapshot")
		for f in [0.0,0.125,0.3333,0.5,0.9,1.0]:
			var now: float=start+f*0.25
			var point:=Vector2(0,depths[tick%depths.size()]-10.0)
			var occupied:=PackedByteArray()
			occupied.resize(groups.size())
			var orders:=PackedInt32Array()
			orders.resize(groups.size())
			var player_slice:=depths.bsearch(point.y+10.0,false)
			occupied[player_slice]=1
			var result:=packet.prepare(f,point,10.0,now)
			for i in nodes.size():
				var n:=nodes[i]
				var r: Array=rows[i]
				if not r[0]:
					check(not n.visible,"dead hidden")
					continue
				var pos: Vector2=r[1].lerp(r[2],f)
				var index:=depths.bsearch(pos.y+10.0,false)
				check(n.visible and n.position==pos and n.get_parent()==groups[index] and n.get_index()==orders[index],"exact position and roster order")
				orders[index]+=1
				occupied[index]=1
				var hit:=int(now-float(r[4])<0.12)
				if dirty[i]!=0 or hit_before[i]!=hit:
					redraws+=1
					dirty[i]=0
					hit_before[i]=hit
			check(result==occupied,"occupied slices")
			check(player.get_parent()==groups[player_slice] and player.get_index()==orders[player_slice],"player follows exact order")
			check(packet.statistics().redraws==redraws,"only dirty pose or hit transitions redraw")
	check(packet.statistics().snapshots==80 and packet.statistics().frames==480,"snapshot and frame counts")
	packet=null
	stage.free()
	await process_frame
	print("VILLAGE_ACTOR_PACKET checks=",checks," failures=",failures," redraws=",redraws)
	quit(int(failures>0))
