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
	check(packet.publish_legacy_native(h,meta),"publish actual immutable snapshot")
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
		check(packet.publish_legacy_native(h,meta),"same tick publish")
	check(packet.builds==builds and packet.bytes()==bytes,"no same-tick rebuild")
	check(h.statistics().checksum==hash,"state read-only")

func run()->void:
	if DisplayServer.get_name()!="headless":
		quit(2);return
	var h:=IndependentBattleHost.new()
	print("ENGINE7_LOADED_BUILD ", h.native_build_id())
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
	test_depth_order()
	test_v2_consumer()
	var native_v2:=test_v2_native(h,ids,points,facings,meta)
	h.shutdown()
	var native_draw:=h.has_method("engine7_draw_packet") and h.has_method("engine7_draw_statistics")
	if native_draw:
		test_draw_stream(h)
	print("ENGINE7_NATIVE_DRAW ", "exercised" if native_draw else "missing")
	print("ENGINE7_NATIVE_V2 ", "exercised" if native_v2 else "legacy_dll")
	print("ENGINE7_PACKET checks=",checks," failures=",failures," native_ticks=",p.tick," builds=",p.builds," repeated=",p.reused_ticks," bytes=",p.bytes().size()," gpu_verified=false")
	quit(int(failures>0))

# A synthetic ABI fixture validates the consumer even when the installed DLL
# is still the previous generation. It is NOT native publication evidence.
func v2_fixture(next_tick: int, epoch := 1) -> Dictionary:
	var body:=PackedFloat32Array([10,20,12,22,2,2,1,0,100,100,1,0,0,0,0,0,30,40,32,42,2,2,-1,0,100,100,1,0,1,0,1,0])
	var pose:=PackedFloat32Array()
	pose.resize(48)
	for i in 2:
		for j in range(4,14):
			pose[i*24+j]=-INF
		pose[i*24+18]=14
		pose[i*24+19]=-1
	var info:=PackedFloat32Array()
	info.resize(32)
	var bullets:=PackedFloat32Array([10,20,11,20,60,0,0,1,0,0,0,1,1,0,0,0,20,20,21,20,60,0,0,1,0,0,0,1,1,0,0,0])
	var traces:=PackedFloat32Array([10,20,100,20,2,3,0,0])
	return {"schema":2,"epoch":epoch,"tick":next_tick,"clock":float(next_tick)/60.0,"ids":PackedInt64Array([16777217,16777218]),"body":body,"pose":pose,"info":info,"bullet_ids":PackedInt64Array([0,0]),"bullets":bullets,"traces":traces,"plain_shields":true,"payload_bytes":(32+48+32+32+8)*4}

