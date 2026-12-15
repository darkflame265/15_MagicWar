extends SceneTree
const Packet=preload("res://battlefield/rendering/engine7/state_packet.gd")
const BodyBatch=preload("res://battlefield/rendering/engine7/body_batch.gd")
const FIELD=Rect2(0,0,1600,960)
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok

func check_native(packet:Packet,h:IndependentBattleHost,meta:PackedFloat32Array)->void:
	var frame:=h.frame_info()
	var hash:String=h.statistics().checksum
	var original:Array=h.campaign_roster_packet()
	var ids:PackedInt64Array=original[0]
	var source:PackedFloat64Array=original[1]
	check(packet.publish_native(h,meta),"publish actual immutable snapshot")
	check(packet.tick==frame.tick and packet.clock==frame.clock,"snapshot epoch")
	check(packet.ids==ids and packet.bytes().size()==ids.size()*64,"stable IDs and exact packed size")
	for i in ids.size():
		var b:=i*Packet.ROW_FLOATS
		var k:=i*16
		check(Vector2(packet.rows[b],packet.rows[b+1])==Vector2(source[k+13],source[k+14]),"previous coordinates")
		check(Vector2(packet.rows[b+2],packet.rows[b+3])==Vector2(source[k],source[k+1]),"current coordinates")
		check(Vector2(packet.rows[b+4],packet.rows[b+5])==Vector2(source[k+2],source[k+3]),"velocity")
		check(Vector2(packet.rows[b+6],packet.rows[b+7])==Vector2(source[k+4],source[k+5]),"facing")
		check(is_equal_approx(packet.rows[b+8],source[k+6]),"HP")
	var builds:=packet.builds
	var bytes:=packet.bytes()
	for i in 8:
		check(packet.publish_native(h,meta),"same tick publish")
	check(packet.builds==builds and packet.bytes()==bytes,"no same-tick rebuild")
	check(h.statistics().checksum==hash,"state read-only")

func run()->void:
	if DisplayServer.get_name()!="headless":
		quit(2);return
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array([1,2])
	var points:=PackedVector2Array([Vector2(300,250),Vector2(1000,650)])
	var facings:=PackedVector2Array([Vector2.RIGHT,Vector2.LEFT])
	var source_meta:=PackedFloat64Array([0,0,0,0,0,100,14,100,1,1,1,0,1,0,0,100,14,100,1,1])
	var meta:=PackedFloat32Array([0,0,0,0,0,100,0,1,0,0,1,100])
	if not check(h.setup(ids,points,facings,source_meta,FIELD,false,false,true,true),"native setup"):
		h.shutdown();quit(1);return
	check(h.campaign_player_init(Vector2(100,800),10000,14),"player")
	check(h.configure_terrain(PackedVector2Array(),true,true,true),"terrain")
	h.campaign_sync()
	var p:=Packet.new()
	for i in 6:
		check_native(p,h,meta)
		if i<5:
			check(h.request_tick(),"native tick")
			h.campaign_sync()
	check(p.builds==6 and p.reused_ticks==48,"one pack per new physics tick")
	var data:Array=h.campaign_roster_packet()
	var raw:PackedFloat64Array=data[1]
	var old:=p.bytes()
	var tick:=p.tick
	check(not p.publish(ids,raw,meta,tick-1,p.clock),"reject stale tick")
	check(not p.publish(PackedInt64Array([2,1]),raw,meta,tick+1,p.clock),"reject changed slot order")
	var broken:=raw.duplicate()
	broken[13]=NAN
	check(not p.publish(ids,broken,meta,tick+1,p.clock),"reject invalid coordinate")
	check(p.tick==tick and p.bytes()==old,"atomic rejection")
	check(p.plain_shields_supported(),"plain shield roster supported")
	# Actual native hit, no synthetic presentation state.
	check(h.queue_command(1,1,10,Vector2.RIGHT),"damage command")
	check(h.request_tick(),"damage tick")
	h.campaign_sync()
	check_native(p,h,meta)
	check(not p.plain_shields_supported(),"unsupported hit/HP state not admitted")
	var batch:=BodyBatch.new()
	check(not batch.configure(p,FIELD,null),"headless renderer cannot activate")
	check(not batch.present_fraction(.5),"unconfigured renderer rejects present")
	batch.free()
	h.shutdown()
	print("ENGINE7_PACKET checks=",checks," failures=",failures," native_ticks=",p.tick," builds=",p.builds," repeated=",p.reused_ticks," bytes=",p.bytes().size()," gpu_verified=false")
	quit(int(failures>0))