func test_v2_consumer()->void:
	# Explicitly clone packed buffers at the publication boundary.
	var cache:=v2_fixture(0)
	var exposed:=cache.duplicate()
	exposed.body=cache.body.duplicate()
	var modified:PackedFloat32Array=exposed.body
	modified[0]=NAN
	exposed.body=modified
	check(cache.body[0]==10.0,"explicit packed copy isolates row mutation")
	var signed_owner:=Packet.new()
	check(signed_owner._accept_native(v2_fixture(1),-9223372036854775807),"signed RefCounted owner ID")
	check(not Packet.new()._accept_native(v2_fixture(1),0),"zero owner invalid")
	var p:=Packet.new()
	var d:=v2_fixture(1)
	check(p._accept_native(d,99),"v2 accepts direct packed rows and optional zero bullet serials")
	check(p.source_schema==2 and p.native_epoch==1 and p.ids[0]==16777217 and p.rows==d.body and p.pose==d.pose and p.info==d.info and p.bullets==d.bullets and p.traces==d.traces,"v2 no repacking and exact int64 ids")
	check(p.plain_shields_supported(),"v2 plain shield fixture")
	var bytes:=p.bytes()
	for i in 8:
		check(p._accept_native(d,99),"v2 immutable repeat")
	check(p.builds==1 and p.reused_ticks==8,"v2 tick-only publication")
	var invalid:Array[Dictionary]=[]
	var x:=v2_fixture(2);x.schema=3;invalid.append(x)
	x=v2_fixture(2);x.epoch=2;invalid.append(x)
	x=v2_fixture(0);invalid.append(x)
	x=v2_fixture(2);x.body=PackedFloat64Array([1.0]);invalid.append(x)
	x=v2_fixture(2);x.payload_bytes+=4;invalid.append(x)
	x=v2_fixture(2);x.ids=PackedInt64Array([16777217,16777217]);invalid.append(x)
	x=v2_fixture(2);x.ids=PackedInt64Array([16777218,16777217]);invalid.append(x)
	x=v2_fixture(2);x.body[0]=NAN;invalid.append(x)
	x=v2_fixture(2);x.pose[0]=INF;invalid.append(x)
	x=v2_fixture(2);x.pose[4]=NAN;invalid.append(x)
	x=v2_fixture(2);x.body[10]=1.5;invalid.append(x)
	x=v2_fixture(2);x.info[6]=3;invalid.append(x)
	x=v2_fixture(2);x.bullet_ids=PackedInt64Array([-1,0]);invalid.append(x)
	x=v2_fixture(2);x.bullets[12]=-INF;invalid.append(x)
	x=v2_fixture(2);x.bullets[12]=INF;invalid.append(x)
	x=v2_fixture(2);x.bullets[12]=INF;x.bullets[11]=0;x.bullets[7]=2;invalid.append(x)
	x=v2_fixture(2);x.traces[4]=INF;invalid.append(x)
	x=v2_fixture(2);x.plain_shields=false;invalid.append(x)
	for bad in invalid:
		check(not p._accept_native(bad,99),"v2 malformed/stale rejected")
		check(p.tick==1 and p.bytes()==bytes and p.builds==1 and not p.plain_shields_supported(),"v2 atomic retention, invalid render admission")
	check(not p._accept_native(v2_fixture(2),100),"v2 rejects different host")
	x=v2_fixture(2);x.body[8]=40;x.info[0]=1;x.info[4]=9.2;x.info[6]=1;x.info[7]=.5;x.plain_shields=false
	check(p._accept_native(x,99) and p.tick==2 and not p.plain_shields_supported() and p.info[0]==1 and p.info[6]==1,"v2 damaged/cooldown data retained without shader admission")
	x=v2_fixture(3);x.bullets[12]=INF;x.bullets[11]=0
	check(p._accept_native(x,99) and p.bullets[12]==INF,"native troop arrow lifetime remains unbounded")
	x=v2_fixture(4);x.body[6]=0;x.body[7]=0;x.plain_shields=false
	check(p._accept_native(x,99) and not p.plain_shields_supported(),"undefined shader direction is not admitted")
	var empty:=v2_fixture(0,2)
	for key in ["ids","bullet_ids"]:empty[key]=PackedInt64Array()
	for key in ["body","pose","info","bullets","traces"]:empty[key]=PackedFloat32Array()
	empty.payload_bytes=0;empty.plain_shields=false
	var stage:=Packet.new()
	check(stage._accept_native(empty,99) and stage.ids.is_empty() and not stage.plain_shields_supported(),"v2 empty stage allowed, no body renderer")

# Real native v2 checks run only when the method is present. No direct
# calls are statically bound to an ABI missing in the installed legacy DLL.
func test_v2_native(h: IndependentBattleHost, ids: PackedInt64Array, points: PackedVector2Array, faces: PackedVector2Array, legacy_meta: PackedFloat32Array)->bool:
	var p:=Packet.new()
	if not h.has_method("engine7_state_packet") and not h.has_method("engine7_state_statistics"):
		check(not p.publish_native(h),"legacy capability rejected by default")
		check(p.publish_native(h,legacy_meta,true) and p.source_schema==1,"explicit legacy diagnostic only")
		return false
	if not check(h.has_method("engine7_state_packet") and h.has_method("engine7_state_statistics"),"both schema 2 native methods"):
		return false
	if not check(p.publish_native(h) and p.source_schema==2,"actual v2 packet"):
		return true
	var initial_epoch:=p.native_epoch
	var initial_bytes:=p.bytes()
	var stats:Dictionary=h.call("engine7_state_statistics")
	var checksum:String=h.statistics().checksum
	for i in 8:
		check(p.publish_native(h),"native cached packet")
	var repeated:Dictionary=h.call("engine7_state_statistics")
	check(repeated.builds==stats.builds and repeated.hits==stats.hits and p.reused_ticks==8 and p.builds==1 and p.bytes()==initial_bytes,"native and consumer one build per tick")
	var returned:Dictionary=h.call("engine7_state_packet")
	var tampered:PackedFloat32Array=returned.body
	tampered[0]=NAN
	returned.body=tampered
	returned.tick=-100
	var fresh:Dictionary=h.call("engine7_state_packet")
	check(fresh.tick==p.tick and fresh.body==p.rows and p.bytes()==initial_bytes,"native API packed-buffer isolation")
	var cache_stats:Dictionary=h.call("engine7_state_statistics")
	check(cache_stats.builds==stats.builds and cache_stats.hits==stats.hits+2,"explicit packet reads reuse native packing")
	check(h.statistics().checksum==checksum,"native stream read-only")
	h.shutdown()
	check(not p.publish_native(h) and not p.native_valid,"shutdown invalidates consumer")
	var reset_stats:Dictionary=h.call("engine7_state_statistics")
	check(reset_stats.tick==-1 and reset_stats.builds==0 and reset_stats.epoch>initial_epoch,"native reset clears cache")
	var mixed_meta:=PackedFloat64Array([0,0,0,0,0,100,14,100,1,1,1,2,1,0,0,100,14,100,1,1])
	if not check(h.setup(ids,points,faces,mixed_meta,FIELD,false,false,true,true),"new stage"):
		return true
	check(h.campaign_player_init(Vector2(100,800),10000,14),"new player")
	check(h.configure_terrain(PackedVector2Array(),true,true,true),"new terrain")
	h.campaign_sync()
	check(not p.publish_native(h),"old consumer rejects new stage at reset tick")
	p=Packet.new()
	if not check(p.publish_native(h),"new stage v2 publication"):
		return true
	check(p.native_epoch>initial_epoch and p.tick==0 and not p.plain_shields_supported(),"new epoch and mixed roles")
	check(h.campaign_set_mage_projectiles(true),"enable actual mage cooldown")
	check(h.queue_command(1,1,60,Vector2.RIGHT),"actual damage")
	check(h.campaign_player_weapon(1,Vector2(100,800),Vector2.RIGHT,1,200,2,1),"actual projectile A")
	check(h.campaign_player_weapon(1,Vector2(100,850),Vector2.RIGHT,1,200,2,1),"actual projectile B")
	check(h.campaign_player_weapon(0,Vector2(100,900),Vector2.RIGHT,1,100,1,2),"actual trace")
	check(h.request_tick(),"mixed combat tick")
	h.campaign_sync()
	if not check(p.publish_native(h),"actual mixed v2 packet"):
		return true
	var roster:Array=h.campaign_roster_packet()
	var old:PackedFloat64Array=roster[1]
	check(p.ids==roster[0] and p.tick==h.frame_info().tick and p.clock==h.frame_info().clock,"native v2 IDs/epoch parity")
	for i in ids.size():
		var a:=i*16
		for j in 8:
			var legacy_slot:=j+13 if j<2 else j-2
			check(is_equal_approx(p.rows[a+j],old[a+legacy_slot]),"native motion field parity")
		check(is_equal_approx(p.rows[a+8],old[a+6]),"native HP parity")
	check(p.rows[8]==40 and p.info[0]==1 and is_equal_approx(p.info[4],9.2),"actual health style")
	check(p.info[16+6]==1 and p.info[16+7]>=0 and p.info[16+7]<=1,"actual mage cooldown")
	check(p.bullet_ids.size()==h.frame_info().bullets and p.bullet_ids.size()>=2 and p.bullets.size()==p.bullet_ids.size()*16,"actual projectile rows")
	check(p.traces.size()>=8 and Vector2(p.traces[0],p.traces[1])==Vector2(100,900) and Vector2(p.traces[2],p.traces[3])==Vector2(200,900) and p.traces[6]==0,"actual weapon trace endpoints/type")
	# Actual troop arrows (not player-shot commands) have +INF life.
	# Bounded fixture: stop at the first live arrow, max 60 ticks.
	h.shutdown()
	var archers:=PackedFloat64Array([0,1,0,0,0,100,14,100,1,1,1,1,1,0,0,100,14,100,1,1])
	if not check(h.setup(ids,PackedVector2Array([Vector2(400,400),Vector2(700,400)]),faces,archers,FIELD,false,false,true,true),"arrow stage"):
		return true
	check(h.campaign_player_init(Vector2(100,850),10000,14),"arrow player")
	check(h.configure_terrain(PackedVector2Array(),true,true,true),"arrow terrain")
	h.campaign_sync()
	p=Packet.new()
	var found:=false
	for i in 60:
		if not check(h.request_tick(),"arrow tick"):
			break
		h.campaign_sync()
		if not check(p.publish_native(h),"native arrow epoch"):
			break
		for b in p.bullet_ids.size():
			var k:=b*16
			if p.bullets[k+7]==1 and p.bullets[k+11]==0 and p.bullets[k+12]==INF:
				found=true
		if found:break
	check(found,"real troop arrow infinite lifetime coverage")
	return true

func test_depth_order()->void:
	var d:=v2_fixture(0)
	var source:PackedFloat32Array=d.body
	source[1]=360;source[3]=360
	source[17]=345;source[19]=345
	var original:=source.duplicate()
	var ordered:=BodyBatch.depth_sorted_rows(source)
	check(ordered.size()==32 and ordered[1]==345 and ordered[17]==360,"RID reversed depth order")
	check(source==original,"depth ordering preserves packet slots")
	source[17]=360;source[19]=360
	check(BodyBatch.depth_sorted_rows(source)==source,"exact equal depth stable slot")
	source[1]=360.9;source[3]=360.9;source[17]=360.1;source[19]=360.1
	check(BodyBatch.depth_sorted_rows(source)==source,"quantized depth tie stable slot")
	source[1]=360;source[3]=361;source[17]=345;source[19]=346
	ordered=BodyBatch.depth_sorted_rows(source)
	check(ordered.size()==32 and ordered[1]==345 and ordered[17]==360,"moving separated depth intervals")
	source[1]=345;source[3]=361;source[17]=360;source[19]=344
	check(BodyBatch.depth_sorted_rows(source).is_empty(),"crossing rejects fixed depth order")
	source[1]=345;source[3]=360;source[17]=345;source[19]=360
	check(BodyBatch.depth_sorted_rows(source)==source,"identical moving trajectory stable slot")
	source[1]=360.9;source[3]=361.1;source[17]=360.1;source[19]=360.2
	check(BodyBatch.depth_sorted_rows(source).is_empty(),"subpixel quantized order change rejected")
	source[1]=-12.9;source[3]=-12.9;source[17]=-12.1;source[19]=-12.1
	check(BodyBatch.depth_sorted_rows(source)==source,"negative depth truncates toward zero")
	source[1]=NAN
	check(BodyBatch.depth_sorted_rows(source).is_empty(),"invalid depth rejected")
	check(BodyBatch.depth_sorted_rows(PackedFloat32Array([1])).is_empty(),"malformed depth row rejected")

func test_draw_stream(h: IndependentBattleHost)->void:
	var roles:=[0,0,1,1,2,2,3,3,6,7,4,10,6,10]
	var undead:=[0,1,0,1,0,1,0,1,1,1,0,1,0,0]
	var expected:=[1,2,3,4,5,6,7,8,0,9,10,11,10,10]
	var ids:=PackedInt64Array()
	var points:=PackedVector2Array()
	var faces:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in roles.size():
		ids.append(i+1)
		points.append(Vector2(100+(i%7)*200,200+int(i/7)*500))
		faces.append(Vector2.RIGHT)
		meta.append_array(PackedFloat64Array([int(i%2==0),roles[i],i,0,undead[i],100,14,100,1,1]))
	var sizes:=PackedVector2Array()
	for i in 12:sizes.append(Vector2(4096,4096))
	if not check(h.setup(ids,points,faces,meta,FIELD,false,false,true,true),"mixed draw setup"):
		return
	check(h.campaign_player_init(Vector2(100,900),10000,14),"mixed draw player")
	h.campaign_sync()
	var checksum:String=h.statistics().checksum
	var packet:Dictionary=h.call("engine7_draw_packet",sizes,false)
	if not check(packet.get("schema")==2 and packet.get("live_ids")==ids,"native draw publication all combat roles"):
		h.shutdown();return
	var rows:PackedFloat32Array=packet.live
	check(rows.size()==28*ids.size() and packet.payload_bytes==rows.size()*4 and packet.graves.is_empty() and packet.live_order.is_empty() and packet.grave_order.is_empty(),"native draw exact row ABI")
	check(packet.live_cull.size()==ids.size()*8 and packet.grave_cull.is_empty() and packet.cull_bytes==ids.size()*32,"native draw cull sidecar ABI")
	var cull_copy:PackedFloat32Array=packet.live_cull
	cull_copy[0]=-123456.0
	check(h.call("engine7_draw_packet",sizes,false).live_cull[0]!=-123456.0,"cull packet detached")
	for i in ids.size():
		check(rows[i*28+22]==expected[i],"native atlas for combat role")
	var stats:Dictionary=h.call("engine7_draw_statistics")
	var changed:PackedFloat32Array=packet.live
	changed[0]=NAN
	var fresh:Dictionary=h.call("engine7_draw_packet",sizes,false)
	var repeated:Dictionary=h.call("engine7_draw_statistics")
	check(fresh.live[0]==points[0].x and repeated.builds==stats.builds and repeated.hits==stats.hits+1,"draw cache and independent copy")
	var combined:Dictionary=h.call("engine7_resident_body_packet",sizes,false)
	check(combined.get("schema")==3 and combined.get("live_ids")==fresh.live_ids and combined.get("grave_state",PackedByteArray()).is_empty(),"combined body ABI")
	var packed:PackedByteArray=combined.get("live_state",PackedByteArray())
	check(packed.size()==ids.size()*144 and combined.payload_bytes==packed.size(),"combined payload bytes")
	var exact:=true
	var pose:PackedByteArray=fresh.live.to_byte_array()
	var cull:PackedByteArray=fresh.live_cull.to_byte_array()
	for i in ids.size():
		exact=exact and packed.slice(i*144,i*144+112)==pose.slice(i*112,(i+1)*112) and packed.slice(i*144+112,(i+1)*144)==cull.slice(i*32,(i+1)*32)
	check(exact,"combined pose and cull bit parity")
	packed[0]=packed[0]^255
	check(h.call("engine7_resident_body_packet",sizes,false).live_state[0]!=packed[0],"combined detached copy")
	check(h.call("engine7_draw_packet",sizes,false).live==fresh.live,"schema2 after schema3")
	check(h.statistics().checksum==checksum,"draw publication read-only")
	check(h.call("engine7_draw_packet",PackedVector2Array(),false).is_empty(),"invalid atlas dimensions reject")
	var order:Dictionary=h.call("engine7_draw_packet",sizes,true)
	check(order.get("individual")==true and order.get("live_ids")==PackedInt64Array([1,2,3,4,5,6,7,9,13,8,11,12,14,10]),"stable native foot depth and ties")
	check(h.queue_command(1,2,10000,Vector2.RIGHT),"draw death command")
	check(h.request_tick(),"draw death tick");h.campaign_sync()
	packet=h.call("engine7_draw_packet",sizes,false)
	check(packet.get("live_ids",PackedInt64Array()).has(2) and h.campaign_visual_state(2)==2,"native falling body still drawn")
	for i in 28:
		check(h.request_tick(),"fall step");h.campaign_sync()
	packet=h.call("engine7_draw_packet",sizes,false)
	check(packet.get("grave_ids",PackedInt64Array()).has(2) and h.campaign_visual_state(2)==3,"native grave layer")
	check(h.queue_command(3,2,100,Vector2.RIGHT),"draw raise command")
	check(h.request_tick(),"draw raise tick");h.campaign_sync()
	packet=h.call("engine7_draw_packet",sizes,false)
	check(packet.get("live_ids",PackedInt64Array()).has(2) and not packet.get("grave_ids",PackedInt64Array()).has(2),"raised body returns to live layer")
	h.shutdown()
	check(h.call("engine7_draw_packet",sizes,false).is_empty() and h.call("engine7_draw_statistics").tick==-1,"draw stage reset")
